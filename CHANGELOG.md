# Changelog – redmine_expert_helpdesk

> 🇬🇧 English version · [Deutsche Version](CHANGELOG.de.md)
>
> This English changelog starts fresh on 2026-07-24. Entries predating it live only in the German
> `CHANGELOG.de.md`. From here on, every change is recorded in **both** files (EN authoritative —
> GitHub release notes are generated from this file).

## [0.27.0] - 2026-11-30

### Added

- **Polish translation** (`config/locales/pl.yml`), using the terms of Redmine core's Polish locale.
  Contributed by [@DefenduShootingSociety](https://github.com/DefenduShootingSociety).
  ([#71](https://github.com/expertZentrale/redmine_expert_helpdesk/pull/71))

## [0.26.0] - 2026-11-16

### Added

- **Look mails up by Message-ID through the REST API.** `GET /helpdesk/messages.json?message_id=…`
  takes up to 50 Message-IDs, with or without angle brackets, and returns the matching mail log
  entries with their ticket and project, across every project the caller can see (`project_id`
  narrows it). An ID that is not listed is in none of the helpdesk messages the caller can see: either
  the mail was never imported, or its ticket is hidden from the caller or its project has the Helpdesk
  module off. That is what you need to match a mail server's message trace against Redmine. The mail log of a ticket
  (`GET /helpdesk/tickets/:id.json?include=messages`) now carries each mail's `message_id` as well,
  always without angle brackets.

## [0.25.3] - 2026-11-16

### Fixed

- **Mail from people whose Redmine account is locked is no longer lost.** Redmine's own
  `MailHandler` drops every mail from a locked account, or one that was never activated, and says
  so only at info level. A colleague whose login had been locked long ago could answer a ticket by
  mail and the answer never arrived, while the same mailbox accepted mail from complete strangers;
  RedmineUP's helpdesk, which some of these mailboxes came from, never checked the account status.
  With *Unknown senders* set to *Accept (anonymous)* or *Create user account* the ticket or note is
  now filed under that account, which stays locked. With *Ignore* the mail is skipped as before.
- **Every skipped mail now says why in the log.** Each mail the helpdesk skips (allow/deny list,
  ignore rule, auto-reply filter, phishing quarantine, duplicate Message-ID, or a mail `MailHandler`
  turned down) is logged at warn level with the reason, sender and subject. Before, several of
  these left no trace on a server logging at warn, and with no skipped folder set the mail sat among
  the processed ones.

## [0.25.2] - 2026-11-13

### Fixed

- **A timed-out Graph call now costs 20 seconds, not 40.** Ruby's HTTP client silently repeats a
  read request once after a timeout. During an Exchange Online outage every mailbox therefore took
  40 seconds to fail, and a `fetch_all` run held its application server thread for two minutes
  instead of one. Graph requests are no longer repeated; the next run tries again.

## [0.25.1] - 2026-11-12

### Fixed

- **No mailbox is left behind while a mail service struggles.** 0.25.0 deferred the remaining
  mailboxes of a service after its first timeout or server error, and fetched in a fixed order - so
  one broken mailbox, or an outage that hit only some mailboxes (as Exchange outages often do), kept
  the same mailboxes waiting on every run. `fetch_all` now takes the mailboxes in turn, the one
  attempted longest ago first, and defers the rest of a service only after three failures in a row;
  a success in between starts the count again.

## [0.25.0] - 2026-11-12

### Fixed

- **A slow or failing mail service can no longer take Redmine down.** `fetch_all` runs inside a
  web request and holds an application server thread while it waits for the mail service. In an
  Exchange Online outage every Graph call hung for 30 seconds, one run over seven mailboxes took
  minutes, a reverse proxy retried the request while Redmine finished every attempt, and soon no
  thread was left for anyone - login included. Now only one `fetch_all` runs at a time across all
  processes (a second call answers at once with `"skipped": true`), a run starts no mailbox and no
  message after 150 seconds, and once a mail service timed out or answered 5xx/429 the run defers
  the remaining mailboxes on that service (`"deferred": "service_unavailable"`) instead of waiting
  on each. A message that failed because the service did, before Redmine processed it, stays unread
  in the mailbox instead of going to the error folder. Microsoft Graph calls give up after 20 seconds instead of 60 (downloading
  and sending a mail keep 60), and requesting the Graph token has timeouts of its own. The phishing
  feed sync that piggybacks on `fetch_all` runs as a background job when a feed is due; inline it
  downloaded and imported tens of thousands of URLs and kept the request busy for minutes. The lock
  lives in Redmine's cache: the default file cache covers one server; with several application
  servers, configure a shared cache (Redis or Memcached), see the README.

### Added

- **The automation keys can be sent as a header.** `fetch_all`, `sla_check` and `maintenance` accept
  `Authorization: Bearer <key>`; `?key=` still works, but a query string ends up in proxy and access
  logs.

### Added

- **Replies can carry the previous message, as a mail client does on Reply (#64).** The reply form
  has an *Include previous message* box, ticked by default whenever the ticket has a previous mail.
  Below the signature the mail then carries the latest message of the conversation — the customer's
  last mail or our own last reply — with an Outlook-style header (From, Sent, To, Cc, Subject) and
  its original HTML body, not `>`-quoted text. Only that one message is appended: it already holds
  the older history. The note on the ticket stays exactly as typed; the appended part is in the mail
  only. Incoming bodies come from the archived `.eml` (HTML part preferred, text otherwise), are
  stripped of scripts, frames, forms, event handlers and `javascript:` links, and keep their
  tables, fonts and inline styles; their embedded images are matched to the ticket's attachments
  and sent inline like any other reply image, and an image that cannot be matched is left out.
  The autoresponder and the completeness follow-up are not conversation mails and are skipped.
  Header labels and date follow the agent's language. Unticked, the mail is the same as before.
- **Agent replies are archived as `.eml` on the ticket.** Every reply sent from the reply form,
  and every initial mail, is stored as `sent_mail_<timestamp>.eml` (attachment description *Sent E-Mail*), without its Bcc
  header, and linked to the reply's message log — the outgoing counterpart of *Original E-Mail*.
  The next reply quotes it from there. Replies sent before this version fall back to their journal
  note. Storing the copy never turns a sent reply into an error. The AI summary and the
  completeness check skip these copies like the original mails.

### Fixed

- **Quotes no longer say "Anonymous wrote on" for customer mails.** A mail from a sender without
  a Redmine account is filed under the anonymous user, and the *Quote* button named that user in
  the header of the original mail and of every reply by mail. It now names the helpdesk contact the
  mail came from (its name, or its address when it has none). Senders with a Redmine account keep
  their account name.

### Changed

- **The tests also run on MySQL and PostgreSQL.** CI runs the suite on MariaDB for every supported
  Redmine version and, for the oldest and the newest (5.1 and 7.0), on MySQL 8.4 and PostgreSQL 17
  as well.

## [0.24.2] - 2026-11-04

### Fixed

- **The plugin settings page no longer sends a failing query without RedmineUP Helpdesk.** The
  count of legacy mails to repair queried RedmineUP's `helpdesk_tickets` table even where it does
  not exist and swallowed the error, so every view of the page logged a failed statement in the
  database. Inside a transaction, as in the tests, PostgreSQL then refuses every later query and
  the page failed. The count, and the one of legacy contacts, now check for the table first.

- **Upgrading on MySQL no longer stops at migration 007.** The step that merges duplicate contacts
  deleted from `helpdesk_contacts` with a subquery on the same table, which MySQL rejects
  (error 1093, *You can't specify target table ... for update in FROM clause*); MariaDB accepts it.
  The subquery now goes through a derived table, as migration 063 already does, so the migration
  runs on MySQL 8 as well. Nothing changes on MariaDB.
  Contributed by [@francescopotenziani](https://github.com/francescopotenziani).
  ([#60](https://github.com/expertZentrale/redmine_expert_helpdesk/issues/60),
  [#61](https://github.com/expertZentrale/redmine_expert_helpdesk/pull/61))

## [0.24.1] - 2026-11-04

### Fixed

- **The third-party notices are complete.** *Third-party components* in the README lists the
  bundled Bootstrap Icons, Tabler Icons and the @kurkle/color library inside Chart.js next to
  Chart.js and chartjs-plugin-datalabels, each with its copyright line, and carries the MIT License
  text. The icon sprite and the stylesheets carry the copyright lines next to the icon paths they
  embed.

## [0.24.0] - 2026-11-02

### Added

- **Spanish, French, Italian and Portuguese.** The UI ships in seven languages: `es`, `fr`, `it`,
  `pt` (Portugal) and `pt-BR` (Brazil) next to English and German. Redmine shows each user the
  language of their account (or the default language, when it is forced for logged-in users) and
  falls back to English for any other. Texts sent to customers are unchanged: the default
  autoresponder and follow-up texts and the AI answer drafts stay German, and the quote header keeps
  following the replying agent's language.
- **The locale files are tested.** `test/unit/locale_files_test.rb` fails when a language lacks a
  key of `en.yml`, has one that `en.yml` does not, orders them differently, or loses a `%{…}`
  placeholder or a `{{macro}}` name.

### Changed

- **The last German-only UI texts come from the locale files.** The mailbox form's folder picker
  (load, create, confirm and error messages), the Azure permission hints in the central settings, the
  attachment count in the ticket header bar, the close button of a failed reply, and the error
  messages of the AI, Microsoft Graph, Qdrant and phishing-feed clients were hard-coded German. An
  error stored on a mailbox or a feed keeps the language of the run that recorded it.

## [0.23.2] - 2026-11-02

### Fixed

- **Uploads and mail fetches spent 1.5–2.5 s searching the attachments table.** After every new
  attachment Redmine looks for an identical stored file to share (same digest and file size), and
  core has no index for that, so every upload, every imported mail (each keeps its `.eml`) and every
  agent reply with a file scanned the whole `attachments` table: 1.6 s per new file on 600,000
  attachments in production. Migration 069 adds an index on `attachments (digest, filesize)` under
  its own name, and skips it when such an index already exists
  (`db/migrate/069_add_digest_index_to_attachments.rb`). The AI summary's check for signature logos
  that recur on other tickets looks attachments up by digest as well and uses the same index.

## [0.23.1] - 2026-10-30

### Fixed

- **Ticket pages with a customer were slow, up to tens of seconds for frequent customers.** The
  sidebar's *Previous tickets* (and the customer page) asked for "tickets with a mail of this
  customer **or** linked to them" as one query with two subqueries, a shape MariaDB answers by
  walking the whole `issues` table — on a production-sized database 0.2 s for a one-off customer and
  25–30 s for a customer with a few hundred tickets, on every view of their tickets and for every
  agent. The ticket ids are now collected with two indexed lookups first (`HelpdeskContact#issue_ids`)
  and the issues fetched by id, and the sidebar runs the query once instead of twice
  (`app/models/helpdesk_contact.rb`, `app/views/helpdesk/_issue_sidebar.html.erb`,
  `app/controllers/helpdesk_contacts_controller.rb`). Introduced in 0.22.0 with hand-over tickets.
- **Ticket pages were slow for helpdesk managers and administrators.** Deciding which attachments
  get the *blacklist* button looked up the ticket's and its journals' attachments with one `OR`
  query that scanned the whole `attachments` table (0.5–2.5 s on 600k attachments, on every ticket
  page). It is now two indexed queries (`lib/redmine_expert_helpdesk/attachment_blacklist.rb`).
  Introduced in 0.13.0.
- **Issue lists ran one or two extra queries per row**: the *awaiting agent* highlight and the
  customer and SLA columns looked up each row's ticket info (and customer) separately. The list now
  loads them for the whole page in one query (two with a customer column)
  (`lib/redmine_expert_helpdesk/patches/issue_query_preload_patch.rb`,
  `lib/redmine_expert_helpdesk/patches/issue_patch.rb`). This covers the issue list, the *My page*
  issue blocks, Gantt, calendar and exports. The load happens on the first row that reads the data,
  so callers that never do (the REST API) run no query for it. The *My page* block *Awaiting agent* loads its
  own rows and now preloads them the same way, and loads its list once instead of twice
  (`app/views/my/blocks/_helpdesk_awaiting_agent.html.erb`).

## [0.23.0] - 2026-10-19

### Added

- **REST API for the knowledge base.** Everything the *Knowledge base* tab does is now available
  under `/projects/:id/helpdesk/kb_entries` and `/helpdesk/kb_entries/:id` (JSON and XML): list
  with status/text/ticket filters, show, create, update, approve, reject, delete, and the
  background *reindex* and *reextract* jobs. Same permissions as the tab
  (`view/edit/manage_helpdesk_kb`). Each write reports whether the vector store took the change
  (`vector_sync`), since an approved entry that failed to embed is otherwise not searchable
  without anyone noticing. See `API.md`.

### Fixed

- **Overlapping changes to a knowledge base entry** (tab, ticket sidebar, index rebuild and now the REST
  API) could undo each other: a reject or delete during another request's embedding call left the entry
  searchable or an orphan vector behind, and a late reject could remove a newer approval's vector. Sync
  and delete now run one after the other per entry and follow the entry as it is stored.
- **Approve in the ticket sidebar** now says so when the entry could not be embedded, instead of always
  reporting success.

## [0.22.0] - 2026-10-18

### Documentation

- **`EMAIL_FLOW.md`** (German mirror `EMAIL_FLOW.de.md`): diagrams of every mail flow — fetching,
  filters, reply or new ticket, what happens to the ticket, mail to several projects, outgoing
  mail — each naming the settings that change its path, plus a reference of all those settings
  and where they are configured.

### Fixed

- **Quoted display names in the initial mail.** *New Helpdesk Ticket* and *Assign Contact* split
  the recipient fields at every comma, so `"Doe, Jane" <jane@doe.com>` fell apart and the first To
  never validated. They now split like the reply form.
- **An internal note can be saved after a reply was stopped.** When sending the reply failed, or
  the form stopped it for a missing choice, unticking the mail to save the note alone did nothing:
  Redmine's double-submit guard had counted the stopped attempt.
- **Assign Contact checks that the agent may see the ticket.** The form checked the project
  permission only, so an agent restricted to their own tickets could mail out — and, with the
  hand-over, copy — another ticket's description and attachments by posting its id.
- **A failed initial mail of a new ticket is reported.** It used to end up in the log only, and the
  agent believed the customer had it; the ticket page now shows the error.
- **The helpdesk fields of the new-ticket form survive a re-render.** Changing the tracker, or a
  ticket that did not validate, emptied them and left the *Send as e-mail to customer* checkbox
  without effect.
- **A mailbox only continues tickets of its own project** — opt-in, experimental. Redmine's `MailHandler` follows a
  `[#id]` subject tag or a Redmine/helpdesk Message-ID in `In-Reply-To`/`References` into any
  project, and the plugin's own thread lookup searched all projects as well. A mail sent to project
  B's address about a ticket of project A was therefore appended to A's ticket instead of becoming
  one in B, and since mail is handed over without a permission check, any sender who knew a ticket
  number could write into it — private projects and projects without the helpdesk module included.
  Thread markers pointing at another project's ticket (subprojects included) are now removed before
  `MailHandler` sees the mail, so it becomes a ticket of the mailbox's project; markers of the own
  project are kept, ordinary replies are unaffected. A subject tag naming a ticket that does not
  exist is removed too — the mail used to be rejected and land in the skipped folder. Message-IDs
  written without angle brackets, nested tags such as `[#[#4]4]` and forum reply tags
  (`[Board - msg45]`, which let a mail post into a forum topic) are covered as well. The `.eml`
  attached to the ticket keeps the headers as received. A subject naming more than 20 ticket numbers,
  nested more than five levels deep or longer than 998 characters loses all of its tags (and square
  brackets) without any lookup, so a crafted subject cannot keep the fetch busy; likewise
  `In-Reply-To`/`References` naming more than 50 message ids are dropped unchecked. A
  ticket opened through a mailbox and moved
  to another project since keeps receiving the customer's replies. **Off by default**, because it
  changes which ticket a mail lands in: switch it on under *Administration → Plugins → Redmine expert
  Helpdesk → Configure → Experimental → Match replies only within the mailbox's project*; while it
  is off, mail is matched as before.
- **The same mail no longer lands twice in one project.** A mail addressed to two mailboxes of one
  project, or to two projects of which one followed the other's thread, was added once per mailbox.
  With project-scoped matching on, a Message-ID the project already received is skipped; another project receiving the same mail
  is not a duplicate and gets its own ticket.
- **Replies to agent replies are found by Message-ID again.** Outgoing messages store their
  Message-ID with angle brackets, incoming ones without; the thread lookup only searched the bare
  form and so never matched an agent reply — it only worked while the subject still carried the
  `[#id]` tag.

### Added

- **Experimental settings, framed.** The plugin settings get an *Experimental* section with an
  amber warning frame, holding the switches that change how mail is matched or delivered —
  project-scoped matching and the hand-over; the project's hand-over switch carries the same frame.
- **Hand-over to another project instead of a mail (experimental).** Central switch *Enable
  hand-over to other projects* plus *Take part in hand-overs* per project (migration 067); both
  projects have to take part. A reply naming a participating project's helpdesk address takes that
  address out of the mail and asks the agent what goes over — only the note with its attachments,
  or the complete history (description, public notes, all attachments; private notes stay behind).
  The ticket is created there directly: authored by the agent, the mailbox's defaults for new
  tickets, the customer as contact, related to the source ticket, and a line in the source note
  names it; the receiving project's *Assign new tickets to* applies. Remaining recipients are mailed
  as before; if that mail fails, the hand-over is undone, but never once the mail is out. A To
  cleared on purpose stays empty, so a hand-over to a Cc address mails nobody. Ticket images the
  note quotes go along, and image references in the copied text point at the copies. The target
  team's notification goes out only once the hand-over is final. A target reached by Bcc only is
  left out of a public note. The agent has to be able to see the source ticket. The customer's
  contact in the target project lists the ticket right away, before any mail of theirs reaches it.
  A handed-over ticket moved on to a third project keeps receiving replies through the mailbox it
  was handed over to (migration 068). Only projects the agent can see are offered as targets - the
  address of any other project stays an ordinary recipient, and the form never learns it. Without a
  helpdesk default assignee, Redmine's project default applies when it is assignable. Contact
  histories list only tickets the viewer may see.
  Each participating project gets one ticket however many of its mailboxes are named; a reply that
  would leave only Bcc recipients is refused before anything is handed over.
- **Hand-over from a new ticket and from *Assign Contact* (experimental).** The initial mail
  (*New Helpdesk Ticket*, and *Assign Contact* on a ticket without one) hands over as a reply does:
  a participating project's helpdesk address leaves To/Cc/Bcc and the ticket is created there
  directly. There is nothing to choose — the other project gets what the mail would have carried:
  subject, text and every attachment of the ticket. The first remaining To address becomes the
  customer, so another team's mailbox no longer turns into the customer of the ticket. The form
  shows, while the agent types, what will happen: which projects get the ticket, who becomes the
  customer, and a warning when nobody is left in To. A checkbox then moves the first Cc recipient
  to To; without it, saving is blocked, since nothing would be mailed or handed over. Only
  hand-over addresses in To means no mail and no customer, and the form says so. A failed mail
  leaves the hand-over in place, and the agent is told both. The source ticket gets a note naming
  the new tickets (private when a target was reached by Bcc only).
- **Hand-over details.** A target reached by Bcc only is no longer related to the source ticket —
  the relation showed the source's readers who else got the topic. Text an AI draft wrote goes
  over as a note of its own, marked as such, with a placeholder in the description, so the target's
  knowledge base and answer drafts do not take it as input; its images point at the copies as well. The provisional ticket is silenced on
  itself instead of switching mail off for the whole process (which could swallow other requests'
  mail), and it enters the knowledge base only once the hand-over is final. The customer list's
  *Last ticket* counts linked tickets too, so a contact who only got a hand-over shows its date
  instead of "–", and sorting follows the same date. A hand-over taken back after a failed mail is
  deleted only while nobody has worked on it; one with an edit, a note or booked time stays, and the
  error names it.
- **Cross-project references for a mail that went to several projects** (with project-scoped
  matching on). The ticket is related
  (*related to*) to the other project's ticket — the one its removed markers pointed at, and the
  one another project created from the same mail. A removed marker is only followed into a project
  with the helpdesk module, since anyone can write a ticket number into a subject. The relation is
  added quietly, without a history entry or notification. Redmine shows a relation only to users who may
  see both tickets. The ticket sidebar lists the other helpdesk addresses the mail was sent to
  under *Also received by*, naming the project only to viewers who may see it. The relation
  requires Redmine's *Allow cross-project issue relations*; without it nothing is linked.

## [0.21.0] - 2026-10-14

### Added

- **Option to disable thinking mode for AI summaries**, centrally and per project (central setting
  / disabled / allowed; migration 066). A reasoning model behind the custom provider occasionally
  spent its whole output on `reasoning_content` and returned an empty answer, so the ticket got no
  summary (*Leere Antwort vom KI-Provider*). When disabled, summary requests send
  `chat_template_kwargs: {"enable_thinking": false}` (vLLM/SGLang, e.g. Qwen3). Only the custom
  provider sends it; OpenAI and Anthropic requests are unchanged. Also in the project settings API
  as `ai_summary_disable_thinking`. Both settings pages warn when thinking is off while
  knowledge-base proposals go into the summary: without reasoning the model added an unfitting or
  empty solution proposal in 9 of 20 test tickets (0 with thinking).
- **Summaries retry once when the model returns an empty answer.** With thinking allowed and the
  custom provider, an empty answer (`EmptyResponseError`) is asked again with thinking off and
  without the knowledge-base block, which the model judges badly without reasoning. The note says
  so, and the sidebar proposals keep no verdict for that run. Other errors are not retried.

## [0.20.4] - 2026-10-06

### Added

- **Detail level for knowledge-base extraction.** The extraction prompt told the model to
  generalise problem and solution, which dropped exactly what decides whether a past fix applies —
  application names, versions, error codes, paths, systems. A new setting offers three levels:
  *General* (previous behaviour, still the default), *Specific* (keeps application/product names,
  versions, error codes and messages) and *Most specific* (also paths, server/share names,
  configuration values and the exact order of steps). At every level, including General, and appended to own central or project prompts, the prompt now tells the model to leave out credentials and personal data.
  The central extraction prompt field is now empty by default and uses the built-in prompt of the
  selected level; a stored copy of the old default counts as not customised.
- **Per-project extraction settings.** Projects can set their own detail level and extraction
  prompt (use central / extend / override, like the other AI prompts) in the knowledge-base section
  of the Helpdesk tab and via the REST API (`kb_extract_detail`, `kb_extract_prompt_mode`,
  `kb_extract_prompt`, read-only `effective_kb_extract_detail`).
- **Re-extraction of existing entries.** *Re-extract entries* on the Knowledge base tab
  (`manage_helpdesk_kb`) and `rake redmine_expert_helpdesk:kb_reextract [PROJECT=…] [ALL=1]` re-run
  extraction at the current level. Entries keep their status (a run without a solution leaves the entry
  unchanged; a skipped entry that now yields a solution is treated like a new one); entries curated by a person are left alone. Migration 065 records the level per entry.

### Changed

- The AI summary now compares application, version, error code, paths and systems of the
  knowledge-base cases with the current ticket and names differences when several fit.
- The customer-facing answer draft is told never to quote internal details (hosts, IPs, network
  paths, accounts, other customers) from knowledge-base cases.

### Fixed

- **Knowledge-base extraction dropped answers containing Windows paths.** A path copied verbatim
  (`\\SRV01\Share\Config`) contains backslashes that are not valid JSON escapes; the stricter JSON
  parser of current Ruby versions rejected the whole answer and the ticket silently got no entry —
  measured on 5 of 16 answers for a ticket with a UNC path. Paths like `C:\new\test` were worse: they
  parsed, with `\n`/`\t` turned into a line break and a tab. Path tokens (drive, UNC, registry hive, `%VAR%`) are now repaired before
  parsing (line breaks elsewhere stay intact), the finer detail levels ask the model to escape them, and an answer that still is not
  valid JSON is logged.

## [0.20.3] - 2026-10-01

### Fixed

- **An attachment read as text could take down the whole AI summary.** Text attachments were read
  as raw bytes, which Ruby then refused to join with the UTF-8 prompt (`Encoding::CompatibilityError`)
  — the job logged the error and the ticket got no summary at all. Any text file with an umlaut
  triggered it, and so did a `.zip` that Outlook had labelled `text/plain`. Attachment text is now
  read as UTF-8 (Windows-1252 as fallback, a character cut at the size limit is dropped), and
  content that is actually binary is skipped instead of being sent to the model as noise. A skipped
  attachment is logged as `[helpdesk][ai][debug] attachment-text … skipped=binary` (level per
  `ai_log_level`), so a summary that left a file out can be traced.

## [0.20.2] - 2026-10-01

### Fixed

- **The sidebar recommended a different ticket than the AI summary.** Both start from the same
  knowledge-base hits, but the summary's model reads problem and solution and cites only the case
  that fits, while the sidebar listed the hits in raw score order — so an unrelated "add a new
  user" entry could sit on top while the summary rightly proposed the Teams call-queue fix. The
  summary's verdict is now stored on the proposals (migration 064): the case it cites comes first
  in the sidebar, marked *in the AI summary*, the others are greyed out, and if it cites none the
  sidebar says so.
- **The knowledge base was searched with the whole mail, signature included.** A two-line request
  under a long signature (phone, links, social icons) matched entries on the signature instead of
  the request. The search now uses the subject and what the customer wrote: quoted history,
  everything from the closing line ("Viele Grüße", "Best regards", …), links, addresses, phone
  numbers and image markers are dropped. The summary itself still sees the full mail.

### Added

- **The sidebar says when the reranker was not used.** A configured but unreachable reranker
  silently fell back to vector order; the sidebar now notes "order by text similarity only".

## [0.20.1] - 2026-10-01

### Changed

- **The plugin website updates itself on release.** The release workflow now asks
  <https://redmine-plugins.expert.de> to rebuild after publishing, so a new version and its
  download links appear there within minutes instead of on the weekly refresh.

### Fixed

- **Deleting an issue left its helpdesk data behind.** Only the plugin's own
  `DELETE /helpdesk/tickets/:id` cleaned up; deleting through Redmine itself (issue page, bulk
  delete, deleting the project) kept the ticket-info row and left the issue's messages pointing at
  an issue that no longer exists. Issues now own both, and both are deleted with them.
  ([#47](https://github.com/expertZentrale/redmine_expert_helpdesk/issues/47))
- **`DELETE /helpdesk/tickets/:id` failed for every ticket that had mail.** It tried to unlink the
  messages, which the schema does not allow (`issue_id` is `NOT NULL`), and answered 500. The
  messages are now deleted with the ticket; the API reference said "detached" and is corrected.
- **Deleting a project left its contacts behind**, invisible in every list and impossible to
  delete through the API, not even by an admin (403). A project's contacts are now deleted with it.
  ([#46](https://github.com/expertZentrale/redmine_expert_helpdesk/issues/46))
- **Migration 063 cleans up what earlier deletes left behind:** ticket infos and messages of
  deleted issues, and contacts of deleted projects.

## [0.20.0] - 2026-09-30

### Added

- **Recipients of the initial mail on the ticket header (#43).** When a ticket is created from an
  email that was also addressed to other people, the info bar now shows a pill `To +1 | CC +2`
  next to the sender: `+N` counts the people besides the mailbox that received the mail. Hovering
  it, clicking it or pressing Enter (it is a real button with `aria-expanded`) opens a popover
  listing every To and CC address, with our own mailbox marked *this mailbox* — so agents see at a
  glance whether the customer wrote to several support mailboxes or copied colleagues in.
  Previously the addresses were only a tooltip on the envelope icon.

### Changed

- **Incoming replies in the history use the same recipients pill.** The separate `To +1` / `CC +1`
  tags in journal headers are replaced by the pill above. Counting changed with it: `+N` is now the
  number of people besides our mailbox (a CC with two addresses reads `CC +2`, was `CC +1`).

## [0.19.0] - 2026-09-28

### Added

- **Maintenance mode for upgrades and scaling down.** A switch under *Administration → Plugins →
  expert Helpdesk* (or `POST /helpdesk/maintenance?key=…&enabled=1|0` with the mail-fetch API key)
  pauses every mail fetch: `fetch_all` returns `{"maintenance": true}` without touching a mailbox,
  the project's *Fetch mails now* button only shows a notice, and a fetch already running stops
  before its next message. `GET /helpdesk/maintenance` lists the fetches still in progress on any
  pod (host name, mailbox, messages done, heartbeat) and reports `"safe_to_stop": true` once none is
  left, so an upgrade script can wait for it instead of someone reading logs. Migration 062 adds the
  `helpdesk_fetch_runs` table that makes running fetches visible across replicas.

## [0.18.1] - 2026-09-28

### Fixed

- **Ticket statistics: agent table lists project members only.** Users who are not members of
  the project (e.g. an administrator who once wrote a note, former members, deleted users) no longer
  get a row in the per-agent table. Users who belong to the project through a group still count. Their
  tickets remain in all other figures; the unassigned row is unchanged.

### Documentation

- **Reranker tuning, with measured numbers.** The knowledge-base section of the README now has a
  worked example: 22 synthetic entries and 12 queries (4 of them unanswerable) run through the real
  retrieval with vector search only and with the reranker at bars from 0.01 to 0.5. With
  `bge-m3` + `bge-reranker-v2-m3` on German tickets, vector search proposed entries for every
  unanswerable query, and the reranker's default bar of 0.2 dropped two correct paraphrases (0.089,
  0.114); 0.05–0.07 found all answers with no false alarm. Seed data and the measuring script ship in
  `docs/kb_reranker_demo/` so installations can repeat the measurement with their own models.

## [0.18.0] - 2026-09-25

### Added

- **Knowledge base tab: view, correct and curate RAG entries per project.** Extracted
  problem/solution pairs were only visible in the vector database, and editing a payload there
  does not help — the vector stays the one computed from the old text. The new project tab
  *Knowledge base* lists the entries (status filter, free-text search, detail page), and editing
  an approved entry **re-embeds it immediately** (one embeddings call, no AI extraction). Entries
  can be approved, rejected (removes the point), created by hand for a ticket of the project,
  deleted, and the project index can be rebuilt in the background. Works for Qdrant and pgvector
  alike. Three new permissions in the helpdesk module: `view_helpdesk_kb`, `edit_helpdesk_kb`,
  `manage_helpdesk_kb` (suggested roles KB viewer / editor / admin). The ticket-sidebar KB
  buttons now also accept `edit_helpdesk_kb` and link to the entry.
- **New status *rejected*** for knowledge-base entries, and a curation trail (who checked an entry
  and when; migration 061).

### Changed

- **A person's verdict survives a re-close.** The ingest job no longer overwrites an entry that
  was edited, approved in the tab or rejected when its ticket is reopened and closed again; only
  the explicit *Add to knowledge base* button re-extracts it.
- **`kb_reembed` rebuilds per project** through the same job as the tab's *Rebuild index*, and
  now also clears the point reference of non-approved entries.

### Fixed

- **Stale vectors after a re-ingest.** An entry that went from approved to *no solution* or
  *pending* kept its point in the store and stayed searchable; the point is now removed.

## [0.17.0] - 2026-09-25

### Added

- **Original mails can be given back to the RedmineUP helpdesk.** The EML repair moves each
  `message.eml` from its redmine_contacts_helpdesk ticket onto the Redmine issue - right for
  projects that left RedmineUP, but a project that still works with the RedmineUP helpdesk then
  no longer finds its original mails, because RedmineUP only looks on its own ticket. The new
  action *Give back to RedmineUP* reverses the repair for the selected projects. It moves only
  unambiguous cases: the issue has exactly one RedmineUP ticket and exactly one `message.eml`,
  and that ticket holds no mail yet; this plugin's own archived mails (`original_mail_*.eml`)
  never match. The "Original-Mail" link of this plugin addresses the file by id and keeps
  working. Offered only while `redmine_contacts_helpdesk` is installed.

### Changed

- **The EML repair works per project, like the contact import.** The settings button now opens
  a project list showing, per project, how many mails can be attached to the issue and - with
  RedmineUP installed - how many can be given back to it; nothing is preselected. Previously
  the repair always ran over every project. Both directions run as background jobs with
  progress, moving attachments in batches of 500 (portable SQL instead of a MySQL-only
  `UPDATE ... JOIN`), and the synthetic-message link step is limited to the selected projects too.

### Fixed

- **Unrepairable legacy attachments no longer keep the repair button visible.** Mails whose
  redmine_contacts_helpdesk ticket no longer exists (no or an unknown `container_id`) were
  counted as "misplaced", so the button stayed on the settings page after every repair while
  doing nothing for them. The count now includes only mails that can actually be moved.

## [0.16.0] - 2026-09-24

### Changed

- **The legacy contact import and the EML attachment repair now run in the background.**
  Both used to do all their work inside the admin's request, and on a real
  redmine_contacts dataset that took longer than the browser or reverse proxy would wait -
  the page timed out while the run carried on (or was cut off) unseen. The buttons in the
  plugin settings now queue a `HelpdeskLegacyImportJob` and open a status page that polls
  the run and shows its phase, a progress bar and, at the end, the same result summary as
  before. The run is recorded in the database (`helpdesk_legacy_import_runs`, migration 060)
  rather than the cache, so the status is correct on multi-replica deployments too. Only one
  run at a time, enforced by a unique lock in the database: a second click - or a second admin,
  even at the same instant - lands on the live run's status page instead of starting a competing
  one. A run with no progress for an hour (worker restarted)
  is reported as interrupted and retired by the next start; should its worker still be alive, it
  stops at its next progress checkpoint instead of writing alongside the replacement; the import is idempotent, so
  starting it again is safe. The settings page links to the live or most recent run.

## [0.15.0] - 2026-09-23

### Added

- **The knowledge base can now rerank its hits with a cross-encoder.** Vector search alone is a
  bi-encoder: it ranks on whole-text proximity, so a ticket that merely shares vocabulary with
  the query could outrank the one describing the same fault. That cost us in both directions —
  the answer drafter refuses to draft without a hit above its threshold, so weak ranking became
  "no matching knowledge-base entry" for tickets we did have an answer for, while a hit that
  cleared the bar for the wrong reason became a customer-facing draft grounded in an unrelated
  ticket. The new stage asks the store for `kb_rerank_candidates` (default 20) instead of Top-K,
  has a cross-encoder re-score that shortlist, and keeps the best Top-K above
  `kb_rerank_min_score`. It applies to both consumers of the one RAG search path — the agent-facing
  proposals of the summary job and the customer-facing answer draft. Off by default
  (`kb_rerank_enabled`); endpoint and key fall back to the embeddings configuration, because with
  most providers the embedding and reranker models sit on the same base URL (e.g. `bge-m3` and
  `bge-reranker-v2-m3`), so the toggle is usually the only thing to set. Only the *problem* text
  is re-scored — the same text that was embedded; feeding the solution in as well pulled up
  entries whose *fix* happened to share the query's words while the fault was a different one.
  Rerank calls are logged as `kb_rerank` in the AI statistics.
- **Rerank scores are normalised to `0..1`.** Cross-encoder output is a logit and not every
  runtime squashes it — the provider we measured returns raw values from `+5.97` (identical text)
  down to `-10.99` (unrelated). A response carrying anything outside `0..1` is put through a
  sigmoid, so `kb_rerank_min_score` is always a `0..1` bar; the transform is monotonic, so the
  ranking is untouched. Without it the threshold would be silently inert on such a provider.

### Changed

- **While reranking is on, the relevance thresholds are read against the rerank score.** Cosine
  similarity and cross-encoder relevance are different scales, so `kb_rerank_min_score` replaces
  `kb_min_score` as the gate, and `ai_answer_min_score` — the stricter, customer-facing bar of
  the answer drafter — is applied to the rerank score instead of the similarity. **Both want
  retuning after switching the reranker on.** Scores stored on knowledge-base proposals and shown
  in the ticket sidebar follow the same change. If the reranker fails or times out, retrieval
  falls back to the similarity ranking *and* the similarity thresholds — the gate follows the
  score, so an outage costs ordering, never the search itself.

## [0.14.0] - 2026-09-23

### Added

- **The attachment-block guards are now part of the project settings REST API.** `blacklist_types`
  and `blacklist_max_kb` — which file types and up to what size the *Block* button is offered for —
  could be set in the web forms but were missing from the endpoint that carries every other
  per-project setting, so an instance configured over the API could not configure them. Both are
  readable and writable now, blank clears the override the way the form does, and
  `blacklist_max_kb` is parsed strictly rather than with `to_i`: a typo would otherwise become `0`,
  which is precisely the value that switches the size guard off and would widen the button to every
  file in the project.

### Changed

- **The customer reply is now one clearly marked block in the edit form.** A reply is written in
  Redmine's ordinary note field, which looks exactly like the field used for an internal note, and
  the mail-specific part sat above it as a separate panel — with the signature preview *above* the
  text it is appended to. The recipients, the note editor and the signature preview are now one
  block: continuous background, signature preview where it belongs (after the body), and while the
  reply is switched on a diagonal hazard border around the whole thing, so it is not possible to
  mistake the field for an internal note. The border appears only while the reply is armed; an
  internal note looks exactly as it always did, because a warning that is always on stops being
  read.
  Both colours are configurable under *Administration → Plugins → Redmine expert Helpdesk* and can
  be overridden per project (leave a project field empty to inherit the central value). They are
  validated as hex colours and anything else falls back to the default — the values are
  interpolated into a stylesheet, where an unchecked string would be a style injection rather than
  a colour. Both are also readable and writable through the project settings REST endpoint
  (`reply_box_color`, `reply_hazard_color`). Both settings forms offer a colour swatch next to the
  hex field and a live preview of the block, so the colours can be chosen without saving and
  opening a ticket to see the result. The hex field stays the field that is submitted, because an
  empty value has to keep meaning "inherit" and a colour input always holds a colour.
  Migration 059.

## [0.13.0] - 2026-09-23

### Fixed

- **Embedded images of a mail no longer all show the same picture.** Outlook names every
  embedded image `image.png`, so a mail whose signature carries a logo, a phone icon, a mail
  icon and four social icons arrives as seven parts with seven Content-IDs and a single file
  name between them. Two things then went wrong at once. Parts were matched to the stored
  attachments **by file name**, so all seven Content-IDs were handed the same file; and the
  markup written into the ticket was the bare name (`!image.png!`), which Redmine does not treat
  as a reference but as a lookup — `Attachment.latest_attach` resolves it against every
  attachment of the rendered object and returns the *newest* match. A ticket that showed nine
  different pictures in the mail showed the same screenshot nine times over.
  Parts are now matched by their **content**: the file name narrows the field, then the part's
  byte count and, if that still ties, its SHA-256 pick the right file, and each part claims its
  attachment so two parts can never take the same one. The markup names the **download path**
  (`!/attachments/download/653892/image.png!`), which carries the id and therefore means exactly
  one file.
  The second half also fixes a slower failure that had nothing to do with duplicate names within
  one mail: `MailHandler` appends a reply's attachments to the *issue*, and the description is
  rendered against those, so the next mail carrying an `image.png` quietly took over the markers
  of the first — a ticket's description could start showing a later reply's pictures. Anything
  written from now on is immune; text written before this release keeps whatever it resolved to.
  Sub-URI installs are handled too: the path now includes `relative_url_root`, which the previous
  download-path fallback omitted.
  **The outgoing reply had the same fault.** `ReplyImages` matched a `src` by file name, so a quote
  of such a mail let the first `image.png` claim every one of them and the customer received one
  picture as many times as the mail had images. A `src` carrying a download path is now resolved by
  the attachment id; the file name still matches a freshly pasted upload, which has no id yet.

### Added

- **Signature logos and icons can now be blocked once instead of deleted forever.**
  A business mail carries the sender's signature logo, a row of social-media icons and a
  tracking pixel, and Redmine's `MailHandler` stores every single one as a real attachment.
  Ten mails in a thread therefore leave thirty files on the ticket, none of them evidence, and
  the one screenshot the customer actually sent is buried among them. The plugin already kept
  those files away from the vision model (`ImageRelevance`) and out of the completeness check,
  but the ticket still showed them, so agents deleted the same logo by hand on every ticket.
  Every attachment row on a ticket now carries a **Block** button. One click blocks that file
  in the project and deletes every copy already attached to a ticket of that project — the
  agent confirms against the real number first ("*3 attachments are deleted*"), which the
  server counts before it asks. From then on, incoming mail carrying the same file arrives
  without it.
  **The match is the file content, not the name.** Outlook numbers embedded images per mail, so
  `image001.png` is whatever that sender's client happened to put first: blocking by name would
  hit a different customer's logo on the next ticket and, sooner or later, a screenshot. Each
  entry is the SHA-256 of the bytes, so a blocked file is blocked exactly when it is byte-for-byte
  the same one. A logo that a mail client re-encodes per mail is deliberately *not* caught — a
  filter that guesses may lose a logo, never a screenshot.
  **Deleting the file is only half of it.** By the time an agent sees the ticket, the plugin has
  turned the mail's `[cid:…]` markers into image syntax pointing at the attachment, so removing
  the file alone would trade a signature logo for a broken image. Every removal therefore also
  strips the markup that named it — in Textile, Markdown and surviving `<img>` tags, and in the
  download-path spelling used for journal notes — and writes the text past the callbacks, so the
  cleanup produces no journal entry, no *edited* marker and no notification for text the customer
  wrote.
  **The button is not offered on everything.** Blocking deletes a file from every ticket in the
  project, so it must not sit next to the evidence. Two guards in the settings decide which
  attachments an agent is even shown the button for: an allow list of file types (extensions
  such as `gif, png`, or MIME types such as `image/gif`, `image/*`; `*` allows all) and an upper
  size limit, defaulting to the image formats logos arrive in and 100 KB. A signature logo is the
  largest thing worth blocking — screenshots normally start above that — so an `.eml`, a `.msg`, a
  PDF or a log never gets the button in the first place, and neither does an image above the
  limit. The guards narrow what the button can reach rather than judging content, so a small
  screenshot saved as a PNG is still eligible and the confirmation is the last check. Both are set
  centrally under
  *Administration → Plugins* and can be overridden per project, and both are enforced again on the
  server: a page left open since the settings changed cannot talk the server into a file it now
  refuses.
  Entries are **per project** and listed under *Project settings → expert Helpdesk → Blocked
  attachments*, with the name and size of the copy that was blocked, who blocked it, and how
  often the filter has dropped a file since — so an entry that never earns its keep is visible
  and can be removed again. Blocking needs `manage_helpdesk`; the project is always taken from
  the ticket the attachment hangs on, never from a parameter. Migrations 057–058.

## [0.12.0] - 2026-09-17

### Added

- **The AI can now draft the answer to the customer, not just the summary for the agent.**
  Every AI feature so far pointed inward: the summary condenses the customer's mail for the
  agent, the completeness check judges it, and the knowledge base files *"PSU replaced,
  firmware 2.14 flashed"* — a repair note written for a colleague. The one customer-facing
  feature, answer templates, is static and knows nothing about the ticket in front of you. So
  the agent still wrote every real answer by hand, even when the identical case had been solved
  and filed last month.
  A third button, **AI answer**, now sits next to *Quote* and *Templates* in the note toolbar.
  It writes a reply addressed to the customer for this ticket — what *they* should do, in
  order — grounded in the project's own knowledge base, and appends it to the note field, which
  is also the body of the outgoing mail. Four variants: a standard answer, step-by-step
  instructions, a short version, and one that asks for missing details. Nothing is ever sent
  automatically: the draft is inserted for the agent to read, edit and send through the normal
  reply form.
  **Without a knowledge base match there is no draft.** An ungrounded reply is exactly the
  artefact that invents a repair date, so the three variants that propose a fix refuse and point
  at the answer templates instead. *Ask for missing details* is the exception — it proposes
  nothing, so it needs no grounding and works on day one against an empty knowledge base.
  **Internal information stays internal.** Unlike the knowledge extractor, whose output never
  leaves the project, the drafter is never given private notes or attachments, and the knowledge
  base cases it works from are passed without their ticket numbers — a foreign ticket number in
  a customer mail discloses the existence, and by inference the content, of another customer's
  ticket. The prompt forbids prices, dates, deadlines, supplier and colleague names, internal
  tooling and any promise of repair, replacement or goodwill that is not already in the ticket.
  The knowledge base tickets a draft was built on are shown to the agent in the toolbar status
  line, never written into the mail.
  The draft also knows what will be wrapped around it: the mailbox's reply header and footer are
  rendered and handed to the model, so the customer never gets two salutations or two
  signatures. Inserted text is marked by a warning bar above the field, and sending or saving a
  draft that has not been touched asks for confirmation first.
  **How good a match has to be is configurable.** `ai_answer_min_score` (default 0.65) decides
  from which similarity a knowledge base entry may carry a customer-facing draft, centrally and
  optionally per project — a project with 75 curated entries can trust 0.65, one with a handful
  should not. It is deliberately separate from `kb_min_score`, which governs the proposals shown
  to agents inside a summary: tightening what goes to customers must not also suppress internal
  suggestions. When a draft is refused the message now names the near miss — *"bester Treffer
  86 %, nötig sind 95 %"* — so the difference between "the bar is too high" and "this case is
  genuinely new" is visible instead of guessed.
  Off by default and enabled twice — centrally under *Administration → Plugins*, then per
  project under *Settings → expert Helpdesk*. The call runs synchronously, unlike every other AI
  call in the plugin, so it has its own shorter timeout (20 s) and its own output budget;
  drafts are logged in `helpdesk_ai_requests` as `answer_draft`, now including *which agent*
  asked for them, and show up in the project's AI statistics. Migrations 052–056.

### Fixed

- **The plugin's secrets no longer appear in the request log.** Every secret this plugin stores was written
  to the Rails parameter log in clear text whenever an administrator saved the settings form:
  the AI provider key, the embedding key, the Qdrant key, the fetch/SLA endpoint keys — and,
  on Redmine 5.1 and 6.0, the Azure `client_secret` as well, which is only covered by the
  host's own filter list on 6.1 and 7.0. On a container deployment
  that log is shipped to wherever stdout goes, with a retention that has nothing to do with
  the ticket data. The two matching patterns are now registered as parameter filters, so the
  keys log as `[FILTERED]`; ordinary settings such as the model name or `info_request_keywords`
  are deliberately left readable. **Rotate the affected keys if your logs were retained**, as
  the fix stops new leaks but cannot unwrite old ones.

## [0.11.0] - 2026-09-16

### Added

- **The original recipients of a customer mail are now one click away in the reply form.** A
  customer mail is often addressed to more than one person — a colleague, a shared team address,
  an account manager in Cc. The reply form only ever prefilled the customer in *To*, so putting
  those people back on the thread meant opening the original mail and retyping their addresses.
  In practice they were dropped: the answer went to one person while the rest of the thread never
  heard it. Behind the *To* and *Cc* fields there is now an **original recipients** button listing
  the addresses of the mail that opened the ticket, each with a checkbox — ticking one adds it to
  the field, unticking takes it back out. *To* offers the original `To:` and *Cc* the original
  `Cc:`, so the customer's own addressing is preserved. Your own mailbox address and the customer
  are filtered out, an address that appeared in both headers is offered once, and the button is
  absent when nothing is left to offer. No migration and no new setting — these addresses have
  been stored with every incoming mail all along. *BCC* has no button: an inbound `Bcc` is
  stripped by the sending server and was never available.

## [0.10.0] - 2026-09-14

### Added

- **A separate status for a reply to an *open* ticket.** Until now a mailbox had one status for
  inbound customer replies, and it only ever applied to a *closed* ticket. That assumed the ticket
  was closed while waiting for the customer — helpdesks that keep it open with a status such as
  *Waiting for customer* or *On hold* had no way to have the reply move it on. The reopen setting
  therefore got a sibling: *Helpdesk → Mailbox → Status on customer reply* now has *Status (closed
  issue)* (the previous reopen status, unchanged) and *Status (open issue)*, and the ticket's state
  when the mail arrives decides which one is applied. Both are optional and independent; leaving the
  new one empty is what every existing mailbox does, so nothing changes until it is configured.
  Like the reopen, the change is written as a status change onto the same journal entry that carries
  the customer's reply — one history entry, no extra notification. Only the closed case still counts
  as a reopen — and only when it ends up in an open status, so a reopen status that is itself closed
  is applied without being labelled *Reopened* — for the ticket statistics and for the
  awaiting-response flag.
  Readable and writable over the REST API as `open_reply_status_id` on `helpdesk_mailbox`. Migration 051.

## [0.9.3] - 2026-09-13

### Fixed
- **The *Reply* button did not preselect the status or the assignee.** Ticking *Send as email to
  customer* by hand applied the configured reply status and claimed the ticket; the *Reply* button
  in the contextual bar — which ticks that very box for you — did not. It set the checkbox from
  script, and assigning `.checked` fires no `change` event, so the listener carrying the
  preselection never ran: the mail fields opened, but the ticket kept its old status and stayed
  unassigned. The button now dispatches the event, so both routes end in the same place.

## [0.9.2] - 2026-09-13

### Fixed
- **Corrected the gem requirements in the documentation.** Both READMEs and the redmine.org
  listing stated "no additional gems required (Ruby standard library only)", which has not been
  true since `PluginGemfile` gained `base64` (required — no longer a Ruby default gem as of Ruby 4.0,
  which the official `redmine:7` image ships) and `pdf-reader` (optional — PDF text for AI summaries). Six places, all corrected.
- **`release.yml` accepted malformed tags.** The semver check allowed the optional suffix to begin
  with `.`, so `v1.2.3.4` validated, and accepted empty identifiers such as `1.2.3-a..b`.


## [0.9.1] - 2026-09-11

### Changed
- **"Status when replying" preselects instead of forcing.** The status configured under
  *Project settings → expert Helpdesk → Reply settings* used to be written into the ticket's
  status field inside the send callback, one statement before the form was submitted — so every
  reply landed on it and the agent never got to see, let alone change, the decision. It is now
  applied the moment *Send as email to customer* is ticked: a preselection sitting in the normal
  status field while the reply is still being written. Pick a different status and yours is kept;
  untick the box and the original status comes back. This is what the answer that ends in a
  question needs — a ticket waiting on the customer belongs out of the open list, in something
  like *Feedback geschlossen*, for however many weeks the answer takes, or forever if it never
  comes. *Assign ticket to me when replying* moved to the same moment and is equally reversible.
  A configured status the acting role's workflow does not allow is now skipped instead of blanking
  the select. No setting, column or API field changed and existing configurations keep working —
  but `reply_status_id` now *means* "preselected rather than applied", and `API.md` says so.

## [0.9.0] - 2026-09-09

### Added

- **"Never ask this customer for more information" per contact.** The completeness check gets a
  second, agent-operated way to keep a sender out: a checkbox on the customer itself
  (*Project → Customers → edit*), next to the project-wide sender list an admin maintains. Whoever
  sees a Veeam report, a monitoring alert or a cron mail land as a ticket flags that customer on
  the spot instead of filing a request for a settings change. Tickets are still created and still
  evaluated — only the follow-up mail is suppressed, in the rule-based and the AI mode alike.
  Writable over the REST API as `info_request_opt_out` on `helpdesk_contact`. Migration 050.
- **One-click "never ask" from the ticket.** The helpdesk bar in the ticket header carries the same
  switch next to the customer, so the decision is taken where the robot is recognised — on the
  ticket it just produced — without a detour through the customer list, and lands back on that
  ticket. Flagged customers show a *no follow-up* tag there and in the customer list, with *ask
  again* next to it; a missing follow-up therefore never reads as a broken check. The link requires
  *Manage customers* and appears only while the check runs in that project; the tag is visible to
  everyone.

### Fixed

- **"Never ask these senders" is now editable in the AI mode.** The field sat inside the
  rule-based block of the project settings, which the mode switch hides when the check runs on AI —
  the list still applied (the job reads it in both modes), it was just invisible and unmaintainable
  there. It has moved next to the follow-up templates, which both modes share.

## [0.8.1] - 2026-09-09

### Added

- **Sortable customer list and statistics tables.** The project's customer list sorts by every
  column (name, email, company, phone, ticket count, last ticket) through the column headers,
  server-side and across pages and searches. The three tables of the ticket statistics (time in
  status, per agent, per customer) sort in the browser by clicking a header; durations and
  percentages sort as numbers, empty cells last.

## [0.8.0] - 2026-09-09

### Added

- **"Ticket statistics" tab per project.** A third statistics page next to SLA and AI
  statistics, available for every helpdesk project — SLA or not — and unlocked by the new
  member permission **View ticket statistics** (`view_helpdesk_ticket_statistics`), meant for a
  "helpdesk manager" role; without it the tab is hidden and the page answers 403. It covers
  helpdesk tickets (issues with a ticket-info row) created in the selected period: ticket
  volume, average/median first response and resolution, **time in status** (only statuses that
  actually occur; completed stays plus the tickets currently sitting there), reopen counts,
  tickets awaiting a response, **conversation length** (incoming mails per ticket, agent
  replies, automatic mails, share of tickets solved with a single reply), a **per-agent**
  table (assigned/open/closed, replies, closures, first-response and resolution medians) and a
  **per-customer** table (top 20 contacts), plus busiest hours and weekdays. Durations are
  calendar time; with SLA enabled a **time basis** switch shows the same figures in the
  project's business hours. Charts use the bundled Chart.js, no CDN.

### Changed

- **The first reaction is recorded for every helpdesk ticket, not only under SLA.** A public
  agent note or a customer reply mail now sets `first_response_at` on the ticket-info row
  regardless of the project's SLA switch; only the business-minute figure, the deadlines, the
  breach mails and the SLA chips remain SLA features. Without SLA no ticket-info row is created
  for this — the timestamp only lands on tickets that already are helpdesk tickets. No backfill:
  tickets of non-SLA projects answered before this version show no first-response figure.
  The acting user is stored alongside as `first_response_by_id` (migration 049), so the per-agent
  first-response figures do not depend on the note being saved after a reply mail; existing rows
  are backfilled from the public note written at the recorded moment where one exists.
- Bucketing, mean/median/percentile and the busiest-hours histograms of the statistics pages
  now live in one shared `StatisticsSupport` module; the filter form is a shared partial.

### Fixed

- **SLA statistics no longer count reopened tickets as closed.** Redmine keeps `closed_on`
  after a reopen; the page now derives "closed" from the current status.

## [0.7.2] - 2026-09-08

### Fixed

- **The settings REST API writes the completeness-check fields.** `PUT …/helpdesk/settings` accepted
  every `info_request_*` key documented in `API.md` without error and then ignored it — the response
  echoed the unchanged value and the caller only noticed by reading it back. All of them are applied
  now, partially like the other fields. Two rules the form silently coerces answer **422** on the API
  instead: a threshold below 1, and a status that is closed or does not exist (#17).

## [0.7.1] - 2026-09-08

### Fixed

- **The completeness check reads the subject line.** Both modes evaluated the mail body alone,
  so a ticket opened as "Drucker HP 4050 im EG druckt nicht" with a one-line body was asked which
  device was affected — the customer had already said so in the subject. The subject (from the
  archived `.eml`, else the issue subject) now counts towards the rule-based length and expected-term
  checks and is shown to the AI model as the first line of its input (`Betreff: …`), with the default
  prompt told to treat it as information. It is joined after the quote/forward stripping, so a
  subject that looks like a forwarded header is never cut, and in AI mode it is appended after the
  body truncation, so a long thread cannot push it out. Rule-based thresholds tuned to the body
  alone may now be met by subject and body together.

- **The AI summary and the knowledge base read the subject line too.** The summary job built
  its model input from the mail body alone, so an informative subject over a one-line body was
  skipped as "too short" or summarised without the device and error the subject named; the
  knowledge extractor embedded the same tickets without it. Both now put `Betreff: …` as the
  first line of the text (from the archived `.eml`, else the issue subject), the subject counts
  towards the minimum input length, and both default prompts explain the line. The subject is the
  head of the text, so the input limit trims the body, not the subject.

## [0.7.0] - 2026-09-03

### Added

- **The completeness check no longer asks robots for more information.** Veeam job reports, cron
  mails and monitoring alerts are legitimate tickets, but there is no author behind them who could
  answer a follow-up — the request bounced or, with a chatty mailer, looped. Two independent gates
  now run before the rule evaluation (so the AI mode spends no token on them either): the new
  per-project **Never ask these senders** list (`info_request_sender_blacklist` — one entry per
  line: full address, bare domain or `@domain`), and automatic detection of mail that marks itself
  machine-generated in its headers (`Auto-Submitted`, `Precedence: bulk`,
  `X-Auto-Response-Suppress`, the Exchange and autoresponder equivalents). Delivery failures (NDR)
  are deliberately excluded from the header rule — a bounce carries the same headers but is
  something the plugin has to act on. Migration 048.

- **The AI summary no longer pays vision tokens for signature logos.** When *Attachments →
  Images* is on, every image of the mail was base64-encoded and sent — including the logos,
  social icons and tracking pixels that hang off nearly every business mail. With only four
  image slots per request, a three-image signature could push the actual screenshot out of the
  batch entirely. Images are now filtered first: below the new per-project **minimum image
  size** (`ai_min_image_kb`, default 15 KB, `0` disables it), below 64x64 pixels, or embedded
  inline *and* byte-identical to an image on other tickets (a signature graphic — a pasted
  screenshot is inline but unique). Every stage keeps the image when its signal is unavailable
  (unknown size, unreadable header, unknown format), so the filter can only lose the logo,
  never the screenshot. Dimensions are read from the file header — no new gem, no ImageMagick.
  The size test itself is now shared with the completeness check
  (`RedmineExpertHelpdesk::ImageRelevance`), which had solved the same problem for
  "attachment required". Migration 047.

### Changed

- **Machine-mail detection lives in one place** (`RedmineExpertHelpdesk::AutomatedMail`).
  `MailProcessor` had the only copy of the header list, used to drop auto-replies before they
  become tickets; the completeness check needs the same answer to "did a human write this" for the
  opposite reason. `MailProcessor` now delegates, so the two cannot drift apart.

- **A two-line mail with a signature logo is skipped again.** The "too short to be worth an AI
  call" short-circuit only fires when no image is attached, so any logo defeated it and sent
  the mail to the provider anyway. With the logos filtered out beforehand, the skip works as
  documented. Filtered images are reported in the AI debug log
  (`images issue=#… candidates=… sent=… dropped=…`).

## [0.6.0] - 2026-09-02

### Fixed

- **An automatic note can no longer clear the "awaiting response" flag.** The plugin writes several
  notes by itself — the autoresponder, the phishing warning and the new completeness follow-up —
  all authored by the anonymous user. Clearing the flag was gated on the author holding
  `send_helpdesk_reply`, which is normally enough, but a project that grants that permission to the
  *Anonymous* role turned every one of those notes into "an agent has answered". The phishing note
  was the worst case: it runs a few lines after the flag is set during the same fetch, so a waiting
  ticket vanished from the queue in the same breath. Anonymous is now excluded outright — it is the
  plugin talking, never an agent, permission or not. A real agent reply is unaffected: the reply
  controller and the web UI both run as a logged-in user.

### Added

- **Incoming mail is checked for sufficient information, and the customer can be asked for the
  rest automatically.** A one-line "printer is broken" with no screenshot, no error message and no
  system name costs an agent the first cycle just to write "please tell us more" — and that cycle
  runs against the SLA. The check evaluates the **first** mail of a new ticket and, when it does
  not carry enough to start working, sends the customer a templated follow-up, records a journal
  note listing what was asked for (public or internal, per project), and optionally moves the
  ticket to a status such as "Waiting for customer".

  Two modes, configured **per project** under *Project → Settings → expert Helpdesk*:

  - **Rule-based** — minimum length in characters and/or words, "an attachment is required", a list
    of expected terms, and a threshold saying how many of those rules have to fail before the
    customer is asked. Quoted history, forwarded headers and signatures are stripped before
    measuring, so a two-word reply under a long thread does not pass as a detailed one. Needs no AI.
  - **AI-powered** — the model returns a verdict plus the concrete details it found missing, which
    go straight into the follow-up mail. The default prompt asks for a **screenshot** when the
    problem is software and a **photo** when it is hardware, and it is told which files are already
    attached so it never asks for one the customer has sent. Uses the existing AI provider
    configuration and shows up in the AI statistics as its own `completeness` request type.

  Images below a configurable size (15 KB by default) are ignored as evidence in both modes —
  signature logos and tracking pixels hang off nearly every mail and would otherwise satisfy
  "an attachment is required" every time. The threshold applies to images only; a small log or PDF
  still counts.

  The follow-up is **SLA-neutral**: its note does not stop the reaction clock, and the optional
  status change can never close the ticket — a closed ticket counts as both reaction-done and
  solution-done everywhere, so closing here would mark both clocks met before the customer had
  answered. Closed statuses are not offered, not saved and not written.

  Everything is **off by default**, behind a central master switch under *Administration → Plugins*
  and a per-project mode that starts at "Off". Subject and body are templates (`{{missing_info}}`
  inserts the list of missing details), centrally with an optional per-project override. Each
  ticket is asked **at most once** — a re-fetch, a reopen or a manual re-run can never mail the same
  customer twice, and the follow-up is claimed inside a row lock before it is sent, so two jobs
  racing on the same ticket cannot both get through. The AI mode **fails closed**: an unparseable or failed model response counts as
  "complete", so no mail goes out on a garbled answer.


## [0.5.1] - 2026-09-02

### Added

- **Reply templates, footers and autoresponders understand far more macros.** The catalogue grew
  from seven entries to 26: besides `{{issue.id}}`, `{{issue.subject}}` and `{{issue.url}}` a
  template can now use `{{issue.status}}`, `{{issue.priority}}`, `{{issue.tracker}}`,
  `{{issue.author}}`, `{{issue.assignee}}`, `{{issue.category}}`, `{{issue.version}}`,
  `{{issue.start_date}}`, `{{issue.due_date}}`, `{{issue.created_on}}`, `{{issue.updated_on}}`,
  `{{issue.done_ratio}}`, `{{issue.description}}` and `{{issue.parent_id}}`.
- **Macros for the replying agent.** `{{user.firstname}}`, `{{user.lastname}}`, `{{user.login}}`
  and `{{user.mail}}` join the existing `{{user.name}}`, so a signature can be built from the
  agent actually sending the mail. `{{project.identifier}}` was added alongside `{{project.name}}`.
- **Issue custom fields as macros, opt-in per field.** An admin enables individual issue custom
  fields under *Administration → Plugins → Helpdesk → Custom fields as macros*; only those expand.
  Each enabled field is addressable both by id (`{{issue.cf.42}}`, survives a rename) and by
  slugified name (`{{issue.cf.vertragsnummer}}`, readable in templates). Redmine's own field
  visibility applies on top — a field the replying agent may not see renders empty, so an internal
  field cannot leak into a customer mail through a shared template.

- **Optional sender override for mailboxes sending through Redmine's SMTP.** A mailbox whose
  reply transport is *Redmine SMTP* can now set a From address that differs from the mailbox
  address (mailbox form → *Sender override (From)*). Empty keeps the previous behaviour.
  The override is deliberately ignored on the Graph and own-SMTP routes, which authenticate as
  the mailbox and reject a foreign sender.
- **Optional `Reply-To` for the sender override.** Off by default: the usual case is a
  distribution list that became a helpdesk mailbox, where the list address still delivers to
  the mailbox and a `Reply-To` would only expose the internal address. Enable *Set Reply-To to
  the mailbox address* where mail to the override address does not come back to the mailbox.

### Fixed

- **Custom-field settings table rendered broken.** The format column printed raw i18n keys
  (`label_string`) because `cf.format.label` returns a String, not a Symbol, and the field
  labels were caught by Redmine's `.tabular label` float, dragging them out of their table
  cells. Labels now use Redmine's `inline` class and the format name is translated.

### Changed

- **Macro resolution is lazy.** Only macros that actually occur in a template are evaluated, so a
  footer using `{{issue.id}}` no longer touches the issue's status, assignee or custom fields.
- **The macro chip bar reads its list from the renderer.** Chips, the settings hint and the
  renderer previously held three hand-maintained copies of the macro list that could drift apart.
  Common macros stay inline, the rest moved behind a "more macros" expander grouped by prefix.


## [0.5.0] - 2026-09-01

### Added

- **The issue list can show a "Customer email" column.** The existing "Customer" column renders the
  contact's display name, which for many senders is long or unclear — a "Firstname Lastname |
  Company | Department" display name tells an agent less at a glance than the plain address. The new
  optional column shows only the contact's email address and is sortable like its sibling; the
  existing "Customer" filter (which matches name **or** email) covers it too, so no second filter is
  needed. The value is deliberately plain text, not a `mailto:` link — links in dense lists get
  clicked by accident.

### Fixed

- **The "Customer" column and filter now also work for agent-created tickets with an assigned
  customer.** Both used to read the sender of the first *incoming* mail only, but a ticket an agent
  creates and assigns a customer to (initial-mail flow) has no incoming mail until the customer
  replies — its customer was invisible in the list and unfindable through the filter, although the
  ticket sidebar showed it. Column, sorting and filter now resolve the customer the way the rest of
  the plugin does: the authoritative ticket link (`helpdesk_ticket_infos`) first, the first incoming
  sender as fallback for legacy tickets without one. Deleting a contact also nullifies its ticket
  links now (as it always did for messages), and the resolution skips dangling links from earlier
  deletions instead of showing a blank customer.

## [0.4.0] - 2026-08-13

### Added

- **New tickets can be assigned to a fixed user or group per project.** Until now the plugin could
  only put a ticket on the agent who happened to answer it: a ticket arriving by mail was created
  unassigned, and the only way to route it anywhere was a mailbox rule matching subject or sender.
  Teams that work out of a shared queue — 2nd level, an on-call group, a dispatcher — had no way to
  express that at all, because nothing in the plugin could address a **group**. *Project settings →
  expert Helpdesk → Reply settings* now carries **Assign new tickets to**, a dropdown of the
  project's assignable principals split into Users and Groups, defaulting to "none" so nothing
  changes for existing projects. It is applied when incoming mail creates a ticket, and only then —
  replies never re-assign, so an agent's manual decision always stands. Two things deliberately win
  over it: an `Assigned to:` keyword in the mail body, which Redmine's own `MailHandler` has already
  honoured by the time we look, and a matching mailbox rule, which is the more specific statement.
  The option list comes from `Project#assignable_users`, the same source the issue form uses, so we
  can never offer an assignee Redmine would reject; groups therefore appear only while *Allow issue
  assignment to groups* is enabled in the Redmine settings. The configured principal is re-checked
  against that list at assignment time, so a member who later loses the role or leaves the project
  silently stops being used instead of producing invalid tickets.

- **Mailbox rules can assign to a group.** The rule action *Assign to* resolved its value against
  the project's members and could only ever find a user, which left the rules engine unable to
  express the same routing the new project default now supports. The dropdown is built from the
  project's assignable principals, groups marked as such in the label, and stores the principal id.
  Rules created before this release store a login and keep resolving unchanged — the login is still
  tried first.

### Changed

- **"Assign ticket to me after reply" only takes effect while the ticket is still unassigned.** The
  option overwrote the assignee on every single reply, so a ticket a dispatcher had just routed to
  2nd level was silently taken over by the first agent who answered — and an assignee picked in the
  very same form was discarded on send. It now claims the ticket only when nobody holds it, which is
  what the option was meant to do; existing assignments, to a user or a group, are left alone.

- **Mailbox rules assigning a ticket now use the project's assignable members** (`assignable_users`)
  instead of all members (`users`). A member whose role is not assignable could previously be set as
  assignee by a rule, which the issue form itself would refuse.

## [0.3.0] - 2026-08-13

### Added

- **Prior ticket content can be quoted into the note field with one click.** Agents answering a
  customer were copy-pasting out of the ticket history by hand, which loses the `>` prefixing mail
  clients need to fold a quote — and, worse, silently drags along whatever was selected. A
  **Quote** button now sits next to the formatting icons of the note editor with three entries:
  *Original email* quotes the ticket description (the mail `MailHandler` turned into the ticket,
  with inline images already resolved), *Complete conversation* adds every public journal note,
  and *Email conversation* adds only the notes that belong to a mail actually exchanged with the
  customer. **Private notes are excluded from all three, including for agents who are allowed to
  read them** — the text is destined for a customer, so "may the customer see it" is the only
  question that matters. The plugin's own bookkeeping notes (autoresponder sent, phishing links
  removed) are dropped as well: they are public and authored by the anonymous user, but carry no
  `HelpdeskMessage`, which is exactly what distinguishes them from a customer mail filed under the
  same user. Very long histories are capped so the note field stays editable, and the toolbar says
  so instead of truncating silently. Entries are separated by a horizontal rule, so a long history
  can be skimmed while scrolling instead of running together into one wall of quoted text.

- **Answer templates are now first-class objects, globally and per project.** Support cases repeat,
  and until now every acknowledgement, follow-up question and closing text was retyped. Templates
  live in their own table with a **Templates** button next to the Quote button; a project's own
  templates are offered first, then the global ones from *Administration → Plugins*, so a project
  can override a central wording by using the same name. The content understands the same `{{…}}`
  macros as autoresponder, header/footer and subject templates, and they are expanded **on the
  server at insertion time** — a macro needs the ticket, its customer and the acting user, none of
  which the browser has. A real table rather than a value in the plugin settings hash, because that
  hash is written atomically: two admins saving the settings page would clobber each other's
  template list, and there would be no validation, ordering or per-project rows.

- **The mailbox form's connection test can copy the whole message.** Provider errors are long and
  the status line wraps, so what is readable on screen is not necessarily what you want to paste
  into a ticket. **Copy message** puts the full text on the clipboard; where the clipboard API is
  unavailable — an internal Redmine over plain http is not a secure context — it selects the text
  instead of failing silently.

- **Embedded images of an incoming mail are now shown in the ticket instead of their `[cid:…]`
  marker.** Redmine's `MailHandler` saved every inline image as an attachment but left the
  reference the mail client had written into the body, so a signature arrived as
  `[cid:image001.png@01DD2980.37ED1560]` where the mail showed a logo. The new
  `RedmineExpertHelpdesk::InlineImages` rewrites those markers — Outlook's `[cid:…]`, Gmail's
  `[image: …]`, `<img src="cid:…">` and the textile/markdown variants — into the image syntax of
  the configured formatting (`!name.png!` resp. `![](name.png)`), pointing at the attachment that
  was just stored. Mails whose body Redmine builds from the HTML part get their `<img>` tags
  turned into the same marker beforehand, because Redmine's HTML-to-text parser drops images
  without a trace. The `.eml` archived on the ticket keeps the untouched original either way, and
  markers without a matching attachment are left alone. Can be switched off under
  *Administration → Plugins → Redmine expert Helpdesk → Embedded images*.

- **Mails sent to the customer now carry their send time in the journal header**, the same way
  received mails already did. The badge on an outgoing note ends with `HelpdeskMessage.sent_at`
  (tooltip *Sent on*), so an agent can follow the whole correspondence on one time axis instead
  of reading the outgoing side off the journal's own timestamp, which is when the note was saved
  rather than when the mail left.
- **`scripts/README.md` (+ its German mirror) documents the Microsoft 365 permission model.** How
  the tenant-wide Entra application permissions and the Exchange Online RBAC scope interact (and
  why the setup is only complete once the former are removed), plus a comparison of the four
  mailbox scope options along the axis that actually decides between them: who can onboard the
  next mailbox, and what they need in order to do it — from "an Exchange Administrator runs the
  script" (`EmailList`) to "whoever creates the shared mailbox sets one attribute"
  (`CustomAttribute`). Includes the migration path between options and a troubleshooting section.

### Changed

- **`-ListRoleAssignments` shows which mailboxes a scope actually covers**, by asking Exchange
  Online to evaluate the filter (`Get-Recipient -RecipientPreviewFilter`) rather than reading it by
  eye — the only way to answer that for a `CustomAttribute`, domain or group filter. With
  `-TestMailbox` it also reports what Exchange Online makes of one specific address, which is the
  diagnosis for a Graph 403 on a single mailbox: a 403 means the filter does not match it, so it
  will be missing from that list.
- **`-ListRoleAssignments` shows what an environment consists of.** Read-only: the app
  registration and its tags, the role assignments, and every scope they point at together with its
  recipient filter — and, for an address-list scope, the mailboxes spelled out one per line. It also
  flags role/scope combinations assigned more than once.
- **Table output is no longer truncated.** `Format-Table` sizes columns to the console, so the
  authorization test's output lost the end of a scope name (`Redmine-expert-Helpdes…`) and, on a
  narrow terminal, dropped the `ScopeType` and `InScope` columns altogether — the two that say
  whether the mailbox is actually reachable. Columns are now sized to their content and rendered at
  a width that leaves everything intact, so the output stays correct however narrow the terminal is
  and when pasted elsewhere. The confirmation details in `delete-app-registration.ps1` get the same
  treatment.
- **`-RemoveDuplicateRoleAssignments` tidies up duplicate role assignments.** Keeps one assignment
  per role and scope and removes the rest, so `Test-ServicePrincipalAuthorization` stops printing
  each role several times. Given on its own the script does only this and stops; given alongside a
  normal run the tidy-up happens as part of it, and `-WhatIf` lists what would go without removing
  anything. Assignments on different scopes are never treated as duplicates, so a DEV and a LIVE
  installation are safe from each other.
- **`scripts/setup-azure-app.ps1` can now add mailboxes to an existing setup.** The script used
  to abort as soon as an app registration with the given name existed, so onboarding one more
  project meant either tearing the whole tenant setup down and rebuilding it — which mints a new
  client secret and forces a Redmine config change — or editing the Exchange Online management
  scope by hand. It is now re-runnable end to end: an existing app registration, service
  principal, client secret, EXO service principal, management scope and role assignments are
  reused instead of duplicated, and a run with a new `-MailboxEmailList` address merges that
  address into the existing RBAC scope. Client ID and client secret stay valid, so nothing
  changes under *Administration → Plugins → Redmine expert Helpdesk*.
- **`-MailboxEmailList` is additive now.** It used to describe the complete scope; it now
  describes the addresses that must be in the scope, and the ones already there are kept. Pass
  the new `-ReplaceMailboxList` to get the old "exactly this list" behaviour, and
  `-RemoveMailboxEmailList` to revoke access to a mailbox again.
- **A re-run no longer re-grants the Entra Graph permissions.** `Mail.ReadWrite`/`Mail.Send` are
  additive to the RBAC scope, and step 5 of the setup removes them on purpose; granting them
  again while adding a mailbox would silently give the app access to every mailbox in the tenant.
  They are now only granted when the run created the app registration itself, or when the new
  `-EnsureEntraGraphPermissions` asks for it explicitly. For the same reason a re-run creates no
  second client secret unless `-NewClientSecret` is given.
- **Further additions to the script:** `-WhatIf` previews a scope change (old filter, new filter,
  added and removed addresses) without writing; `-TestMailbox` takes several addresses and
  defaults to the ones the run just added; the authorization test retries, because Exchange
  Online needs a moment to replicate a scope change and an immediate `InScope: False` is not yet
  a failure; `-RbacScopeName` is a parameter like it already was in `delete-app-registration.ps1`;
  and `-SelfTest` runs the scope-filter assertions offline, without connecting to a tenant.

  The script grants access to mailboxes, it does not create them — the mailboxes still have to
  exist in the tenant.

- **The setup scripts find their resources by a marker, not by name.** Display names were the only
  handle on an installation, so a setup created by hand under a different name than the script's
  default was not found at all — and the script would then build a second, parallel app
  registration and scope instead of extending the first, silently. `setup-azure-app.ps1` now tags
  the app registration (`Tags` contains `RedmineExpertHelpdesk`, configurable via `-ResourceTag`)
  and looks it up by that tag; the service principal is resolved from the AppId; and the management
  scope to extend is read off the app's existing role assignments, so a differently named scope is
  extended rather than duplicated. Installations predating the tag are stamped on the next run, so
  it heals itself. `-AppDisplayName` and `-RbacScopeName` are therefore only needed for the initial
  setup or to disambiguate, and `delete-app-registration.ps1` finds its target the same way. Several
  installations in one tenant are kept apart by `-Environment` (see below).
- **`-Environment` sets up a dev installation alongside the live one.** A dev stack needs its own
  app registration so that its plugin instance cannot reach the live helpdesk mailboxes, and
  keeping the two apart previously meant passing a matching display name and scope name on every
  single run. `-Environment DEV` now derives all three identities at once — tag
  `RedmineExpertHelpdesk:DEV`, app `redmine-expert-helpdesk-dev`, scope
  `Redmine-expert-Helpdesk-Mailboxes-DEV` — so nothing collides and a dev run is just
  `-Environment DEV`. The label is free-form (`TEST`, `STAGING`, …) and case-insensitive;
  `delete-app-registration.ps1` takes it too, so tearing down only the dev side is
  `-Environment DEV`. The default `LIVE` reproduces exactly the names used until now, which is
  locked down by a self-test so existing installations keep being found. Every installation also
  carries the plain `RedmineExpertHelpdesk` tag, which lists all of them in a tenant regardless of
  environment.

### Fixed

- **Images already attached to the ticket never reached the customer.** Only images an agent had
  just pasted or dropped into the form were turned into inline mail parts; anything already stored
  on the ticket was left as `<img src="image001.png">`, a relative path that means nothing in a
  mail client, so the customer received an empty box. This was invisible while the only way to get
  an image into a reply was to paste it, and became obvious the moment quoting made it easy to
  reference the pictures of the original mail. The candidate set now covers the ticket's own image
  attachments as well; a freshly pasted image still wins over an older one of the same name, and
  attachments whose filename does not actually occur in the body are still left out of the mail.
  The resolution moved into `RedmineExpertHelpdesk::ReplyImages`, the outgoing counterpart of
  `InlineImages`, so it is covered by tests instead of living privately in the reply controller.

- **`-WhatIf` did not stop the Entra ID writes.** It was documented as a dry run and guarded the
  Exchange Online calls, but the Microsoft Graph ones ran regardless — so
  `-RemoveEntraGraphPermissions -WhatIf` really removed the permissions, `-NewClientSecret -WhatIf`
  really minted a secret nobody wrote down, and `-EnsureEntraGraphPermissions -WhatIf` really
  re-granted tenant-wide mail access. Every write is now guarded explicitly rather than trusting the
  Graph SDK to honour the preference, and the remaining creates are unreachable under `-WhatIf`
  because the run stops earlier.
- **Values were interpolated into Exchange Online recipient filters without escaping apostrophes.**
  A group DN (`O'Brien`) or an address (`o'brien@example.com`) containing one would have broken the
  scope filter or silently changed which mailboxes it matched. All four scope options escape now,
  reading an address list back understands the escaped form, and escaping is idempotent so a re-run
  cannot add another layer of quotes. The same rule already applied to the Graph `$filter`.
- **`delete-app-registration.ps1` could describe the wrong app in its deletion prompts.** Having
  found an app by tag, it still named the `-AppDisplayName` parameter in the confirmation and used it
  to look up the soft-deleted copy and the Exchange service principal — so for an installation
  carrying a different name, the prompt described one object while another was deleted, and the
  follow-up steps found nothing. It now works from the app it actually found (AppId for the Exchange
  object, real display names elsewhere), and refuses to proceed when several apps share the tag
  unless `-AppDisplayName` or `-Force` says which is meant.
- **The authorization test reported success for a mailbox that was not in scope.** Exchange Online
  returns `InScope` as the string `"False"`, and every non-empty string is truthy in PowerShell, so
  the check inverted itself: it announced "All tested mailboxes are in scope" for a mailbox the app
  could not reach. This gates `-RemoveEntraGraphPermissions`, so acting on it would have removed the
  tenant-wide permissions while the RBAC scope did not actually cover the mailbox — leaving the
  mailbox unreachable. The value is now parsed explicitly and anything unrecognised counts as not in
  scope, and the result set is counted rather than tested for truthiness.
- **The same role was assigned to a scope again on every run.** The check for an existing assignment
  compared `RoleAssigneeName`, a display name that need not equal the app registration's; where it
  differed the check matched nothing and each run added another assignment. Assignments are now
  resolved via `-RoleAssignee`, and duplicates left by earlier runs are reported with the command to
  remove them.
- **Supplying a scope option's parameter without also naming the option was silently ignored.**
  `-MailboxCustomAttributeValue "…"` left `-MailboxScopeOption` at its `EmailList` default, so the
  parameter did nothing and the run aborted asking for `-MailboxEmailList` — a parameter of a
  different option than the one plainly intended. The option is now taken from whichever mailbox
  parameter was supplied; supplying parameters of two options, or one that contradicts an explicit
  `-MailboxScopeOption`, is an error rather than a silent choice. The `EmailList` message also lists
  the other options' parameters now, and the `-TestMailbox` message says which scope it verifies.
- **An apostrophe in `-AppDisplayName` broke the app registration lookup** in both scripts. Single
  quotes delimit strings in an OData filter and have to be doubled to be escaped; unescaped, such a
  name either errored out or silently queried something else — which in `setup-azure-app.ps1` would
  have meant creating a duplicate app registration, and in `delete-app-registration.ps1` not finding
  the app to remove.

### Fixed

- **A failing Microsoft Graph call now says what Graph actually reported.** The message ended at the
  HTTP status, so a 403 could not be told apart from another 403 — `ErrorAccessDenied` (the Exchange
  RBAC scope does not cover this mailbox) and `MailboxNotEnabledForRESTAPI` (the mailbox is inactive,
  soft-deleted or hosted on-premises) look identical that way and need opposite fixes. Graph puts the
  reason in the response body, which the exception already carried but never showed; the code and
  message are now part of it. Unparsable, empty or HTML bodies add nothing rather than raising.

## [0.2.4] - 2026-08-07

### Fixed

- **The AI statistics tab no longer shows up when AI is switched off.** The tab appeared on every
  helpdesk project for anyone holding the global *View AI usage statistics* permission — even with
  both the AI features and the knowledge base disabled, in which case it only ever led to an empty
  page. It is now shown when at least one of the two is enabled (the page reports both AI summary
  and knowledge-base requests, so either one alone makes it meaningful), and the page itself
  answers 403 while both are off instead of being reachable by typing the URL.

- **Duplicate DOM ids on every checkbox in the plugin settings and the mailbox form.** Each
  checkbox is preceded by a hidden field carrying its unchecked value, and Rails derived the same
  id for both from the shared field name — so `getElementById` returned the invisible hidden field
  instead of the checkbox. The hidden companions are id-less now (12 checkboxes across
  *Administration → Plugins → Redmine expert Helpdesk* and the mailbox form). Form submission was
  never affected, which is why this went unnoticed.

### Changed

- **One place decides whether the AI features are on.** The `ai_enabled` / `kb_enabled` check was
  copied into eight controllers, jobs, patches, views and rake tasks, and the AI statistics tab was
  missing it entirely — which is what caused the bug above. All of them now call the new
  `RedmineExpertHelpdesk::AiFeatures` predicates. No behaviour change beyond the fix.

## [0.2.3] - 2026-08-06

### Added

- **Tickets awaiting a response are now visible at a glance.** When a customer replied by mail —
  or a reply reopened a closed ticket — nothing marked the ticket as needing attention, so agents
  had to fall back on filtering by SLA status. A ticket is now flagged **Awaiting response** the
  moment an inbound reply arrives on an existing ticket, and the flag clears as soon as an agent
  posts a public note or closes the ticket. Four surfaces show it: a sortable **Awaiting response**
  column plus filter in the ticket list, a highlighted row, a counter in the ticket-list sidebar,
  and a *Helpdesk: awaiting response* block for My Page. Private notes deliberately do not clear
  the flag — an internal remark is not an answer to the customer. Turn the whole thing off under
  *Administration → Plugins → Redmine expert Helpdesk*.

- **Short mails no longer cost an AI call.** A two-line "please call me back" summarizes to
  itself, yet every ingested mail went to the provider. The new central setting **Min. input
  characters** (*Administration → Plugins → Redmine expert Helpdesk*, default 200) sets the
  threshold: below it, `HelpdeskAiSummaryJob` skips the provider (and the knowledge-base
  retrieval) and posts a private note stating that the summary was skipped and why. The note
  is recorded like any other AI note, so it keeps its 🤖 journal badge (0 tokens) and the
  saved call shows up in the usage statistics. Whitespace is normalized before measuring, so quoted-printable
  line noise does not inflate the length; mails with images always go to the AI, and `0`
  disables the check.
- **AI diagnostics have their own log level.** The new `RedmineExpertHelpdesk::AiLogger`
  (counterpart of `MailLogger`) writes the measured input length and the skip decision as
  `[helpdesk][ai] length issue=#… chars=… min=… images=… decision=skip|summarize`, at the
  severity set by **Log level for AI diagnostics** (*Logging*, default `debug`, `off` to
  silence). Rails runs its logger at `:info` in production, which would swallow a `debug` line
  and make the setting look broken, so a line below the logger's threshold is raised to that
  threshold and carries its own severity in the prefix instead. Without the line the threshold
  could only be tuned by guessing what a given mail measured.

### Fixed

- **Auto-reopening a ticket now shows up in its history.** `MailProcessor` set the reopen status
  with `save(validate: false)` and without a journal, so the status jumped from closed to open with
  no trace in the ticket history or the activity feed. The status change is now recorded as a
  detail on the journal the inbound reply already creates — one history entry instead of two, and
  no additional notification mail.

- **Graph was offered as the send path for IMAP mailboxes it cannot serve.** Sending an IMAP
  mailbox's mail through the central Graph registration is legitimate for "Microsoft 365 over IMAP"
  (and the only working path in tenants that disable SMTP AUTH), but the rule that decided it read
  the mailbox's own `oauth_preset` **column** — which is not in effect when credentials come from the
  plugin settings, the default. A mailbox on global credentials was therefore judged by a value
  nobody was using: blank (the REST API never backfills it) refused Graph for a genuine Microsoft
  mailbox, a stale `microsoft` allowed it on an install whose global template is Google. On top of
  that, nothing checked whether a central app registration existed at all, so on a pure IMAP install
  `graph` could be selected and saved and then failed at send time. `HelpdeskMailbox#microsoft_hosted?`
  now asks `MailboxCredentials.preset_for` for the **effective** preset, and the new
  `#graph_transport_available?` additionally requires configured central credentials (a Graph mailbox
  stays exempt — its own backend is Graph either way, and requiring credentials there would make it
  unsavable while the Azure app is still being set up). The mailbox form applies the same rule, so
  the option no longer appears where it cannot work.

### Changed

- **The send path moved next to the mail provider in the mailbox form.** "Send via" sat in the
  *Reply templates* section, between header, footer and signature preview — a transport choice
  filed under text snippets, and one that governs replies, initial mails and the autoresponder
  alike, not just replies. It now sits directly under *Provider* at the top of the form, where
  "how mail comes in" and "how mail goes out" are read together. No stored value or field name
  changed (`reply_transport`), so nothing needs re-configuring.

### Added

- **Every outgoing mail is logged with the transport it took.** Outgoing mail leaves the plugin
  through three transports (Graph `sendMail`, the mailbox's own SMTP server, Redmine's global
  ActionMailer SMTP) from four places (agent reply, initial mail, autoresponder, SLA breach
  notification) — when a customer reported a missing mail, nothing in the log said *which way* it
  had been sent. All send sites now funnel through `RedmineExpertHelpdesk::MailLogger`, which
  writes one line per mail containing the route (including SMTP host/port), mailbox, project,
  issue, recipients, message id and subject. Failed sends are logged at **error** level with the
  exception and re-raised, so existing error handling is unchanged. The severity of the success
  line is configurable under *Administration → Plugins → Redmine expert Helpdesk → Logging*
  (`mail_log_level`, default `info`; `debug` keeps it out of a production log).

## [0.2.2] - 2026-08-04

### Added

- **Mailboxes in the REST API.** The mail backend gained a large configuration surface with the
  generic IMAP/SMTP support (provider choice, IMAP/SMTP hosts, OAuth2 grants and presets, sent
  folder), but none of it was reachable from the API — mailboxes were UI-only, and the embedded
  mailbox reference on a ticket did not even say which backend the mail had arrived through.
  There is now a full CRUD resource: `GET`/`POST /projects/:id/helpdesk/mailboxes` and
  `GET`/`PUT`/`DELETE /helpdesk/mailboxes/:id`, plus
  `POST /helpdesk/mailboxes/:id/test_connection` to probe the stored configuration and list its
  folders. Reading requires `manage_helpdesk` just like writing, because the configuration
  exposes hosts, usernames and OAuth client/tenant ids. **Secrets are write-only**:
  `mail_password`, `oauth_client_secret` and `oauth_sa_key` can be set but are never returned —
  responses carry `mail_password_set`-style booleans instead — and sending `"-"` clears a stored
  secret, matching the UI's masked-field behaviour. The interactive OAuth consent stays in the
  UI; `oauth_connected` tells an API client when it is still outstanding. The embedded mailbox
  reference on tickets and messages now carries `provider`. See `API.md`.
- **AI and knowledge-base settings in the project settings API.** `GET`/`PUT
  /projects/:id/helpdesk/settings` silently omitted every `ai_*` and `kb_*` field, so the AI
  summary and RAG knowledge base could only be configured through the UI. Both are now read and
  written like the SLA and phishing settings.
- **`docs/redmine_org/` — maintained copy-paste sources for the redmine.org plugin directory.**
  The listing at <https://www.redmine.org/plugins/redmine_expert_helpdesk> renders Textile, not
  Markdown, so the description had to be hand-converted on every update and had silently gone
  stale: it still advertised "only Microsoft O365 is supported" after 0.2.0 shipped the generic
  IMAP/SMTP backend. `description.textile`, `installation.textile` (the directory keeps those in separate
  fields) and `releases/<version>.textile` now hold the current text, ready to paste unedited. Keeping them
  current is part of cutting a release (documented in `CLAUDE.md` and
  `.github/copilot-instructions.md`); `docs/` is excluded from the release archives, so none of it
  ships to users.

### Fixed

- **Both READMEs had no table of contents.** They run past 1150 lines with around 20 top-level
  sections, so finding out whether the plugin documents, say, the knowledge base or the release
  process meant scrolling the whole file. Each now opens with a contents list in document order,
  the three mail-provider recipes nested under *Mail providers*.
- **`README.de.md` had drifted from the English structure**, which the language policy asks us to
  keep in sync. The AI-summary and knowledge-base sections sat near the end instead of after the
  REST API; the CI description was a subsection of *Tests ausführen* where English gives it its
  own *Tests* section; and *Assigning a contact to an existing ticket* was missing from the German
  file altogether. Section order and subsection counts now match one-for-one.
- **The redmine.org sources did not mention the REST API.** `description.textile` listed every
  other feature but left the API to a bare link at the bottom, and `installation.textile`
  documented only the two key-secured cron endpoints — so nothing told a reader that the REST
  web service has to be enabled in *Administration → Settings → API*, or that mailbox endpoints
  need `manage_helpdesk` to read. Both now cover it.
- **The README still introduced the plugin as Microsoft-365-only.** Its opening sentence —
  "Email-to-ticket plugin for Redmine with Microsoft 365 integration via the Microsoft Graph API"
  — predated the generic IMAP/SMTP backend, so the one paragraph most readers see contradicted
  the feature list right below it. This is the same silent drift that had left
  `docs/redmine_org/description.textile` advertising "only Microsoft O365 is supported" after
  0.2.0 shipped. Also corrected the *Customer replies* bullet, which described the Graph
  `sendMail` path as the only way a reply leaves the system, and noted in *Prerequisites* that
  `rake db:create RAILS_ENV=test` cannot work alongside the RedmineUP plugins (it boots Rails,
  and `redmine_contacts` calls `table_exists?` against the database that does not exist yet).
- **Phishing detection crashed on Ruby 4.0 (Redmine 7 images).** `PhishingScanner` used `CGI.parse`
  to pull the wrapped target out of Microsoft SafeLinks and other redirect links, and Ruby 4.0
  removed that method — every link with a query string raised `NoMethodError: undefined method
  'parse' for class CGI`, so SafeLinks were no longer decoded and redirect links were never
  flagged. Query strings are now parsed with `URI.decode_www_form_component` behind a small
  `query_pairs` helper. Deliberately not `URI.decode_www_form`: it raises on a segment without
  `=` and then discards the whole query string along with the valid pairs, whereas `CGI.parse`
  was tolerant — and the redirect links this code exists to unwrap are rarely well-formed.

## [0.2.1] - 2026-08-04

### Changed

- **The folder fields on the mailbox form are real comboboxes now.** All five (source, processed,
  skipped, failed, sent) were `<input list="…">` bound to a shared `<datalist>`. Browsers draw that
  popup exactly like their own autofill history — no dropdown affordance, no way to style it, and
  prefix-only matching in several of them — so a folder actually read from the mailbox was
  indistinguishable from a value typed there once before. Each field now has a `▾` toggle that
  opens the full list, filters by substring as you type (so `arbeit` finds `Verarbeitet`), and
  supports arrow keys, Enter, Escape and mouse selection. Free text is still valid: a folder that
  does not exist yet is offered as `+ "…" anlegen` and is still created on submit, so the existing
  create-on-save flow is untouched. Vanilla JS, no new dependency
  (`assets/stylesheets/helpdesk_mailbox_form.css`).

## [0.2.0] - 2026-08-04

### Added

- **GitHub issue templates.** Bug reports and feature requests are now filed through YAML issue
  forms in `.github/ISSUE_TEMPLATE/`, so the details that were previously missing from most
  reports — plugin version, the Administration → Information table, and the affected area — are
  required up front. Free-form issues are disabled; `config.yml` points at the README and `API.md`
  instead.
- **Generic IMAP/SMTP mailboxes with modern authentication.** Until now the plugin could only
  ingest mail from Microsoft 365 via the Graph API — Google Workspace, Exchange on-premises,
  self-hosted Dovecot/Zimbra and ordinary hosters were out of reach. A mailbox now selects its
  backend with the new `provider` column (`graph` — unchanged default — or `imap`). Incoming mail
  arrives over IMAP (`lib/redmine_expert_helpdesk/imap_client.rb`), outgoing mail leaves over the
  mailbox's own SMTP server (`smtp_sender.rb`), and both are wrapped by `imap_provider.rb`.
  Migrations `034` and `035`.
- **OAuth2 (XOAUTH2) as the default authentication, with three grants.** `client_credentials`
  (app-only; Microsoft IMAP needs `IMAP.AccessAsApp` / `SMTP.SendAsApp` granted in the tenant),
  `authorization_code` (one interactive consent, refresh token stored encrypted — for Gmail and
  arbitrary identity providers) and `jwt_bearer` (Google service account with domain-wide
  delegation, the assertion signed with `OpenSSL::PKey::RSA` so no `jwt`/`googleauth` gem is
  needed). Implemented in `oauth_token_provider.rb`; the shared SASL string lives in `xoauth2.rb`.
  Username/password over TLS remains available as a secondary `auth_method` for servers without
  OAuth2. **No new gems** — `net/imap` and `net/smtp` already ship as runtime dependencies of the
  `mail` gem Redmine bundles.
- **OAuth consent flow.** New `HelpdeskOauthController` with a *single fixed* callback URL
  (`/helpdesk/oauth/callback`), because identity providers only accept exactly registered redirect
  URIs; the mailbox id travels in a signed, ten-minute `state`
  (`Rails.application.message_verifier`) rather than in the path. The mailbox form shows the URL
  read-only next to a Connect/Reconnect button and the connection date.
- **Connection presets** for Microsoft 365, Google Workspace and generic servers
  (`provider_presets.rb`) prefill hosts, ports, endpoints and scopes. They are applied both in the
  form and server-side in `HelpdeskMailbox#apply_preset!`, so API-created mailboxes get them too,
  and they **never overwrite a value that was entered manually**.
- **"Test connection" button** in the mailbox form (`HelpdeskMailboxesController#test_connection`)
  reports the authentication result and lists the folders it can see, for both providers.
- **Encrypted secrets at rest.** Per-mailbox passwords, client secrets, refresh tokens and service
  account keys are stored through `secret_box.rb` (`ActiveSupport::MessageEncryptor` keyed off
  `secret_key_base` — `ActiveRecord::Encryption` is Rails 7+ and this plugin still supports
  Redmine 5.1). Values carry an `enc:v1:` prefix; anything without it is returned unchanged, so
  legacy plaintext stays readable and no data migration is forced. Note that rotating
  `secret_key_base` makes stored secrets unrecoverable — they then have to be re-entered.
- **A copy of outgoing mail is filed in the mailbox's Sent folder.** Graph's `sendMail` does this
  by itself; plain SMTP does not, so an IMAP helpdesk mailbox showed the inbound half of every
  conversation and nothing else. `ImapClient#append_sent` now files the message as read, whichever
  route sent it — including Redmine's global relay, which files nothing anywhere. The folder is
  taken from the server's own RFC 6154 `\Sent` flag, then the new `sent_folder` column, then the
  preset (`Sent Items` / `[Gmail]/Sent Mail` / `Sent`); "Test connection" reports which one it
  resolved. **A failed APPEND is logged and swallowed** — by that point the customer already has
  the mail, and an archiving problem must never look like a send failure.

### Changed

- **`MailProcessor` is now provider-neutral.** It talks to a `MailProvider` instead of `GraphClient`
  and consumes a normalized `MailProvider::MessageMeta` struct instead of reading raw Graph JSON
  keys (`meta['subject']`, `meta.dig('from','emailAddress','address')`, …). A whole fetch cycle runs
  inside one `provider.with_session` block, so IMAP opens a single connection per fetch rather than
  one per message. `GraphProvider` adapts the **unchanged** `GraphClient`; `GraphClient::GraphError`
  now inherits from `MailProvider::ProviderError`, which widens the existing rescues in
  `HelpdeskFetchController` and `HelpdeskRepliesController` without further churn.
- **Reply transport gained a `provider` option** (`REPLY_TRANSPORTS`), the new default for new
  mailboxes: replies go out over whatever the mailbox itself is configured for — Graph, or its own
  SMTP server. The legacy `graph` and `smtp` (Redmine's global ActionMailer settings) values behave
  exactly as before. Wired through `HelpdeskRepliesController` and `InitMailer#send_provider_mime`.
- **Credential precedence is now explicit.** `credentials_source` (`global` | `mailbox`) decides
  where a mailbox reads its credentials from; blank fields are deliberately **not** backfilled from
  the other source, because a half-filled mailbox silently authenticating against the wrong tenant
  is the failure mode that makes two sources of truth unsupportable. `graph` + `global` is
  byte-identical to the previous behaviour. Global defaults for IMAP/SMTP mailboxes were added to
  the plugin settings partial and `init.rb`.
- **The Graph access-token cache key now includes a credential fingerprint.** Rotating the client
  secret used to leave a stale token in the cache for up to an hour.

### Fixed

- **Rotating an OAuth2 client secret did not invalidate the cached access token.** The comment on
  `OauthTokenProvider#cache_key` promised that "changing any credential changes the key", but the
  fingerprint covered only `client_id`, `tenant_id`, `token_url`, `scope` and the grant — none of
  which move when just the secret is rotated. The token issued for the superseded secret therefore
  stayed in use until it expired (up to `expires_in - 120` seconds). The secrets are now part of
  the fingerprint, which is a SHA-256 digest, so nothing sensitive reaches the cache key itself.
  The existing test for this could never have caught it: Redmine's test environment uses a null
  cache store, so the "cached" token was silently discarded and every lookup looked like a fresh
  request.
- **Presets and global connection defaults could never set a port or an encryption mode.**
  `HelpdeskMailbox#apply_preset!` assigns only where `self[attr].blank?`, but migration `034` gave
  `imap_port` / `imap_security` / `smtp_port` / `smtp_security` column defaults (993 / `ssl` /
  587 / `starttls`), and a column default is never blank — so the assignment was skipped every
  time. Only `imap_host` and `smtp_host`, which have no column default, ever worked. The
  precedence rule documented in `apply_preset!` (a named preset outranks the global defaults, the
  `generic` preset yields to them) was therefore dead code for four of its six attributes. It went
  unnoticed because the `microsoft` and `google` presets use 993/587 themselves. Migration `037`
  drops the four defaults and hands the decision back to `apply_preset!`; `ImapClient#port` and
  `SmtpSender#port` already fall back per security mode on an empty column. Stored values are
  untouched.
- **A new IMAP mailbox defaulted to a reply transport its own validation rejects.**
  `reply_transport` defaulted to `graph` (migration `014`, back when Graph was the only backend),
  while `#available_reply_transports` offers `graph` only to `microsoft_hosted?` mailboxes — so a
  plain IMAP mailbox had to have the value overwritten by the form before it could save. Migration
  `037` changes the default to `provider` ("this mailbox's own backend"), which is valid for every
  mailbox; for a Graph mailbox `#outgoing_route` resolves it straight back to `graph`.
- **The autoresponder ignored the mailbox's reply transport.** `MailProcessor#send_autoresponder`
  called `GraphClient#send_mail_mime` unconditionally, so a mailbox configured for SMTP still sent
  its automatic acknowledgements through the Graph API — and an IMAP mailbox could not have sent
  them at all. It now uses the mailbox's provider like every other outgoing path.
- **Hardening: the folder AJAX endpoints trusted an arbitrary `mailbox_address` parameter.**
  `HelpdeskMailboxesController#folders` / `#create_folder` / `#ensure_mailbox_folders` built a
  `GraphClient` straight from that parameter, so anyone with `manage_helpdesk` on any project could
  enumerate or create folders in **any** mailbox the central Azure app registration could reach.
  They now build the provider from the submitted form state scoped to the current project, or from
  the persisted record — whose secrets never travel back to the browser.
- **Boot failure and a dead OAuth controller, both caused by autoloading.** `oauth_token_provider.rb`
  defined `OAuthTokenProvider`, while Zeitwerk's default inflector expects `OauthTokenProvider` from
  that filename — Redmine aborted at startup with a `Zeitwerk::NameError`. Separately, the new
  controller was named `HelpdeskOauthController`, the same name RedmineUP's
  `redmine_contacts_helpdesk` already ships; since all plugins share one autoload path, only their
  class was ever loaded and the mailbox form died with `undefined method 'callback_url'`. Ours is
  now `ExpertHelpdeskOauthController` with `expert_helpdesk_oauth_*` route helpers. The public
  callback path `/helpdesk/oauth/callback` is unchanged, so nothing has to be re-registered with an
  identity provider.

- **Redundant and dead global settings.** The plugin settings offered *two* application
  registrations — the long-standing `tenant_id`/`client_id`/`client_secret` and a second
  `default_oauth_tenant_id`/`_client_id`/`_client_secret` triple — for what is, in the Microsoft
  case, the same Entra app, with a precedence rule nothing on screen explained. The second triple
  is gone; there is now exactly one central registration, shared by Graph and OAuth2 IMAP/SMTP.
  Conversely `default_imap_host`/`_port`/`_security` and `default_smtp_host`/`_port`/`_security`
  were stored but read by nothing at all — they now serve as the fallback the "Other / self-hosted"
  preset uses, so an operator with one mail server can configure it once instead of on every
  mailbox. A named preset (Microsoft, Google) still wins, and an explicit value on the mailbox
  wins over both.
- **"Netzwerkfehler" instead of a folder list on every saved mailbox.** The hardened folder
  endpoint sends the whole form via `new FormData(form)`, which on an edit page also picks up
  Rails' hidden `_method=put` field. Rails honoured it, turned the POST into a PUT against the
  member route and ran `#update` with `id="folders"` — a 404 whose HTML body then broke the
  JSON parser, so the form reported a network error. The field is now stripped from the payload,
  and a non-JSON response reports its actual HTTP status instead of a blanket "Netzwerkfehler".
  Affected "Ordner laden", "Ordner anlegen" and "Verbindung testen" on existing mailboxes; new
  mailboxes were fine, since their form carries no `_method`.

- **Password login for simple IMAP/SMTP servers now negotiates its mechanism.** Both protocols
  pinned exactly one: IMAP always sent the `LOGIN` command, SMTP always asked for `AUTH LOGIN`.
  A server that advertises `LOGINDISABLED` (RFC 3501 requires it on unprotected connections, and
  Dovecot sets it) or that offers only `PLAIN` or `CRAM-MD5` therefore rejected perfectly correct
  credentials with what looked like an authentication failure. `ImapClient` now falls back to
  `AUTHENTICATE PLAIN`/`LOGIN` when the plain command is refused, and `SmtpSender` picks the first
  of `PLAIN`, `LOGIN`, `CRAM-MD5` the server actually advertises. If none is usable the error says
  so and points at the encryption setting, instead of claiming bad credentials.
- **The IMAP capability list is re-read after logging in.** It was cached from the pre-auth
  response, and `MOVE` and `UIDPLUS` are commonly advertised only once authenticated — so the
  client could take the destructive plain-`EXPUNGE` path against a server that supports neither.

- **The autoresponder ignored the `smtp` reply transport too.** The previous fix moved it off its
  hard-coded Graph call onto the mailbox's provider, which is right for the `provider` and `graph`
  transports but still bypassed *SMTP (Redmine default)* — a mailbox set to send through Redmine's
  own ActionMailer configuration had its automatic acknowledgements go out through the Graph API
  or its own SMTP server instead. `MailProcessor#deliver_autoresponder` now follows the same
  three-way rule as replies and initial mails, and `graph` correctly means the central
  registration even when the mail arrived over IMAP.

- **An IMAP mailbox could be configured to send through Microsoft Graph.** The transport select
  offered all three values to every mailbox, so a Gmail or Dovecot mailbox could be pointed at
  `POST /users/{address}/sendMail` against the central Azure registration — a 404 discovered at
  send time, with the customer's reply lost. `graph` is now offered and accepted only for a
  mailbox Microsoft actually hosts: a `graph` mailbox, or an `imap` mailbox on the Microsoft
  preset (the legitimate "Microsoft 365 over IMAP" setup). The form hides the option and
  `HelpdeskMailbox` validates the same rule, so the API cannot store it either.
- **Every outgoing path decided for itself which provider sends.** The replies controller,
  `InitMailer` and `MailProcessor` each carried their own copy of that branch, and each was wrong
  at least once — most recently the autoresponder. There is now one
  `MailProvider.outgoing_for(mailbox)`, and `effective_reply_transport` is renamed to
  `outgoing_route`, since it governs replies, initial mails and the autoresponder alike rather
  than replies only.

### Changed (configuration UI)

- **The settings page now shows only the fields the selected provider type actually needs.** The
  preset select comes first and governs the rest: the tenant ID appears for Microsoft only, the
  authorize/token URLs, scope and IMAP/SMTP hosts for "Other / self-hosted" only, the callback URL
  only for the one-time-consent flow, and the Azure hints only for Microsoft. The API keys for the
  cron endpoints moved into their own section, since they have nothing to do with mail credentials.
- **The mailbox form hides its own credential fields when the mailbox is set to use the plugin
  settings.** Those fields are ignored entirely in that mode, and leaving them on screen displayed
  a second set of values that had no effect. The same preset-driven rules as above apply to the
  tenant ID and the URL/scope trio. The "Connect" button stays visible either way — the refresh
  token belongs to the mailbox, not to the application registration.

- **"Test connection" probes the route the mailbox actually sends over** instead of always
  probing SMTP: SMTP for its own server, Graph for the Graph route, and nothing for the Redmine
  relay, whose health is Redmine's own business.

### Migration

- `036_add_sent_folder_to_helpdesk_mailboxes.rb` — `sent_folder`. Blank means "ask the server",
  so no configuration is required.
- `034_add_provider_to_helpdesk_mailboxes.rb` — `provider`, `credentials_source`, `imap_host`,
  `imap_port`, `imap_security`, `imap_username`, `imap_verify_ssl`, `imap_unseen_only`,
  `imap_timeout`, `smtp_host`, `smtp_port`, `smtp_security`, `smtp_username`, `smtp_verify_ssl`,
  `auth_method`, `mail_password_enc`.
- `035_add_oauth_tokens_to_helpdesk_mailboxes.rb` — `oauth_preset`, `oauth_grant`,
  `oauth_tenant_id`, `oauth_client_id`, `oauth_client_secret_enc`, `oauth_authorize_url`,
  `oauth_token_url`, `oauth_scope`, `oauth_refresh_token_enc`, `oauth_token_expires_at`,
  `oauth_connected_at`, `oauth_sa_email`, `oauth_sa_key_enc`.
- Both are idempotent (`unless column_exists?`). Existing mailboxes default to `provider = 'graph'`
  and `credentials_source = 'global'`, so **no configuration change is required** for current
  installations.

### Notes on IMAP behaviour

- UIDs are used throughout (`UID SEARCH`/`FETCH`/`STORE`/`MOVE`); sequence numbers shift under
  concurrent mailbox activity.
- Fetches use `BODY.PEEK[...]`, never `BODY[...]`, which would silently set `\Seen`.
- Folder names are stored as human-readable UTF-8 with `/` and translated to modified UTF-7 plus
  the server's own hierarchy delimiter on the wire — German folder names such as
  `Gelöschte Elemente` depend on this.
- Moving uses `MOVE` (RFC 6851) when advertised, otherwise `COPY` + `\Deleted` + `UID EXPUNGE`
  (UIDPLUS). Servers offering neither fall back to a plain `EXPUNGE`, which also removes **other**
  messages already flagged `\Deleted` in the source folder; this is logged as a warning and stated
  in the UI.

## [Unreleased] 2026-07-24 (85)

### Added
- **Documentation: "Flow per mailbox fetch" brought back in sync with `MailProcessor`.** The
  diagram had drifted and was missing the auto-reply filter, the phishing scan
  (quarantine vs. neutralize), the MIME preprocessing stage (thread-header stripping for the
  reopen-age limit, `Auto-Submitted` stripping on NDRs, `In-Reply-To`/`References` injection),
  ticket reopening on replies, the `HelpdeskTicketInfo` link and the async AI-summary enqueue. It
  also showed a single "target folder" where the code actually uses three
  (`processed_folder` / `skipped_folder` / `failed_folder`, with fallbacks). Adds notes on target
  folders and per-message failure isolation. Mirrored in `README.de.md`.
- **`LICENSE` file (GPL-2.0-or-later)** — the plugin is now explicitly licensed under the GNU
  General Public License v2 or later, matching Redmine itself. Adds a copyright/license header to
  `init.rb` and a **License** plus **Third-party components** section to `README.md` /
  `README.de.md` (documenting the bundled MIT-licensed Chart.js 4.4.6 and
  chartjs-plugin-datalabels 2.2.0, both served locally — no CDN request at runtime).
- **AI usage statistics** dashboard: a per-project **"AI statistics"** tab (mirroring the SLA
  dashboard — time-frame selector, at-a-glance totals, Chart.js visualisations) covering request
  volume, token usage, request-type/provider-model breakdown, success/failure, latency and busiest
  times. Backed by a new unified **AI request log** (`helpdesk_ai_requests`, migration 033) that
  records **every** AI call — summaries, KB extraction, embeddings and RAG retrieval — including
  failures (previously only logged) and embedding-token usage (previously discarded). Access is
  gated by a new **global** permission `view_helpdesk_ai_statistics` (grant it to a role, e.g.
  "ai-admin", to see the tab on all helpdesk projects). Tokens only — no cost/pricing yet.
- **Administration menu** entry ("expert Helpdesk", with a headset icon) that links directly to
  the plugin settings, so the configuration is reachable in one click from the Administration
  sidebar and the Administration index — instead of going via *Plugins → Configure*. The icon is
  version-aware: a plugin SVG-sprite icon on Redmine 6/7, the legacy `icon-*` CSS icon on Redmine 5
  (`init.rb`, `assets/images/icons.svg`).

### Fixed
- Issue list view: the JavaScript-injected **"Neues Helpdesk-Ticket"** button (next to "Neues Ticket")
  was rendered mangled under Redmine 7 — it still used the old `icon icon-*` CSS class, which Redmine 7
  removed, so no icon was supplied. Like the other JS-generated buttons, it now prepends the SVG sprite
  icon via `window.hdSpriteIcon('email')` (falling back to a plain label when unavailable)
  (`lib/redmine_expert_helpdesk/hooks.rb`).

### Changed
- **Documentation examples now use neutral placeholders**: the Microsoft Graph / Exchange setup
  snippets in `README.md`, `README.de.md` and `scripts/setup-azure-app.ps1` use
  `helpdesk.example.com` / `@example.com` throughout, and the development-workflow section of
  `CLAUDE.md` refers to the repository root relatively instead of by absolute path. This makes the
  examples copy-pasteable for any installation — `-MailboxDomainSuffix` / `-MailboxEmailList` are
  per-installation parameters and always had to be supplied. No functional change.
- **Screenshots in both READMEs**: `README.md` and `README.de.md` now open with a short gallery of
  the main screens (SLA statistics, AI statistics, customer list, ticket view) and carry inline
  screenshots in the customer, AI-summary and knowledge-base sections, so the plugin can be
  evaluated without installing it first. Images live in `docs/screenshots/{en,de}/` and are
  **excluded from the release archives** (`--exclude='docs'` in `.github/workflows/release.yml`),
  so the installable package does not grow.
- **New maintenance scripts** `scripts/seed_screenshot_demo.rb` and
  `scripts/teardown_screenshot_demo.rb` build and remove the synthetic demo project the
  screenshots are taken from (contacts, tickets with a realistic SLA mix, AI request log,
  knowledge-base entries). Both are scoped to a single project, write no global settings and are
  excluded from the release archives along with the rest of `scripts/`.
