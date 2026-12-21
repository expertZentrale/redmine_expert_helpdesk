require 'ipaddr'
require 'time'

module RedmineExpertHelpdesk
  # The readable side of the "Mail headers" dialog: who sent the mail and where
  # an answer goes, the receiving server's verdict on its authenticity, and the
  # route it took. Built from the header block of the archived .eml alone - no
  # DNS, no network - so it shows what held when the mail arrived, months later
  # too. Anything it cannot read is left out; the raw block stays in the third
  # tab for the rest.
  module MailHeaderSummary
    # A gap between two stations above this is marked in the route.
    SLOW_HOP = 10 * 60

    Summary = Struct.new(:from, :reply_to, :reply_to_foreign, :to, :cc, :subject, :mailer,
                         :message_id, :sent_at, :auth, :hops, :fetched_at, :fetch_delay,
                         :transit, :field_count, :keyword_init => true) do
      # Something in the route deserves a look: a slow hop or an unencrypted
      # one from a public address.
      def route_marked?
        hops.any?(&:marked?) || MailHeaderSummary.slow?(fetch_delay)
      end
    end

    # Results are the words RFC 8601 uses (pass, fail, none, softfail, ...),
    # lower case; nil when the header names no such check at all.
    Auth = Struct.new(:server, :spf, :dkim, :dmarc, :spf_domain, :dkim_domain, :dmarc_domain,
                      :client_ip, :keyword_init => true) do
      def present?
        !(spf || dkim || dmarc).nil?
      end

      def failed?
        [spf, dkim, dmarc].include?('fail')
      end
    end

    Hop = Struct.new(:from_host, :from_ip, :by_host, :protocol, :encrypted, :time, :delay,
                     :keyword_init => true) do
      def slow?
        MailHeaderSummary.slow?(delay)
      end

      # Plain SMTP from an address on the internet: someone could have read or
      # changed the mail on the way. Hops inside a network are not marked.
      def exposed?
        encrypted == false && MailHeaderSummary.public_address?(from_ip)
      end

      def marked?
        slow? || exposed?
      end
    end

    module_function

    # +text+ is the header block as MailHeaders reads it (UTF-8, "\n" line
    # ends). +fetched_at+ is when the helpdesk took the mail in: the last
    # station of the route.
    def build(text, fetched_at: nil)
      fields = unfold(text.to_s)
      from = value(fields, 'From')
      reply_to = value(fields, 'Reply-To')
      sent_at = parse_time(value(fields, 'Date'))
      route = hops(fields.select { |name, _| name.casecmp?('Received') }.map(&:last).reverse, sent_at)
      last_time = route.reverse.map(&:time).compact.first || sent_at

      Summary.new(
        :from => from, :reply_to => reply_to,
        :reply_to_foreign => foreign_reply_to?(from, reply_to),
        :to => value(fields, 'To'), :cc => value(fields, 'Cc'),
        :subject => value(fields, 'Subject'),
        :mailer => value(fields, 'X-Mailer') || value(fields, 'User-Agent'),
        :message_id => value(fields, 'Message-ID')&.delete('<>')&.strip.presence,
        :sent_at => sent_at,
        :auth => auth(fields.find { |name, _| name.casecmp?('Authentication-Results') }&.last),
        :hops => route,
        :fetched_at => fetched_at,
        :fetch_delay => difference(last_time, fetched_at),
        :transit => difference(sent_at, fetched_at),
        :field_count => fields.size
      )
    end

    # [[name, value], ...] in the order of the block, continuation lines joined.
    def unfold(text)
      text.each_line.each_with_object([]) do |line, fields|
        line = line.chomp
        if line.start_with?(' ', "\t")
          fields.last[1] << ' ' << line.strip if fields.any?
        elsif (match = line.match(/\A([!-9;-~]+):\s*(.*)\z/))
          fields << [match[1], match[2].dup]
        end
      end
    end

    # The first field of that name, encoded words (RFC 2047) decoded.
    def value(fields, name)
      raw = fields.find { |field, _| field.casecmp?(name) }&.last
      return nil if raw.blank?

      decode(raw).squish.presence
    end

    def decode(raw)
      decoded = Mail::Encodings.value_decode(raw).dup
      decoded.force_encoding(Encoding::UTF_8)
      decoded.valid_encoding? ? decoded : decoded.scrub
    rescue StandardError
      raw
    end

    # Reply-To pointing at another domain than From: the classic way to make
    # an answer reach someone else. A subdomain of the sender's counts as the
    # sender's own.
    def foreign_reply_to?(from, reply_to)
      sender = domains(from).first
      return false if sender.nil? || reply_to.nil?

      domains(reply_to).any? { |domain| !related?(domain, sender) }
    end

    def domains(addresses)
      addresses.to_s.scan(/[^\s<>@",;:()]+@([A-Za-z0-9.-]+)/).flatten.map(&:downcase)
    end

    def related?(a, b)
      a == b || a.end_with?(".#{b}") || b.end_with?(".#{a}")
    end

    # Only the topmost Authentication-Results counts: the receiving server adds
    # it on top. Lower ones came with the mail and the sender could have written
    # them.
    def auth(raw)
      return Auth.new if raw.blank?

      segments = raw.split(';').map(&:strip).reject(&:empty?)
      server = segments.first unless segments.first.to_s.include?('=')
      results = Hash.new { |hash, key| hash[key] = [] }
      segments.each do |segment|
        method, result = segment.match(/\A(spf|dkim|dmarc)\s*=\s*([a-z]+)/i)&.captures
        results[method.downcase] << [result.downcase, segment] if method
      end

      spf = results['spf'].first
      # A mail may carry several DKIM signatures; one that holds is enough.
      dkim = results['dkim'].find { |result, _| result == 'pass' } || results['dkim'].first
      dmarc = results['dmarc'].first
      Auth.new(
        :server => server&.split&.first,
        :spf => spf&.first, :dkim => dkim&.first, :dmarc => dmarc&.first,
        :spf_domain => property(spf&.last, 'smtp.mailfrom')&.split('@')&.last,
        :dkim_domain => property(dkim&.last, 'header.d') || property(dkim&.last, 'header.i')&.split('@')&.last,
        :dmarc_domain => property(dmarc&.last, 'header.from'),
        :client_ip => spf&.last.to_s[/sender IP is ([0-9A-Fa-f:.]+)/i, 1] ||
                      spf&.last.to_s[/client-ip=([0-9A-Fa-f:.]+)/i, 1]
      )
    end

    def property(segment, name)
      segment.to_s[/(?:\A|\s)#{Regexp.escape(name)}=([^\s;]+)/i, 1]
    end

    # Received lines, oldest first. Each hop's delay is measured from the
    # station before it, the first one's from the Date header.
    def hops(lines, sent_at)
      previous = sent_at
      lines.map do |line|
        hop = received(line)
        hop.delay = difference(previous, hop.time)
        previous = hop.time || previous
        hop
      end
    end

    def received(line)
      info, _, date = line.rpartition(';')
      if info.empty?
        info = line
        date = nil
      end
      from = info.match(/\bfrom\s+(\S+)(?:\s+\(([^)]*)\))?/i)
      # "by" and "with" outside the comments: Postfix writes "(using TLSv1.3
      # with cipher ...)" before them.
      bare = info.dup
      nil while bare.gsub!(/\([^()]*\)/, ' ')
      protocol = bare[/\bwith\s+(.+?)(?=\s+(?:id|via|for)\s|\s*\(|\s*\z)/i, 1]
      Hop.new(
        :from_host => from && from[1],
        :from_ip => address_in(from && from[2]) || address_in(from && from[1]),
        :by_host => bare[/\bby\s+(\S+)/i, 1],
        :protocol => protocol,
        :encrypted => encrypted?(protocol, info),
        :time => parse_time(date)
      )
    end

    # ESMTPS, ESMTPSA, HTTPS and the like, or a TLS note in the line (Exchange:
    # "version=TLS1_2", Postfix: "using TLSv1.3"). Unknown without a protocol.
    def encrypted?(protocol, info)
      return nil if protocol.nil?

      protocol.match?(/\A(?:E?SMTPS|ESMTPSA|LMTPS|HTTPS|UTF8SMTPS)/i) || info.match?(/TLS/)
    end

    def address_in(text)
      text.to_s.scan(/[0-9A-Fa-f:.]{3,}/).each do |token|
        token = token.delete_prefix('IPv6:')
        next unless token.include?('.') || token.count(':') >= 2

        return IPAddr.new(token).to_s
      rescue IPAddr::InvalidAddressError, IPAddr::AddressFamilyError
        next
      end
      nil
    end

    def public_address?(address)
      return false if address.blank?

      ip = IPAddr.new(address)
      !(ip.private? || ip.loopback? || ip.link_local?)
    rescue IPAddr::InvalidAddressError, IPAddr::AddressFamilyError
      false
    end

    # In UTC: Ruby keeps "+0000" or "-0500" as a fixed offset, and Redmine
    # shows such a time unconverted to a user without a time zone.
    def parse_time(value)
      return nil if value.blank?

      text = value.gsub(/\([^)]*\)/, ' ').squish
      begin
        Time.rfc2822(text)
      rescue ArgumentError
        Time.parse(text)
      end.getutc
    rescue ArgumentError
      nil
    end

    # Seconds from +from+ to +to+; nil when one is missing or the clocks of two
    # servers disagree so much that it would run backwards.
    def difference(from, to)
      return nil if from.nil? || to.nil?

      seconds = (to - from).round
      seconds.negative? ? nil : seconds
    end

    def slow?(seconds)
      !seconds.nil? && seconds > SLOW_HOP
    end
  end
end
