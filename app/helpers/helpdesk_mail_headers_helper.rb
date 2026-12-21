# Rendering for the "Mail headers" dialog (HelpdeskMailHeadersController): the
# overview, the route and the authentication badges built from
# RedmineExpertHelpdesk::MailHeaderSummary.
module HelpdeskMailHeadersHelper
  AUTH_SYMBOLS = { 'pass' => "✓", 'fail' => "✗", 'none' => "–" }.freeze

  # "33 s", "4 min 12 s", "2 h 14 min".
  def hd_mail_duration(seconds)
    return '' if seconds.nil?

    if seconds < 60
      l(:text_helpdesk_mail_duration_seconds, :seconds => seconds)
    elsif seconds < 3600
      l(:text_helpdesk_mail_duration_minutes, :minutes => seconds / 60, :seconds => seconds % 60)
    else
      l(:text_helpdesk_mail_duration_hours, :hours => seconds / 3600, :minutes => (seconds % 3600) / 60)
    end
  end

  # One check as a badge: green passed, red failed, grey no statement, yellow
  # anything else (softfail, neutral, temperror, ...), named as the header does.
  def hd_mail_auth_badge(check, result)
    state = case result
            when 'pass' then 'pass'
            when 'fail' then 'fail'
            when nil, 'none' then 'none'
            else 'warn'
            end
    word = %w(pass fail none).include?(state) ? l(:"label_helpdesk_mail_auth_#{state}") : result
    content_tag(:span, "#{AUTH_SYMBOLS.fetch(state, '!')} #{check} #{word}",
                :class => "hd-mail-auth hd-mail-auth-#{state}")
  end

  # The sentences behind a failed check, for the warning above the overview.
  def hd_mail_auth_failures(auth)
    unknown = l(:label_helpdesk_mail_auth_unknown_domain)
    reasons = []
    reasons << l(:text_helpdesk_mail_auth_spf_failed, :domain => auth.spf_domain || unknown) if auth.spf == 'fail'
    reasons << l(:text_helpdesk_mail_auth_dkim_failed, :domain => auth.dkim_domain || unknown) if auth.dkim == 'fail'
    reasons << l(:text_helpdesk_mail_auth_dmarc_failed, :domain => auth.dmarc_domain || unknown) if auth.dmarc == 'fail'
    l(:text_helpdesk_mail_auth_failed, :reasons => reasons.join(' '))
  end

  def hd_mail_auth_source(auth)
    source = if auth.server.present?
               l(:text_helpdesk_mail_auth_source, :server => auth.server)
             else
               l(:text_helpdesk_mail_auth_source_unknown)
             end
    auth.client_ip.present? ? "#{source} #{l(:text_helpdesk_mail_auth_client, :ip => auth.client_ip)}" : source
  end

  # Time of a station in the reader's time zone, to the second. The date only
  # where it differs from the day the mail was sent; the title has it in full.
  def hd_mail_route_time(time, day)
    return '' if time.nil?

    local = User.current.convert_time_to_user_timezone(time)
    text = local.strftime('%H:%M:%S')
    text = "#{format_date(local)} #{text}" if day && local.to_date != day
    content_tag(:span, text, :title => format_time(time))
  end

  def hd_mail_route_day(summary)
    first = summary.sent_at || summary.hops.map(&:time).compact.first || summary.fetched_at
    first && User.current.convert_time_to_user_timezone(first).to_date
  end
end
