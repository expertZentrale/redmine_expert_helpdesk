# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A **Redmine plugin** (`redmine_expert_helpdesk`) that turns Microsoft 365 **or IMAP** mailboxes
into a helpdesk: incoming mail becomes tickets (or journal replies), agents reply to
customers from the ticket page, and contacts/SLA/phishing detection layer on top. Requires
Redmine 5.0+.

This plugin is developed **inside the parent `redmine-expert` deployment repo** (two levels
up, `../../`), which packages plugins, themes and Docker/Kubernetes config. **This repo is
NOT a Redmine checkout** — there is no Gemfile, `rake`, or `config/database.yml` at
`../../`. Base Redmine is supplied by a Docker image; the app only exists inside the running
container (`/usr/src/redmine`), so host-level `bundle exec rake` does not work.

**Language policy:** **code comments are English** (write new comments in English; the surrounding
codebase still has legacy German comments — leave them unless you're already editing that code).
**i18n covers eight languages** (`config/locales/{en,de,es,fr,it,pl,pt,pt-BR}.yml`): `en.yml` is the
source, and every new or changed key goes into all eight files in the same change, in the same
order, with the same `%{…}` placeholders and `{{macro}}` names (`test/unit/locale_files_test.rb`
enforces it). Write en and de, then translate the rest from en using the terms Redmine core uses in
that language. No user-visible literal in views, JS or raised errors: everything goes through `l()`
/ `I18n.t`. The production UI is German.
Docs are **English-first with a German mirror kept in sync**: `README.md` (EN) / `README.de.md` (DE),
and `CHANGELOG.md` (EN, authoritative — release notes are generated from it) / `CHANGELOG.de.md` (DE).
Keep each EN/DE pair in sync for user-facing changes. **`EMAIL_FLOW.md` / `EMAIL_FLOW.de.md`** hold
the Mermaid diagrams of every mail flow and the settings that steer them — any change to the
incoming pipeline, reply matching, outgoing routes or a setting that affects them must update both
(diagram *and* settings table), using the exact UI labels from `config/locales/{en,de}.yml`.

## Development workflow (Docker)

Run everything from the **parent repo root** (`../../`, i.e. the `redmine-expert` checkout).

```bash
# Start / rebuild the local stack (MariaDB + Redmine + phpMyAdmin) — Redmine on :3000
docker-compose -f docker-compose.yml up --build
```

> **Never use `docker exec` to run commands inside a running container** (hard project
> rule, see parent `README.md`). Claude **may** use `docker-compose` itself to manage the
> stack — e.g. `docker-compose -f docker-compose.yml restart redmine-expert` or
> `... up --build` (rebuild + restart). Code changes, migrations and config updates take
> effect only after a rebuild, because the plugin is **`COPY`'d into the image** (see
> `Dockerfile.dev`), not volume-mounted — a plain `restart` alone does **not** pick up
> edited source or new routes; use `up --build` for that.

- **Migrations run automatically** on container build via `REDMINE_PLUGINS_MIGRATE=1`
  (see `docker-compose.yml`). The manual equivalent (run in the build/container
  context, not on the host) is:
  `bundle exec rake redmine:plugins:migrate NAME=redmine_expert_helpdesk RAILS_ENV=production`.
- A DB dump in `../../redmine_db_dump/` is auto-imported on first MariaDB start.

## Tests

Tests are MiniTest (`ActiveSupport::TestCase`); `test/test_helper.rb` loads Redmine's own
test helper, so they **require a Redmine environment** (the container / a Redmine checkout —
they cannot run standalone in this repo). GitLab CI here handles deployment only, not tests.
Inside a Redmine environment the standard commands are:

```bash
# All plugin tests
bundle exec rake redmine:plugins:test NAME=redmine_expert_helpdesk RAILS_ENV=test

# Single file / single test
bundle exec ruby -Itest plugins/redmine_expert_helpdesk/test/unit/sla_test.rb
bundle exec ruby -Itest plugins/redmine_expert_helpdesk/test/unit/sla_test.rb -n test_reaction_deadline
```

The plugin also ships a rake task for the phishing mirror:
`bundle exec rake redmine_expert_helpdesk:phishtank_sync`.

## Git workflow (feature branches)

`main` is the protected integration branch — **release tags are cut only from merged `main`**, so
do **not** develop features directly on it.

- **Branch per unit of work**, named `type/short-desc` where `type` matches the Conventional-Commit
  style used in the CHANGELOG: `feat/…`, `fix/…`, `chore/…`, `docs/…`, `refactor/…`, `test/…`
  (e.g. `feat/sla-priority-overrides`, `fix/graph-token-refresh`). Branch off the latest `main`.
- **Commit messages** use the same Conventional-Commit prefixes; keep commits focused and include
  the CHANGELOG/README updates the change requires (EN authoritative + DE mirror, per the language
  policy above).
- **Open a PR** into `main`. CI (`ci.yml`, `docker-image.yml`) runs on `main`/PRs and **must pass**
  before merge; describe the change and link it to its CHANGELOG entry.
- **Squash-merge** the PR — one commit per feature keeps `main` history linear. Delete the branch
  after merge.
- **Exception — trivial fixes may commit straight to `main`**: docs/typo/CHANGELOG-only tweaks that
  touch no code and no schema. Anything touching Ruby/JS, migrations, i18n or behavior needs a
  branch + PR.
- **Never rewrite published history** (`main`, or any branch someone else has pulled); rebase only
  your own un-pushed local commits.
- **Credit outside contributors.** When a PR from outside the team adds a feature, a translation
  or a fix, its CHANGELOG entry credits them after the text with
  `Contributed by [@login](https://github.com/login).` (DE: `Beigetragen von …`), followed by
  links to the PR and, if there is one, its issue, so the release notes carry the credit. A merged
  outside PR without an entry gets one in the next release at the latest.
- After a feature merges to `main` and is ready to ship, bump `init.rb` + CHANGELOG and cut the tag
  (see *Releases* below).

## Releases (tag-driven)

GitHub Releases are produced only by pushing a semver tag — never on normal pushes/PRs. The plugin
version is the **single source of truth in `init.rb`** (`version '...'`): bump it and commit
first, then tag the same commit and push:
`git tag -a vX.Y.Z -m 'Release X.Y.Z' && git push origin vX.Y.Z`.
**Annotated (`-a`), not lightweight**: `git describe` — and `git submodule status` in the
parent deployment repo, which uses it — considers annotated tags only, so a lightweight tag
leaves the superproject naming an older release.
`.github/workflows/release.yml` (triggered on `push: tags: v*`) **verifies** that the `init.rb`
version equals the tag (fails on mismatch), builds `redmine_expert_helpdesk-<version>.{zip,tar.gz}`
(top-level `redmine_expert_helpdesk/` dir, dev files excluded) from the tagged tree, and publishes
the release with notes taken from the CHANGELOG entries added since the previous tag. The two
other workflows (`ci.yml`, `docker-image.yml`) run on `main`/PRs only.
A final step asks the plugin website (`expertZentrale/redmine-plugins`) to rebuild via a
`plugin-released` dispatch, using the `SITE_DISPATCH_TOKEN` secret (fine-grained token, Contents
read/write on that repo only); without it the site catches up on its weekly cron, and the step
never fails a release.

**Every release must also update `docs/redmine_org/`** — the copy-paste sources for the listing at
<https://www.redmine.org/plugins/redmine_expert_helpdesk>. That directory renders **Textile**, not
Markdown (`h3.` headings, `*bold*`, `@code@`, `"label":url`), so these files are written in Textile
and are pasted in unedited. Part of the release commit, not an afterthought:

- `docs/redmine_org/releases/<version>.textile` — new file per release. User-facing changes only;
  the CHANGELOG is the source but this is not a copy of it. Add an *Upgrade notes* section when
  migrations run or behaviour changes.
- `docs/redmine_org/description.textile` — what the plugin *is*; update when a release changes
  what it supports (new backends, new requirements, dropped limitations) and bump the Redmine
  versions under *Requirements* when they move. This one drifts silently: 0.1.6 still advertised
  "only Microsoft O365 is supported" after 0.2.0 had shipped generic IMAP/SMTP.
- `docs/redmine_org/installation.textile` — how to install and run it; update when a release
  changes a step (new migration requirement, new permission or setting, changed endpoint, new gem).
  The directory keeps description and installation notes in **separate fields** — keep them split.

`docs/` is excluded from the release archives, so none of it ships to users.

### REST API smoke tests against local dev

The plugin's REST API (see `API.md`) can be exercised live against the local Docker stack —
no container shell needed, just HTTP from the host.

- **Prereqs**: the stack is running (`docker-compose -f docker-compose.yml up --build` from the
  parent repo root) and the REST web service is enabled in *Administration → Settings → API*.
- **Credentials**: read them from `.dev.env` (git-ignored, local-only) — it holds `REDMINE_URL`
  (default `http://localhost:3000`) and `REDMINE_API_KEY`. Do **not** hard-code the key; source
  the file:

  ```bash
  set -a; . ./.dev.env; set +a   # loads REDMINE_URL + REDMINE_API_KEY

  # List helpdesk tickets of a project (JSON)
  curl -sS -H "X-Redmine-API-Key: $REDMINE_API_KEY" \
       "$REDMINE_URL/projects/1/helpdesk/tickets.json"

  # Create a contact (JSON body)
  curl -sS -H "X-Redmine-API-Key: $REDMINE_API_KEY" -H "Content-Type: application/json" \
       -d '{"helpdesk_contact":{"email":"test@example.com","name":"Test"}}' \
       "$REDMINE_URL/projects/1/helpdesk/contacts.json"

  # XML also works — swap the extension
  curl -sS -H "X-Redmine-API-Key: $REDMINE_API_KEY" \
       "$REDMINE_URL/helpdesk/contacts/1.xml"
  ```

- Use a real `project_id` that has the **Helpdesk module enabled** (tickets endpoints 403
  otherwise). The acting user (owner of the key) needs the relevant permissions
  (`view_helpdesk_info`/`manage_helpdesk_contacts` for contacts, `view/add/edit/delete_issues`
  for tickets). See `API.md` for every endpoint, parameter, and expected status.
- This is host-side HTTP smoke testing. The MiniTest **integration** tests
  (`test/integration/helpdesk_api_test.rb`) still run inside the Redmine env via
  `rake redmine:plugins:test` (see above), not against localhost.

## Triggering mail fetch

No built-in scheduler. Fetch runs via the project settings button
(*Helpdesk → Fetch mails now*) or the API-key-secured global endpoint used by cron:
`curl -H "Authorization: Bearer API-KEY" "https://redmine.example.com/helpdesk/fetch_all"`
(`?key=` works too; `valid_api_key?` takes the Bearer header first, for `sla_check` and
`maintenance` as well). The `fetch_all` cycle also queues the phishing-feed sync
(`HelpdeskPhishingFeedsJob`, only when a feed is due). The SLA breach check is **not** part of it:
it has its own cron endpoint, `sla_check`.
**`FetchAll` (`fetch_all.rb`) guards the cron run**, which holds a web thread for its whole
duration (an Exchange outage on 2026-11-12 plus proxy retries took every thread): a cache lock
(one run across pods, `LOCK_TTL` 10 min, deleted only while the run is `RELEASE_MARGIN` inside the
TTL - cache stores have no atomic compare-and-delete; Redmine's tests run a null store,
so lock tests swap in a `MemoryStore`), a `TIME_BUDGET` of 150 s passed to
`MailProcessor#process_all(limit, deadline:)` as a monotonic `FetchAll.clock` value (stub that,
not `Time`), per-run deferral of every mailbox on a service (`FetchAll.service_key`: `graph`,
or `imap:<host>`) after `FAILURES_BEFORE_DEFERRING` (3) consecutive failures (a success resets; one
failure deferred everything in 0.25.0 and starved the mailboxes behind a broken one), and
`FetchAll.in_turn` ordering by the newer of `last_fetched_at` / `last_error_at` (never attempted
first; `record_error` stamps errors raised out of `process_all`, so a failing mailbox moves to the
back). A failure is `MailProvider.service_unavailable?` (timeout/network error anywhere in the
cause chain, or `ProviderError#status` 5xx/429). `MailProcessor` leaves a message that failed that
way unread instead of `move_failed` only before the `MailHandler` hand-off (`@handed_to_mail_handler`);
after it a ticket may exist, so `move_failed` as before (never ingest a mail twice). The deadline is
checked before every message, the first included. Graph JSON calls use `READ_TIMEOUT` 20 s, raw MIME and sending
`TRANSFER_TIMEOUT` 60 s; every Graph connection is built in `GraphClient#http_for` with
`max_retries = 0` (Net::HTTP otherwise repeats a timed-out GET once, so 20 s became 40 s).
**The cache locks** (`FetchAll`, `SlaBreachCheck`, `PhishingFeeds`) span only the processes that
share `Rails.cache`: Redmine's default `FileStore` in `tmp/cache` covers one host, so installs with
several app servers need a shared cache (Redis/Memcached) - documented in the README. A portable
lock table in the database was considered (2026-11-12) and deferred; do not assume Redis or
Kubernetes anywhere else.
**Maintenance mode** (`maintenance.rb`, plugin setting `maintenance_mode`, `GET/POST
/helpdesk/maintenance?key=` with the fetch key) blocks both triggers, and
`MailProcessor#process_all` re-reads the flag from the DB (`fresh: true`) before each message. Every
fetch registers a `HelpdeskFetchRun` (migration 062, host + heartbeat) **before** checking the flag —
that order is what makes `safe_to_stop` trustworthy across pods.

## Architecture

### Plugin bootstrap (`init.rb`)
Registers the plugin, its central settings (Azure tenant/client/secret, fetch API key,
display limits, phishing feeds), the `:helpdesk` project module with its permissions, the
"Kunden" project menu, and the `HelpdeskMessage` activity provider. **Patches are prepended
directly in `init.rb`** (guarded by `unless ...include?`), *not* via `to_prepare` — the
comment there explains why: Redmine runs `init.rb` inside a `to_prepare` callback, so a
nested registration would never fire in production.

### Core: incoming mail (`lib/redmine_expert_helpdesk/`)
- **`mail_provider.rb` / `graph_provider.rb` / `imap_provider.rb`** — the mail backend
  abstraction. `MailProvider.for(mailbox)` picks the backend from `HelpdeskMailbox#provider`
  (`graph` | `imap`) and returns an object with a fixed interface (`list_messages`,
  `message_mime`, `mark_as_read`, `move_message`, folder methods, `send_mail_mime`,
  `test_connection`, `with_session`). `list_messages` returns normalized
  `MailProvider::MessageMeta` structs, so `MailProcessor` never sees provider-specific
  payloads. All provider errors derive from `MailProvider::ProviderError` — including
  `GraphClient::GraphError` — so one rescue covers both backends.
- **`imap_client.rb` / `smtp_sender.rb`** — the IMAP/SMTP backend (stdlib `net/imap`,
  `net/smtp`; no extra gem — they ship with the `mail` gem Redmine bundles). UIDs
  throughout, `BODY.PEEK` only, modified UTF-7 + server delimiter for folder names, `MOVE`
  with a `COPY`+`\Deleted`+`UID EXPUNGE` fallback. `SmtpSender` moves `Bcc` from the header
  into the envelope, which Graph/Exchange would have done for us.
- **`oauth_token_provider.rb` / `xoauth2.rb` / `mailbox_credentials.rb` / `provider_presets.rb`
  / `secret_box.rb`** — OAuth2 for IMAP/SMTP. Three grants (`client_credentials`,
  `authorization_code`, `jwt_bearer` — the last one signs its own assertion with OpenSSL, no
  `jwt` gem). Tokens are cached in `Rails.cache` under a key that fingerprints the
  credentials. `MailboxCredentials` resolves `credentials_source` (`global` | `mailbox`) —
  **one source entirely, never a field-level mix**. `SecretBox` encrypts per-mailbox secrets
  with `ActiveSupport::MessageEncryptor` (not `ActiveRecord::Encryption`, which is Rails 7+
  while we still support Redmine 5.1); values without the `enc:v1:` prefix are legacy
  plaintext and pass through. Note `net/smtp` has **no stable public XOAUTH2 API** across the
  supported Ruby range — `SmtpXoauth2` dispatches over three shapes, see the comments there.
- **`graph_client.rb`** — Microsoft Graph REST client. OAuth2 client-credentials (app-only)
  flow; token cached in the Rails cache. Lists/moves/reads messages, fetches raw MIME,
  sends mail (JSON and full-MIME variants). Needs `Mail.ReadWrite` + `Mail.Send` app permissions.
- **`mail_processor.rb`** — the heart. Per mailbox: load from source folder → black/whitelist
  → ignore rules → hand raw MIME to **Redmine's own `MailHandler`** (which does ticket
  creation, reply matching via `In-Reply-To`/`[#id]`, attachments, user creation) → apply
  new-ticket defaults → link contact → autoresponder → phishing check → attach `.eml` → move
  to target folder. Reply-vs-new-ticket matching is done by `MailHandler`; with the experimental, opt-in plugin
  setting `thread_scope_enabled` (`ThreadScope.enabled?`, default off — off keeps the old global
  matching, every scoped step is gated through `MailProcessor#thread_scope?`) it happens **only within the
  mailbox's project**: `ThreadScope#scrub` (`thread_scope.rb`) runs first and removes every
  thread marker (`[#id]`/`[Project - Tracker #id]` subject tags via `MailHandler::ISSUE_REPLY_SUBJECT_RE`,
  Redmine and helpdesk Message-IDs in `In-Reply-To`/`References`) that points at a ticket of another
  project, subprojects included — `MailHandler` would follow it anywhere, and with
  `:no_permission_check` any sender could write into any ticket. Every later step that looks up the
  referenced ticket (`find_referenced_issue`, reopen age, `ensure_thread_reference`) is scoped to the
  project as well, so none can reintroduce a foreign one. "Own project" is `ThreadScope#local?`: the
  ticket's project, or a ticket opened through one of the project's mailboxes and moved away since
  (`opened_here?`: the first incoming `HelpdeskMessage`, without journal, stored within minutes of the
  ticket — **not** `HelpdeskTicketInfo#helpdesk_mailbox`, which `link!` also fills on replies).
  `received_in_project?` matches the receiving mailbox's project as well as the ticket's. The removed tickets and the tickets other
  projects made from the same Message-ID are related (`relate_across_projects`, respects
  `Setting.cross_project_issue_relations`); `HelpdeskMessage.received_in_project?` skips a mail the
  project already has. **Message-IDs are stored in both spellings** (incoming bare, outgoing
  through the mailbox `<id>`, replies over Redmine's SMTP bare, autoresponder/info request NULL) —
  always query through `HelpdeskMessage.message_id_variants`, and emit
  `HelpdeskMessage.bare_message_id`. The REST lookup `GET /helpdesk/messages?message_id=`
  (`HelpdeskMessagesApiController`) is global (Issue.visible + helpdesk module, optional
  `project_id`), requires `message_id` (at most `MAX_IDS` 50) and never lists the whole log.
  Returns a `Result` struct.
- **`handover.rb`** — experimental hand-over to another project instead of a mail. Active only when
  the central `handover_enabled` **and** `HelpdeskProjectSetting#handover_enabled` of *both* projects
  are on (migration 067). `HelpdeskRepliesController#create` splits participating helpdesk
  addresses out of To/Cc/Bcc (`Handover.split`, same parser as the recipient pill), requires
  `handover_mode` (`note`|`history`, nothing preselected in the form), creates the target tickets
  **before** the mail and destroys them again if the mail raises — the agent re-sends after an
  error, and a surviving hand-over would then exist twice. `Handover.undo` deletes only an
  untouched ticket (row lock; `lock_version` as re-read at the end of the creation **transaction**
  — a save callback may bump it, and read after the commit another request's work would count as
  baseline — **plus** no journals beyond `helpdesk_handover_journal_ids`, because a note within the
  creation second writes nothing to the row on whole-second columns, plus no time entries);
  a kept one is finalized and named in the error. Only failures *before* delivery undo it;
  until then the ticket is provisional: `issue.notify = false` (per issue — **not**
  `Mailer.with_deliveries`, which flips a process-wide flag and swallows other requests' mail) and
  `helpdesk_skip_kb_ingest` (a closed default status would put it into the knowledge base, where it
  outlives an undo); `Handover.finalize` sends the "issue added" notification and enqueues the
  ingest. `relink_attachments` points `/attachments/…/<id>` references in the
  copied text at the copies — via `update_all`: `update_column` did not persist inside the reply
  request. `HelpdeskTicketInfo#handover_mailbox_id` (migration 068, written only by `Handover`) is the
  provenance `ThreadScope#handed_over_here?` trusts for a moved hand-over ticket. Hand-over requires `@issue.visible?` (the initial-mail path too: `HelpdeskInitController#find_issue`,
  `InitMailer#check_recipients!`); Bcc-only targets carry `bcc: true` so the form keeps
  them out of public notes, and get **no relation** (it would show them to the source's readers).
  Text a model wrote (`KnowledgeExtractor.ai_journal_ids`, and the reply note when `hd_ai_drafted`)
  goes over as notes of its own, flagged in `HelpdeskAiDraftedJournal`, with a placeholder in the
  description — `ticket_text` reads the description unconditionally. History mode quotes the description and
  **public** notes only and copies all attachments via `Attachment#copy` (shared disk file). The
  reply form re-enables its submit button on a 50 ms timer: jquery-ujs disables
  `data-disable-with` buttons on a 13 ms timer *after* the submit handler, so a synchronous or
  0 ms re-enable is undone and the form stays stuck.
  `apply_new_issue_defaults` runs **for new tickets only** and in this order: the project's
  `default_assigned_to_id` (a `Principal`, so a user **or** a group — skipped when `MailHandler`
  already honoured an `Assigned to:` keyword), then the mailbox rules, which are the more
  specific statement and may override it. One `reload`, one `save(:validate => false)`.
- **`inline_images.rb`** — embedded images of incoming mail. `MailHandler` saves them as
  attachments but keeps the client's reference in the text (`[cid:…]` from Outlook,
  `[image: …]` from Gmail, `<img src="cid:…">`), so the ticket showed markers instead of
  pictures. `rewrite!` points those markers at the attachment that was just stored, in the
  image syntax of `Setting.text_formatting`, for the issue description and for journal notes
  alike. **Parts are paired to attachments by content, and the markup always names the download
  path** — never the bare file name. Outlook calls every embedded image `image.png`, so one
  signature arrives as seven Content-IDs sharing one name: name-based pairing gave them all the
  same file, and a bare name in the markup is not a reference but a lookup
  (`Attachment.latest_attach` returns the *newest* match), which also rots over time because
  `MailHandler` appends a reply's attachments to the issue the description renders against.
  `find_attachment` narrows by name, then decides on the part's byte count and its SHA-256, and
  each part claims its attachment so two can never take the same one. `prepare_mime` runs **before** `MailHandler` and only
  when Redmine builds the body from the HTML part (its HTML-to-text parser has no `img` rule, so
  the reference would vanish) — it rewrites `<img>` to the same `[cid:…]` marker and touches only
  the copy handed to `MailHandler`, never the `.eml` archived on the ticket. Unknown references
  are left in place; the plugin setting `inline_images_enabled` switches the whole thing off.
- **`attachment_blacklist.rb`** — per-project blacklist of attachment *contents*: the signature
  logos, social-media icons and tracking pixels `MailHandler` stores as real attachments on every
  mail. An agent blacklists one from the ticket page; `HelpdeskAttachmentBlacklist` keys the entry
  by the SHA-256 of the bytes, because file names are worthless here (Outlook numbers embedded
  images per mail, so `image001.png` collides across senders). `filter!` runs during ingestion
  **right after `InlineImages.rewrite!`**, `purge!` retroactively clears the project when an entry
  is created. Both go through `drop!`, which **strips the image markup before deleting the file** —
  the rewrite has by then pointed the text at that attachment, so deleting alone would trade a
  signature logo for a broken image — and writes the text through `InlineImages.store_text`, so
  the cleanup produces no journal, no *edited* marker and no notification for text the customer
  wrote. The digest is computed here rather than read from `Attachment#digest`: that column held
  MD5 before Redmine 3.4, and if its algorithm moves again every existing entry would silently
  stop matching. The ticket-page button is placed **client-side**
  (`assets/javascripts/helpdesk_attachment_blacklist.js`, config island from `hooks.rb`) because
  Redmine's `attachments/_links` partial has no view hook and its markup moved between Redmine 5,
  6 and 7 — the script finds rows by their `/attachments/<id>` link instead of by structure.
  Migration 057.
  **The button is guarded, not universal**: `eligible?` gates it on an allow list of file types
  (extension, or MIME when the entry has a slash; `*` allows all) and an upper size limit —
  central plugin setting, overridable per project via `HelpdeskProjectSetting#effective_blacklist_*`,
  with `DEFAULT_TYPES`/`DEFAULT_MAX_KB` as the real floor (a key added to init.rb's `:default` hash
  reads nil until the settings form is saved again, and a nil allow list would offer the button on
  everything). The guards bound what the button can reach; they do not judge content, so a small
  screenshot saved as a PNG is still eligible and the confirmation dialog is the last check.
  The **hook computes the eligible ids server-side** and ships them in the config
  island rather than handing the script the rules: the row renders its size as "(139 Bytes)" in the
  user's locale, and re-parsing that to enforce a limit would be guesswork. The controller rechecks
  `eligible?` — the page may have been open since the settings changed. Migration 058.
- **`reply_box.rb`** — the two colours of the customer-facing block in the edit form.
  `_reply_in_edit.html.erb` wraps the mail fields, Redmine's note editor (`.jstBlock`) and the
  signature preview in one client-side `#hd-outgoing`, and marks it with a hazard border **only
  while the reply is armed** — the note field is identical whether its text stays internal or is
  mailed, and a border that is always on stops being read. The wrapper is built in JS because the
  hook renders after the note field; the `.jstBlock` lookup stays scoped to `#add_notes`, since the
  hidden description editor in `#all_attributes` has one too. `syncOutgoing()` is the single place
  that decides armed state, because the preview left `#hd-mail-extra` and no longer hides for free.
  Colours resolve project → central → `DEFAULT_BOX_COLOR`/`DEFAULT_HAZARD_COLOR` and are
  **validated as hex and otherwise discarded** — they are interpolated into a stylesheet as CSS
  custom properties on `:root`, where an unchecked string is a style injection, not a colour.
  Migration 059.
- **`previous_message.rb`** / **`sent_mail_archive.rb`** — "Include previous message" (#64): the
  reply controller appends `PreviousMessage.html_for(issue)` to `body_html` **before** the
  CID/data-URI pass, so its images embed like the note's. The latest `HelpdeskMessage` by
  `COALESCE(sent_at, created_at)` counts when it is incoming or outgoing **with a Message-ID** —
  autoresponder and info request store none and are skipped. Body from the archived `.eml` (HTML
  part decoded via `InlineImages.decoded_body`, inner `<body>` only, Loofah deny-list scrubber),
  `cid:` images mapped to ticket attachments with `InlineImages.cid_index` and rewritten to the
  download path `ReplyImages` matches by id; anything unmapped is removed. Without an `.eml` it
  falls back to the linked journal note (or the description for the first incoming mail).
  `SentMailArchive.attach!` stores every sent reply and initial mail (`InitMailer`) as `sent_mail_*.eml` (*Sent E-Mail*, Bcc
  header stripped) and sets the outgoing row's `eml_attachment_id`; it never raises. Readers of
  `eml_attachment` that must only see customer mail filter on direction `in` (sidebar, header bar,
  jobs) or on `SentMailArchive.archived_eml?`. No migration: the box has no stored default.
- **`init_mailer.rb`** — outbound "initial" mail when an agent assigns a contact to a ticket
  and opts to email them (also used by the "New Helpdesk Ticket" flow). With the mail ticked it
  hands over like a reply (`take_out_handovers`), but without a mode: the target gets the mail text
  and **every** ticket attachment (`Handover` mode `note`). Rules, mirrored by the form's
  `hdInitPlan()` (`_init_section`/`_init_status`) so the form never promises what the server
  refuses: the first remaining To is the customer; `move_cc` moves the first Cc up; no To but
  Cc/Bcc raises `InitMailer::Error` **before anything happens**; only hand-overs = no mail, no
  contact. A failed mail keeps the hand-over (no undo, unlike replies — nobody re-sends). Errors are
  `InitMailer::Error` with the agent-facing message; the new-ticket hook puts them in
  `flash[:error]` (IssuesController overwrites `:notice` after the hook). The new-ticket form is
  re-rendered by Redmine on tracker change (`replaceIssueFormWith`), so its values come from
  `params[:helpdesk_init]` and its script runs immediately when the page is already loaded.
- **`mail_logger.rb`** — one log line per outgoing mail, naming the transport it took.
  **Every send site wraps its send in `MailLogger.track`** (reply controller, `init_mailer`,
  autoresponder in `mail_processor`, `info_request_mailer`, `HelpdeskSlaMailer`) — three
  transports × five senders otherwise all look identical in the log. Success uses the `mail_log_level` plugin setting
  (default `info`), failures are always `error` and the exception is re-raised.
- **`template_renderer.rb`** — `{{issue.*}}`-style Mustache-ish templating for subjects,
  headers/footers, autoresponder bodies. `RESOLVERS` feeds both the renderer and the chip
  catalogue; `CONTEXT_RESOLVERS` (currently `{{missing_info}}`) resolves from a value the caller
  passes in and is deliberately **kept out of `catalogue`**, because it is meaningless outside its
  own template and would only clutter the chip bar.
- **`ai_client.rb`** — AI provider client for per-project mail summaries. The summary job
  prepends `Betreff: …` to the model input and counts the subject towards `ai_min_input_chars`
  (it once fell through entirely; see `HelpdeskAiSummaryJob#source_subject`/`with_subject`). `Net::HTTP` (mirrors
  `graph_client.rb`), three providers: `openai` (Chat Completions), `anthropic` (Messages),
  `custom` (OpenAI-compatible base URL for self-hosted). Central config in the plugin settings
  (`ai_*` keys). Ships `DEFAULT_PROMPT`. Called from **`HelpdeskAiSummaryJob`**
  (`app/jobs/`, ActiveJob), which `MailProcessor#enqueue_ai_summary` fires `perform_later` after
  ingest (opt-in per project via `HelpdeskProjectSetting` `ai_summary_enabled`/`ai_summary_scope`/
  `ai_prompt_mode`/`ai_prompt`/`ai_attach_*`/`ai_include_journal`/`ai_include_private_notes`); the job builds input from the `.eml` body (or the full ticket journal) +
  selected attachments and posts a **private** journal note. Off by default; failures are logged,
  never break ingestion. Token usage is captured (`AiClient#last_usage`) and stored per note in
  **`HelpdeskAiSummary`** (`app/models/`, migration 028); the `_issue_sidebar` badge JS renders a
  🤖 token badge on that note's journal header, mirroring the to/cc/bcc recipient badges.
  Agents can re-run it on demand via **`HelpdeskAiController#regenerate`** (sidebar button,
  `send_helpdesk_reply` permission), which enqueues the job with `force: true` (bypasses the
  per-project enable/scope).
- **`completeness_check.rb` / `info_request_mailer.rb`** — completeness check of the *first* mail of
  a new ticket. `CompletenessCheck` is pure (no DB/HTTP/mail) and holds both modes: `evaluate` runs
  the per-project rule set (min chars/words, attachment required, expected terms, threshold — a `0`
  disables an individual rule) after stripping quoted history/forward headers/signatures, and
  `parse_ai_verdict` reads the model's JSON. **`relevant_attachments` drops images under
  `info_request_min_attachment_kb` (default 15 KB)** — signature logos and tracking pixels are on
  nearly every mail and made "attachment required" always true; the floor is images-only (a small
  log/PDF is still evidence) and an attachment reporting no size is kept, not dropped. The AI
  prompt asks for a screenshot (software) or a photo (hardware), so the job appends
  `attachment_inventory` to the model input — without it the model asks for a screenshot the
  customer already sent. **The subject line is evaluated together with the body in both modes**
  (`evaluate(subject:)`, `ai_input`): joined after the quote stripping so it is never cut, and in AI
  mode prepended as `Betreff: …` after the body truncation — it once fell through entirely and the
  follow-up asked for the device the customer had named in the subject. Both return the same
  `Verdict`. The AI path **fails
  closed** — unparseable output, a missing `complete` field, or "incomplete" with no reasons all
  render as *complete*, so a garbled response never mails a customer. Driven by
  **`HelpdeskCompletenessJob`** (`app/jobs/`), which `MailProcessor#enqueue_completeness_check`
  fires `perform_later` for **new tickets only**; it re-checks every gate (global
  `info_request_enabled`, per-project `info_request_mode`, plus `AiFeatures.ai_enabled?` +
  `AiClient#configured?` in AI mode) before anything leaves the box. `InfoRequestMailer` sends the
  templated follow-up along the mailbox's `outgoing_route` (the autoresponder's shape, plain text —
  none of `init_mailer`'s HTML/CID machinery), threads it with `In-Reply-To`/`References`, writes a
  journal note (public by default, internal per `info_request_note_visibility`). The repeat guard is
  **`HelpdeskTicketInfo.claim_info_request!`** — guard + increment inside **one row lock**, taken
  *before* the send, so a duplicate enqueue or a retry overlap cannot both mail the customer; a
  failed send deliberately keeps the claim, because a missed follow-up is repairable and a duplicate
  is not. **The whole flow is SLA-neutral**: the note never reaches `Sla.record_first_response!`
  (that is a controller hook), and `apply_status` refuses a **closed** status — `helpdesk_sla_*`,
  `issue_query_patch`'s `COALESCE(first_response_at, closed_on)` and `sla_statistics` all read a
  closed ticket as reaction-done *and* solution-done, so an automatic close would mark both clocks
  met before the customer answered. Enforced in the controller, the select and the job.
  AI-mode calls log as `HelpdeskAiRequest` type `completeness`. Off by default; migrations 043–046.
- **`knowledge_store.rb` / `knowledge_extractor.rb`** — RAG knowledge base from resolved tickets.
  `KnowledgeExtractor#ticket_text` starts with the `Betreff: …` line, then description and notes.
  On close (**`Issue#after_save`** in `patches/issue_patch.rb` → `saved_change_to_status_id? &&
  closed?`, so single **and** bulk/API closes are caught) or via rake
  (`redmine_expert_helpdesk:kb_backfill` / `kb_reembed`), **`HelpdeskKnowledgeIngestJob`** extracts
  `{problem, solution}` (`AiClient.summarize`), stores a `HelpdeskKnowledgeEntry` (SQL = system of
  record + curation), and — when approved — embeds the problem (`AiClient#embed`) into the vector
  store. **`KnowledgeStore.for(settings)`** picks the backend by `kb_backend`: `QdrantStore` (REST,
  no gem, collection per project) or `PgvectorStore` (`gem 'pg'`, guarded require; single table with
  a mandatory `WHERE project_id`). **Strict per-project isolation.** `HelpdeskAiSummaryJob` retrieves
  similar entries and injects a "Lösungsvorschlag" into the summary and/or writes `HelpdeskKbProposal`
  rows for the sidebar (per-project `kb_ingest_mode` / `kb_proposal_display`; `HelpdeskKnowledgeController`
  for manual approve/ingest). Off by default; failures logged, never break ingestion. Migrations 030–032.
  **Curation (`HelpdeskKbEntriesController`, project tab "Wissensbasis", migration 061):** the
  vector store holds a *copy* — editing a payload in Qdrant leaves the vector computed from the
  old text, so every change goes through the SQL row and then `index_entry` (approved) or
  `HelpdeskKnowledgeEntry.unindex` (anything else). Permissions `view/edit/manage_helpdesk_kb`.
  Status `rejected` plus `curated_at`/`updated_by_id`: the ingest job **skips a curated or rejected
  entry unless `force`**, otherwise a re-close would replace a correction with the model's original
  mistake. `HelpdeskKnowledgeReindexJob.rebuild(pid)` is the one per-project rebuild (tab and
  `kb_reembed`). `AiFeatures.kb_ready?` gates every write to the store.
  **REST API** (`HelpdeskKbEntriesApiController`, `/projects/:id/helpdesk/kb_entries`, member routes
  global by id) maps to the same three permissions in init.rb and shares the post-write logic via
  `HelpdeskKnowledgeEntry#sync_vector!`, whose result symbol the tab turns into a flash and the API
  returns as `vector_sync` — add a new outcome there, not in either controller.
  It runs under the entry's **row lock** and acts on the re-read row, not the request's copy, and
  `destroy_with_vector!` unindexes + destroys under the same lock: overlapping approve/reject/edit/
  delete requests otherwise finish their store calls in either order and the slower undoes the
  faster (stale upsert of rejected text, late delete of a newer vector). The lock is held across the
  embedding call. `index_fenced` (index + `fence_index`) still covers the ingest job, which embeds
  without the lock. **Every person-triggered or rebuild write to the store goes through `sync_vector!`**
  (tab, API, sidebar approve, `HelpdeskKnowledgeReindexJob`) — never call `index_entry` directly there.
  **Detail levels** (`KnowledgeExtractor::DETAIL_LEVELS` = general/specific/most_specific, migration
  065): `prompt_for(level)` builds the built-in prompt; `general` keeps the old generalising
  wording, plus the privacy instruction every level (and, via `with_privacy`, every own prompt) gets. init.rb used to seed the then-current default into `kb_extract_prompt`, so
  `custom_prompt?` treats **any built-in text and every formerly shipped default
  (`LEGACY_DEFAULT_PROMPTS`) as "not customised"** — otherwise existing installs stay pinned to
  it. Changing a default prompt again means adding the old text to that list. The project combines level + own prompt via `effective_kb_extract_prompt`
  (`combine_prompts`, central side = built-in of the *effective* level). Entries record
  `extract_detail` (NULL = pre-levels = general). `HelpdeskKnowledgeReextractJob` fans out
  `HelpdeskKnowledgeIngestJob(reextract: true)`, which **keeps approved/pending status** — in
  `manual` mode a plain re-ingest would demote approved to pending and drop it from the store.
  `reextract` also bypasses the `kb_ingest_mode` gate (it never creates a row); the re-extract
  scope only counts entries whose ticket is still closed, since the job skips the rest. `parse_json`
  **repairs Windows path tokens before parsing** (`repair_paths`/`PATH_TOKEN`): verbatim paths are
  invalid JSON on json >= 2.10 (`\W`) or, worse, valid with the wrong meaning (`C:\new` → newline).
  Only path tokens are touched (solutions carry real `\n` line breaks), and **per separator**, not per
  token, because models mix spellings within one path (`\\SRV\\Share\new`).
  An escape-like segment followed by lowercase (`C:\Temp\npruefen`) is ambiguous; the **ticket text
  decides** (`path_segment?`: a segment the ticket contains is a path, otherwise it is the escape).
  Re-extract jobs carry `requested_at` and **claim their row atomically** (`updated_at < requested_at`
  → touch) before the AI call, so a double-submit or a second admin costs no second call. The claim
  (and the save after it) sets `updated_at` at least a second past `requested_at` — CI's MariaDB
  columns have no fractional seconds. After the post-commit upsert, `fence_index` re-reads the row
  and unindexes / re-embeds if a person rejected or edited it during the embedding call.
  Before saving, the job compares the row under the lock with the snapshot taken at claim time
  (`claim_snapshot`) and drops its result if anything wrote the row during the AI call. With ticket
  text available, path tokens also span `\n`+uppercase (`PATH_TOKEN_WITH_BREAKS`); `path_segment?`
  decides those too.
  The **pgvector backend needs `gem 'pg'`** added in the deployment (not in `PluginGemfile`, to keep
  the default Qdrant build free of libpq).
- **`knowledge_retrieval.rb`** — the one RAG search path, shared by the summary job and the
  answer drafter. `KnowledgeRetrieval.search` holds the settings defaults (`kb_top_k`,
  `kb_min_score`, `kb_min_results`), the self-hit rejection and the all-or-nothing `min_results`
  rule; the *caller* keeps the gate that differs (summary: `kb_show_in_*?`, drafter: its own
  threshold). `format_hits(with_issue_ids:)` is load-bearing, not cosmetic — the summary names
  the source ticket, a customer-facing draft must never, because a foreign ticket number
  discloses another customer's ticket. Optional `diagnostics:` hash reports the best *rejected*
  score so a refusal can say "near miss" rather than "nothing found".
  **Two-stage when a reranker is configured** (`kb_rerank_*`, off by default): the store is asked
  for `kb_rerank_candidates` instead of Top-K and its score is *not* judged, `AiClient#rerank`
  re-scores the shortlist, and `first(top_k)` truncates — that truncation is load-bearing the
  moment we over-fetch. Only `payload['problem']` is re-scored, the text that was embedded;
  including the solution pulled up entries whose fix shared the query's words while the fault
  differed. Two rules keep this honest: the self-hit is dropped *before* the reranker sees it,
  and **the threshold follows the score, not the setting** — `apply_rerank` rescues its own
  errors and returns a `reranked` flag, so a dead reranker leaves cosine scores that are then
  gated by the cosine bar. Deciding the threshold from `kb_rerank_enabled` instead would judge
  similarities with a cross-encoder bar on every outage.
  **Tuning evidence:** `docs/kb_reranker_demo/` (dataset + `seed.rb` + `experiment.rb`, run via
  `docker compose run ... rails runner`) measures every threshold with the real `search`; the README
  table comes from it. With bge-m3/bge-reranker-v2-m3 on German text the gap between correct and
  unanswerable was 0.048–0.089, i.e. the 0.2 default is conservative — re-measure before changing it.
- **`answer_drafter.rb`** — customer-facing answer drafts ("KI-Antwortvorschlag"), the only AI
  feature whose output is addressed to the customer rather than the agent. Reached synchronously
  through `HelpdeskNoteContentController`'s `answer_draft` source (not a job — an agent is
  waiting), so it carries its own timeout (`ai_answer_timeout`, default 20 s, well under any
  reverse proxy), its own token budget (`ai_answer_max_tokens`) and a per-user/per-issue throttle.
  Both are applied by constructing `AiClient.new(settings.merge(...))` — the client reads its
  limits from the hash it is built with, so no other call site is affected.
  **Input is narrower than the extractor's on purpose**: subject, description and *public* notes
  only (`KnowledgeExtractor.ticket_text(include_private: false)`), no attachments, and replies
  that came from a draft are excluded (`HelpdeskMessage#ai_drafted`) so the model never re-ingests
  its own output. **No knowledge-base hit means no draft** — the three variants that propose a fix
  refuse (`NoGroundingError`), only `ask` (Rückfrage) runs ungrounded because it proposes nothing.
  `ai_answer_min_score` (central + per-project, default 0.65) is deliberately separate from
  `kb_min_score`: one governs text to customers, the other proposals to agents. The mailbox's
  reply header/footer are rendered into the prompt so the customer never gets two salutations.
  Off by default, opt-in per project; logged as `answer_draft` in `helpdesk_ai_requests` including
  the acting `user_id`. Migrations 052–055.
- **`business_hours.rb` / `sla.rb` / `sla_breach_check.rb`** — SLA in *business minutes*.
  `business_hours` defines the working-day/time window; `sla` computes reaction/solution
  deadlines (with per-priority overrides via `HelpdeskSlaPriority`); `sla_breach_check`
  runs during fetch and notifies on breach.
- **`statistics_support.rb` / `sla_statistics.rb` / `ticket_statistics.rb` / `ai_usage_statistics.rb`** —
  the three statistics tabs. House style: pluck flat rows into Structs, fold in Ruby, `to_h` returns
  pure hashes; bucketing/mean/median/histograms come from the shared `StatisticsSupport` mixin; the
  filter form is `app/views/helpdesk/_stats_filter.html.erb`. `TicketStatistics` derives "closed"
  from `IssueStatus#is_closed` (Redmine keeps `issues.closed_on` after a reopen), builds time-in-status
  from `journal_details` status changes and keeps every fold a DB-free class method
  (`test/unit/ticket_statistics_test.rb`). **First response is recorded regardless of SLA**
  (`Sla.record_first_response!` only *creates* the ticket-info row under SLA) together with the acting
  user (`first_response_by_id`, migration 049) — the reply mail and the note are two requests, so the
  per-agent figure must not depend on the journal; deadlines, breach mails and chips stay SLA-gated.
- **`phish*.rb` / `phishing_scanner.rb`** — download PhishTank + Phishing.Database feeds into
  a local `HelpdeskPhishingUrl` mirror; scan incoming links (decoding Microsoft SafeLinks
  locally). On hit: neutralize (warn banner + journal note) or quarantine, per project.
- **`legacy_contacts_import.rb`** — one-off import from the `redmine_contacts` plugin, plus
  the EML attachment repair (`fix_attachments`: legacy `HelpdeskTicket` → issue) and its reverse
  (`restore_attachments`: `message.eml` → back to the RedmineUP ticket, for projects still on
  RedmineUP; only offered while `redmine_contacts_helpdesk` is installed). All three are
  **per project** (`project_condition`); restore moves only unambiguous cases (one ticket, one
  `message.eml`, no mail on the ticket yet — checked in `HAVING` across all of the issue's
  tickets). Selections are driven from `helpdesk_tickets` so the attachments index is used; the
  restore count is a grouped scan (seconds), so it lives on the selection page, not the settings
  page. Moves go in batches of 500 by id (`move_attachments`), which is where progress is fenced. **Never run inline from a request** — on real datasets both outlast
  the browser/proxy timeout. `HelpdeskLegacyImportController` records a
  `HelpdeskLegacyImportRun` (migration 060) and enqueues `HelpdeskLegacyImportJob`; the status
  page polls `helpdesk/legacy_import/runs/:id/status` (not `.json`: Redmine drops the session on json requests). Status lives in the DB, not `Rails.cache`
  (file store is per pod). One live run at a time via a unique `active_lock` index (`claim!`),
  not check-then-insert; no heartbeat for `STALE_AFTER` (1 h) = retired as `stale` by the next
  claim, since the `:async` adapter loses queued jobs on restart. Every job write is fenced on
  still holding the lock (`Superseded`), re-checked every 100 rows **or** 30 s (`HEARTBEAT_EVERY`) —
  the time bound is what catches a stalled worker before its next row — so `link_issues` keeps `report` outside its per-row rescue.
- **`hooks.rb`** — `ViewListener` view hooks (customer sidebar card, ticket-header info bar,
  reply form, activity-feed CSS) and `controller_issues_*_after_save` hooks. Injected via
  Redmine view hooks, so no Deface.

### Patches (`lib/redmine_expert_helpdesk/patches/`)
`Issue`, `IssueQuery`, `Project`, `ProjectsHelper` — extend Redmine core with helpdesk
associations, query columns/filters, and helpers. Applied in `init.rb` (see above). Most are
`prepend`ed; **`ProjectsHelperPatch` and `QueriesHelperPatch` are the exceptions** — both wrap a
core helper (`project_settings_tabs` resp. `column_content`) via **UnboundMethod capture**
(`apply!` captures the current method as an `UnboundMethod`, `define_method`s a replacement that
calls the captured original explicitly), **not** prepend/super, so they coexist with
`alias_method_chain`-based plugins that patch the same methods (e.g. RedmineUP
`redmine_contacts_helpdesk`) — prepend/super collides there (`super: no superclass method`). For the
same coexistence, our project-settings tab is named **`expert_helpdesk`** (not `helpdesk`, which
RedmineUP also registers); the internal `:tab => 'expert_helpdesk'` redirects match.

**Query shape on hot paths (ticket page, issue list).** Never combine two `IN (subquery)`
conditions with `OR` (`where(id: a.select(..)).or(where(id: b.select(..)))`, or
`container_id = x OR container_id IN (SELECT ..)`): MariaDB can use neither a semi-join nor an
index merge there and scans the whole outer table — that is how `HelpdeskContact#issues` cost
25–30 s per ticket page for frequent customers (0.22.0) and the blacklist eligibility 0.5 s on every
ticket page (0.13.0). Pluck the ids with indexed lookups first and pass a literal list
(`HelpdeskContact#issue_ids`), or run two queries. Anything a grid reads per row goes through a
page-wide deferred preload (`IssueQueryPreloadPatch` → `IssuePatch.defer_ticket_infos`, loaded on the
first read; read it via
`Issue#helpdesk_ticket_info_for_display`, not `HelpdeskTicketInfo.for_issue`). `IssueQuery#issues` is
aliased by RedmineUP, so that patch uses UnboundMethod capture like `IssueCssClassesPatch` — a
prepended `issues` recursed endlessly (`SystemStackError`). With
redmine_expert_metrics 1.4.0's performance metrics on, *Slow requests* names the statement and the
hook that cost the time; `test/unit/helpdesk_query_cost_test.rb` pins the shapes.
Looking attachments up by content means `digest` (+ `filesize`): core Redmine has no index there,
migration 069 adds `attachments (digest, filesize)` (own name, skipped if one exists), pinned by
`test/unit/attachment_digest_index_test.rb`. Without it Redmine's own duplicate-file check after
every new attachment scanned all 600k rows (1.6 s per upload or imported mail).

**Controller and constant names must not collide with `redmine_contacts_helpdesk`.** Every
plugin's `app/` is on the same Zeitwerk autoload path, so two plugins shipping
`app/controllers/helpdesk_oauth_controller.rb` means only the first one on the path is ever
loaded — the second silently never exists, and calls against it fail with `NoMethodError`, not
with a missing-constant error. Ours is therefore **`ExpertHelpdeskOauthController`**
(`expert_helpdesk_oauth_controller.rb`, route helpers `expert_helpdesk_oauth_*`); the public
path `/helpdesk/oauth/callback` is unaffected. Before adding a file under `app/`, check
`ls ../redmine_contacts_helpdesk/app/<dir>` for the same basename. Note also that Zeitwerk
derives the constant from the filename with its default inflector, so an acronym-cased class
(`OAuthTokenProvider`) in `oauth_token_provider.rb` aborts boot — spell it `Oauth…`.

### Web layer (`app/`)
Standard Rails MVC under the plugin. Controllers map to permissions declared in `init.rb`'s
`project_module :helpdesk` block (`manage_helpdesk`, `fetch_helpdesk_mail`,
`send_helpdesk_reply`, `view_helpdesk_info`, `manage_helpdesk_contacts`,
`view_helpdesk_sla_statistics`, `view_helpdesk_ticket_statistics` — the latter `:require => :member`,
like `edit_helpdesk_kb`/`manage_helpdesk_kb` (`view_helpdesk_kb` is `:read`),
meant for a "helpdesk manager" role; `view_helpdesk_ai_statistics` is global). Key ones:
`helpdesk_fetch` (fetch button + `fetch_all` endpoint), `helpdesk_replies` (agent→customer
replies, largest controller — handles MIME/CID inline images/transport choice),
`helpdesk_mailboxes`, `helpdesk_contacts`, `helpdesk_init`, `helpdesk_project_settings`.

### Models (`app/models/`)
`HelpdeskMailbox` (per-project mailbox config: provider, IMAP/SMTP + OAuth2 credentials, folders, filters, reply transport),
`HelpdeskContact` (auto-saved senders, per project), `HelpdeskMessage` (in/out/init message
log with `.eml` + sent attachments, powers the activity feed), `HelpdeskRule`,
`HelpdeskProjectSetting` (reply/SLA/phishing defaults), `HelpdeskSlaPriority`,
`HelpdeskTicketInfo` (contact link + SLA tracking per issue), `HelpdeskPhishingUrl`,
`HelpdeskAttachmentBlacklist` (blocked attachment contents per project).

### Schema (`db/migrate/`)
Sequential numbered migrations (`001_...` onward). Add the next number when changing schema;
never edit a shipped migration.

## Key behaviors worth knowing

- **Outgoing mail is per-mailbox and validated against the provider**: `provider` (default for
  new mailboxes — the mailbox's own backend: Graph, or its own SMTP server), `graph` (Graph via
  the central app registration), or `smtp` (Redmine's global SMTP, inline images become Base64
  data URIs). Both MIME paths send full Base64 MIME to preserve CID inline images — Exchange
  rewrites HTML in the JSON send path. `HelpdeskMailbox#outgoing_route` resolves `provider` to
  `graph`/`mailbox_smtp`; it is named for the route, not for replies, because replies, initial
  mails **and** the autoresponder all follow it. **Anything that sends must ask
  `MailProvider.outgoing_for(mailbox)`** — never `MailProvider.for`, which is the *receiving*
  factory; three call sites once kept their own copy of that branch and each was wrong at least
  once. `graph` is only available when `graph_transport_available?`: a Graph mailbox, or an IMAP
  mailbox whose **effective** preset is Microsoft **and** with the central app registration
  configured. Effective means `MailboxCredentials.preset_for` — the `oauth_preset` column is not in
  force for a mailbox on global credentials (blank or stale), and deciding this from the column was
  a bug. The model validates it, so a Gmail mailbox cannot be pointed at `sendMail` for an address
  that does not exist in the tenant; `syncTransport` in the mailbox form mirrors the same rule.
- **A Sent copy is filed for IMAP mailboxes** (`ImapClient#append_sent`), because SMTP files
  nothing and Graph's `sendMail` does. Folder resolution: RFC 6154 `\Sent` special-use flag →
  `sent_folder` column → preset. A failed APPEND is logged and swallowed — the customer already
  has the mail by then.
- **Every processed mail is stored as an `.eml` attachment** ("Original E-Mail") on the
  ticket; replies also get a download link at the top of the journal comment.
- **`unknown_user_mode` on the mailbox** (`accept`/`create`/`ignore`) controls handling of
  senders with no Redmine user — enforced by `MailHandler`. Senders with a **non-active** account
  (locked, or registered and never activated) are dropped by core `MailHandler` in every mode;
  `Patches::MailHandlerPatch` (prepended on `MailHandler#receive`, opt-in via the handler option
  `:accept_inactive_sender`, which `MailProcessor` sets unless the mode is `ignore`) receives them
  under that account instead, as RedmineUP did. It repeats core's two pre-lookup checks (own
  emission address, auto-generated headers) because core has no hook between lookup and status
  check. Every skip goes through `MailProcessor#skip_message`, which logs the reason at **warn** —
  production often runs at warn, so MailHandler's own info-level reasons are invisible there.
- Azure app registration is a one-time external setup (README has PowerShell/Terraform/CLI
  recipes); central credentials live under *Administration → Plugins → Redmine expert Helpdesk*,
  which also holds the default IMAP/SMTP + OAuth2 credentials. The README's *Mail providers*
  section has setup recipes for Microsoft app-only IMAP, Gmail consent, and self-hosted servers.
- **OAuth consent uses one fixed callback URL** (`/helpdesk/oauth/callback`) because identity
  providers only accept exactly registered redirect URIs; the mailbox id rides in a signed
  `state` (`Rails.application.message_verifier`), never in the path.
