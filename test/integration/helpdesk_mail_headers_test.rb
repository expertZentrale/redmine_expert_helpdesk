require File.expand_path('../../test_helper', __FILE__)

# "Mail headers" next to "Original Email": the header block of an incoming mail's
# archived .eml, as a dialog on the ticket page (XHR) or as a page of its own.
class HelpdeskMailHeadersTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :members, :member_roles, :roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :enumerations, :issues

  EML = "Return-Path: <bounce@mail.example.com>\r\n" \
        "Received: from mail.example.com (mail.example.com [192.0.2.10])\r\n" \
        "\tby mx.helpdesk.example; Tue, 8 Dec 2026 09:15:02 +0100\r\n" \
        "Authentication-Results: mx.helpdesk.example; spf=pass smtp.mailfrom=example.com;\r\n" \
        "\tdkim=pass header.d=example.com; dmarc=pass\r\n" \
        "From: Kunde <kunde@example.com>\r\n" \
        "Subject: Drucker <script>alert(1)</script>\r\n" \
        "Message-ID: <customer-1@mail.example.com>\r\n" \
        "\r\n" \
        "Body: this line belongs to the body\r\n".freeze

  def setup
    @project = Project.find(1)
    @project.enable_module!(:helpdesk)
    Role.find(1).add_permission!(:view_helpdesk_info)
    @issue = Issue.find(1)

    HelpdeskMessage.delete_all
    @eml = Attachment.create!(:container => @issue, :author => User.find(2),
                              :file => upload('original_mail_20261208_091502.eml',
                                              'application/octet-stream', EML))
    @message = HelpdeskMessage.create!(:issue => @issue, :direction => 'in',
                                       :subject => 'Drucker', :eml_attachment_id => @eml.id,
                                       :sent_at => Time.zone.parse('2026-12-08 09:15:02'))
  end

  def headers_path(message = @message)
    "/helpdesk/messages/#{message.id}/headers"
  end

  def upload(filename, content_type, body)
    io = StringIO.new(body.b)
    io.define_singleton_method(:original_filename) { filename }
    io.define_singleton_method(:content_type) { content_type }
    io
  end

  def test_shows_the_header_block_and_not_the_body
    log_user('jsmith', 'jsmith') # Manager in project 1
    get headers_path

    assert_response :success
    assert_select 'pre.hd-mail-headers-text' do |pre|
      text = pre.first.text
      assert_includes text, "Authentication-Results: mx.helpdesk.example; spf=pass smtp.mailfrom=example.com;\n" \
                            "\tdkim=pass header.d=example.com; dmarc=pass"
      assert_includes text, 'Message-ID: <customer-1@mail.example.com>'
      assert_not_includes text, 'belongs to the body'
    end
    assert_select 'pre.hd-mail-headers-text strong', :text => 'Authentication-Results'
    assert_select 'button.hd-mail-headers-copy'
    assert_select "a[href*='/attachments/download/#{@eml.id}/']"
  end

  # Header text is the sender's: it is escaped, never markup.
  def test_header_text_is_escaped
    log_user('jsmith', 'jsmith')
    get headers_path

    assert_response :success
    assert_includes response.body, 'Drucker &lt;script&gt;alert(1)&lt;/script&gt;'
    assert_not_includes response.body, '<script>alert(1)</script>'
  end

  def test_the_dialog_request_gets_no_layout
    log_user('jsmith', 'jsmith')
    get headers_path, :xhr => true

    assert_response :success
    assert_select 'pre.hd-mail-headers-text'
    assert_select '#top-menu', 0
  end

  def test_the_page_of_its_own_has_the_layout
    log_user('jsmith', 'jsmith')
    get headers_path

    assert_select '#top-menu'
  end

  def test_a_missing_file_says_so
    log_user('jsmith', 'jsmith')
    File.delete(@eml.diskfile)
    get headers_path

    assert_response :success
    assert_select 'p.nodata', :text => I18n.t(:error_helpdesk_mail_headers_unreadable, :locale => :en)
    assert_select 'pre.hd-mail-headers-text', 0
    assert_select 'button.hd-mail-headers-copy', 0
  end

  # The first line alone is longer than the limit: nothing to show, but the
  # notice says why and points at the original, rather than "no data".
  def test_a_first_line_over_the_limit_shows_the_notice
    File.binwrite(@eml.diskfile, "X-Huge: #{'x' * (RedmineExpertHelpdesk::MailHeaders::MAX_BYTES + 10)}\r\n\r\nBody\r\n")
    log_user('jsmith', 'jsmith')
    get headers_path

    assert_response :success
    assert_select '.hd-mail-headers p.warning', 1
    assert_select '.hd-mail-headers p.nodata', 0
    assert_select 'pre.hd-mail-headers-text', 0
    assert_select 'button.hd-mail-headers-copy', 0
  end

  # Overview first, route and the raw block behind their tabs.
  def test_three_tabs_overview_route_and_all_headers
    log_user('jsmith', 'jsmith')
    get headers_path, :xhr => true

    assert_response :success
    assert_select '.hd-mail-headers-tabs button[data-tab]', 3
    assert_select '.hd-mail-headers-tabs button.selected[data-tab=overview]'
    assert_select '.hd-mail-headers-tab[data-tab=overview]:not([hidden])'
    assert_select '.hd-mail-headers-tab[data-tab=route][hidden]'
    assert_select '.hd-mail-headers-tab[data-tab=all][hidden] pre.hd-mail-headers-text'
    assert_select '.hd-mail-headers-tab[data-tab=all][hidden] button.hd-mail-headers-copy'

    assert_select 'table.hd-mail-headers-fields td', :text => 'Kunde <kunde@example.com>'
    assert_select 'table.hd-mail-headers-fields code', :text => 'customer-1@mail.example.com'
    assert_select '.hd-mail-auth-pass', 3
    assert_select '.hd-mail-auth-alert', 0
    assert_includes response.body, 'mx.helpdesk.example'

    assert_select 'table.hd-mail-route tbody tr' do |rows|
      # Date header is missing: the hop and the helpdesk's fetch.
      assert_equal 2, rows.size
      assert_includes rows.first.text, 'mail.example.com'
      assert_includes rows.first.text, '192.0.2.10'
    end
  end

  def test_a_failed_check_and_a_foreign_reply_to_are_marked
    File.binwrite(@eml.diskfile,
                  "Authentication-Results: mx.helpdesk.example; spf=fail smtp.mailfrom=kunde-support.example;\r\n" \
                  " dkim=none; dmarc=fail header.from=kunde-support.example\r\n" \
                  "From: IT <it@kunde-support.example>\r\n" \
                  "Reply-To: konto@post-mailbox.example\r\n" \
                  "Subject: Postfach voll\r\n\r\nBody\r\n")
    log_user('jsmith', 'jsmith')
    get headers_path, :xhr => true

    assert_response :success
    assert_select '.hd-mail-auth-alert', :text => /kunde-support\.example/
    assert_select '.hd-mail-auth-fail', 2
    assert_select '.hd-mail-auth-none', 1
    assert_select 'table.hd-mail-headers-fields .hd-mail-marked', :text => 'konto@post-mailbox.example'
  end

  # --- Who may look -----------------------------------------------------------

  def test_denied_without_view_helpdesk_info
    Role.find(1).remove_permission!(:view_helpdesk_info)
    log_user('jsmith', 'jsmith')
    get headers_path

    assert_response :forbidden
  end

  def test_denied_when_the_module_is_off
    @project.disable_module!(:helpdesk)
    log_user('jsmith', 'jsmith')
    get headers_path

    assert_response :forbidden
  end

  def test_denied_when_the_ticket_is_not_visible
    Role.find(2).add_permission!(:view_helpdesk_info)
    @issue.update_columns(:is_private => true, :author_id => 2, :assigned_to_id => nil)
    log_user('dlopper', 'foo') # Developer in project 1, sees no private tickets of others
    get headers_path

    assert_response :forbidden
  end

  def test_a_logged_out_visitor_is_sent_to_the_login
    get headers_path

    assert_response :redirect
    assert_match %r{/login}, response.location
  end

  def test_outgoing_mail_has_no_headers_to_show
    log_user('jsmith', 'jsmith')
    reply = HelpdeskMessage.create!(:issue => @issue, :direction => 'out',
                                    :eml_attachment_id => @eml.id)
    get headers_path(reply)

    assert_response :not_found
  end

  def test_incoming_mail_without_an_archived_original
    log_user('jsmith', 'jsmith')
    @message.update_column(:eml_attachment_id, nil)
    get headers_path

    assert_response :not_found
  end

  # --- Links on the ticket page -------------------------------------------------

  def test_the_ticket_page_links_the_headers_and_loads_the_dialog
    contact = HelpdeskContact.create!(:project_id => @project.id,
                                      :email => 'kunde@example.com', :name => 'Kunde')
    HelpdeskTicketInfo.create!(:issue_id => @issue.id, :helpdesk_contact_id => contact.id)
    log_user('jsmith', 'jsmith')
    get "/issues/#{@issue.id}"

    assert_response :success
    assert_select ".helpdesk-issue-header a.hd-mail-headers-link[href=?]", headers_path
    assert_select 'script[src*="helpdesk_mail_headers"]'
    # Journal badges are built client-side from this list.
    assert_includes response.body, %("headersUrl":"#{headers_path}")
  end
end
