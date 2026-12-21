# Kernstueck des Helpdesk-Plugins: Verarbeitung eingehender Mails.
#
# Der Mail-Backend wird pro Postfach ueber MailProvider aufgeloest (Microsoft
# Graph oder generisches IMAP/SMTP); dieser Ablauf ist providerneutral.
#
# Ablauf pro Postfach:
#   1. Nachrichten ueber den Provider aus dem Quellordner laden
#   2. Check the sender against the black-/whitelist
#   3. Apply the "ignore" rules
#   4. Hand the MIME to Redmine's own MailHandler
#      (does ticket creation, reply matching via In-Reply-To / [#id] subject,
#       attachments and user creation)
#   5. Apply the rules to the created ticket, link the contact
#   6. Send the autoresponder for new tickets
#   7. Enqueue the AI summary and the completeness check asynchronously
#   8. Move the message to the target folder

module RedmineExpertHelpdesk
  class MailProcessor
    Result = Struct.new(:processed, :created_issues, :updated_issues, :skipped, :errors) do
      def to_h
        { :processed => processed, :created_issues => created_issues,
          :updated_issues => updated_issues, :skipped => skipped, :errors => errors }
      end
    end

    # The second argument stays positional for backwards compatibility - tests
    # inject a fake provider through it.
    def initialize(mailbox, provider = nil)
      @mailbox = mailbox
      @provider = provider || MailProvider.for(mailbox)
    end

    # Verarbeitet alle Nachrichten des Postfachs. Liefert ein Result-Objekt.
    # In maintenance mode nothing is fetched; the run is registered first so a
    # status read never misses a fetch that got past the check (see Maintenance).
    # +deadline+ (FetchAll.clock seconds): no further message is started after
    # it, the rest stays in the source folder for the next fetch.
    def process_all(limit = 25, deadline: nil)
      @service_unavailable = false
      HelpdeskFetchRun.track(@mailbox) do |run|
        @run = run
        next Result.new(0, [], [], 0, []) if Maintenance.active?(:fresh => true)

        # One session for the whole cycle: IMAP opens a single connection here
        # instead of one per message. Graph ignores it.
        @provider.with_session { run_cycle(limit, deadline) }
      end
    ensure
      @run = nil
    end

    # Whether the last process_all stopped because the mail service timed out
    # or answered 5xx/429 (MailProvider.service_unavailable?).
    def service_unavailable?
      @service_unavailable == true
    end

    private

    def run_cycle(limit, deadline = nil)
      result = Result.new(0, [], [], 0, [])

      begin
        messages = Array(@provider.list_messages(limit))
      rescue StandardError => e
        @service_unavailable = MailProvider.service_unavailable?(e)
        msg = MailProvider.utf8(I18n.t(:error_helpdesk_fetch_failed, :message => e.message))
        Rails.logger.error "Helpdesk (#{@mailbox.mailbox_address}): #{msg}"
        @mailbox.update_columns(:last_error => msg, :last_error_at => Time.current)
        result.errors << { :subject => nil, :error => msg }
        return result
      end

      messages.each_with_index do |meta, i|
        # Maintenance switched on mid-cycle: finish the message at hand, leave
        # the rest in the source folder for the next fetch.
        if i.positive?
          @run&.heartbeat!(i)
          if Maintenance.active?(:fresh => true)
            Rails.logger.info "Helpdesk (#{@mailbox.mailbox_address}): maintenance mode - " \
                              "stopped after #{i} of #{messages.size} message(s)"
            break
          end
        end
        # Before every message, the first included: listing alone may have used
        # up the budget.
        if deadline && FetchAll.clock >= deadline
          Rails.logger.warn "Helpdesk (#{@mailbox.mailbox_address}): time budget used up - " \
                            "stopped after #{i} of #{messages.size} message(s), the rest waits for the next fetch"
          break
        end

        begin
          process_message(meta, result)
        rescue StandardError => e
          Rails.logger.error "Helpdesk: Fehler bei Nachricht #{meta.id} (#{@mailbox.mailbox_address}): #{e.message}"
          # Both may carry raw header bytes (the database error quotes them):
          # they go into last_error and the fetch's JSON answer.
          result.errors << { :subject => MailProvider.utf8(meta.subject), :error => MailProvider.utf8(e.message) }
          unavailable = MailProvider.service_unavailable?(e)
          # The service failed, not the message. Before MailHandler saw the mail
          # nothing was stored: leave it unread for the next fetch instead of
          # filing a good mail as failed. After the hand-off a ticket or note may
          # exist, and an unread mail would be ingested a second time - so it is
          # filed as failed, as any other error.
          unless unavailable && !@handed_to_mail_handler
            begin
              move_failed(meta.id)
            rescue StandardError => move_err
              Rails.logger.warn "Helpdesk: Nachricht #{meta.id} konnte nicht in Fehlerordner verschoben werden: #{move_err.message}"
              # A mailbox-local error, but the service failed on the move.
              unavailable ||= MailProvider.service_unavailable?(move_err)
            end
          end
          # Do not try the remaining messages against a service that just failed.
          if unavailable
            @service_unavailable = true
            break
          end
        end
      end

      if result.errors.any?
        last = result.errors.last
        error_text = last[:subject].present? ? "\"#{last[:subject]}\": #{last[:error]}" : last[:error]
        @mailbox.update_columns(
          :last_fetched_at => Time.current,
          :last_error      => error_text,
          :last_error_at   => Time.current
        )
      else
        @mailbox.update_columns(:last_fetched_at => Time.current, :last_error => nil, :last_error_at => nil)
      end

      result
    end

    def process_message(meta, result)
      # Set right before MailHandler.receive: from there on a failure may leave
      # a ticket or note behind (see run_cycle).
      @handed_to_mail_handler = false
      sender = meta.from_address.to_s.downcase
      # Providers deliver UTF-8 already (ImapProvider#to_meta); this is the
      # last line before both reach the database.
      sender_name = MailProvider.utf8(meta.from_name)
      subject = MailProvider.utf8(meta.subject)

      # Black-/Whitelist und Ignorieren-Regeln: Nachricht bleibt unangetastet liegen?
      # Nein – abgelehnte Mails werden ebenfalls verschoben, damit sie nicht
      # bei jedem Abruf erneut geprueft werden.
      if sender_rejected?(sender)
        skip_message(meta, result, 'sender not allowed by the allow/deny list')
        return
      end
      if ignore_rule_matches?(subject, sender)
        skip_message(meta, result, 'ignore rule')
        return
      end

      # The project already has this mail (it was addressed to two of its
      # mailboxes, or a fetch repeats after a failed move). Another project
      # receiving it is no duplicate - each project gets its own ticket.
      # Part of the project-scoped matching: without it the second copy
      # threads into the same ticket anyway, as it always did.
      if thread_scope? && HelpdeskMessage.received_in_project?(meta.internet_message_id, @mailbox.project)
        skip_message(meta, result, "Message-ID #{meta.internet_message_id} already received in project " \
                                   "#{@mailbox.project.identifier}")
        return
      end

      # Before anything parses it: see MailProvider.utf8_header. That returns a
      # copy; the archived .eml keeps the bytes as received (archive_mime).
      raw_mime = @provider.message_mime(meta.id)
      mime = MailProvider.utf8_header(raw_mime)
      archive_mime = raw_mime

      if auto_reply_filtered?(mime, sender)
        skip_message(meta, result, 'auto-reply filter')
        return
      end

      # Phishing-Pruefung gegen den lokalen Feed-Spiegel (pro Projekt aktivierbar).
      # 'quarantine': Mail mit bestaetigtem Treffer wird ohne Ticket in den Skipped-Ordner verschoben.
      # 'neutralize': Links werden im Body ersetzt, Verarbeitung laeuft weiter.
      # Verdachtsfaelle (Weiterleitung/Kurz-URL/Linktext-Mismatch) werden nur markiert,
      # nie quarantaenisiert (zu viele legitime Faelle, z. B. Newsletter-Tracking).
      phishing_hits = []
      phishing_suspicions = []
      if phishing_check_enabled?
        scan = PhishingScanner.scan(mime)
        if scan[:hits].any? && phishing_action == 'quarantine'
          skip_message(meta, result, "phishing quarantine, #{scan[:hits].size} URL(s)")
          return
        end

        if scan[:hits].any? || scan[:suspicions].any?
          phishing_hits = scan[:hits]
          phishing_suspicions = scan[:suspicions]
          mime = scan[:mime]
          archive_mime = mime
          Rails.logger.warn "Helpdesk (#{@mailbox.mailbox_address}): #{phishing_hits.size} Phishing-URL(s) neutralisiert, " \
                            "#{phishing_suspicions.size} verschleierte(r) Link(s) markiert – #{subject.inspect} von #{sender}"
        end
      end

      # Thread markers pointing at another project's ticket are removed, so the
      # mail cannot leave this mailbox's project (see ThreadScope). Runs first:
      # every step below looks up the referenced ticket and must only find ours.
      # The archived .eml (archive_mime, set above) keeps the headers as
      # received (after phishing neutralisation, which is deliberate) - agents
      # need the original subject and references to follow the conversation.
      # Only MailHandler sees the rewritten copy.
      scope = thread_scope? ? ThreadScope.new(@mailbox.project).scrub(mime) : ThreadScope::Result.new(mime, [], false)
      if scope.changed
        Rails.logger.info "Helpdesk (#{@mailbox.mailbox_address}): thread markers of other projects removed " \
                          "(#{scope.foreign_issues.map { |i| "##{i.id}" }.join(', ').presence || 'unknown tickets'})"
      end
      mime = scope.mime

      # Vorverarbeitung: Wenn das referenzierte Ticket geschlossen und zu alt ist,
      # Thread-Header entfernen, damit MailHandler ein neues Ticket anlegt.
      mime = maybe_strip_thread_for_new_issue(mime)

      # NDR-Mails haben Auto-Submitted: auto-replied, was Redmines MailHandler
      # ebenfalls als Auto-Reply ablehnt. Header fuer NDRs entfernen.
      mime = strip_auto_submitted_for_ndr(mime)

      # Stellt sicher, dass Antworten auf Helpdesk-Mails dem richtigen Ticket
      # zugeordnet werden, auch wenn der Betreff kein [#id]-Tag enthaelt.
      mime = ensure_thread_reference(mime)

      # Inline images: make sure the body MailHandler keeps still references the
      # embedded images (only needed when Redmine builds the body from the HTML
      # part - see InlineImages). The original MIME stays untouched, it is what
      # gets archived as .eml further down.
      @handed_to_mail_handler = true
      object = MailHandler.receive(InlineImages.prepare_mime(mime), mail_handler_options)

      unless object
        # MailHandler turned the mail down and logged why at info level only.
        skip_message(meta, result, mail_handler_rejection(mime, sender))
        return
      end

      issue, new_issue = extract_issue(object)

      if issue
        # MailHandler has saved the embedded images as attachments but left their
        # "[cid:...]" references in the text - point them at those attachments so
        # the ticket shows the pictures instead of the markers.
        InlineImages.rewrite!(object, mime)

        # Signature logos and tracking pixels an agent has blacklisted. After the
        # rewrite, because the markup this removes is the one the rewrite wrote.
        AttachmentBlacklist.filter!(object, issue)

        apply_new_issue_defaults(issue, subject, sender) if new_issue
        reopened = new_issue ? false : apply_reply_status(issue, (object.is_a?(Journal) ? object : nil))
        contact = HelpdeskContact.find_or_create_for(sender, sender_name, @mailbox.project)
        HelpdeskTicketInfo.link!(issue, contact, @mailbox)

        # Mark the ticket as waiting for an agent. Runs after link!, so the
        # HelpdeskTicketInfo row is guaranteed to exist. New tickets are not flagged
        # (they are new work by definition), and neither are mails an agent sent in
        # themselves.
        if !new_issue && HelpdeskTicketInfo.awaiting_agent_enabled? && !agent_authored?(object, issue)
          HelpdeskTicketInfo.mark_awaiting_agent!(
            issue, reopened ? 'reopen' : 'reply', meta.received_at || Time.current
          )
        end

        eml_author = (object.is_a?(Journal) ? object.user : issue.author) || User.anonymous

        # The archive may carry raw header bytes; To and Cc go to the database.
        parsed_mail = Mail.read_from_string(MailProvider.utf8_header(archive_mime)) rescue nil
        msg = HelpdeskMessage.create!(
          :issue             => issue,
          :helpdesk_contact  => contact,
          :helpdesk_mailbox  => @mailbox,
          :direction         => 'in',
          :message_id        => meta.internet_message_id,
          :subject           => subject,
          :sent_at           => meta.received_at,
          :recipient_to      => parsed_mail&.to&.join(', '),
          :recipient_cc      => parsed_mail&.cc&.join(', '),
          :journal_id        => (object.is_a?(Journal) ? object.id : nil)
        )

        eml_att = attach_eml(issue, archive_mime, eml_author)
        if eml_att
          msg.update_column(:eml_attachment_id, eml_att.id)
          # Kein HTML mehr in die Journal-Notiz schreiben: Redmines Wiki-Sanitizer
          # entfernt class-Attribute, Styling ist so nicht moeglich. Die einzeilige
          # Mail-Kopfzeile wird clientseitig injiziert (_issue_sidebar.html.erb,
          # Badge im h4.note-header per Timestamp-Matching).
        end

        relate_across_projects(issue, scope.foreign_issues, meta.internet_message_id) if thread_scope?

        send_autoresponder(issue, contact, meta.internet_message_id) if new_issue && @mailbox.autoresponder_enabled?
        if phishing_hits.any? || phishing_suspicions.any?
          add_phishing_note(issue, phishing_hits, phishing_suspicions)
        end
        enqueue_ai_summary(issue, object, new_issue, msg)
        enqueue_completeness_check(issue, msg) if new_issue
        (new_issue ? result.created_issues : result.updated_issues) << issue.id
      end

      move_processed(meta.id)
      result.processed += 1
    end

    # Optionen fuer den Redmine MailHandler – Projekt und Standardwerte des Postfachs
    def mail_handler_options
      issue_attrs = { :project => @mailbox.project.identifier }
      issue_attrs[:tracker]  = @mailbox.default_tracker.name  if @mailbox.default_tracker
      issue_attrs[:priority] = @mailbox.default_priority.name if @mailbox.default_priority
      issue_attrs[:status]   = @mailbox.default_status.name   if @mailbox.default_status

      {
        :issue                  => issue_attrs,
        :unknown_user           => unknown_user_mode,
        :no_account_notice      => '1',
        :no_permission_check    => '1',
        :no_notification        => @mailbox.suppress_notifications? ? '1' : nil,
        :accept_inactive_sender => accept_inactive_sender? || nil
      }.compact
    end

    def unknown_user_mode
      @mailbox.unknown_user_mode.presence || 'accept'
    end

    # A mailbox that takes mail from people without any account takes it from
    # people with a locked one too (see Patches::MailHandlerPatch). Only a
    # mailbox that ignores unknown senders keeps core's rule.
    def accept_inactive_sender?
      unknown_user_mode != 'ignore'
    end

    # Why MailHandler returned no ticket. It logs the reason at info level only,
    # so this names the likely one, checked in MailHandler's own order.
    def mail_handler_rejection(mime, sender)
      mail = Mail.read_from_string(mime) rescue nil
      return "sent from Redmine's own address" if Patches::MailHandlerPatch.emission_address?(sender)
      return 'auto-generated mail (Auto-Submitted or X-Autoreply)' if mail && Patches::MailHandlerPatch.auto_generated?(mail)

      user = User.find_by_mail(sender)
      return "the sender's Redmine account #{user.login} is not active" if user && !user.active?
      return 'unknown sender, the mailbox ignores them' if user.nil? && unknown_user_mode == 'ignore'

      'rejected by MailHandler, e.g. a reply to a ticket that no longer exists'
    end

    def extract_issue(object)
      case object
      when Issue   then [object, true]
      when Journal then [object.journalized.is_a?(Issue) ? object.journalized : nil, false]
      else [nil, false]
      end
    end

    # KI-Zusammenfassung asynchron anstossen (nicht blockierend). Prueft globale
    # und projektspezifische Aktivierung sowie den Umfang (nur Erstmail vs. auch
    # Antworten), damit ohne aktivierte Funktion kein Job in die Queue geht.
    # Fehler beim Enqueue duerfen die Mailverarbeitung nicht abbrechen.
    def enqueue_ai_summary(issue, object, new_issue, msg)
      return unless RedmineExpertHelpdesk::AiFeatures.ai_enabled?

      ps = HelpdeskProjectSetting.for_project(issue.project)
      return unless ps.ai_summary_enabled?
      return if !new_issue && !ps.ai_summary_for_replies?

      HelpdeskAiSummaryJob.perform_later(
        issue.id,
        :journal_id => (object.is_a?(Journal) ? object.id : nil),
        :message_id => msg.id
      )
    rescue => e
      Rails.logger.warn("[helpdesk][ai] Enqueue fehlgeschlagen (Issue ##{issue.id}): #{e.message}")
    end

    # Enqueue the completeness check of the first mail. New tickets only: a reply in
    # a running conversation must never trigger an automatic follow-up. The cheap
    # switches are checked here already, so no job is queued while the feature is
    # off. An enqueue failure must not abort mail processing.
    def enqueue_completeness_check(issue, msg)
      return unless Setting.plugin_redmine_expert_helpdesk['info_request_enabled'].to_s == '1'
      return unless HelpdeskProjectSetting.for_project(issue.project).info_request_enabled?

      HelpdeskCompletenessJob.perform_later(issue.id, :message_id => msg.id)
    rescue => e
      Rails.logger.warn("[helpdesk][info_request] Enqueue fehlgeschlagen " \
                        "(Issue ##{issue.id}): #{e.message}")
    end

    # --- Ticket-Wiedereroeffnung --------------------------------------------

    # Entfernt Thread-Header aus der MIME-Nachricht, wenn das referenzierte
    # Ticket geschlossen UND aelter als reopen_max_age_days ist.
    # Dadurch legt MailHandler ein neues Ticket an statt einen Kommentar anzuhaengen.
    def maybe_strip_thread_for_new_issue(mime)
      return mime unless @mailbox.reopen_max_age_days.to_i > 0

      msg = Mail.read_from_string(mime)
      issue = find_referenced_issue(msg)
      return mime unless issue&.status&.is_closed?

      age_days = (Time.current.to_f - issue.updated_on.to_f) / 86_400.0
      return mime if age_days <= @mailbox.reopen_max_age_days.to_i

      Rails.logger.info "Helpdesk (#{@mailbox.mailbox_address}): Ticket ##{issue.id} ist #{age_days.round} Tage geschlossen " \
                        "(Limit: #{@mailbox.reopen_max_age_days} Tage) – neues Ticket wird erstellt"

      msg['in-reply-to'] = nil
      msg['references']  = nil
      msg.subject = msg.subject.to_s.gsub(/\s*\[#\d+\]\s*/, ' ').strip
      msg.to_s
    rescue StandardError => e
      Rails.logger.warn "Helpdesk: Thread-Vorverarbeitung fehlgeschlagen: #{e.message}"
      mime
    end

    # The ticket the mail refers to: the [#ID] tag in the subject, else a logged
    # helpdesk message named in In-Reply-To/References. With the project-scoped
    # matching on, never a ticket of another project - ThreadScope has removed
    # those markers already, and the lookup applies the same rule so it cannot
    # reintroduce one.
    def find_referenced_issue(msg)
      scope = ThreadScope.new(@mailbox.project) if thread_scope?
      ours  = ->(issue) { issue && (scope.nil? || scope.local?(issue)) }

      if msg.subject.to_s =~ /\[#(\d+)\]/
        issue = Issue.find_by(:id => $1.to_i)
        return issue if ours.call(issue)
      end

      ref_ids = [msg['in-reply-to']&.value.to_s, msg['references']&.value.to_s]
                .join(' ').scan(/<([^>]+)>/).flatten
      if ref_ids.any?
        variants = ref_ids.flat_map { |id| HelpdeskMessage.message_id_variants(id) }
        issue = HelpdeskMessage.includes(:issue).where(:message_id => variants)
                               .filter_map(&:issue).find(&ours)
        return issue if issue
      end

      nil
    end

    def thread_scope?
      @thread_scope = ThreadScope.enabled? if @thread_scope.nil?
      @thread_scope
    end

    # --- Cross-project references ---------------------------------------------

    # Relates the ticket to the tickets of other projects this mail belongs to:
    # the ones its thread markers pointed at (removed by ThreadScope) and the
    # ones other projects created from the very same mail (same Message-ID).
    # A relation instead of a note, because Redmine shows a relation - and its
    # journal detail - only to users who can see both tickets: people of one
    # project learn the mail went elsewhere too, without seeing anything of a
    # project they have no access to.
    #
    # Redmine's "Allow cross-project issue relations" setting is respected; when
    # it is off the relation is skipped and logged. A failure never breaks the
    # mail processing - the ticket is already saved at this point.
    def relate_across_projects(issue, foreign_issues, message_id)
      variants = HelpdeskMessage.message_id_variants(message_id)
      siblings = if variants.any?
                   HelpdeskMessage.incoming.includes(:issue).where(:message_id => variants)
                                  .where.not(:issue_id => issue.id).filter_map(&:issue)
                 else
                   []
                 end

      # A removed marker only proves that the sender knows a ticket number; any
      # stranger can put "[#1]" in a subject. Relate to it only when the ticket
      # is a helpdesk ticket, i.e. a conversation the mail can plausibly belong
      # to. Siblings are helpdesk tickets by definition.
      helpdesk_foreign = Array(foreign_issues).select { |o| o.project&.module_enabled?(:helpdesk) }
      others = (helpdesk_foreign + siblings).uniq.reject { |o| o.project_id == issue.project_id }
      others.each { |other| relate_issues(issue, other) }
    rescue StandardError => e
      Rails.logger.warn "Helpdesk (#{@mailbox.mailbox_address}): cross-project relation for ##{issue.id} failed: #{e.message}"
    end

    def relate_issues(issue, other)
      ThreadScope.relate(issue, other, "Helpdesk (#{@mailbox.mailbox_address})")
    end

    # Injiziert [#id] in den Betreff, wenn die Mail als Antwort auf eine bekannte
    # Helpdesk-Nachricht erkannt wird und der Betreff noch kein [#id]-Tag enthaelt.
    # Sichert die Thread-Zuordnung auch dann, wenn das Betreff geaendert wurde oder
    # der Autoresponder ohne [#id] konfiguriert ist.
    def ensure_thread_reference(mime)
      msg = Mail.read_from_string(mime)
      return mime if msg.subject.to_s =~ /\[#\d+\]/  # bereits vorhanden

      issue = find_referenced_issue(msg)
      return mime unless issue

      Rails.logger.info "Helpdesk (#{@mailbox.mailbox_address}): Thread-Referenz auf Ticket ##{issue.id} erkannt – [##{issue.id}] in Betreff injiziert"
      msg.subject = "[##{issue.id}] #{msg.subject}"
      msg.to_s
    rescue StandardError => e
      Rails.logger.warn "Helpdesk: ensure_thread_reference fehlgeschlagen: #{e.message}"
      mime
    end

    # Applies the mailbox's configured status for an inbound customer reply. Which
    # status that is depends on the state the ticket is in when the mail arrives:
    # a closed ticket is reopened with reopen_status_id, an open one is moved to
    # open_reply_status_id. The two are separate settings because a helpdesk that keeps
    # a ticket open while it waits for the customer ("waiting for customer") still
    # wants the reply to move it on, and that is not the status a reopened ticket
    # should land in. Either one blank means "leave the ticket's status alone".
    #
    # Returns true only for an actual reopen, meaning a closed ticket that ends up in
    # an open status. The caller labels the awaiting-agent reason from that, and the
    # two cases it deliberately excludes are a status change on an already open
    # ticket, and a reopen status that is itself closed (a mailbox may well point at
    # *Rejected*): neither leaves the ticket open, and TicketStatistics counts a
    # reopen as a closed -> non-closed transition, so calling either one a reopen
    # would label a ticket *Reopened* that the statistics never count.
    #
    # save(validate: false) is deliberate and must stay: the ticket is mutated from
    # arbitrary inbound mail, and a field made mandatory, a workflow transition or a
    # locked version added since the ticket was created would otherwise make the save
    # fail silently -- leaving the ticket closed with the customer's reply inside it.
    #
    # Not resetting the SLA solution time here is deliberate too, and looks like an
    # oversight if you only read this method. Sla.sync_solution! hangs off
    # controller_issues_edit_after_save, so it never fires for this model-level save
    # and info.solution_business_minutes keeps the value from the first close. That
    # is the intended reading: the statistic means "time to first solution". The
    # displayed clock is unaffected -- helpdesk_sla_solution derives "done" from
    # closed?, so it correctly starts running again while the ticket is open -- and
    # a later close through the UI keeps the first value anyway, because
    # sync_solution! returns early once solution_business_minutes is set. Making the
    # reopen reset it would change what the SLA statistics report, so do not "fix"
    # this without deciding that question first.
    def apply_reply_status(issue, journal = nil)
      closed    = issue.status&.is_closed? ? true : false
      status_id = closed ? @mailbox.reopen_status_id : @mailbox.open_reply_status_id
      return false if status_id.blank?

      new_status = IssueStatus.find_by(:id => status_id)
      return false unless new_status
      return false if new_status.id == issue.status_id

      reopened      = closed && !new_status.is_closed?
      old_status_id = issue.status_id
      issue.status = new_status
      issue.save(:validate => false)
      record_reply_status_journal(issue, journal, old_status_id, new_status.id)
      Rails.logger.info "Helpdesk (#{@mailbox.mailbox_address}): Ticket ##{issue.id} " \
                        "#{reopened ? 'wiedereroffnet' : 'auf Antwortstatus gesetzt'} \u2013 Status \"#{new_status.name}\""
      reopened
    end

    # Makes the automatic status change visible in the ticket history. Because the
    # status is set without init_journal, Redmine writes no journal on its own.
    #
    # Preferred path: attach the status detail to the journal MailHandler just created
    # for the customer reply. That shows one history entry (note + status change)
    # instead of two, and creates no new Journal record -- so it cannot notify anyone.
    # Using issue.init_journal instead would arm Redmine's notification after_save and
    # could send mail, which this feature explicitly must not do.
    def record_reply_status_journal(issue, journal, old_status_id, new_status_id)
      detail = {
        :property => 'attr', :prop_key => 'status_id',
        :old_value => old_status_id.to_s, :value => new_status_id.to_s
      }

      if journal&.persisted?
        JournalDetail.create!(detail.merge(:journal => journal))
      else
        fallback = Journal.new(:journalized => issue, :user => issue.author || User.anonymous)
        fallback.notify = false # Journal#after_create would mail the watchers otherwise
        fallback.details << JournalDetail.new(detail)
        fallback.save!
      end
    rescue StandardError => e
      Rails.logger.warn "Helpdesk: Status-Journal fuer Ticket ##{issue.id} fehlgeschlagen: #{e.message}"
    end

    # True when the inbound mail was written by an agent (someone allowed to reply to
    # customers), so their own mail does not flag the ticket as waiting. Uses the same
    # definition of "agent" as the clear path in JournalPatch, which keeps setting and
    # clearing symmetric.
    def agent_authored?(object, issue)
      return false unless object.is_a?(Journal)

      user = object.user
      user.present? && user.allowed_to?(:send_helpdesk_reply, issue.project)
    rescue StandardError
      false
    end

    # --- Auto-Reply-Filter --------------------------------------------------

    # Prueft, ob die Mail als automatisch generierte Nachricht erkannt wurde
    # und vom Filter abgefangen werden soll.
    # Gibt false zurueck, wenn:
    #   - der Filter am Postfach deaktiviert ist
    #   - der Absender in der Absender-Whitelist steht
    #   - ein Header:Wert-Paar der Header-Whitelist in der Mail vorkommt
    def auto_reply_filtered?(mime, sender)
      return false unless @mailbox.auto_reply_filter_enabled?

      # Absender-Whitelist: dieser Absender soll auch mit Auto-Reply-Headern
      # verarbeitet werden (z. B. bekanntes Monitoring-System).
      sender_wl = parse_list(@mailbox.auto_reply_sender_whitelist)
      return false if sender_wl.any? && list_matches?(sender_wl, sender)

      begin
        msg = Mail.read_from_string(mime)
      rescue StandardError => e
        Rails.logger.warn "Helpdesk: Mail-Parse fuer Auto-Reply-Check fehlgeschlagen: #{e.message}"
        return false
      end

      # NDR-Erkennung vor dem eigentlichen Auto-Reply-Check.
      # RFC 3462: Delivery Status Notification hat immer report-type=delivery-status.
      # Exchange-spezifische Indikatoren als Fallback.
      if ndr_message?(msg)
        Rails.logger.info "Helpdesk (#{@mailbox.mailbox_address}): NDR erkannt, wird verarbeitet – CT=#{msg.content_type.inspect}"
        return false
      end

      trigger = auto_reply_trigger(msg)
      return false unless trigger

      Rails.logger.debug "Helpdesk: Auto-Reply-Trigger: #{trigger}"

      # Header-Whitelist: bestimmte Header:Wert-Paare heben den Filter auf.
      # Format je Zeile: "Header-Name: Wert" oder "Header-Name: *" fuer beliebigen Wert.
      return false if auto_reply_header_whitelist_matches?(msg)

      true
    end

    # Shared with HelpdeskCompletenessJob, which needs the same answer to "did a
    # human write this" for the opposite reason - see AutomatedMail.
    def auto_reply_trigger(msg)
      AutomatedMail.trigger(msg)
    end

    # Erkennt NDR-/DSN-Nachrichten, die trotz Auto-Reply-Headern verarbeitet werden sollen.
    def ndr_message?(msg)
      AutomatedMail.ndr?(msg)
    end

    # Entfernt Auto-Submitted-Header aus NDR-MIME, damit Redmines MailHandler
    # die Nachricht nicht als Auto-Reply ignoriert.
    def strip_auto_submitted_for_ndr(mime)
      msg = Mail.read_from_string(mime)
      return mime unless ndr_message?(msg)

      msg.header.fields.delete_if { |f| f.name.casecmp('auto-submitted').zero? }
      msg.to_s
    rescue StandardError => e
      Rails.logger.warn "Helpdesk: strip_auto_submitted_for_ndr fehlgeschlagen: #{e.message}"
      mime
    end

    # Prueft, ob ein Eintrag der Header-Whitelist des Postfachs in der Mail vorkommt.
    def auto_reply_header_whitelist_matches?(msg)
      parse_list(@mailbox.auto_reply_header_whitelist).any? do |entry|
        if entry.include?(':')
          header_name, expected = entry.split(':', 2).map(&:strip)
          actual = msg[header_name.downcase]&.value.to_s.strip
          expected == '*' ? actual.present? : actual.casecmp(expected).zero?
        else
          msg[entry.downcase.strip]&.value.to_s.present?
        end
      end
    end

    # --- Black-/Whitelist ---------------------------------------------------

    # Eintraege (eine Adresse oder Domain pro Zeile). Whitelist gewinnt:
    # Ist eine Whitelist gepflegt, sind nur deren Absender erlaubt.
    def sender_rejected?(sender)
      allow = parse_list(@mailbox.allow_list)
      deny  = parse_list(@mailbox.deny_list)

      return true if allow.any? && !list_matches?(allow, sender)
      return true if deny.any? && list_matches?(deny, sender)

      false
    end

    def parse_list(text)
      AutomatedMail.parse_list(text)
    end

    def list_matches?(entries, sender)
      AutomatedMail.list_matches?(entries, sender)
    end

    # --- Regeln ---------------------------------------------------------------

    def ignore_rule_matches?(subject, sender)
      @mailbox.helpdesk_rules.where(:action_type => 'ignore').any? do |rule|
        rule.matches?(subject, sender)
      end
    end

    # New tickets only: first the project's default assignee, then the mailbox
    # rules - a matching rule is the more specific statement and may override
    # the default.
    def apply_new_issue_defaults(issue, subject, sender)
      # Ticket neu laden, damit lock_version aktuell ist (MailHandler speichert das
      # Ticket mehrfach, was zu StaleObjectError fuehrt, wenn wir die veraltete
      # In-Memory-Instanz speichern wuerden).
      issue.reload
      changed = apply_default_assignee(issue)
      @mailbox.helpdesk_rules.where.not(:action_type => 'ignore').order(:position).each do |rule|
        next unless rule.matches?(subject, sender)

        changed = true if rule.apply_to(issue)
      end
      issue.save(:validate => false) if changed
    end

    # Only when nobody is assigned yet: MailHandler may already have honoured an
    # "Assigned to:" keyword from the mail, and that wins over the project default.
    def apply_default_assignee(issue)
      return false if issue.assigned_to_id.present?

      assignee = project_setting.default_assignee
      return false unless assignee

      issue.assigned_to = assignee
      true
    end

    # --- Phishing-Pruefung ----------------------------------------------------

    # Aktiv wenn: global eingeschaltet + im Projekt aktiviert + Spiegel nicht leer.
    # Loggt den Grund, wenn die Pruefung uebersprungen wird.
    def phishing_check_enabled?
      unless Setting.plugin_redmine_expert_helpdesk['phishtank_enabled'] == '1'
        Rails.logger.info "Helpdesk/Phishing (#{@mailbox.mailbox_address}): Pruefung uebersprungen – global deaktiviert"
        return false
      end
      unless project_setting.phishing_check_enabled?
        Rails.logger.info "Helpdesk/Phishing (#{@mailbox.mailbox_address}): Pruefung uebersprungen – im Projekt '#{@mailbox.project.identifier}' deaktiviert"
        return false
      end
      unless HelpdeskPhishingUrl.exists?
        Rails.logger.warn "Helpdesk/Phishing (#{@mailbox.mailbox_address}): Pruefung uebersprungen – PhishTank-Spiegel ist leer"
        return false
      end

      Rails.logger.info "Helpdesk/Phishing (#{@mailbox.mailbox_address}): Pruefung aktiv (Aktion: #{phishing_action})"
      true
    end

    def phishing_action
      project_setting.effective_phishing_action
    end

    def project_setting
      @project_setting ||= HelpdeskProjectSetting.for_project(@mailbox.project)
    end

    # Interne Notiz am Ticket: welche Phishing-URLs neutralisiert und welche
    # verschleierten Links markiert wurden.
    def add_phishing_note(issue, hits, suspicions = [])
      sections = []

      if hits.any?
        lines = hits.map do |h|
          detail = h[:target].present? ? " (Ziel: #{h[:target]})" : ''
          resolved = h[:resolved_url].present? ? " -> #{h[:resolved_url]}" : ''
          "* #{h[:url]}#{resolved} – #{h[:source_label]}#{detail}"
        end
        sections << "#{I18n.t(:note_helpdesk_phishing_links_removed, :count => hits.size)}\n\n#{lines.join("\n")}"
      end

      if suspicions.any?
        lines = suspicions.map { |s| "* #{s[:url]} – #{s[:label]}" }
        sections << "#{I18n.t(:note_helpdesk_phishing_suspicions, :count => suspicions.size)}\n\n#{lines.join("\n")}"
      end

      Journal.create!(
        :journalized   => issue,
        :user          => User.anonymous,
        :notes         => sections.join("\n\n"),
        :private_notes => false
      )
    rescue StandardError => e
      Rails.logger.error "Helpdesk: Phishing-Notiz fuer Ticket ##{issue.id} fehlgeschlagen: #{e.message}"
    end

    # --- Autoresponder --------------------------------------------------------

    def send_autoresponder(issue, contact, in_reply_to_message_id = nil)
      body = TemplateRenderer.render(@mailbox.autoresponder_body, :issue => issue, :contact => contact)
      subject = TemplateRenderer.render(
        @mailbox.autoresponder_subject.presence || "[##{issue.id}] {{ticket_subject}}",
        :issue => issue, :contact => contact
      )

      # MIME aufbauen, damit In-Reply-To / References gesetzt werden koennen.
      # Microsoft Graph lehnt diese Header bei JSON-Anfragen (sendMail) mit HTTP 400 ab.
      # Durch die References-Verknuepfung mit der urspruenglichen Kundenmail erkennt
      # Redmines MailHandler Antworten auf den Autoresponder und ordnet sie dem Ticket zu.
      mail = Mail.new
      mail.from    = @mailbox.from_address
      # Opt-in only; see HelpdeskMailbox#reply_to_address.
      reply_to_addr = @mailbox.reply_to_address
      mail.reply_to = reply_to_addr if reply_to_addr
      mail.to      = contact.email
      mail.subject = subject
      mail.body    = body

      if in_reply_to_message_id.present?
        ref_id = "<#{in_reply_to_message_id.to_s.delete('<>').strip}>"
        mail['In-Reply-To'] = ref_id
        mail['References']  = ref_id
      end

      MailLogger.track(
        :kind => 'autoresponder', :mailbox => @mailbox, :issue => issue,
        :to => contact.email, :subject => subject, :message_id => mail.message_id
      ) { deliver_autoresponder(mail) }

      HelpdeskMessage.create!(
        :issue => issue, :helpdesk_contact => contact, :helpdesk_mailbox => @mailbox,
        :direction => 'out', :subject => subject, :sent_at => Time.current
      )

      # Interne Notiz: Autoresponder-Versand im Ticket-Journal vermerken
      Journal.create!(
        :journalized   => issue,
        :user          => User.anonymous,
        :notes         => I18n.t(:note_helpdesk_autoresponder_sent, :email => contact.email),
        :private_notes => false
      )
    rescue MailProvider::ProviderError => e
      Rails.logger.error "Helpdesk: Autoresponder fuer Ticket ##{issue.id} fehlgeschlagen: #{e.message}"
    end

    # The autoresponder takes the mailbox's outgoing route like every other
    # outgoing mail: 'smtp' hands the message to Redmine's own ActionMailer
    # configuration, everything else goes through a provider.
    def deliver_autoresponder(mail)
      if @mailbox.outgoing_route == 'smtp'
        mail.delivery_method(ActionMailer::Base.delivery_method,
                             ActionMailer::Base.smtp_settings || {})
        mail.deliver!
        # Redmine's relay files nothing in the mailbox, so archive it ourselves.
        @provider.archive_sent(mail.to_s)
      else
        autoresponder_provider.send_mail_mime(mail.to_s)
      end
    end

    # Reuse the injected fetch provider where it is also the sender, so tests can
    # keep driving the whole cycle through one double.
    def autoresponder_provider
      return @provider if @mailbox.outgoing_route == 'mailbox_smtp'

      MailProvider.outgoing_for(@mailbox)
    end

    def move_processed(message_id)
      @provider.mark_as_read(message_id)
      return if @mailbox.processed_folder.blank?

      @provider.move_message(message_id, @mailbox.processed_folder)
    end

    # Every skipped mail says why, at warn level: a log level of warn hides
    # MailHandler's own info lines, and a mail skipped without a trace looks like
    # one that never arrived - with no skipped folder set it even lies among the
    # processed ones.
    def skip_message(meta, result, reason)
      Rails.logger.warn "Helpdesk (#{@mailbox.mailbox_address}): message skipped (#{reason}) - " \
                        "#{meta.subject.to_s.inspect} from #{meta.from_address}"
      move_skipped(meta.id)
      result.skipped += 1
    end

    # Uebersprungene Mails (Blacklist, Ignorier-Regel, Auto-Reply) in den
    # konfigurierten Ordner verschieben. Fallback: processed_folder.
    def move_skipped(message_id)
      @provider.mark_as_read(message_id)
      target = @mailbox.skipped_folder.presence || @mailbox.processed_folder.presence
      return if target.blank?

      @provider.move_message(message_id, target)
    end

    # Fehlgeschlagene Mails (Exception waehrend der Verarbeitung) in den
    # konfigurierten Ordner verschieben. Fallback: processed_folder.
    def move_failed(message_id)
      @provider.mark_as_read(message_id)
      target = @mailbox.failed_folder.presence || @mailbox.processed_folder.presence
      return if target.blank?

      @provider.move_message(message_id, target)
    end

    # Haengt die originale Mail als .eml-Datei an das Ticket an.
    # Verwendet StringIO um Probleme mit Tempfile-Lebensdauer zu vermeiden.
    # Liefert das gespeicherte Attachment-Objekt oder nil bei Fehler.
    def attach_eml(issue, mime, author)
      filename = "original_mail_#{Time.current.strftime('%Y%m%d_%H%M%S')}.eml"

      # Sicherstellen, dass die Bytes unveraendert als Binary gespeichert werden
      raw = mime.dup.force_encoding('BINARY')
      io  = StringIO.new(raw)
      io.define_singleton_method(:original_filename) { filename }
      io.define_singleton_method(:content_type)      { 'application/octet-stream' }

      att = Attachment.new(
        :container   => issue,
        :file        => io,
        :description => 'Original E-Mail',
        :author      => author
      )
      att.save!
      att
    rescue StandardError => e
      Rails.logger.warn "Helpdesk: EML-Anhang fuer Ticket ##{issue.id} fehlgeschlagen: #{e.message}\n#{e.backtrace.first(3).join('\n')}"
      nil
    end
  end
end
