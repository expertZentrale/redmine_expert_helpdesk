# Provider-neutral mail backend interface.
#
# MailProcessor talks to a provider, never to a concrete client, so the same
# ingestion pipeline works for Microsoft 365 (Graph API) and generic IMAP/SMTP.
# Redmine's own MailHandler does the ticket creation, so a provider only has to
# supply raw RFC-2822 bytes plus list / move / mark-read / send.
#
# Instance interface (all mailbox-scoped - the address is bound at construction):
#
#   configured?                  -> true/false, no network
#   list_messages(limit)         -> Array<MessageMeta>, oldest first
#   message_mime(id)             -> String (BINARY), raw RFC-2822
#   mark_as_read(id)             -> nil, idempotent
#   move_message(id, folder)     -> nil, folder auto-created if missing
#   list_folders                 -> Array<String>, '/'-delimited display paths
#   create_folder(name)          -> String
#   find_or_create_folder(name)  -> String (Graph: folder id, IMAP: encoded name)
#   send_mail_mime(mime)         -> nil
#   archive_sent(mime)           -> nil   (file a copy in the Sent folder)
#   test_connection              -> {:ok, :message, :folders}, never raises
#   with_session { |p| ... }     -> block value; opens one connection for IMAP
#   close                        -> nil
require 'timeout'
require 'socket'
require 'openssl'

module RedmineExpertHelpdesk
  module MailProvider
    # Normalized message metadata. Providers translate their native payload into
    # this, so MailProcessor never sees Graph JSON or IMAP FETCH attributes.
    MessageMeta = Struct.new(
      :id,                  # String, opaque handle (Graph message id / IMAP UID)
      :subject,             # String, decoded; may be ''
      :from_address,        # String, lowercased; may be ''
      :from_name,           # String; may be ''
      :received_at,         # Time or nil
      :internet_message_id, # String WITHOUT angle brackets; may be ''
      :keyword_init => true
    )

    class ProviderError < StandardError
      attr_reader :status, :body

      def initialize(message, status = nil, body = nil)
        super(message)
        @status = status
        @body = body
      end
    end

    # Credentials missing or incomplete - no point retrying.
    class ConfigurationError < ProviderError; end

    # Server rejected the credentials or token.
    class AuthenticationError < ProviderError; end

    class << self
      def for(mailbox)
        case mailbox.provider
        when 'imap' then ImapProvider.new(mailbox)
        else             GraphProvider.new(mailbox)
        end
      end

      # The receiving backend is not automatically the sender: a mailbox can send
      # through its own server, through the central Graph registration, or (route
      # 'smtp') through no provider at all. Anything that sends must ask for this
      # one rather than #for - three call sites each grew their own copy of this
      # branch, and each of them was wrong at least once.
      def outgoing_for(mailbox)
        case mailbox.outgoing_route
        when 'mailbox_smtp' then self.for(mailbox)
        else                     GraphProvider.new(mailbox)
        end
      end

      # Strips angle brackets from a Message-ID header value.
      def normalize_message_id(value)
        value.to_s.strip.delete('<>')
      end

      # Valid UTF-8 for text taken from a mail header. A header with raw 8-bit
      # characters (no RFC 2047 encoding) reaches us as bytes: valid UTF-8 is
      # kept as is, every byte that is not is read as Windows-1252, the usual
      # charset of such mail (a superset of Latin-1). Without this, MariaDB
      # refuses the subject ("Incorrect string value") and the whole fetch fails.
      def utf8(value)
        text = value.to_s
        unless [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].include?(text.encoding)
          return text.encode(Encoding::UTF_8, :invalid => :replace, :undef => :replace)
        end

        text = text.dup.force_encoding(Encoding::UTF_8)
        return text if text.valid_encoding?

        text.scrub do |bytes|
          bytes.force_encoding(Encoding::Windows_1252)
               .encode(Encoding::UTF_8, :invalid => :replace, :undef => :replace, :replace => '?')
        end
      end

      # #utf8 for the header block of a whole message. Redmine's MailHandler
      # takes subject and sender from the MIME, not from the header fetch, so
      # raw bytes there fail the ticket the same way. Only the top-level header
      # is touched: the body's bytes belong to the charset its Content-Type
      # declares. A header that is ASCII or valid UTF-8 comes back unchanged.
      def utf8_header(mime)
        raw = mime.to_s.b
        split = raw.index(/\r?\n\r?\n/)
        header = split ? raw[0...split] : raw
        return mime if header.ascii_only? || header.dup.force_encoding(Encoding::UTF_8).valid_encoding?

        utf8(header).b + (split ? raw[split..] : ''.b)
      end

      # True when +error+ says the mail service itself is down or overloaded -
      # a timeout, a failed connection, HTTP 5xx or 429 - rather than that one
      # mailbox has a problem (folder missing, access denied, bad credentials).
      # The cause chain counts too: ImapClient wraps socket errors in ImapError.
      # FetchAll stops asking a service that answered like this for the rest of
      # its run, and MailProcessor leaves the message in place instead of moving
      # it to the error folder.
      def service_unavailable?(error)
        seen = 0
        while error && seen < 5
          return true if NETWORK_ERRORS.any? { |klass| error.is_a?(klass) }
          if error.is_a?(ProviderError)
            status = error.status.to_i
            return true if status >= 500 || status == 429
          end
          error = error.cause
          seen += 1
        end
        false
      end
    end

    # Network failures only. Net::OpenTimeout and Net::ReadTimeout are
    # Timeout::Errors. Not IOError or SystemCallError as a whole: a full disk or
    # a file permission while storing attachments is no outage of the service.
    NETWORK_ERRORS = [
      Timeout::Error, SocketError, EOFError, OpenSSL::SSL::SSLError,
      Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::ECONNABORTED, Errno::EPIPE,
      Errno::EHOSTUNREACH, Errno::ENETUNREACH, Errno::ETIMEDOUT
    ].freeze
  end
end
