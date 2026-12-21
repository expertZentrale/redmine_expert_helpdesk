# The header block of an incoming mail, read from its archived .eml: the
# "Mail headers" link next to "Original Email" in the ticket's info bar and on
# every incoming journal. On the ticket page the link opens a dialog and the
# request arrives as XHR, which gets the content without the layout; opened in
# a tab of its own it is an ordinary page.
#
# Who may look: whoever sees the info bar (:view_helpdesk_info, mapped in
# init.rb) and may see the .eml itself - the very file the download link next to
# it hands out. Ticket and project come from the mail log entry, never from a
# parameter.
class HelpdeskMailHeadersController < ApplicationController
  helper :helpdesk_mail_headers

  before_action :find_message
  before_action :authorize
  before_action :require_visible_original

  def show
    @headers = RedmineExpertHelpdesk::MailHeaders.read(@attachment)
    if @headers&.text.present?
      # The helpdesk took the mail in when it wrote the mail log entry: the
      # last station of the route.
      @summary = RedmineExpertHelpdesk::MailHeaderSummary.build(@headers.text, :fetched_at => @message.created_at)
    end
    render :layout => !request.xhr?
  end

  private

  # Only incoming mail has an archived original; a reply or an initial mail has
  # none, and neither has a mail whose .eml was never stored or was deleted.
  def find_message
    @message = HelpdeskMessage.incoming.find(params[:id])
    @attachment = @message.eml_attachment
    raise ActiveRecord::RecordNotFound if @attachment.nil?

    @issue = Issue.find(@message.issue_id)
    @project = @issue.project
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  # As Redmine's own attachment download does: the issue has to be visible and
  # its attachments with it. deny_access sends a logged-out visitor to the login
  # page instead of a bare 403.
  def require_visible_original
    deny_access unless @issue.visible? && @attachment.visible?
  end
end
