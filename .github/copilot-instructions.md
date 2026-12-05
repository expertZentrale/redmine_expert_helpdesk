# GitHub Copilot instructions — redmine_expert_helpdesk

These instructions apply to the whole repository. They mirror `CLAUDE.md` (the fuller
companion doc — read it for deeper architecture notes); keep the two in sync when either changes.

## What this is

A **Redmine plugin** (`redmine_expert_helpdesk`) that turns Microsoft 365 **or IMAP** mailboxes into a
helpdesk: incoming mail becomes tickets (or journal replies), agents reply to customers from
the ticket page, and contacts/SLA/phishing detection layer on top. Requires Redmine 5.0+.

The plugin is developed **inside the parent `redmine-expert` deployment repo** (two levels up,
`../../`), which packages plugins, themes and Docker/Kubernetes config. **This repo is NOT a
Redmine checkout** — there is no Gemfile, `rake`, or `config/database.yml` at `../../`. Base
Redmine is supplied by a Docker image; the app only exists inside the running container
(`/usr/src/redmine`), so host-level `bundle exec rake` does not work.

## Hard rules (must follow)

- **Never use `docker exec`** to run commands inside a running container (hard project rule).
  You **may** use `docker-compose` to manage the stack.
- Because the plugin is **`COPY`'d into the image** (see `Dockerfile.dev`), not volume-mounted,
  a plain `restart` does **not** pick up edited source or new routes. Rebuild with
  `docker-compose -f docker-compose.yml up --build` (run from the parent repo root `../../`).
- **Every change must update `CHANGELOG.md` (EN, authoritative)** and its German mirror
  **`CHANGELOG.de.md`**; for user-facing changes also **`README.md` (EN) and `README.de.md` (DE)**.
  Keep each EN/DE pair in sync. GitHub release notes are generated from `CHANGELOG.md`.
- **`EMAIL_FLOW.md` / `EMAIL_FLOW.de.md`** hold the Mermaid diagrams of every mail flow and the
  settings that steer them. Any change to the incoming pipeline, reply matching, outgoing routes or a
  setting that affects them must update both (diagram and settings table), using the exact UI labels
  from `config/locales/{en,de}.yml`.
- **Language policy:** write **code comments in English** (legacy German comments may remain until
  that code is next touched). **i18n covers eight languages** (`config/locales/{en,de,es,fr,it,pl,pt,pt-BR}.yml`):
  `en.yml` is the source, and every new or changed key goes into all eight files in the same change,
  in the same order, with the same `%{…}` placeholders and `{{macro}}` names
  (`test/unit/locale_files_test.rb` enforces it). Write en and de, then translate the rest from en
  using the terms Redmine core uses in that language. No user-visible literal in views, JS or raised
  errors: everything goes through `l()` / `I18n.t`. The production UI is German.
- **Never edit a shipped migration.** When changing schema, add the next sequential number in
  `db/migrate/` (`001_...` onward).
- Don't hard-code secrets/API keys. Local dev credentials live in `.dev.env` (git-ignored).
- **Query shape on hot paths (ticket page, issue list):** never `OR` two `IN (subquery)` conditions —
  MariaDB then scans the whole outer table (`HelpdeskContact#issues` cost 25–30 s per ticket page for
  frequent customers in 0.22.0). Pluck ids with indexed lookups and pass a literal list
  (`HelpdeskContact#issue_ids`), or run two queries; per-row grid data goes through
  `IssuePatch.defer_ticket_infos` / `Issue#helpdesk_ticket_info_for_display` (`IssueQueryPreloadPatch`,
  UnboundMethod capture — RedmineUP aliases `IssueQuery#issues`, a prepend recurses). Pinned by
  `test/unit/helpdesk_query_cost_test.rb`. Attachment lookups by content use `digest` (+ `filesize`),
  covered by migration 069's index `attachments (digest, filesize)` — core has none
  (`test/unit/attachment_digest_index_test.rb`).
- **Don't develop features on `main`.** Every feature, bugfix or schema change goes on a
  `type/short-desc` branch and reaches `main` via a squash-merged PR (see *Git workflow* below).

## Development workflow (Docker)

Run everything from the **parent repo root** (`../../`).

```bash
# Start / rebuild the local stack (MariaDB + Redmine + phpMyAdmin) — Redmine on :3000
docker-compose -f docker-compose.yml up --build
```

- **Migrations run automatically** on build via `REDMINE_PLUGINS_MIGRATE=1` (see
  `docker-compose.yml`). Manual equivalent (in the container/build context, not the host):
  `bundle exec rake redmine:plugins:migrate NAME=redmine_expert_helpdesk RAILS_ENV=production`.
- A DB dump in `../../redmine_db_dump/` is auto-imported on first MariaDB start.
- To inspect Redmine core behavior, use the Redmine source on GitHub — do **not** `docker exec`.

## Tests

MiniTest (`ActiveSupport::TestCase`); `test/test_helper.rb` loads Redmine's own test helper, so
tests **require a Redmine environment** (the container / a Redmine checkout — they cannot run
standalone here). Inside a Redmine environment:

```bash
bundle exec rake redmine:plugins:test NAME=redmine_expert_helpdesk RAILS_ENV=test
bundle exec ruby -Itest plugins/redmine_expert_helpdesk/test/unit/sla_test.rb
```

The REST API (see `API.md`) can be smoke-tested live against the local stack over HTTP from the
host — source `.dev.env` for `REDMINE_URL` + `REDMINE_API_KEY`, then `curl` with an
`X-Redmine-API-Key` header. Use a `project_id` with the Helpdesk module enabled.

## Git workflow (feature branches)

`main` is the protected integration branch — **release tags are cut only from merged `main`**.
Do not build features directly on it.

- **Branch per unit of work**, named `type/short-desc` where `type` matches the Conventional-Commit
  style used in the CHANGELOG: `feat/…`, `fix/…`, `chore/…`, `docs/…`, `refactor/…`, `test/…`
  (e.g. `feat/sla-priority-overrides`, `fix/graph-token-refresh`). Branch off the latest `main`.
- **Commit messages** follow the same Conventional-Commit prefixes; keep commits focused and
  include the CHANGELOG/README updates the change requires (see the CHANGELOG hard rule above).
- **Open a PR** into `main`. CI (`ci.yml`, `docker-image.yml`) runs on PRs and **must pass** before
  merge. Prefer a short self-review / description linking the change to its CHANGELOG entry.
- **Squash-merge** the PR — one commit per feature keeps `main` history linear and readable. Delete
  the branch after merge.
- **Exception — trivial fixes may commit straight to `main`**: docs/typo/CHANGELOG-only tweaks that
  touch no code and no schema. Anything touching Ruby/JS, migrations, i18n or behavior needs a
  branch + PR.
- **Never rewrite published history** (`main`, or any branch someone else has pulled). Rebase only
  your own un-pushed local commits.
- **Credit outside contributors.** When a PR from outside the team adds a feature, a translation
  or a fix, its CHANGELOG entry credits them after the text with
  `Contributed by [@login](https://github.com/login).` (DE: `Beigetragen von …`), followed by
  links to the PR and, if there is one, its issue, so the release notes carry the credit. A merged
  outside PR without an entry gets one in the next release at the latest.

## Releases (tag-driven)

GitHub Releases are produced only by pushing a semver tag, never on normal pushes/PRs. The plugin
version is the **single source of truth in `init.rb`** (`version '...'`): bump + commit it, then
tag the same commit and push (`git tag -a vX.Y.Z -m 'Release X.Y.Z' && git push origin vX.Y.Z`).
**Annotated (`-a`), not lightweight**: `git describe` — and `git submodule status` in the parent
deployment repo, which uses it — sees annotated tags only, so a lightweight tag makes the
superproject report an older release.
`.github/workflows/release.yml` (`push: tags: v*`) **verifies** `init.rb` version == tag (fails on
mismatch), builds `redmine_expert_helpdesk-<version>.{zip,tar.gz}` (top-level
`redmine_expert_helpdesk/` dir, dev files excluded) from the tagged tree, and publishes the release
with notes from the CHANGELOG entries added since the previous tag. `ci.yml` / `docker-image.yml`
run on `main`/PRs only.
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

## Triggering mail fetch

No built-in scheduler. Fetch runs via the project settings button (*Helpdesk → Fetch mails now*)
or the API-key-secured global endpoint used by cron: `/helpdesk/fetch_all` with
`Authorization: Bearer API-KEY` (`?key=` works too; `valid_api_key?` takes the Bearer header first,
for `sla_check` and `maintenance` as well). The `fetch_all` cycle also queues the phishing-feed sync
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

- **`init.rb`** — plugin bootstrap: settings (Azure tenant/client/secret, fetch key, phishing
  feeds), the `:helpdesk` project module + permissions, project menu, activity provider.
  **Patches are prepended directly in `init.rb`** (guarded by `unless ...include?`), *not* via
  `to_prepare` (the comment there explains why).
- **`lib/redmine_expert_helpdesk/`** — core:
  - `mail_provider.rb` / `graph_provider.rb` / `imap_provider.rb` — mail backend abstraction.
    `MailProvider.for(mailbox)` picks the backend from `HelpdeskMailbox#provider` (`graph` |
    `imap`); `list_messages` returns normalized `MailProvider::MessageMeta` structs, so
    `MailProcessor` never sees provider-specific payloads. All provider errors derive from
    `MailProvider::ProviderError` — including `GraphClient::GraphError`.
  - `imap_client.rb` / `smtp_sender.rb` — IMAP/SMTP backend on stdlib `net/imap` + `net/smtp`
    (no extra gem; they ship with the `mail` gem Redmine bundles). UIDs throughout, `BODY.PEEK`
    only, modified UTF-7 + server delimiter for folder names, `MOVE` with a
    `COPY`+`\Deleted`+`UID EXPUNGE` fallback. `SmtpSender` moves `Bcc` into the envelope, which
    Graph/Exchange used to do for us. `net/smtp` has **no stable public XOAUTH2 API** across the
    supported Ruby range — `SmtpXoauth2` dispatches over three shapes.
  - `oauth_token_provider.rb` / `xoauth2.rb` / `mailbox_credentials.rb` / `provider_presets.rb` /
    `secret_box.rb` — OAuth2 for IMAP/SMTP: grants `client_credentials`, `authorization_code`,
    `jwt_bearer` (own OpenSSL-signed assertion, no `jwt` gem); tokens cached in `Rails.cache`
    under a credential-fingerprinted key. `credentials_source` (`global` | `mailbox`) selects
    **one source entirely, never a field-level mix**. `SecretBox` encrypts per-mailbox secrets
    with `ActiveSupport::MessageEncryptor` (not `ActiveRecord::Encryption` — Rails 7+, and we
    still support Redmine 5.1); values without the `enc:v1:` prefix are legacy plaintext.
  - `graph_client.rb` — Microsoft Graph REST client (OAuth2 client-credentials, token cached).
  - `mail_processor.rb` — the heart: per mailbox, hands raw MIME to Redmine's own `MailHandler`
    (which does ticket creation / reply matching via `In-Reply-To`/`[#id]` / attachments /
    user creation), then applies the new-ticket defaults, links contact, autoresponder, phishing
    check, stores `.eml`, moves the mail. Reply-vs-new matching is done by `MailHandler`; with the
    experimental, opt-in plugin setting `thread_scope_enabled` (`ThreadScope.enabled?`, default off,
    gated through `MailProcessor#thread_scope?`) only within the mailbox's project:
    `ThreadScope#scrub` (`thread_scope.rb`) first removes every thread
    marker (`[#id]` subject tags, Redmine/helpdesk Message-IDs) pointing at another project's ticket,
    subprojects included, and all ticket lookups after it are project-scoped. `ThreadScope#local?`
    also counts a ticket opened through one of the project's mailboxes and moved away since
    (provenance from the creating incoming `HelpdeskMessage`, not `HelpdeskTicketInfo#helpdesk_mailbox`,
    which `link!` also fills on replies). Removed tickets and
    other projects' tickets from the same Message-ID are related (`relate_across_projects`);
    `HelpdeskMessage.received_in_project?` skips a mail the project already has. Message-IDs are
    stored in both spellings (incoming bare, outgoing through the mailbox `<id>`, replies over
    Redmine's SMTP bare, autoresponder/info request NULL) — query via
    `HelpdeskMessage.message_id_variants`, emit `HelpdeskMessage.bare_message_id`. The REST lookup
    `GET /helpdesk/messages?message_id=` (`HelpdeskMessagesApiController`) is global (Issue.visible +
    helpdesk module, optional `project_id`), requires `message_id` (at most `MAX_IDS` 50) and never
    lists the whole log. Experimental `handover.rb`: with the central
    `handover_enabled` and both projects' `HelpdeskProjectSetting#handover_enabled` on, the reply
    controller takes participating helpdesk addresses out of the mail and creates the ticket there
    (`note` or `history` mode, chosen by the agent; private notes never go over), before the mail,
    undone only if the mail fails before delivery, and only while untouched (`Handover.undo`:
    `lock_version` and journals read inside the creation transaction, no new journals, no time entries; kept ones are
    finalized and named in the error). Until final the ticket is provisional
    (`issue.notify = false` — never `Mailer.with_deliveries`, a process-wide flag — and
    `helpdesk_skip_kb_ingest`); `Handover.finalize` notifies and enqueues the KB ingest. Bcc-only
    targets get no relation; AI-drafted text (`KnowledgeExtractor.ai_journal_ids`) goes over as
    flagged notes of its own, not inside the description; `relink_attachments` points image references at the copies
    (`update_all` — `update_column` did not persist inside the reply request); `HelpdeskTicketInfo#handover_mailbox_id` (migration
    068, written only by `Handover`) lets `ThreadScope` keep a moved hand-over ticket local; the source ticket
    must be visible; Bcc-only targets are flagged `bcc: true` and kept out of public notes.
    `apply_new_issue_defaults` runs for new tickets only: project
    `default_assigned_to_id` (a `Principal` — user **or** group) first, mailbox rules second
    (they win); an `Assigned to:` keyword already honoured by `MailHandler` beats both.
  - `inline_images.rb` — embedded images. `MailHandler` saves them as attachments but leaves the
    client's reference in the text (`[cid:…]`, `[image: …]`, `<img src="cid:…">`), so
    `rewrite!` points those markers at the stored attachment using the image syntax of
    `Setting.text_formatting`. `prepare_mime` runs *before* `MailHandler` and only for bodies
    Redmine builds from the HTML part (its HTML-to-text parser has no `img` rule and would drop
    the reference); it edits only the copy handed to `MailHandler`, never the archived `.eml`.
    **Parts are paired to attachments by content and the markup always names the download path**,
    never the bare file name: Outlook calls every embedded image `image.png`, so name-based pairing
    gave one signature's seven Content-IDs the same file, and a bare name is a lookup
    (`Attachment.latest_attach` takes the newest match) that also rots as replies add attachments
    to the issue the description renders against. `find_attachment` narrows by name then decides on
    byte count and SHA-256; each part claims its attachment.
    Off switch: plugin setting `inline_images_enabled`.
  - `attachment_blacklist.rb` — per-project blacklist of attachment *contents* (signature logos,
    icons, tracking pixels), keyed by the SHA-256 of the bytes in `HelpdeskAttachmentBlacklist`.
    `filter!` runs during ingestion right after `InlineImages.rewrite!`; `purge!` removes every
    copy already on a ticket of the project when an agent blacklists one. Both go through `drop!`,
    which **strips the image markup before it deletes the file** — the rewrite has by then pointed
    the text at the attachment, so deleting alone would leave a broken image — and writes the text
    via `InlineImages.store_text`, so the cleanup produces no journal and no notification. The
    digest is computed here, never read from `Attachment#digest`: that column was MD5 before
    Redmine 3.4, and a future change there would silently stop every existing entry from matching.
    The button on the ticket page is placed client-side (`helpdesk_attachment_blacklist.js`) —
    Redmine's attachment partial has no view hook and its markup moved between Redmine 5, 6 and 7.
    `eligible?` guards which attachments get the button at all (allow list of extensions/MIME types
    plus a size ceiling; central setting, per-project override, constants as the real fallback), so
    an .eml/.msg/PDF/log never shows it, nor does an image over the limit (where screenshots
    normally sit) — the guards bound reach, they do not classify content. The hook resolves the eligible ids server-side and
    ships them in the config island; the controller rechecks. Migration 058.
  - `reply_box.rb` — colours of the customer-facing block in the edit form. The partial wraps mail
    fields + `.jstBlock` + signature preview in a client-side `#hd-outgoing` and adds a hazard
    border only while the reply is armed (`syncOutgoing()` is the one place that decides). Colours
    resolve project → central → constant and are **validated as hex, otherwise discarded**: they
    become CSS custom properties on `:root`, so an unchecked value is a style injection. The
    `.jstBlock` lookup must stay scoped to `#add_notes`. Migration 059.
  - `previous_message.rb` / `sent_mail_archive.rb` — "Include previous message" (#64). The reply
    controller appends `PreviousMessage.html_for` to `body_html` before the image pass; latest
    message = incoming, or outgoing with a Message-ID (autoresponder/info request have none), body
    from the `.eml` (sanitized, `cid:` mapped via `InlineImages.cid_index`, unmapped images removed),
    else the linked journal note. `SentMailArchive.attach!` archives each sent reply and initial mail as
    `sent_mail_*.eml` (*Sent E-Mail*, no Bcc) on the outgoing row; never raises. Jobs skip
    `archived_eml?` attachments.
  - `init_mailer.rb` — outbound "initial" mail (contact-assign / "New Helpdesk Ticket" flow). With
    the mail ticked it hands over like a reply, but without a mode: the target gets the mail text and
    every ticket attachment. The form's `hdInitPlan()` mirrors its rules: first remaining To is the
    customer, `move_cc` moves the first Cc up, no To but Cc/Bcc raises `InitMailer::Error` before
    anything happens, only hand-overs = no mail and no contact. A failed mail keeps the hand-over.
    The new-ticket hook reports errors in `flash[:error]`; the form takes its values from
    `params[:helpdesk_init]` because Redmine re-renders it on tracker change.
  - `mail_logger.rb` — one log line per outgoing mail incl. the transport used. Every send site
    wraps its send in `MailLogger.track` (replies, init mail, autoresponder, info request, SLA
    mail); success at
    the `mail_log_level` setting (default `info`), failures always `error` + re-raise.
  - `template_renderer.rb` — `{{issue.*}}` templating for subjects/headers/footers/autoresponder.
    `RESOLVERS` feeds renderer + chip catalogue; `CONTEXT_RESOLVERS` (`{{missing_info}}`) resolves
    from a caller-supplied value and is deliberately kept out of `catalogue`.
  - `ai_client.rb` — AI provider client (the summary job prepends `Betreff: …` to the model input and counts the subject towards `ai_min_input_chars`) (`Net::HTTP`, mirrors `graph_client.rb`) for per-project
    mail summaries: `openai` / `anthropic` / `custom` (OpenAI-compatible, self-hosted). Central
    `ai_*` plugin settings; ships `DEFAULT_PROMPT`. Runs via `HelpdeskAiSummaryJob` (`app/jobs/`,
    ActiveJob) enqueued from `MailProcessor#enqueue_ai_summary` after ingest; opt-in per project
    (`HelpdeskProjectSetting` `ai_summary_enabled`/`ai_summary_scope`/`ai_prompt_mode`/`ai_prompt`/
    `ai_attach_*`/`ai_include_journal`/`ai_include_private_notes`); posts a **private** journal note. Off by default; failures are logged, never
    break ingestion. Token usage (`AiClient#last_usage`) is stored per note in `HelpdeskAiSummary`
    (migration 028) and shown as a 🤖 token badge in the note's journal header (via the
    `_issue_sidebar` badge JS, like the to/cc/bcc recipient badges). Manual re-run via
    `HelpdeskAiController#regenerate` (sidebar button, `send_helpdesk_reply`) enqueues the job
    with `force: true` (bypasses per-project enable/scope).
  - `completeness_check.rb` / `info_request_mailer.rb` — completeness check of the *first* mail of
    a new ticket, asking the customer for what is missing. `CompletenessCheck` is pure (no
    DB/HTTP/mail): `evaluate` runs the per-project rule set (min chars/words, attachment required,
    expected terms, threshold; `0` disables a rule) after stripping quoted history/forward
    headers/signatures, `parse_ai_verdict` reads the model's JSON — both return a `Verdict`.
    `relevant_attachments` drops images under `info_request_min_attachment_kb` (default 15 KB;
    images only, unknown size kept) so signature logos cannot satisfy "attachment required". The
    AI prompt asks for a screenshot (software) / photo (hardware), so the job appends
    `attachment_inventory` to the input — otherwise the model asks for one already attached. The subject
    line is evaluated together with the body in both modes (`evaluate(subject:)`; `ai_input` prepends
    `Betreff: …` after truncation) — it once fell through entirely and the follow-up asked for the
    device the customer had named in the subject. The AI
    path **fails closed** (unparseable output, missing `complete`, or "incomplete" with no reasons
    all count as complete), so a garbled response never mails a customer. `HelpdeskCompletenessJob`
    (`app/jobs/`) is enqueued by `MailProcessor#enqueue_completeness_check` for **new tickets only**
    and re-checks every gate (global `info_request_enabled`, per-project `info_request_mode`, plus
    `AiFeatures.ai_enabled?` + `AiClient#configured?` in AI mode). `InfoRequestMailer` sends the
    plain-text follow-up along the mailbox's `outgoing_route` (autoresponder shape), threads it via
    `In-Reply-To`/`References` and writes a journal note (public by default, internal per
    `info_request_note_visibility`). The repeat guard is `HelpdeskTicketInfo.claim_info_request!`:
    guard + increment in one row lock, claimed BEFORE the send so racing jobs cannot both mail; a
    failed send keeps the claim on purpose (at-most-once). SLA-neutral by design: the note never
    reaches `Sla.record_first_response!`, and `apply_status` refuses a closed status because every
    SLA reader counts a closed ticket as reaction-done AND solution-done. AI calls log as
    `HelpdeskAiRequest` type `completeness`. Off by default; migrations 043-046.
  - `knowledge_store.rb` / `knowledge_extractor.rb` — RAG knowledge base from resolved tickets (`ticket_text` starts with the `Betreff: …` line).
    On close (`Issue#after_save` in `patches/issue_patch.rb` — catches single + bulk + API) or rake
    (`kb_backfill`/`kb_reembed`), `HelpdeskKnowledgeIngestJob` extracts
    `{problem, solution}`, stores a `HelpdeskKnowledgeEntry` (SQL system of record), and embeds
    approved entries (`AiClient#embed`) into the vector store. `KnowledgeStore.for(settings)` picks
    `QdrantStore` (REST, no gem) or `PgvectorStore` (`gem 'pg'`, guarded) per `kb_backend`. **Strict
    per-project isolation** (collection / enforced `project_id`). `HelpdeskAiSummaryJob` injects a
    "Lösungsvorschlag" and/or writes `HelpdeskKbProposal` rows (per-project `kb_ingest_mode` /
    `kb_proposal_display`; `HelpdeskKnowledgeController` for manual approve/ingest). Migrations 030–032.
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
    pgvector needs `gem 'pg'` in the deployment (kept out of `PluginGemfile`).
  - `knowledge_retrieval.rb` — the one RAG search path, shared by the summary job and the answer
    drafter. `KnowledgeRetrieval.search` holds the settings defaults, the self-hit rejection and the
    all-or-nothing `min_results` rule; callers keep their own gate. `format_hits(with_issue_ids:)`
    matters: the summary names the source ticket, a customer-facing draft must never, because a
    foreign ticket number discloses another customer's ticket. Optional `diagnostics:` reports the
    best *rejected* score so a refusal can say "near miss" instead of "nothing found".
    **Two-stage when a reranker is configured** (`kb_rerank_*`, off by default): over-fetch
    `kb_rerank_candidates` without judging the cosine score, re-score via `AiClient#rerank`, then
    `first(top_k)` — that truncation is load-bearing once we over-fetch. Only `payload['problem']`
    is re-scored (the text that was embedded). The self-hit is dropped before the reranker sees
    it, and **the threshold follows the score, not the setting**: `apply_rerank` rescues its own
    errors and returns a `reranked` flag, so a failed rerank leaves cosine scores gated by the
    cosine bar rather than by a cross-encoder one.
    **Tuning evidence:** `docs/kb_reranker_demo/` (dataset + `seed.rb` + `experiment.rb`, run via
    `docker compose run ... rails runner`) measures every threshold with the real `search`; the README
    table comes from it. With bge-m3/bge-reranker-v2-m3 on German text the gap between correct and
    unanswerable was 0.048–0.089, i.e. the 0.2 default is conservative — re-measure before changing it.
  - `answer_drafter.rb` — customer-facing answer drafts ("KI-Antwortvorschlag"), the only AI feature
    writing to the customer rather than the agent. Synchronous via `HelpdeskNoteContentController`'s
    `answer_draft` source (an agent is waiting), so it carries its own timeout (`ai_answer_timeout`,
    default 20 s), token budget (`ai_answer_max_tokens`) and per-user/per-issue throttle — all applied
    by `AiClient.new(settings.merge(...))`, so no other call site is affected. Input is deliberately
    narrower than the extractor's: subject + description + **public** notes only, no attachments, and
    replies that came from a draft are skipped (`HelpdeskMessage#ai_drafted`) so the model never
    re-ingests its own output. **No knowledge-base hit means no draft** (`NoGroundingError`); only the
    `ask` variant runs ungrounded because it proposes nothing. `ai_answer_min_score` (central + per
    project, default 0.65) is separate from `kb_min_score`: one governs text to customers, the other
    proposals to agents. Mailbox reply header/footer are rendered into the prompt to avoid a double
    salutation. Off by default, opt-in per project; logged as `answer_draft` in `helpdesk_ai_requests`
    including the acting `user_id`. Migrations 052–055.
  - `business_hours.rb` / `sla.rb` / `sla_breach_check.rb` — SLA in *business minutes*.
    **First response is recorded regardless of SLA** (`Sla.record_first_response!` only
    *creates* the ticket-info row under SLA) together with the acting user (`first_response_by_id`,
    migration 049); deadlines, breach mails and chips stay SLA-gated.
  - `statistics_support.rb` / `sla_statistics.rb` / `ticket_statistics.rb` / `ai_usage_statistics.rb` —
    the three statistics tabs: pluck flat rows into Structs, fold in Ruby, `to_h` returns pure
    hashes; bucketing/mean/median/histograms from the shared `StatisticsSupport` mixin, filter form
    in `app/views/helpdesk/_stats_filter.html.erb`. `TicketStatistics` derives "closed" from
    `IssueStatus#is_closed` (Redmine keeps `closed_on` after a reopen) and builds time-in-status
    from `journal_details`; every fold is a DB-free class method.
  - `phish*.rb` / `phishing_scanner.rb` — PhishTank + Phishing.Database mirror, link scanning
    (decodes Microsoft SafeLinks locally), neutralize/quarantine.
  - `legacy_contacts_import.rb` — one-off `redmine_contacts` import + EML attachment repair and its
    reverse (`restore_attachments`, back to RedmineUP's ticket), all per project; restore moves only
    unambiguous cases, attachments move in batches of 500 by id.
    Never inline from a request: the controller records a `HelpdeskLegacyImportRun` (migration
    060, status in the DB, not `Rails.cache`), enqueues `HelpdeskLegacyImportJob`, and the status
    page polls `helpdesk/legacy_import/runs/:id/status` (not `.json`: Redmine drops the session on json requests). One live run at a time via a unique
    `active_lock` index (`claim!`); 1 h without heartbeat = retired as `stale` (the `:async` adapter
    loses jobs on restart); job writes are fenced on the lock (`Superseded`),
    re-checked every 100 rows or 30 s so a stalled worker stops before its next row.
  - `hooks.rb` — `ViewListener` view hooks (customer sidebar card, ticket-header info bar, reply
    form, activity-feed CSS) + `controller_issues_*_after_save` hooks. No Deface.
- **`lib/redmine_expert_helpdesk/patches/`** — `Issue`, `IssueQuery`, `Project`, `ProjectsHelper`
  core extensions (associations, query columns/filters, helpers). Applied in `init.rb`. Mostly
  `prepend`; **`ProjectsHelperPatch` and `QueriesHelperPatch` use UnboundMethod capture** (not
  prepend/super) for `project_settings_tabs` resp. `column_content`, so they coexist with
  `alias_method_chain` plugins (RedmineUP `redmine_contacts_helpdesk`) — prepend/super collides
  there (`super: no superclass method`). Our settings tab is named `expert_helpdesk` (not
  `helpdesk`, which RedmineUP also uses); internal `:tab => 'expert_helpdesk'` redirects match.
  **File basenames under `app/` must not collide with `redmine_contacts_helpdesk` either** — every
  plugin shares one Zeitwerk autoload path, so a duplicate `app/controllers/x_controller.rb` means
  only the first on the path loads and the other silently never exists (`NoMethodError`, not a
  missing-constant error). Hence `ExpertHelpdeskOauthController` /
  `expert_helpdesk_oauth_controller.rb` / route helpers `expert_helpdesk_oauth_*`; the public path
  `/helpdesk/oauth/callback` is unchanged. Zeitwerk also derives constants with its default
  inflector — `oauth_token_provider.rb` must define `OauthTokenProvider`, not `OAuthTokenProvider`.
- **`app/`** — standard Rails MVC. Controllers map to permissions in `init.rb`'s
  `project_module :helpdesk` block (`view_helpdesk_ticket_statistics` is `:require => :member`,
  meant for a "helpdesk manager" role; `view_helpdesk_ai_statistics` is global). Key:
  `helpdesk_fetch`, `helpdesk_replies` (largest — MIME / CID inline images / transport choice),
  `helpdesk_mailboxes`, `helpdesk_contacts`, `helpdesk_init`, `helpdesk_project_settings`,
  `helpdesk_sla_statistics` / `helpdesk_ticket_statistics` / `helpdesk_ai_statistics`.
- **`app/models/`** — `HelpdeskMailbox`, `HelpdeskContact`, `HelpdeskMessage` (in/out/init log +
  `.eml`, powers the activity feed), `HelpdeskRule`, `HelpdeskProjectSetting`,
  `HelpdeskSlaPriority`, `HelpdeskTicketInfo`, `HelpdeskPhishingUrl`.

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
  mailbox whose **effective** preset is Microsoft (`MailboxCredentials.preset_for`, not the
  `oauth_preset` column — that one is not in force for global credentials) **and** with the central
  app registration configured. The model validates it, so a Gmail mailbox cannot be pointed at
  `sendMail` for an address that does not exist in the tenant; `syncTransport` in the mailbox form
  mirrors the same rule.
- **A Sent copy is filed for IMAP mailboxes** (`ImapClient#append_sent`), because SMTP files
  nothing and Graph's `sendMail` does. Folder resolution: RFC 6154 `\Sent` special-use flag →
  `sent_folder` column → preset. A failed APPEND is logged and swallowed — the customer already
  has the mail by then.
- **Redmine version DOM differs**: RM5 journals use `#journal-<id>-notes` / `h4.note-header`;
  RM6/7 use `#change-<id>` / `h4.journal-header` (with `span.journal-info` + `span.journal-meta`).
  View-hook JS that touches journals must handle both.
- Every processed mail is stored as an `.eml` attachment ("Original E-Mail") on the ticket.
- `unknown_user_mode` on the mailbox (`accept`/`create`/`ignore`) controls senders with no
  Redmine user, enforced by `MailHandler`. Senders with a non-active account (locked, or
  registered and never activated) are dropped by core `MailHandler` in every mode;
  `Patches::MailHandlerPatch` (prepended on `MailHandler#receive`, opt-in via the handler option
  `:accept_inactive_sender`, which `MailProcessor` sets unless the mode is `ignore`) receives them
  under that account instead, as RedmineUP did. It repeats core's two pre-lookup checks (own
  emission address, auto-generated headers) because core has no hook between lookup and status
  check. Every skip goes through `MailProcessor#skip_message`, which logs the reason at warn —
  production often runs at warn, so MailHandler's own info-level reasons are invisible there.
- Azure app registration is a one-time external setup; central credentials live under
  *Administration → Plugins → Redmine expert Helpdesk*, which also holds the default IMAP/SMTP
  + OAuth2 credentials. The README's *Mail providers* section has setup recipes for Microsoft
  app-only IMAP, Gmail consent, and self-hosted servers.
- **OAuth consent uses one fixed callback URL** (`/helpdesk/oauth/callback`) because identity
  providers only accept exactly registered redirect URIs; the mailbox id rides in a signed
  `state` (`Rails.application.message_verifier`), never in the path.
