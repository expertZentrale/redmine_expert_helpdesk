require File.expand_path('../../test_helper', __FILE__)

# Reading the header block of an archived .eml: up to the first empty line, as
# received, and never more than MailHeaders::MAX_BYTES.
class MailHeadersTest < ActiveSupport::TestCase
  MailHeaders = RedmineExpertHelpdesk::MailHeaders

  def extract(raw)
    MailHeaders.extract(StringIO.new(raw.b))
  end

  def test_stops_at_the_first_empty_line_with_crlf
    result = extract("From: a@example.com\r\nSubject: Test\r\n\r\nBody: not a header\r\n")

    assert_equal "From: a@example.com\nSubject: Test\n", result.text
    assert_not result.truncated?
  end

  def test_stops_at_the_first_empty_line_with_lf
    result = extract("From: a@example.com\nSubject: Test\n\nBody\n")

    assert_equal "From: a@example.com\nSubject: Test\n", result.text
  end

  # Folded lines and encoded words are what a header analyzer expects, so they
  # are passed on unchanged.
  def test_keeps_folded_lines_and_encoded_words
    raw = "Subject: =?UTF-8?Q?Gr=C3=BC=C3=9Fe?=\r\n" \
          "Authentication-Results: spf=pass smtp.mailfrom=example.com;\r\n" \
          "\tdkim=pass header.d=example.com\r\n\r\nBody"
    result = extract(raw)

    assert_equal "Subject: =?UTF-8?Q?Gr=C3=BC=C3=9Fe?=\n" \
                 "Authentication-Results: spf=pass smtp.mailfrom=example.com;\n" \
                 "\tdkim=pass header.d=example.com\n", result.text
  end

  def test_a_mail_without_a_body_is_read_to_the_end
    assert_equal "From: a@example.com\nTo: b@example.com",
                 extract("From: a@example.com\r\nTo: b@example.com").text
  end

  def test_a_header_block_over_the_limit_is_cut_at_a_line_and_flagged
    line = "X-Filler: #{'x' * 1000}\r\n"
    count = (MailHeaders::MAX_BYTES / line.bytesize) + 10
    result = extract((line * count) + "\r\nBody")

    assert result.truncated?
    assert_operator result.text.bytesize, :<=, MailHeaders::MAX_BYTES
    assert result.text.end_with?("x\n"), 'cut between lines, not inside one'
  end

  def test_a_file_without_any_line_break_is_not_read_whole
    io = StringIO.new('x' * (MailHeaders::MAX_BYTES * 3))
    result = MailHeaders.extract(io)

    assert result.truncated?
    assert_equal '', result.text, 'no part of a line the limit cut off'
    assert_operator io.pos, :<=, MailHeaders::MAX_BYTES
  end

  # A single header line longer than the limit is left out whole, with the
  # lines before it kept, rather than shown up to the point the limit cut it.
  def test_an_oversized_line_is_left_out_not_cut
    result = extract("From: a@example.com\r\nX-Huge: #{'x' * (MailHeaders::MAX_BYTES + 10)}\r\nTo: b@example.com\r\n\r\n")

    assert result.truncated?
    assert_equal "From: a@example.com\n", result.text
  end

  def test_a_header_block_ending_without_a_line_break_is_complete
    result = extract("From: a@example.com\r\nTo: b@example.com")

    assert_not result.truncated?
  end

  def test_utf8_headers_are_kept_and_invalid_bytes_replaced
    result = extract("Subject: Grüße\r\nX-Latin1: Gr\xFC\xDFe\r\n\r\n")

    assert result.text.valid_encoding?
    assert_includes result.text, 'Subject: Grüße'
    assert_includes result.text, "X-Latin1: Gr��e"
  end

  def test_read_returns_nil_without_a_file
    assert_nil MailHeaders.read(nil)

    attachment = Attachment.new
    attachment.stubs(:diskfile).returns('/nonexistent/original_mail.eml')
    assert_nil MailHeaders.read(attachment)
  end
end
