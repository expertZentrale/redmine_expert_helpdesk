require File.expand_path('../../test_helper', __FILE__)

# Mail whose headers carry raw 8-bit characters instead of RFC 2047 encoded
# words. The IMAP header fetch hands those over as bytes; stored unchanged, an
# umlaut in the subject made MariaDB refuse the mail log row, and the error
# text quoting it then failed on the mailbox's last_error, so the whole fetch
# answered 500 and the mail ended in the failed folder.
class RawHeaderCharsetTest < ActiveSupport::TestCase
  fixtures :projects, :users, :email_addresses, :members, :member_roles, :roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses,
           :enumerations, :issues

  Provider = RedmineExpertHelpdesk::MailProvider

  # --- MailProvider.utf8 -------------------------------------------------------

  def test_valid_utf8_bytes_are_kept
    value = Provider.utf8('Drucker gelöscht'.b)
    assert_equal 'Drucker gelöscht', value
    assert_equal Encoding::UTF_8, value.encoding
  end

  def test_latin1_bytes_are_read_as_windows_1252
    assert_equal 'gelöscht für 5 €', Provider.utf8("gel\xF6scht f\xFCr 5 \x80".b)
  end

  # A database error quotes the stray byte inside an otherwise valid text.
  def test_stray_bytes_in_valid_utf8_are_repaired_alone
    assert_equal 'Größe: gelöscht', Provider.utf8("Größe: gel\xF6scht".dup.force_encoding('UTF-8'))
  end

  def test_other_charsets_are_converted
    assert_equal 'gelöscht', Provider.utf8('gelöscht'.encode('ISO-8859-1'))
  end

  def test_nil_is_empty
    assert_equal '', Provider.utf8(nil)
  end

  # --- MailProvider.utf8_header ------------------------------------------------

  def test_utf8_header_converts_the_header_and_keeps_the_body_bytes
    mime = "Subject: gel\xF6scht\r\nContent-Type: text/plain; charset=iso-8859-1\r\n\r\nGr\xFC\xDFe".b
    out  = Provider.utf8_header(mime)

    assert_equal "Subject: gel\xC3\xB6scht\r\nContent-Type: text/plain; charset=iso-8859-1\r\n\r\nGr\xFC\xDFe".b, out
  end

  def test_utf8_header_leaves_a_clean_mail_alone
    ascii = "Subject: =?UTF-8?Q?gel=C3=B6scht?=\r\n\r\nGr\xFC\xDFe".b
    utf8  = "Subject: gelöscht\r\n\r\nGr\xFC\xDFe".b

    assert_same ascii, Provider.utf8_header(ascii)
    assert_same utf8, Provider.utf8_header(utf8)
  end

  # --- IMAP header -------------------------------------------------------------

  FetchData = Struct.new(:attr)

  def meta_for(header)
    mailbox  = HelpdeskMailbox.new(:provider => 'imap', :imap_host => 'mail.example.com')
    provider = RedmineExpertHelpdesk::ImapProvider.new(mailbox, Object.new, Object.new)
    provider.send(:to_meta, FetchData.new({ 'UID' => 7,
                                            'BODY[HEADER.FIELDS (SUBJECT FROM MESSAGE-ID DATE)]' => header }))
  end

  def test_imap_subject_with_raw_utf8
    meta = meta_for("Subject: Drucker (wird gelöscht)\r\nFrom: Jürgen Kunde <kunde@example.org>\r\n\r\n".b)

    assert_equal 'Drucker (wird gelöscht)', meta.subject
    assert_equal 'Jürgen Kunde', meta.from_name
    assert_equal 'kunde@example.org', meta.from_address
    assert meta.subject.valid_encoding?
  end

  def test_imap_subject_with_raw_latin1
    meta = meta_for("Subject: Drucker (wird gel\xF6scht)\r\nFrom: J\xFCrgen <kunde@example.org>\r\n\r\n".b)

    assert_equal 'Drucker (wird gelöscht)', meta.subject
    assert_equal 'Jürgen', meta.from_name
  end

  def test_imap_subject_with_encoded_words_is_unchanged
    meta = meta_for("Subject: =?UTF-8?Q?gel=C3=B6scht?=\r\n\r\n".b)
    assert_equal 'gelöscht', meta.subject
  end

  # --- The fetch ---------------------------------------------------------------

  class FakeProvider
    def initialize(messages, fail_with: nil)
      @messages  = messages
      @fail_with = fail_with
    end

    def with_session
      yield self
    end

    def list_messages(*)
      @messages.map(&:first)
    end

    def message_mime(id)
      raise @fail_with if @fail_with

      @messages.find { |meta, _| meta.id == id }.last
    end

    def mark_as_read(*); end

    def move_message(*); end
  end

  def setup
    @project = Project.find(1)
    @project.enable_module!(:helpdesk)
    @mailbox = HelpdeskMailbox.create!(:project => @project, :mailbox_address => 'support-a@expert.local',
                                       :provider => 'imap', :imap_host => 'mail.example.com',
                                       :unknown_user_mode => 'accept')
  end

  def raw_meta(id)
    RedmineExpertHelpdesk::MailProvider::MessageMeta.new(
      :id => id, :subject => "Drucker (wird gel\xF6scht)".b, :from_address => 'kunde@example.org',
      :from_name => "J\xFCrgen".b, :received_at => Time.current, :internet_message_id => id
    )
  end

  # Even a provider that passes bytes through cannot break the mail log.
  def test_mail_with_a_raw_subject_is_received
    mime = "From: kunde@example.org\r\nTo: support-a@expert.local\r\nSubject: Drucker\r\n" \
           "Message-ID: <raw-1@example.org>\r\n\r\nHallo"
    result = RedmineExpertHelpdesk::MailProcessor.new(@mailbox, FakeProvider.new([[raw_meta('raw-1@example.org'), mime]]))
                                                 .process_all

    assert_empty result.errors
    assert_equal 1, result.processed
    assert_equal 'Drucker (wird gelöscht)', HelpdeskMessage.find_by(:message_id => 'raw-1@example.org').subject
  end

  # The whole mail, not only the header fetch: Redmine's MailHandler reads
  # subject and sender from the MIME itself when it creates the ticket.
  def test_mail_with_raw_latin1_headers_creates_the_ticket
    set_tmp_attachments_directory
    mime = "From: J\xFCrgen <kunde@example.org>\r\nTo: Support \xC4 <support-a@expert.local>\r\n" \
           "Subject: Drucker (wird gel\xF6scht)\r\nMessage-ID: <raw-3@example.org>\r\n" \
           "Content-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: 8bit\r\n\r\n" \
           "Gr\xFC\xDFe".b
    result = RedmineExpertHelpdesk::MailProcessor.new(@mailbox, FakeProvider.new([[raw_meta('raw-3@example.org'), mime]]))
                                                 .process_all

    assert_empty result.errors
    message = HelpdeskMessage.find_by(:message_id => 'raw-3@example.org')
    issue = message.issue
    assert_equal 'Drucker (wird gelöscht)', issue.subject
    assert_includes issue.description, 'Grüße'
    assert_includes message.recipient_to, 'support-a@expert.local'
    # The archived .eml is the mail as received, raw bytes and all.
    assert_equal mime, File.binread(Attachment.find(message.eml_attachment_id).diskfile)
  end

  # An error that quotes the raw bytes is stored as the mailbox's last error
  # instead of failing the fetch.
  def test_error_quoting_raw_bytes_does_not_fail_the_fetch
    error  = RuntimeError.new("Incorrect string value: '\\xF6scht)' near gel\xF6scht".b)
    result = RedmineExpertHelpdesk::MailProcessor.new(@mailbox, FakeProvider.new([[raw_meta('raw-2@example.org'), '']],
                                                                                  :fail_with => error))
                                                 .process_all

    assert_equal 1, result.errors.size
    last_error = @mailbox.reload.last_error
    assert last_error.valid_encoding?
    assert_includes last_error, 'Drucker (wird gelöscht)'
    assert_includes last_error, 'gelöscht'
  end
end
