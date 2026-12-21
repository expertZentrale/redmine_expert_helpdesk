require File.expand_path('../../test_helper', __FILE__)

# The overview and route of the "Mail headers" dialog, read from the header
# block of an archived .eml.
class MailHeaderSummaryTest < ActiveSupport::TestCase
  Summary = RedmineExpertHelpdesk::MailHeaderSummary

  # Exchange Online's shape: no authserv-id, results run together without a
  # space after the semicolon, the newest Received on top.
  EXCHANGE = <<~HEADER.freeze
    Received: from AM0PR01MB1234.eurprd01.prod.outlook.com (2603:10a6:208:1b::18) by
     AM0PR01MB5678.eurprd01.prod.outlook.com with HTTPS; Thu, 10 Dec 2026 20:46:33 +0000
    Received: from mailer.kunde.example (198.51.100.25) by
     AM0PR01MB1234.eurprd01.prod.outlook.com (10.13.4.2) with Microsoft SMTP Server
     (version=TLS1_2, cipher=TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384) id 15.20.1; Thu, 10 Dec 2026 20:46:32 +0000
    Received: from pc-lager-04.kunde.example (10.1.4.22) by mailer.kunde.example with ESMTP id 4XyZ;
     Thu, 10 Dec 2026 21:46:29 +0100
    Authentication-Results: spf=pass (sender IP is 198.51.100.25)
     smtp.mailfrom=kunde.example; dkim=pass (signature was verified)
     header.d=kunde.example;dmarc=pass action=none header.from=kunde.example;compauth=pass reason=100
    From: =?UTF-8?Q?J=C3=BCrgen_Kunde?= <j.kunde@kunde.example>
    Reply-To: support@kunde.example
    To: helpdesk@expert.example
    Cc: m.lager@kunde.example
    Subject: =?UTF-8?Q?Drucker_im_Lager_druckt_nicht_mehr?=
    Date: Thu, 10 Dec 2026 21:46:28 +0100
    Message-ID: <hdr-check-1@kunde.example>
    X-Mailer: Microsoft Outlook 16.0
  HEADER

  def build(text = EXCHANGE, fetched_at: Time.utc(2026, 12, 10, 20, 47, 5))
    Summary.build(text, :fetched_at => fetched_at)
  end

  def test_addresses_and_subject_are_decoded
    summary = build
    assert_equal 'Jürgen Kunde <j.kunde@kunde.example>', summary.from
    assert_equal 'support@kunde.example', summary.reply_to
    assert_equal 'helpdesk@expert.example', summary.to
    assert_equal 'm.lager@kunde.example', summary.cc
    assert_equal 'Drucker im Lager druckt nicht mehr', summary.subject
    assert_equal 'Microsoft Outlook 16.0', summary.mailer
    assert_equal 'hdr-check-1@kunde.example', summary.message_id
    assert_equal 12, summary.field_count
  end

  def test_missing_headers_stay_nil
    summary = build("From: a@example.com\nSubject: Hallo\n")
    assert_nil summary.reply_to
    assert_nil summary.cc
    assert_nil summary.mailer
    assert_nil summary.sent_at
    assert_not summary.auth.present?
    assert_empty summary.hops
  end

  def test_reply_to_another_domain_is_marked
    assert_not build.reply_to_foreign
    foreign = build("From: IT <it@kunde-support.example>\nReply-To: konto@post-mailbox.example\n")
    assert foreign.reply_to_foreign
    sub = build("From: a@kunde.example\nReply-To: b@service.kunde.example\n")
    assert_not sub.reply_to_foreign
  end

  def test_exchange_authentication_results
    auth = build.auth
    assert auth.present?
    assert_not auth.failed?
    assert_nil auth.server
    assert_equal %w(pass pass pass), [auth.spf, auth.dkim, auth.dmarc]
    assert_equal 'kunde.example', auth.spf_domain
    assert_equal 'kunde.example', auth.dkim_domain
    assert_equal 'kunde.example', auth.dmarc_domain
    assert_equal '198.51.100.25', auth.client_ip
  end

  def test_rfc_authentication_results_with_server_and_failures
    auth = build("Authentication-Results: mx.example.org 1; spf=fail smtp.mailfrom=it@kunde-support.example;\n" \
                 " dkim=none; dmarc=fail header.from=kunde-support.example\n").auth
    assert_equal 'mx.example.org', auth.server
    assert auth.failed?
    assert_equal 'fail', auth.spf
    assert_equal 'none', auth.dkim
    assert_equal 'kunde-support.example', auth.spf_domain
    assert_equal 'kunde-support.example', auth.dmarc_domain
  end

  # The receiving server writes its verdict on top; one further down came with
  # the mail and could say anything.
  def test_only_the_topmost_authentication_results_counts
    auth = build("Authentication-Results: mx.example.org; spf=fail smtp.mailfrom=x.example\n" \
                 "Authentication-Results: forged.example; spf=pass; dkim=pass; dmarc=pass\n").auth
    assert_equal 'fail', auth.spf
    assert_nil auth.dkim
  end

  def test_one_valid_dkim_signature_is_enough
    auth = build("Authentication-Results: mx.example.org; dkim=fail header.d=list.example; dkim=pass header.d=kunde.example\n").auth
    assert_equal 'pass', auth.dkim
    assert_equal 'kunde.example', auth.dkim_domain
  end

  def test_route_runs_oldest_first_with_delays
    hops = build.hops
    assert_equal 3, hops.size
    first, second, third = hops
    assert_equal 'pc-lager-04.kunde.example', first.from_host
    assert_equal '10.1.4.22', first.from_ip
    assert_equal 'mailer.kunde.example', first.by_host
    assert_equal 'ESMTP', first.protocol
    assert_equal false, first.encrypted
    assert_equal 1, first.delay # from the Date header

    assert_equal '198.51.100.25', second.from_ip
    assert_equal 'Microsoft SMTP Server', second.protocol
    assert_equal true, second.encrypted # version=TLS1_2
    assert_equal 3, second.delay

    assert_equal '2603:10a6:208:1b::18', third.from_ip
    assert_equal 'HTTPS', third.protocol
    assert third.encrypted
    assert_equal 1, third.delay
  end

  def test_fetch_and_transit
    summary = build
    assert_equal 32, summary.fetch_delay
    assert_equal 37, summary.transit
    assert_not summary.route_marked?
  end

  def test_a_slow_hop_marks_the_route
    text = "Date: Fri, 18 Dec 2026 04:58:10 +0100\n" \
           "Received: from vps.host.example (vps.host.example [203.0.113.77]) by mx.example.org with ESMTPS;\n" \
           " Fri, 18 Dec 2026 07:12:03 +0100\n"
    summary = build(text, :fetched_at => Time.zone.parse('2026-12-18 06:12:40 UTC'))
    hop = summary.hops.first
    assert_equal 8033, hop.delay
    assert hop.slow?
    assert_not hop.exposed?
    assert summary.route_marked?
    assert_equal 37, summary.fetch_delay
  end

  # Plain SMTP inside the sender's network is normal; from an address on the
  # internet someone could read along.
  def test_plain_smtp_from_a_public_address_is_marked
    inside = build("Received: from pc (10.1.4.22) by mailer.example with ESMTP; Thu, 10 Dec 2026 21:46:29 +0100\n").hops.first
    assert_not inside.exposed?
    outside = build("Received: from relay (198.51.100.9) by mx.example with SMTP; Thu, 10 Dec 2026 21:46:29 +0100\n").hops.first
    assert outside.exposed?
    assert outside.marked?
    postfix = build("Received: from relay (relay.example [198.51.100.9]) (using TLSv1.3 with cipher TLS_AES_256_GCM_SHA384)\n" \
                    " by mx.example with ESMTP id 1; Thu, 10 Dec 2026 21:46:29 +0100\n").hops.first
    assert postfix.encrypted
    assert_not postfix.exposed?
  end

  def test_times_are_utc_whatever_the_sender_wrote
    summary = build("Date: Thu, 10 Dec 2026 15:46:28 -0500\n" \
                    "Received: from a (198.51.100.1) by b with ESMTPS; Thu, 10 Dec 2026 20:46:29 +0000\n")
    assert summary.sent_at.utc?
    assert_equal Time.utc(2026, 12, 10, 20, 46, 28), summary.sent_at
    assert summary.hops.first.time.utc?
    assert_equal 1, summary.hops.first.delay
  end

  def test_clocks_running_backwards_give_no_delay
    text = "Date: Thu, 10 Dec 2026 21:50:00 +0100\n" \
           "Received: from a (198.51.100.1) by b with ESMTPS; Thu, 10 Dec 2026 21:46:29 +0100\n"
    assert_nil build(text).hops.first.delay
  end

  def test_unreadable_lines_do_not_break_the_summary
    summary = build("Received: by localhost\nDate: not a date\nFrom: \n")
    assert_equal 1, summary.hops.size
    assert_nil summary.hops.first.time
    assert_nil summary.hops.first.encrypted
    assert_nil summary.sent_at
    assert_nil summary.from
  end
end
