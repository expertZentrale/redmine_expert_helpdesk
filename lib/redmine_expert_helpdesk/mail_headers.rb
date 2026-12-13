# The header block of an archived incoming mail (the .eml the mail processor
# attaches to the ticket), for checking where a mail really came from: the
# Received chain, SPF/DKIM/DMARC results, Return-Path and Reply-To.
#
# Only the header block is read, never the whole file: an .eml with attachments
# runs to megabytes, its headers to a few dozen KB at most.
module RedmineExpertHelpdesk
  module MailHeaders
    # Exchange Online adds some 15 KB of X-MS-* lines to every mail; a quarter of
    # a megabyte leaves room for long relay chains and still bounds a file whose
    # header block never ends (no blank line).
    MAX_BYTES = 256 * 1024

    Result = Struct.new(:text, :truncated) do
      def truncated?
        truncated
      end
    end

    module_function

    # The header block of the attachment's file, or nil when there is no file to
    # read (deleted from disk, storage not mounted).
    def read(attachment)
      path = attachment&.diskfile
      return nil if path.blank? || !File.file?(path) || !File.readable?(path)

      File.open(path, 'rb') { |io| extract(io) }
    rescue SystemCallError, IOError => e
      Rails.logger.warn "Helpdesk: headers of attachment ##{attachment&.id} not readable: #{e.message}"
      nil
    end

    # Every line up to the first empty one, as received: folded lines stay
    # folded and encoded words stay encoded, because that text is what goes into
    # a header analyzer. Line ends become LF for display.
    def extract(io)
      buffer = String.new(:encoding => Encoding::BINARY)
      truncated = false
      # The limit caps a single line as well, so a file without any line break
      # is not read whole either. A line it cut off (no line end, more input
      # behind it) is left out rather than shown in part: the block is only
      # ever cut between lines.
      io.each_line("\n", MAX_BYTES) do |line|
        break if line == "\n" || line == "\r\n"

        if buffer.bytesize + line.bytesize > MAX_BYTES || (!line.end_with?("\n") && !io.eof?)
          truncated = true
          break
        end
        buffer << line
      end
      Result.new(to_text(buffer), truncated)
    end

    # Headers are ASCII by the RFCs, UTF-8 under SMTPUTF8, and now and then raw
    # Latin-1 from an old mailer; whatever does not decode as UTF-8 shows as U+FFFD
    # rather than failing the page.
    def to_text(bytes)
      bytes.force_encoding(Encoding::UTF_8).scrub.gsub(/\r\n?/, "\n")
    end
  end
end
