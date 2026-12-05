# Changelog – redmine_expert_helpdesk

> 🇩🇪 Deutsche Version · [English version](CHANGELOG.md)
>
> Die englische `CHANGELOG.md` ist maßgeblich und wird synchron gehalten. Diese deutsche Fassung
> enthält zusätzlich die vollständige Historie vor dem 2026-07-24 (Einträge, die es nur auf Deutsch gibt).

## [0.27.0] - 2026-11-30

### Hinzugefügt

- **Polnische Übersetzung** (`config/locales/pl.yml`), mit den Begriffen der polnischen Redmine-Übersetzung.
  Beigetragen von [@DefenduShootingSociety](https://github.com/DefenduShootingSociety).
  ([#71](https://github.com/expertZentrale/redmine_expert_helpdesk/pull/71))

## [0.26.0] - 2026-11-16

### Hinzugefügt

- **Mails per Message-ID über die REST-API finden.** `GET /helpdesk/messages.json?message_id=…`
  nimmt bis zu 50 Message-IDs, mit oder ohne spitze Klammern, und liefert die passenden Einträge des
  Nachrichtenverlaufs mit Ticket und Projekt, über alle Projekte, die der Aufrufer sehen darf
  (`project_id` schränkt ein). Eine ID, die nicht vorkommt, steht in keiner Helpdesk-Nachricht, die der
  Aufrufer sehen darf: Entweder wurde die Mail nie importiert, oder ihr Ticket ist für ihn unsichtbar
  oder das Helpdesk-Modul im Projekt aus. Genau das braucht man, um die Nachrichtenablaufverfolgung
  eines Mailservers mit Redmine abzugleichen. Der
  Nachrichtenverlauf eines Tickets (`GET /helpdesk/tickets/:id.json?include=messages`) enthält jetzt
  ebenfalls die `message_id` jeder Mail, immer ohne spitze Klammern.

## [0.25.3] - 2026-11-16

### Behoben

- **Mails von Personen mit gesperrtem Redmine-Konto gehen nicht mehr verloren.** Redmines eigener
  `MailHandler` verwirft jede Mail von einem gesperrten oder nie aktivierten Konto und sagt das nur
  auf Info-Level. Ein Kollege, dessen Login vor langer Zeit gesperrt wurde, konnte so per Mail auf
  ein Ticket antworten, ohne dass die Antwort ankam – während dasselbe Postfach Mails von völlig
  Fremden annahm. Der Helpdesk von RedmineUP, von dem einige dieser Postfächer kamen, hat den
  Kontostatus nie geprüft. Mit *Unbekannte Absender* auf *Akzeptieren (anonym)* oder
  *Benutzerkonto anlegen* landen Ticket oder Notiz jetzt unter diesem Konto, das gesperrt bleibt.
  Mit *Ignorieren* wird die Mail wie bisher übersprungen.
- **Jede übersprungene Mail nennt jetzt im Log den Grund.** Jede Mail, die der Helpdesk überspringt
  (Allow-/Deny-Liste, Ignorier-Regel, Auto-Reply-Filter, Phishing-Quarantäne, doppelte Message-ID
  oder eine vom `MailHandler` abgelehnte Mail), wird mit Grund, Absender und Betreff als Warnung
  geloggt. Bisher hinterließen mehrere davon auf einem Server mit Log-Level Warn keine Spur, und
  ohne Ordner für übersprungene Mails lag die Mail zwischen den verarbeiteten.

## [0.25.2] - 2026-11-13

### Behoben

- **Ein Graph-Aufruf mit Timeout kostet jetzt 20 Sekunden statt 40.** Rubys HTTP-Client wiederholt
  eine lesende Anfrage nach einem Timeout stillschweigend einmal. Während einer Exchange-Online-Störung
  brauchte so jedes Postfach 40 Sekunden bis zum Fehler, und ein `fetch_all`-Lauf belegte seinen
  Thread im Anwendungsserver zwei Minuten statt einer. Graph-Anfragen werden nicht mehr wiederholt;
  der nächste Lauf versucht es erneut.

## [0.25.1] - 2026-11-12

### Behoben

- **Kein Postfach bleibt mehr zurück, während ein Mail-Dienst hakt.** 0.25.0 verschob die übrigen
  Postfächer eines Dienstes schon nach dem ersten Timeout oder Serverfehler und rief in fester
  Reihenfolge ab – ein kaputtes Postfach oder eine Störung, die nur einen Teil der Postfächer traf (wie
  oft bei Exchange), ließ so bei jedem Lauf dieselben Postfächer warten. `fetch_all` nimmt die
  Postfächer jetzt reihum, das am längsten nicht versuchte zuerst, und verschiebt den Rest eines
  Dienstes erst nach drei Ausfällen in Folge; ein Erfolg dazwischen setzt die Zählung zurück.

## [0.25.0] - 2026-11-12

### Behoben

- **Ein langsamer oder gestörter Mail-Dienst legt Redmine nicht mehr lahm.** `fetch_all` läuft in
  einem Web-Request und belegt einen Thread des Anwendungsservers, solange es auf den Mail-Dienst
  wartet. Bei einer Störung von Exchange Online hing jeder Graph-Aufruf 30 Sekunden, ein Lauf über
  sieben Postfächer dauerte Minuten, ein Reverse-Proxy wiederholte den Request, während Redmine jeden
  Versuch zu Ende rechnete, und bald war kein Thread mehr frei – auch nicht für den Login. Jetzt läuft
  immer nur ein `fetch_all` über alle Prozesse hinweg (ein zweiter Aufruf antwortet sofort mit
  `"skipped": true`), nach 150 Sekunden beginnt ein Lauf kein Postfach und keine Nachricht mehr, und
  hat ein Mail-Dienst mit Timeout oder 5xx/429 geantwortet, verschiebt der Lauf die übrigen Postfächer
  dieses Dienstes (`"deferred": "service_unavailable"`), statt auf jedes zu warten. Eine Nachricht,
  die am Dienst gescheitert ist, bevor Redmine sie verarbeitet hat, bleibt ungelesen im Postfach,
  statt in den Fehlerordner zu wandern.
  Aufrufe an Microsoft Graph geben nach 20 statt 60 Sekunden auf (Laden und Senden einer Mail behalten
  60), und der Abruf des Graph-Tokens hat eigene Timeouts. Der Abgleich der Phishing-Feeds, der mit
  `fetch_all` mitläuft, startet als Hintergrundjob, wenn ein Feed fällig ist; im Request lud und
  importierte er Zehntausende URLs und hielt ihn minutenlang auf. Die Sperre liegt in Redmines Cache:
  Der Standard-Dateicache deckt einen Server ab; bei mehreren Anwendungsservern einen gemeinsamen Cache
  (Redis oder Memcached) einrichten, siehe README.

### Hinzugefügt

- **Die Automatisierungs-Keys gehen auch als Header.** `fetch_all`, `sla_check` und `maintenance`
  nehmen `Authorization: Bearer <key>` an; `?key=` funktioniert weiter, landet als Query-String aber in
  Proxy- und Zugriffslogs.

### Hinzugefügt

- **Antworten können die vorherige Nachricht mitschicken, wie ein Mailprogramm beim Antworten (#64).**
  Das Antwortformular hat ein Kästchen *Vorherige Nachricht anhängen*, angehakt, sobald das Ticket
  eine vorherige Mail hat. Unter der Signatur trägt die Mail dann die letzte Nachricht des Verlaufs
  — die letzte Mail des Kunden oder unsere letzte Antwort — mit einem Kopf im Stil von Outlook
  (Von, Gesendet, An, Cc, Betreff) und ihrem ursprünglichen HTML, kein mit `>` zitierter Text. Nur
  diese eine Nachricht wird angehängt: Sie enthält den älteren Verlauf bereits. Die Notiz am Ticket
  bleibt genau so, wie sie geschrieben wurde; der angehängte Teil steht nur in der Mail. Eingehende
  Mails kommen aus der archivierten `.eml` (bevorzugt der HTML-Teil, sonst der Text), verlieren
  Skripte, Frames, Formulare, Event-Handler und `javascript:`-Links und behalten Tabellen, Schriften
  und Inline-Styles; ihre eingebetteten Bilder werden den Anhängen des Tickets zugeordnet und wie
  jedes andere Antwortbild inline verschickt, ein Bild ohne Zuordnung entfällt. Autoresponder und
  Rückfrage der Vollständigkeitsprüfung sind keine Mails des Verlaufs und werden übersprungen.
  Kopfbeschriftungen und Datum folgen der Sprache des Bearbeiters. Ohne Haken bleibt die Mail wie
  bisher.
- **Antworten der Bearbeiter werden als `.eml` am Ticket archiviert.** Jede Antwort aus dem
  Antwortformular und jede Initialmail wird als `sent_mail_<Zeitstempel>.eml` (Anhangsbeschreibung *Sent E-Mail*) ohne
  ihren Bcc-Header abgelegt und mit dem Nachrichtenprotokoll der Antwort verknüpft — das ausgehende
  Gegenstück zu *Original E-Mail*. Die nächste Antwort zitiert sie von dort. Antworten aus älteren
  Versionen greifen auf ihre Journal-Notiz zurück. Das Ablegen der Kopie macht aus einer versendeten
  Antwort nie einen Fehler. KI-Zusammenfassung und Vollständigkeitsprüfung überspringen diese Kopien
  wie die Originalmails.

### Behoben

- **Zitate sagen bei Kundenmails nicht mehr „Anonym schrieb am".** Eine Mail eines Absenders ohne
  Redmine-Konto wird unter dem anonymen Benutzer abgelegt, und der *Zitieren*-Button nannte diesen
  Benutzer im Kopf der originalen Mail und jeder Antwort per Mail. Jetzt nennt er den
  Helpdesk-Kontakt, von dem die Mail kam (seinen Namen, oder seine Adresse, wenn er keinen hat).
  Absender mit Redmine-Konto behalten ihren Kontonamen.

### Geändert

- **Die Tests laufen auch auf MySQL und PostgreSQL.** Die CI führt die Suite für jede unterstützte
  Redmine-Version auf MariaDB aus und für die älteste und die neueste (5.1 und 7.0) zusätzlich auf
  MySQL 8.4 und PostgreSQL 17.

## [0.24.2] - 2026-11-04

### Behoben

- **Die Plugin-Einstellungsseite schickt ohne RedmineUP Helpdesk keine fehlschlagende Abfrage mehr.**
  Die Zählung der zu reparierenden Alt-Mails fragte RedmineUPs Tabelle `helpdesk_tickets` auch dort
  ab, wo es sie nicht gibt, und verschluckte den Fehler, sodass jeder Aufruf der Seite eine
  fehlgeschlagene Anweisung im Datenbank-Log hinterließ. Innerhalb einer Transaktion, wie in den
  Tests, lehnt PostgreSQL danach jede weitere Abfrage ab, und die Seite brach ab. Diese Zählung und
  die der Alt-Kontakte prüfen jetzt zuerst, ob die Tabelle existiert.

- **Das Upgrade auf MySQL bleibt nicht mehr bei Migration 007 stehen.** Der Schritt, der doppelte
  Kontakte zusammenführt, löschte aus `helpdesk_contacts` mit einer Unterabfrage auf dieselbe
  Tabelle, die MySQL ablehnt (Fehler 1093, *You can't specify target table ... for update in FROM
  clause*); MariaDB akzeptiert sie. Die Unterabfrage läuft jetzt über eine abgeleitete Tabelle, wie
  es Migration 063 bereits tut, sodass die Migration auch auf MySQL 8 durchläuft. Auf MariaDB ändert
  sich nichts.
  Beigetragen von [@francescopotenziani](https://github.com/francescopotenziani).
  ([#60](https://github.com/expertZentrale/redmine_expert_helpdesk/issues/60),
  [#61](https://github.com/expertZentrale/redmine_expert_helpdesk/pull/61))

## [0.24.1] - 2026-11-04

### Behoben

- **Die Hinweise auf Fremdkomponenten sind vollständig.** *Komponenten von Drittanbietern* im README
  nennt neben Chart.js und chartjs-plugin-datalabels auch die mitgelieferten Bootstrap Icons, Tabler
  Icons und die in Chart.js enthaltene Bibliothek @kurkle/color, jeweils mit Copyright-Zeile, und
  enthält den Text der MIT-Lizenz. Icon-Sprite und Stylesheets tragen die Copyright-Zeilen neben den
  eingebetteten Icon-Pfaden.

## [0.24.0] - 2026-11-02

### Hinzugefügt

- **Spanisch, Französisch, Italienisch und Portugiesisch.** Die Oberfläche gibt es in sieben
  Sprachen: `es`, `fr`, `it`, `pt` (Portugal) und `pt-BR` (Brasilien) neben Englisch und Deutsch.
  Redmine zeigt jedem Benutzer die Sprache seines Kontos (oder die Standardsprache, wenn sie für
  angemeldete Benutzer erzwungen ist) und fällt für jede andere auf Englisch zurück. Texte an Kunden
  bleiben unverändert: Die Standardtexte für Autoresponder und Rückfrage sowie die KI-Antwortentwürfe
  bleiben deutsch, und der Zitat-Kopf folgt weiter der Sprache des antwortenden Agenten.
- **Die Sprachdateien werden getestet.** `test/unit/locale_files_test.rb` schlägt fehl, wenn einer
  Sprache ein Schlüssel aus `en.yml` fehlt, sie einen hat, den `en.yml` nicht hat, die Reihenfolge
  abweicht oder ein `%{…}`-Platzhalter oder ein `{{Makro}}`-Name verloren geht.

### Geändert

- **Die letzten nur deutschen Oberflächentexte kommen aus den Sprachdateien.** Die Ordnerauswahl im
  Postfach-Formular (Laden, Anlegen, Rückfrage und Fehlermeldungen), die Azure-Berechtigungshinweise
  in den zentralen Einstellungen, die Anhangzahl in der Kopfleiste des Tickets, der Schließen-Knopf
  einer fehlgeschlagenen Antwort und die Fehlermeldungen der KI-, Microsoft-Graph-, Qdrant- und
  Phishing-Feed-Clients waren fest deutsch im Code. Ein an einem Postfach oder Feed gespeicherter
  Fehler behält die Sprache des Laufs, der ihn geschrieben hat.

## [0.23.2] - 2026-11-02

### Behoben

- **Uploads und Mailabrufe suchten 1,5–2,5 s in der Tabelle der Anhänge.** Nach jedem neuen Anhang
  sucht Redmine eine gleiche, bereits gespeicherte Datei, um sie mitzunutzen (gleicher Digest und
  gleiche Größe), und der Kern hat dafür keinen Index. Jeder Upload, jede importierte Mail (jede
  behält ihre `.eml`) und jede Bearbeiter-Antwort mit Datei durchlief deshalb die ganze Tabelle
  `attachments`: 1,6 s pro neuer Datei bei 600.000 Anhängen in Produktion. Migration 069 legt einen
  Index auf `attachments (digest, filesize)` unter eigenem Namen an und überspringt ihn, wenn es einen
  solchen Index schon gibt (`db/migrate/069_add_digest_index_to_attachments.rb`). Die Prüfung der
  KI-Zusammenfassung auf Signatur-Logos, die auf anderen Tickets wiederkehren, sucht Anhänge ebenfalls
  über den Digest und nutzt denselben Index.

## [0.23.1] - 2026-10-30

### Behoben

- **Ticketseiten mit Kunde waren langsam, bei häufigen Kunden bis zu einige zehn Sekunden.** Die
  *Bisherigen Tickets* in der Seitenleiste (und die Kundenseite) fragten „Tickets mit einer Mail
  dieses Kunden **oder** mit ihm verknüpft“ als eine Abfrage mit zwei Unterabfragen ab — eine Form,
  die MariaDB mit einem Durchlauf über die ganze Tabelle `issues` beantwortet: auf einer Datenbank in
  Produktionsgröße 0,2 s bei einem einmaligen Kunden und 25–30 s bei einem Kunden mit einigen hundert
  Tickets, bei jedem Aufruf ihrer Tickets und für jeden Bearbeiter. Die Ticket-IDs werden jetzt
  zuerst mit zwei indizierten Abfragen gesammelt (`HelpdeskContact#issue_ids`) und die Tickets über
  ihre ID geladen, und die Seitenleiste führt die Abfrage einmal statt zweimal aus
  (`app/models/helpdesk_contact.rb`, `app/views/helpdesk/_issue_sidebar.html.erb`,
  `app/controllers/helpdesk_contacts_controller.rb`). Eingeführt in 0.22.0 mit den Übergabe-Tickets.
- **Ticketseiten waren für Helpdesk-Manager und Administratoren langsam.** Die Entscheidung, welche
  Anhänge die *Sperrlisten*-Schaltfläche bekommen, suchte die Anhänge des Tickets und seiner
  Journale mit einer `OR`-Abfrage, die die ganze Tabelle `attachments` durchlief (0,5–2,5 s bei
  600.000 Anhängen, auf jeder Ticketseite). Jetzt sind es zwei indizierte Abfragen
  (`lib/redmine_expert_helpdesk/attachment_blacklist.rb`). Eingeführt in 0.13.0.
- **Ticketlisten führten pro Zeile ein bis zwei zusätzliche Abfragen aus**: die Hervorhebung
  *Wartet auf Bearbeiter* sowie die Kunden- und SLA-Spalten lasen die Ticket-Infos (und den Kunden)
  jeder Zeile einzeln. Die Liste lädt sie jetzt für die ganze Seite mit einer Abfrage (zwei mit einer
  Kundenspalte) (`lib/redmine_expert_helpdesk/patches/issue_query_preload_patch.rb`,
  `lib/redmine_expert_helpdesk/patches/issue_patch.rb`). Das gilt für die Ticketliste, die
  Ticket-Blöcke auf *Meine Seite*, Gantt, Kalender und Exporte. Geladen wird bei der ersten Zeile,
  die die Daten liest; wer sie nie liest (die REST-API), führt dafür keine Abfrage aus. Der Block *Wartet auf Bearbeiter* auf *Meine Seite* lädt seine Zeilen selbst und lädt
  sie jetzt ebenso vor, und seine Liste einmal statt zweimal
  (`app/views/my/blocks/_helpdesk_awaiting_agent.html.erb`).

## [0.23.0] - 2026-10-19

### Hinzugefügt

- **REST-API für die Wissensbasis.** Alles, was der Reiter *Wissensbasis* kann, steht jetzt unter
  `/projects/:id/helpdesk/kb_entries` und `/helpdesk/kb_entries/:id` bereit (JSON und XML): Liste
  mit Status-, Text- und Ticketfilter, Anzeigen, Anlegen, Bearbeiten, Freigeben, Ablehnen, Löschen
  sowie die Hintergrundjobs *reindex* und *reextract*. Dieselben Berechtigungen wie im Reiter
  (`view/edit/manage_helpdesk_kb`). Jede Änderung meldet, ob der Vektor-Store sie übernommen hat
  (`vector_sync`) – ein freigegebener Eintrag, dessen Einbettung fehlschlug, wäre sonst unbemerkt
  nicht auffindbar. Siehe `API.md`.

### Behoben

- **Überlappende Änderungen an einem Wissensbasis-Eintrag** (Reiter, Ticket-Seitenleiste, Index-Neuaufbau
  und jetzt die REST-API) konnten sich gegenseitig rückgängig machen: Ein Ablehnen oder Löschen während
  der Einbettung eines anderen Requests ließ den Eintrag durchsuchbar oder einen verwaisten Vektor zurück,
  ein spätes Ablehnen konnte den Vektor einer neueren Freigabe löschen. Abgleich und Löschen laufen jetzt
  je Eintrag nacheinander und richten sich nach dem aktuellen Stand des Eintrags.
- **Freigeben in der Ticket-Seitenleiste** meldet jetzt, wenn der Eintrag nicht eingebettet werden konnte,
  statt immer Erfolg anzuzeigen.

## [0.22.0] - 2026-10-18

### Dokumentation

- **`EMAIL_FLOW.de.md`** (englisch `EMAIL_FLOW.md`): Diagramme aller Mailabläufe – Abruf, Filter,
  Antwort oder neues Ticket, was mit dem Ticket passiert, Mails an mehrere Projekte, ausgehende
  Mails –, jeweils mit den Einstellungen, die den Weg verändern, dazu eine Übersicht all dieser
  Einstellungen und wo sie gepflegt werden.

### Behoben

- **Anzeigenamen in Anführungszeichen in der Initialmail.** *Neues Helpdesk-Ticket* und *Kontakt
  zuordnen* trennten die Empfängerfelder an jedem Komma, `"Doe, Jane" <jane@doe.com>` zerfiel also,
  und die erste An-Adresse war nie gültig. Sie trennen jetzt wie das Antwortformular.
- **Eine interne Notiz lässt sich speichern, nachdem eine Antwort angehalten wurde.** Schlug das
  Senden fehl oder hielt das Formular die Antwort wegen einer fehlenden Auswahl an, bewirkte das
  Abwählen der Mail, um nur die Notiz zu speichern, nichts: Redmines Schutz vor doppeltem Absenden
  hatte den angehaltenen Versuch mitgezählt.
- **Kontakt zuordnen prüft, ob der Bearbeiter das Ticket sehen darf.** Das Formular prüfte nur die
  Projektberechtigung; ein Bearbeiter, der nur eigene Tickets sehen darf, konnte so Beschreibung und
  Anhänge eines fremden Tickets per Mail verschicken – und mit der Übergabe kopieren –, indem er
  dessen Nummer absendete.
- **Eine fehlgeschlagene Initialmail eines neuen Tickets wird gemeldet.** Sie landete nur im Log,
  und der Bearbeiter hielt sie für zugestellt; die Ticketseite zeigt den Fehler jetzt an.
- **Die Helpdesk-Felder im Formular für neue Tickets überstehen ein Neuladen.** Ein Trackerwechsel
  oder ein nicht speicherbares Ticket leerte sie, und der Haken *Als E-Mail an Kunden senden* blieb
  danach wirkungslos.
- **Ein Postfach führt nur noch Tickets seines eigenen Projekts fort** – zuschaltbar, experimentell. Redmines `MailHandler`
  folgt einem `[#id]`-Betrefftag oder einer Redmine-/Helpdesk-Message-ID in
  `In-Reply-To`/`References` in jedes Projekt, und die Thread-Suche des Plugins durchsuchte ebenfalls
  alle Projekte. Eine Mail an die Adresse von Projekt B zu einem Ticket aus Projekt A wurde deshalb
  an das Ticket von A angehängt, statt in B ein Ticket zu werden – und da Mails ohne
  Berechtigungsprüfung übergeben werden, konnte jeder Absender, der eine Ticketnummer kannte, in
  dieses Ticket schreiben, auch in privaten Projekten und Projekten ohne Helpdesk-Modul.
  Thread-Marker auf Tickets anderer Projekte (Unterprojekte eingeschlossen) werden jetzt entfernt,
  bevor der `MailHandler` die Mail sieht, sodass sie zum Ticket im Projekt des Postfachs wird; Marker
  des eigenen Projekts bleiben, normale Antworten sind nicht betroffen. Ein Betrefftag auf ein nicht
  existierendes Ticket wird ebenfalls entfernt – die Mail wurde bisher abgelehnt und landete im
  Skipped-Ordner. Message-IDs ohne spitze Klammern, verschachtelte Tags wie `[#[#4]4]` und
  Forum-Antwort-Tags (`[Forum - msg45]`, über die eine Mail in ein Forenthema schreiben konnte) sind
  ebenfalls abgedeckt. Die am Ticket angehängte `.eml` behält die Header so, wie sie angekommen sind.
  Ein Betreff mit mehr als 20 Ticketnummern, mehr als fünf Ebenen Verschachtelung oder mehr als 998
  Zeichen verliert alle Tags (und eckigen Klammern) ohne Nachschlagen, ein präparierter
  Betreff kann den Abruf also nicht aufhalten; ebenso werden `In-Reply-To`/`References` mit mehr als
  50 Message-IDs ungeprüft verworfen.
  Ein Ticket, das über ein Postfach eröffnet und später in ein anderes Projekt verschoben wurde,
  erhält die Antworten des Kunden weiterhin. **Standardmäßig aus**, weil es ändert, in welchem Ticket
  eine Mail landet: einschalten unter *Administration → Plugins → Redmine expert Helpdesk →
  Konfigurieren → Experimentell → Antworten nur im Projekt des Postfachs zuordnen*; solange es aus
  ist, werden Mails zugeordnet wie bisher.
- **Dieselbe Mail landet nicht mehr doppelt in einem Projekt.** Eine Mail an zwei Postfächer eines
  Projekts, oder an zwei Projekte, von denen eines dem Thread des anderen folgte, wurde je Postfach
  einmal ergänzt. Mit projektbezogener Zuordnung wird eine Message-ID, die das Projekt schon
  erhalten hat, übersprungen; ein
  anderes Projekt, das dieselbe Mail erhält, ist kein Duplikat und bekommt sein eigenes Ticket.
- **Antworten auf Agentenantworten werden wieder per Message-ID gefunden.** Ausgehende Nachrichten
  speichern ihre Message-ID mit spitzen Klammern, eingehende ohne; die Thread-Suche suchte nur die
  nackte Form und fand eine Agentenantwort deshalb nie – sie funktionierte nur, solange der Betreff
  noch das `[#id]`-Tag trug.

### Hinzugefügt

- **Experimentelle Einstellungen, gerahmt.** Die Plugin-Einstellungen erhalten einen Abschnitt
  *Experimentell* mit gelbem Warnrahmen für die Schalter, die ändern, wie Mails zugeordnet oder
  zugestellt werden – projektbezogene Zuordnung und Übergabe; der Übergabe-Schalter im Projekt trägt
  denselben Rahmen.
- **Übergabe an ein anderes Projekt statt einer Mail (experimentell).** Zentraler Schalter
  *Übergabe an andere Projekte aktivieren* plus *An Übergaben teilnehmen* je Projekt (Migration 067);
  beide Projekte müssen teilnehmen. Nennt eine Antwort die Helpdesk-Adresse eines teilnehmenden
  Projekts, wird diese Adresse aus der Mail genommen und der Bearbeiter gefragt, was übergeben wird –
  nur die Notiz mit ihren Anhängen oder die komplette Historie (Beschreibung, öffentliche Notizen, alle
  Anhänge; private Notizen bleiben zurück). Das Ticket wird dort direkt angelegt: mit dem Bearbeiter als
  Autor, den Standardwerten des Postfachs, dem Kunden als Kontakt, in Beziehung zum Ausgangsticket, und
  eine Zeile in der Notiz des Ausgangstickets nennt es. Übrige Empfänger werden wie bisher gemailt;
  schlägt diese Mail fehl, wird die Übergabe zurückgenommen, aber nie, nachdem die Mail
  raus ist. *Neue Tickets zuweisen an* des Zielprojekts gilt. Ein bewusst geleertes An bleibt leer,
  eine Übergabe an eine CC-Adresse mailt also niemanden. Bilder des Tickets, die die Notiz zitiert,
  gehen mit, und Bildverweise im kopierten Text zeigen auf die Kopien. Die Benachrichtigung des
  Zielteams geht erst raus, wenn die Übergabe endgültig ist. Ein nur per BCC erreichtes Ziel bleibt
  aus einer öffentlichen Notiz heraus. Der Bearbeiter muss das Ausgangsticket sehen dürfen. Der Kontakt des Kunden im
  Zielprojekt führt das Ticket sofort, schon bevor eine Mail von ihm dort ankommt. Ein übergebenes
  Ticket, das in ein drittes Projekt weiterverschoben wird, erhält Antworten über das Postfach, an
  das es übergeben wurde, weiterhin (Migration 068). Als Ziel werden nur Projekte angeboten, die der
  Bearbeiter sehen darf – die Adresse jedes anderen Projekts bleibt ein normaler Empfänger, und das
  Formular erfährt sie nie. Ohne Helpdesk-Standardzuweisung gilt Redmines Projektstandard, sofern
  zuweisbar. Kontaktverläufe zeigen nur Tickets, die der Betrachter sehen darf. Jedes teilnehmende Projekt erhält ein
  Ticket, egal wie viele seiner Postfächer genannt sind; eine Antwort, nach der nur BCC-Empfänger übrig
  blieben, wird abgelehnt, bevor etwas übergeben wird.
- **Übergabe aus einem neuen Ticket und aus *Kontakt zuordnen* (experimentell).** Die Initialmail
  (*Neues Helpdesk-Ticket* und *Kontakt zuordnen* an einem Ticket ohne Kontakt) übergibt wie eine
  Antwort: Die Helpdesk-Adresse eines teilnehmenden Projekts verlässt An/CC/BCC, und das Ticket wird
  dort direkt angelegt. Zu wählen gibt es nichts – das andere Projekt erhält, was die Mail enthalten
  hätte: Betreff, Text und alle Anhänge des Tickets. Die erste verbleibende An-Adresse wird Kunde,
  das Postfach eines anderen Teams wird also nicht mehr Kunde des Tickets. Das Formular zeigt schon
  beim Tippen, was passieren wird: welche Projekte das Ticket erhalten, wer Kunde wird, und eine
  Warnung, wenn niemand in An übrig ist. Ein Haken verschiebt dann den ersten CC-Empfänger nach An;
  ohne ihn wird das Speichern blockiert, weil weder gemailt noch übergeben würde. Stehen in An nur
  Übergabe-Adressen, gibt es keine Mail und keinen Kunden, und das Formular sagt das. Schlägt die
  Mail fehl, bleibt die Übergabe bestehen, und der Bearbeiter erfährt beides. Das Ausgangsticket
  erhält eine Notiz mit den neuen Tickets (privat, wenn ein Ziel nur per BCC erreicht wurde).
- **Details der Übergabe.** Ein nur per BCC erreichtes Ziel wird nicht mehr mit dem Ausgangsticket
  verknüpft – die Beziehung zeigte den Lesern des Ausgangstickets, wer das Thema noch erhalten hat.
  Text aus einem KI-Entwurf geht als eigene, entsprechend markierte Notiz über, mit einem Platzhalter
  in der Beschreibung, damit Wissensbasis und Antwortvorschläge des Zielprojekts ihn nicht als
  Eingabe nehmen; seine Bilder zeigen ebenfalls auf die Kopien. Das vorläufige Ticket wird an sich selbst stummgeschaltet statt Mails für den ganzen
  Prozess abzuschalten (was Mails anderer Anfragen verschlucken konnte), und es kommt erst in die
  Wissensbasis, wenn die Übergabe endgültig ist. *Letztes Ticket* in der Kundenliste berücksichtigt
  auch verknüpfte Tickets: Ein Kontakt, der nur eine Übergabe erhalten hat, zeigt deren Datum statt
  „–“, und die Sortierung folgt demselben Datum. Eine nach einer fehlgeschlagenen Mail
  zurückgenommene Übergabe wird nur gelöscht, solange niemand daran gearbeitet hat; eine mit
  Änderung, Notiz oder gebuchter Zeit bleibt, und die Fehlermeldung nennt sie.
- **Projektübergreifende Verweise für eine Mail an mehrere Projekte** (bei eingeschalteter
  projektbezogener Zuordnung). Das Ticket wird mit dem
  Ticket des anderen Projekts in Beziehung gesetzt (*verwandt mit*) – mit dem, auf das die
  entfernten Marker zeigten, und mit dem, das ein anderes Projekt aus derselben Mail angelegt hat. Einem entfernten Marker wird nur
  in ein Projekt mit Helpdesk-Modul gefolgt, da jeder eine Ticketnummer in einen Betreff schreiben
  kann. Die Beziehung wird still angelegt, ohne Historieneintrag und Benachrichtigung.
  Redmine zeigt eine Beziehung nur Benutzern, die beide Tickets sehen dürfen. Die Ticket-Seitenleiste
  listet unter *Auch zugestellt an* die anderen Helpdesk-Adressen, an die die Mail ging, und nennt
  das Projekt nur, wenn der Betrachter es sehen darf. Die Beziehung setzt Redmines
  *Ticket-Beziehungen zwischen Projekten erlauben* voraus; ohne die Einstellung wird nichts verknüpft.

## [0.21.0] - 2026-10-14

### Hinzugefügt

- **Denkmodus für KI-Zusammenfassungen abschaltbar**, zentral und je Projekt (zentrale Einstellung
  / aus / erlaubt; Migration 066). Ein Reasoning-Modell hinter dem eigenen Endpunkt steckte
  gelegentlich seine ganze Ausgabe in `reasoning_content` und lieferte eine leere Antwort, sodass
  das Ticket keine Zusammenfassung bekam (*Leere Antwort vom KI-Provider*). Abgeschaltet senden
  Zusammenfassungs-Anfragen `chat_template_kwargs: {"enable_thinking": false}` (vLLM/SGLang,
  z. B. Qwen3). Nur der eigene Endpunkt sendet das Feld; Anfragen an OpenAI und Anthropic bleiben
  unverändert. Auch in der Projekteinstellungs-API als `ai_summary_disable_thinking`. Beide
  Einstellungsseiten warnen, wenn der Denkmodus aus ist, während Wissensbasis-Vorschläge in die
  Zusammenfassung einfließen: Ohne Denkphase ergänzte das Modell in 9 von 20 Testtickets einen
  unpassenden oder leeren Lösungsvorschlag (mit Denkmodus: 0).
- **Zusammenfassungen werden bei leerer Antwort einmal wiederholt.** Mit erlaubtem Denkmodus und
  eigenem Endpunkt wird eine leere Antwort (`EmptyResponseError`) ohne Denkmodus und ohne
  Wissensbasis-Block erneut angefragt, weil das Modell diesen ohne Denkphase schlecht beurteilt.
  Die Notiz weist darauf hin, und die Vorschläge in der Seitenleiste bekommen für diesen Lauf keine
  Bewertung. Andere Fehler werden nicht wiederholt.

## [0.20.4] - 2026-10-06

### Hinzugefügt

- **Detailgrad für die Wissensbasis-Extraktion.** Der Extraktions-Prompt ließ das Modell Problem
  und Lösung verallgemeinern und verwarf damit genau das, was entscheidet, ob eine frühere Lösung
  passt — Anwendungsnamen, Versionen, Fehlercodes, Pfade, Systeme. Eine neue Einstellung bietet drei
  Stufen: *Allgemein* (bisheriges Verhalten, weiterhin Standard), *Spezifisch* (behält
  Anwendungs-/Produktnamen, Versionen, Fehlercodes und -meldungen) und *Sehr spezifisch* (zusätzlich
  Pfade, Server-/Freigabenamen, Konfigurationswerte und die genaue Reihenfolge der Schritte).
  Auf jeder Stufe, auch Allgemein, und angehängt an eigene zentrale oder Projekt-Prompts weist der Prompt das Modell jetzt an, Zugangsdaten und personenbezogene Daten wegzulassen. Das zentrale Feld
  Extraktions-Prompt ist jetzt standardmäßig leer und nutzt den eingebauten Prompt der gewählten
  Stufe; eine gespeicherte Kopie des alten Standards gilt als nicht angepasst.
- **Extraktions-Einstellungen pro Projekt.** Projekte können im Wissensbasis-Abschnitt des
  Helpdesk-Reiters und per REST-API einen eigenen Detailgrad und Extraktions-Prompt festlegen
  (zentral verwenden / erweitern / ersetzen, wie bei den anderen KI-Prompts; `kb_extract_detail`,
  `kb_extract_prompt_mode`, `kb_extract_prompt`, nur lesend `effective_kb_extract_detail`).
- **Neu-Extraktion bestehender Einträge.** *Einträge neu extrahieren* im Reiter Wissensbasis
  (`manage_helpdesk_kb`) und `rake redmine_expert_helpdesk:kb_reextract [PROJECT=…] [ALL=1]`
  extrahieren mit der aktuellen Stufe neu. Einträge behalten ihren Status (ein Lauf ohne Lösung lässt den
  Eintrag unverändert; ein übersprungener Eintrag, der jetzt eine Lösung liefert, wird wie ein neuer behandelt); von Personen kuratierte Einträge bleiben unberührt. Migration 065 speichert die Stufe je Eintrag.

### Geändert

- Die KI-Zusammenfassung vergleicht Anwendung, Version, Fehlercode, Pfade und Systeme der
  Wissensbasis-Fälle mit dem aktuellen Ticket und nennt Unterschiede, wenn mehrere passen.
- Der kundengerichtete Antwortvorschlag wird angewiesen, keine internen Details (Hosts, IPs,
  Netzwerkpfade, Konten, andere Kunden) aus Wissensbasis-Fällen zu übernehmen.

### Behoben

- **Die Wissensbasis-Extraktion verwarf Antworten mit Windows-Pfaden.** Ein wörtlich übernommener
  Pfad (`\\SRV01\Share\Config`) enthält Backslashes, die keine gültigen JSON-Escapes sind; der
  strengere JSON-Parser aktueller Ruby-Versionen lehnte die ganze Antwort ab, und das Ticket bekam
  stillschweigend keinen Eintrag — gemessen bei 5 von 16 Antworten zu einem Ticket mit UNC-Pfad.
  Pfade wie `C:\new\test` waren schlimmer: Sie wurden geparst, mit `\n`/`\t` als Zeilenumbruch und
  Tabulator. Pfad-Token (Laufwerk, UNC, Registry-Zweig, `%VAR%`) werden jetzt vor dem Parsen repariert (Zeilenumbrüche sonst bleiben erhalten), die feineren Detailgrade bitten das
  Modell, sie zu maskieren, und eine weiterhin ungültige Antwort wird geloggt.

## [0.20.3] - 2026-10-01

### Behoben

- **Ein als Text gelesener Anhang konnte die ganze KI-Zusammenfassung abbrechen.** Text-Anhänge
  wurden als rohe Bytes gelesen, die Ruby dann nicht mit dem UTF-8-Prompt zusammenfügen wollte
  (`Encoding::CompatibilityError`) – der Job protokollierte den Fehler, das Ticket bekam gar keine
  Zusammenfassung. Jede Textdatei mit Umlaut löste das aus, ebenso eine `.zip`, die Outlook als
  `text/plain` ausgewiesen hatte. Anhang-Text wird jetzt als UTF-8 gelesen (Windows-1252 als
  Rückfall, ein an der Größengrenze abgeschnittenes Zeichen entfällt), tatsächlich binäre Inhalte
  werden übersprungen, statt als Rauschen an das Modell zu gehen. Ein übersprungener Anhang wird als
  `[helpdesk][ai][debug] attachment-text … skipped=binary` protokolliert (Level gemäß `ai_log_level`),
  sodass nachvollziehbar ist, wenn eine Zusammenfassung eine Datei ausgelassen hat.

## [0.20.2] - 2026-10-01

### Behoben

- **Die Seitenleiste empfahl ein anderes Ticket als die KI-Zusammenfassung.** Beide gehen von
  denselben Treffern der Wissensbasis aus, aber das Modell der Zusammenfassung liest Problem und
  Lösung und nennt nur den passenden Fall, während die Seitenleiste die Treffer stur nach Score
  sortierte — so konnte ein unpassender Eintrag „neuen Benutzer anlegen“ oben stehen, während die
  Zusammenfassung richtig die Lösung über die Teams-Warteschlange vorschlug. Das Urteil der
  Zusammenfassung wird jetzt an den Vorschlägen gespeichert (Migration 064): Der genannte Fall steht
  oben und ist mit *in der KI-Zusammenfassung* markiert, die übrigen sind ausgegraut; nennt sie
  keinen, sagt die Seitenleiste das.
- **Die Wissensbasis wurde mit der ganzen Mail samt Signatur durchsucht.** Eine zweizeilige Bitte
  unter einer langen Signatur (Telefon, Links, Social-Icons) traf Einträge über die Signatur statt
  über das Anliegen. Gesucht wird jetzt mit Betreff und dem, was der Kunde geschrieben hat:
  zitierter Verlauf, alles ab der Grußzeile („Viele Grüße“, „Best regards“, …), Links, Adressen,
  Telefonnummern und Bildmarker fallen weg. Die Zusammenfassung selbst sieht weiterhin die ganze
  Mail.

### Hinzugefügt

- **Die Seitenleiste zeigt an, wenn der Reranker nicht genutzt wurde.** Ein konfigurierter, aber
  nicht erreichbarer Reranker fiel still auf die Vektor-Reihenfolge zurück; die Seitenleiste weist
  jetzt mit „Reihenfolge nur nach Textähnlichkeit“ darauf hin.

## [0.20.1] - 2026-10-01

### Geändert

- **Die Plugin-Website aktualisiert sich beim Release selbst.** Der Release-Workflow stößt nach
  dem Veröffentlichen einen Neubau von <https://redmine-plugins.expert.de> an, sodass eine neue
  Version samt Download-Links dort binnen Minuten erscheint statt erst beim wöchentlichen Lauf.

### Behoben

- **Beim Löschen eines Tickets blieben seine Helpdesk-Daten zurück.** Nur das plugin-eigene
  `DELETE /helpdesk/tickets/:id` räumte auf; beim Löschen über Redmine selbst (Ticketseite,
  Sammellöschung, Löschen des Projekts) blieb der Ticket-Info-Datensatz stehen, und die
  Nachrichten zeigten weiter auf ein Ticket, das es nicht mehr gibt. Jetzt gehören beide zum
  Ticket und werden mit ihm gelöscht.
  ([#47](https://github.com/expertZentrale/redmine_expert_helpdesk/issues/47))
- **`DELETE /helpdesk/tickets/:id` schlug bei jedem Ticket mit Mails fehl.** Es versuchte, die
  Nachrichten vom Ticket zu lösen, was das Schema nicht zulässt (`issue_id` ist `NOT NULL`), und
  antwortete mit 500. Die Nachrichten werden jetzt mit dem Ticket gelöscht; die API-Referenz
  („detached“) ist korrigiert.
- **Beim Löschen eines Projekts blieben seine Kontakte zurück** — in keiner Liste sichtbar und
  über die API nicht löschbar, nicht einmal für Administratoren (403). Die Kontakte eines Projekts
  werden jetzt mit ihm gelöscht.
  ([#46](https://github.com/expertZentrale/redmine_expert_helpdesk/issues/46))
- **Migration 063 räumt auf, was frühere Löschvorgänge hinterlassen haben:** Ticket-Infos und
  Nachrichten gelöschter Tickets sowie Kontakte gelöschter Projekte.

## [0.20.0] - 2026-09-30

### Hinzugefügt

- **Empfänger der Erst-Mail in der Ticket-Kopfzeile (#43).** Wird ein Ticket aus einer E-Mail
  erstellt, die auch an weitere Personen ging, zeigt die Info-Leiste neben dem Absender eine Pille
  `An +1 | CC +2`: `+N` zählt die Personen außer dem Postfach, das die Mail empfangen hat. Hover,
  Klick oder Enter (echter Button mit `aria-expanded`) öffnet ein Popover mit allen An- und
  CC-Adressen, das eigene Postfach ist als *dieses Postfach* markiert — so sieht man sofort, ob der
  Kunde mehrere Support-Postfächer angeschrieben oder Kollegen in Kopie genommen hat. Bisher standen
  die Adressen nur im Tooltip des Brief-Icons.

### Geändert

- **Eingehende Antworten im Verlauf nutzen dieselbe Empfänger-Pille.** Die getrennten Tags
  `An +1` / `CC +1` in den Journal-Überschriften werden durch die Pille ersetzt. Die Zählung ändert
  sich mit: `+N` ist jetzt die Anzahl der Personen außer unserem Postfach (eine CC-Zeile mit zwei
  Adressen zeigt `CC +2`, bisher `CC +1`).

## [0.19.0] - 2026-09-28

### Hinzugefügt

- **Wartungsmodus für Upgrades und Herunterskalieren.** Ein Schalter unter *Administration →
  Plugins → expert Helpdesk* (oder `POST /helpdesk/maintenance?key=…&enabled=1|0` mit dem
  Mailabruf-API-Key) pausiert jeden Mailabruf: `fetch_all` liefert `{"maintenance": true}`, ohne
  ein Postfach anzufassen, der Button *Mails jetzt abrufen* im Projekt zeigt nur einen Hinweis, und
  ein bereits laufender Abruf hört vor der nächsten Nachricht auf. `GET /helpdesk/maintenance`
  listet die noch laufenden Abrufe aller Pods (Hostname, Postfach, erledigte Nachrichten, Heartbeat)
  und meldet `"safe_to_stop": true`, sobald keiner mehr übrig ist – ein Upgrade-Skript kann darauf
  warten, statt dass jemand Logs liest. Migration 062 legt die Tabelle `helpdesk_fetch_runs` an, die
  laufende Abrufe über alle Replikas sichtbar macht.

## [0.18.1] - 2026-09-28

### Behoben

- **Ticket-Statistik: Agenten-Tabelle zeigt nur Projektmitglieder.** Benutzer, die nicht Mitglied
  des Projekts sind (z. B. ein Administrator, der einmal eine Notiz geschrieben hat, ehemalige
  Mitglieder, gelöschte Benutzer), erhalten keine Zeile mehr in der Agenten-Tabelle. Benutzer, die
  über eine Gruppe zum Projekt gehören, zählen weiterhin. Ihre Tickets bleiben in allen übrigen
  Kennzahlen enthalten; die Zeile „nicht zugewiesen" bleibt unverändert.

### Dokumentation

- **Reranker einstellen, mit gemessenen Zahlen.** Der Wissensbasis-Abschnitt der README enthält jetzt
  ein durchgerechnetes Beispiel: 22 synthetische Einträge und 12 Anfragen (4 davon unbeantwortbar),
  durch die echte Suche geschickt — nur Vektorsuche und mit Reranker bei Schwellen von 0,01 bis 0,5.
  Mit `bge-m3` + `bge-reranker-v2-m3` auf deutschen Tickets schlug die Vektorsuche bei jeder
  unbeantwortbaren Anfrage Einträge vor, und die Reranker-Standardschwelle 0,2 verwarf zwei richtige
  Umschreibungen (0,089, 0,114); 0,05–0,07 fand alle Antworten ohne Fehlalarm. Demo-Daten und
  Mess-Skript liegen in `docs/kb_reranker_demo/`, damit Installationen die Messung mit den eigenen
  Modellen wiederholen können.

## [0.18.0] - 2026-09-25

### Hinzugefügt

- **Reiter „Wissensbasis": RAG-Einträge je Projekt ansehen, korrigieren und kuratieren.**
  Extrahierte Problem/Lösung-Paare waren nur in der Vektor-Datenbank sichtbar, und dort den Payload
  zu ändern hilft nicht — der Vektor bleibt der aus dem alten Text berechnete. Der neue Projekt-Reiter
  *Wissensbasis* listet die Einträge (Statusfilter, Freitextsuche, Detailseite), und das Bearbeiten
  eines freigegebenen Eintrags **bettet ihn sofort neu ein** (ein Embeddings-Aufruf, keine
  KI-Extraktion). Einträge lassen sich freigeben, ablehnen (entfernt den Punkt), für ein Ticket des
  Projekts von Hand anlegen und löschen; der Projekt-Index kann im Hintergrund neu aufgebaut werden.
  Funktioniert für Qdrant und pgvector gleichermaßen. Drei neue Berechtigungen im Helpdesk-Modul:
  `view_helpdesk_kb`, `edit_helpdesk_kb`, `manage_helpdesk_kb` (vorgeschlagene Rollen KB-Leser /
  -Redakteur / -Admin). Die KB-Buttons der Ticket-Seitenleiste akzeptieren jetzt auch
  `edit_helpdesk_kb` und verlinken auf den Eintrag.
- **Neuer Status *Abgelehnt*** für Wissensbasis-Einträge sowie eine Prüfspur (wer einen Eintrag
  wann geprüft hat; Migration 061).

### Geändert

- **Das Urteil einer Person übersteht erneutes Schließen.** Der Aufnahme-Job überschreibt keinen
  Eintrag mehr, der im Reiter bearbeitet, freigegeben oder abgelehnt wurde, wenn das Ticket wieder
  geöffnet und geschlossen wird; nur der ausdrückliche Button *Zur Wissensbasis hinzufügen* extrahiert neu.
- **`kb_reembed` baut je Projekt neu auf** — über denselben Job wie *Index neu aufbauen* im Reiter —
  und löscht jetzt auch die Punkt-Referenz nicht freigegebener Einträge.

### Behoben

- **Veraltete Vektoren nach erneuter Aufnahme.** Ein Eintrag, der von freigegeben zu *Keine Lösung*
  oder *Ausstehend* wechselte, behielt seinen Punkt im Store und blieb suchbar; der Punkt wird jetzt entfernt.

## [0.17.0] - 2026-09-25

### Hinzugefügt

- **Original-Mails können an den RedmineUP-Helpdesk zurückgegeben werden.** Die EML-Reparatur
  hängt jede `message.eml` vom redmine_contacts_helpdesk-Ticket an das Redmine-Ticket um – richtig
  für Projekte, die RedmineUP verlassen haben, aber ein Projekt, das noch mit dem RedmineUP-Helpdesk
  arbeitet, findet seine Original-Mails danach nicht mehr, weil RedmineUP nur an seinem eigenen
  Ticket sucht. Die neue Aktion *An RedmineUP zurückgeben* macht die Reparatur für die gewählten
  Projekte rückgängig. Verschoben werden nur eindeutige Fälle: Das Ticket hat genau ein
  RedmineUP-Ticket und genau eine `message.eml`, und daran hängt noch keine Mail; die eigenen
  archivierten Mails dieses Plugins (`original_mail_*.eml`) passen nie. Der „Original-Mail“-Link
  dieses Plugins adressiert die Datei per ID und funktioniert weiter. Nur angeboten, solange
  `redmine_contacts_helpdesk` installiert ist.

### Geändert

- **Die EML-Reparatur arbeitet projektbezogen, wie der Kontaktimport.** Der Button in den
  Einstellungen öffnet jetzt eine Projektliste, die je Projekt zeigt, wie viele Mails an das
  Ticket gehängt und – bei installiertem RedmineUP – wie viele an RedmineUP zurückgegeben werden
  können; vorausgewählt ist nichts. Bisher lief die Reparatur immer über alle Projekte. Beide
  Richtungen laufen als Hintergrund-Job mit Fortschritt und verschieben Anhänge in Blöcken zu 500
  (portables SQL statt eines MySQL-spezifischen `UPDATE … JOIN`); auch das Verknüpfen der
  synthetischen Messages beschränkt sich auf die gewählten Projekte.

### Behoben

- **Nicht reparierbare Alt-Anhänge halten den Reparatur-Button nicht mehr sichtbar.** Mails, deren
  redmine_contacts_helpdesk-Ticket nicht mehr existiert (keine oder unbekannte `container_id`),
  zählten als „falsch zugeordnet“; der Button blieb deshalb nach jeder Reparatur in den
  Einstellungen stehen, ohne für sie etwas zu tun. Gezählt werden jetzt nur Mails, die sich
  tatsächlich verschieben lassen.

## [0.16.0] - 2026-09-24

### Geändert

- **Der Alt-Kontaktimport und die EML-Anhang-Reparatur laufen jetzt im Hintergrund.**
  Beide erledigten ihre gesamte Arbeit innerhalb des Admin-Requests; bei einem echten
  redmine_contacts-Bestand dauerte das länger, als Browser oder Reverse-Proxy warten – die
  Seite lief in einen Timeout, während der Lauf unbemerkt weiterlief (oder abgebrochen wurde).
  Die Buttons in den Plugin-Einstellungen stellen jetzt einen `HelpdeskLegacyImportJob` ein und
  öffnen eine Statusseite, die den Lauf abfragt und Phase, Fortschrittsbalken und am Ende
  dieselbe Ergebniszusammenfassung wie bisher anzeigt. Der Lauf wird in der Datenbank
  (`helpdesk_legacy_import_runs`, Migration 060) statt im Cache festgehalten, damit der Status
  auch bei mehreren Replikaten stimmt. Immer nur ein Lauf, abgesichert durch eine eindeutige Sperre in der
  Datenbank: Ein zweiter Klick – oder ein zweiter Admin, auch im selben Moment – landet auf der Statusseite des aktiven Laufs, statt einen konkurrierenden zu starten.
  Ein Lauf ohne Fortschritt seit einer Stunde (Worker neu gestartet) wird als unterbrochen
  gemeldet und beim nächsten Start abgelöst; lebt sein Worker doch noch, bricht er am nächsten
  Fortschritts-Checkpoint ab, statt parallel zum Nachfolger zu schreiben; der Import ist idempotent, ein erneuter Start
  ist also gefahrlos. Die Einstellungsseite verlinkt den aktiven bzw. letzten Lauf.

## [0.15.0] - 2026-09-23

### Hinzugefügt

- **Die Wissensbasis kann ihre Treffer jetzt mit einem Cross-Encoder neu bewerten.** Die
  Vektorsuche allein ist ein Bi-Encoder: Sie bewertet die Nähe ganzer Texte, weshalb ein Ticket,
  das nur Vokabular mit der Anfrage teilt, dasjenige verdrängen konnte, das denselben Fehler
  beschreibt. Das kostete in beide Richtungen — der Antwortvorschlag verweigert ohne Treffer
  oberhalb seines Schwellwerts den Entwurf, sodass eine schwache Sortierung zu „kein passender
  Eintrag in der Wissensbasis“ wurde, obwohl es eine Antwort gab; und ein Treffer, der den
  Schwellwert aus dem falschen Grund überschritt, wurde zu einem kundengerichteten Entwurf auf
  Basis eines fremden Tickets. Die neue Stufe holt `kb_rerank_candidates` (Standard 20) statt
  Top-K aus dem Store, lässt einen Cross-Encoder diese Vorauswahl neu bewerten und behält davon
  die besten Top-K oberhalb von `kb_rerank_min_score`. Sie wirkt auf beide Nutzer des einen
  RAG-Suchpfads — die bearbeitergerichteten Vorschläge der Zusammenfassung und den
  kundengerichteten Antwortentwurf. Standardmäßig aus (`kb_rerank_enabled`); Endpunkt und Key
  fallen auf die Embeddings-Konfiguration zurück, weil bei den meisten Anbietern Embedding- und
  Reranker-Modell auf derselben Basis-URL liegen (z. B. `bge-m3` und `bge-reranker-v2-m3`) — in
  der Regel ist also nur der Schalter zu setzen. Neu bewertet wird ausschließlich der
  *Problem*-Text, derselbe, der auch eingebettet wurde; die Lösung mitzugeben zog Einträge nach
  vorn, deren *Fix* zufällig die Worte der Anfrage teilte, während der Fehler ein anderer war.
  Rerank-Aufrufe erscheinen in der KI-Statistik als `kb_rerank`.
- **Rerank-Scores werden auf `0..1` normalisiert.** Die Ausgabe eines Cross-Encoders ist ein
  Logit, und nicht jede Laufzeit rechnet sie um — der gemessene Anbieter liefert Rohwerte von
  `+5,97` (identischer Text) bis `-10,99` (ohne Zusammenhang). Eine Antwort mit Werten außerhalb
  von `0..1` wird durch eine Sigmoid geschickt, damit `kb_rerank_min_score` immer ein
  `0..1`-Wert ist; die Umrechnung ist streng monoton, die Reihenfolge bleibt also unberührt. Ohne
  sie wäre der Schwellwert bei einem solchen Anbieter still wirkungslos.

### Geändert

- **Solange das Reranking aktiv ist, werden die Schwellwerte gegen den Rerank-Score gelesen.**
  Kosinus-Ähnlichkeit und Cross-Encoder-Relevanz sind unterschiedliche Skalen, daher ersetzt
  `kb_rerank_min_score` den Schwellwert `kb_min_score`, und `ai_answer_min_score` — die
  strengere, kundengerichtete Grenze des Antwortvorschlags — wird auf den Rerank-Score statt auf
  die Ähnlichkeit angewandt. **Beide sind nach dem Einschalten neu einzustellen.** Die an
  Wissensbasis-Vorschlägen gespeicherten und in der Ticket-Seitenleiste angezeigten Scores folgen
  derselben Änderung. Fällt der Reranker aus oder läuft er in einen Timeout, greift wieder die
  Ähnlichkeits-Reihenfolge *samt* ihrer Schwellwerte — der Schwellwert folgt dem Score, ein
  Ausfall kostet also die Sortierung, nie die Suche selbst.

## [0.14.0] - 2026-09-23

### Hinzugefügt

- **Die Grenzen des Sperren-Buttons sind jetzt Teil der REST-API der Projekteinstellungen.**
  `blacklist_types` und `blacklist_max_kb` – für welche Dateitypen und bis zu welcher Größe der
  Button „Sperren“ angeboten wird – ließen sich nur in den Formularen setzen und fehlten in dem
  Endpunkt, der jede andere Projekteinstellung führt; eine über die API konfigurierte Instanz kam
  also nicht an sie heran. Beide sind nun les- und schreibbar, leer löscht die Überschreibung wie im
  Formular, und `blacklist_max_kb` wird streng geparst statt mit `to_i`: Ein Tippfehler würde sonst
  zu `0` – genau dem Wert, der die Größengrenze abschaltet und den Button auf jede Datei im Projekt
  ausweiten würde.

### Geändert

- **Die Kundenantwort ist im Bearbeitungsformular jetzt ein klar markierter Block.** Eine Antwort
  wird in Redmines gewöhnlichem Notizfeld geschrieben, das genauso aussieht wie das Feld für eine
  interne Notiz; der Mailteil saß als eigenes Panel darüber – mit der Signaturvorschau *über* dem
  Text, an den sie angehängt wird. Empfänger, Notizfeld und Signaturvorschau bilden nun einen
  Block: durchgehender Hintergrund, Signaturvorschau dort, wo sie hingehört (unter dem Text), und
  solange die Antwort aktiviert ist ein diagonaler Warnrahmen um das Ganze. Das Feld lässt sich
  damit nicht mehr mit einer internen Notiz verwechseln. Der Rahmen erscheint nur bei aktivierter
  Antwort; eine interne Notiz sieht aus wie immer, denn eine Warnung, die immer da ist, wird nicht
  mehr gelesen.
  Beide Farben sind unter *Administration → Plugins → Redmine expert Helpdesk* einstellbar und je
  Projekt überschreibbar (Feld im Projekt leer lassen, um den zentralen Wert zu übernehmen). Sie
  werden als Hex-Farbe geprüft, alles andere fällt auf den Standard zurück – die Werte landen in
  einem Stylesheet, wo eine ungeprüfte Zeichenkette keine Farbe wäre, sondern eine
  Style-Injection. Beide sind auch über den REST-Endpunkt der Projekteinstellungen les- und
  schreibbar (`reply_box_color`, `reply_hazard_color`). Beide Einstellungsformulare bieten neben
  dem Hex-Feld einen Farbwähler und eine Live-Vorschau des Blocks – die Farben lassen sich damit
  wählen, ohne zu speichern und ein Ticket zu öffnen. Abgeschickt wird weiterhin das Hex-Feld, denn
  ein leerer Wert muss „erben“ bedeuten können, und ein Farbfeld enthält immer eine Farbe.
  Migration 059.

## [0.13.0] - 2026-09-23

### Behoben

- **Eingebettete Bilder einer Mail zeigen nicht mehr alle dasselbe Bild.** Outlook nennt jedes
  eingebettete Bild `image.png`; eine Mail, deren Signatur ein Logo, ein Telefon-Icon, ein
  Mail-Icon und vier Social-Icons führt, kommt also als sieben Teile mit sieben Content-IDs und
  einem einzigen Dateinamen an. Dabei ging zweierlei gleichzeitig schief. Die Teile wurden den
  gespeicherten Anhängen **über den Dateinamen** zugeordnet, sodass alle sieben Content-IDs
  dieselbe Datei bekamen; und in das Ticket wurde der bloße Name geschrieben (`!image.png!`), den
  Redmine nicht als Referenz behandelt, sondern als Suche — `Attachment.latest_attach` löst ihn
  gegen alle Anhänge des gerenderten Objekts auf und liefert den *neuesten* Treffer. Ein Ticket,
  das in der Mail neun verschiedene Bilder zeigte, zeigte neunmal denselben Screenshot.
  Die Teile werden jetzt über ihren **Inhalt** zugeordnet: Der Dateiname engt ein, dann
  entscheiden die Byte-Größe des Teils und, falls die noch gleich ist, sein SHA-256; jeder Teil
  beansprucht seinen Anhang, sodass zwei Teile nie denselben nehmen können. Die Auszeichnung
  benennt den **Download-Pfad** (`!/attachments/download/653892/image.png!`), der die ID trägt
  und damit genau eine Datei meint.
  Die zweite Hälfte behebt zugleich einen langsameren Fehler, der mit doppelten Namen innerhalb
  einer Mail nichts zu tun hat: `MailHandler` hängt die Anhänge einer Antwort an das *Ticket*,
  und die Beschreibung wird gegen diese gerendert — die nächste Mail mit einer `image.png` übernahm
  also stillschweigend die Marken der ersten, und die Beschreibung eines Tickets konnte plötzlich
  Bilder einer späteren Antwort zeigen. Alles ab dieser Version Geschriebene ist dagegen immun;
  vorher geschriebener Text behält, worauf er aufgelöst wurde.
  Auch Sub-URI-Installationen sind berücksichtigt: Der Pfad enthält jetzt `relative_url_root`, das
  der bisherige Download-Pfad-Fallback wegließ.
  **Die ausgehende Antwort hatte denselben Fehler.** `ReplyImages` traf ein `src` über den
  Dateinamen; in einem Zitat solcher Mails beanspruchte die erste `image.png` damit alle, und der
  Kunde bekam ein Bild so oft, wie die Mail Bilder hatte. Ein `src` mit Download-Pfad wird jetzt
  über die Anhang-ID aufgelöst; der Dateiname trifft weiterhin frisch eingefügte Uploads, die noch
  keine ID haben.

### Hinzugefügt

- **Signaturlogos und Icons lassen sich jetzt einmal sperren, statt sie ewig zu löschen.**
  Eine Geschäftsmail führt das Signaturlogo des Absenders, eine Reihe Social-Media-Icons und ein
  Zählpixel mit sich, und Redmines `MailHandler` legt jedes einzelne davon als echten Anhang ab.
  Zehn Mails in einem Verlauf hinterlassen so dreißig Dateien am Ticket, keine davon ein Nachweis,
  und der eine Screenshot, den der Kunde tatsächlich geschickt hat, geht darin unter. Diese
  Dateien hielt das Plugin bereits vom Vision-Modell (`ImageRelevance`) und aus der
  Vollständigkeitsprüfung fern, im Ticket standen sie aber weiterhin – also löschten die
  Bearbeiter dasselbe Logo in jedem Ticket von Hand.
  Jede Anhangszeile eines Tickets hat nun einen Button **Sperren**. Ein Klick sperrt die Datei im
  Projekt und löscht jede Kopie, die bereits an einem Ticket dieses Projekts hängt – die
  Rückfrage nennt vorher die tatsächliche Zahl („*3 Anhänge werden gelöscht*“), die der Server
  zuvor ermittelt. Ab dann kommen eingehende Mails mit derselben Datei ohne sie an.
  **Verglichen wird der Dateiinhalt, nicht der Name.** Outlook nummeriert eingebettete Bilder pro
  Mail durch; `image001.png` ist also das, was das Mailprogramm des Absenders zufällig zuerst
  einsortiert hat. Eine Sperre über den Namen träfe im nächsten Ticket das Logo eines anderen
  Kunden und früher oder später einen Screenshot. Jeder Eintrag ist daher der SHA-256 der Bytes:
  Gesperrt ist genau die Datei, die Byte für Byte dieselbe ist. Ein Logo, das ein Mailprogramm pro
  Mail neu kodiert, wird bewusst *nicht* erfasst – ein Filter, der rät, darf ein Logo verlieren,
  niemals einen Screenshot.
  **Die Datei zu löschen ist nur die halbe Arbeit.** Wenn ein Bearbeiter das Ticket sieht, hat das
  Plugin die `[cid:…]`-Marken der Mail längst in Bild-Syntax auf den Anhang umgeschrieben; nur die
  Datei zu entfernen, tauschte das Signaturlogo also gegen ein kaputtes Bild. Jede Entfernung
  räumt deshalb auch die Auszeichnung weg, die sie benannt hat – in Textile, Markdown und
  überlebenden `<img>`-Tags, ebenso in der Download-Pfad-Schreibweise für Journalnotizen – und
  schreibt den Text an den Callbacks vorbei: Die Bereinigung erzeugt keinen Journaleintrag, keine
  *bearbeitet*-Markierung und keine Benachrichtigung zu einem Text, den der Kunde geschrieben hat.
  **Der Button wird nicht überall angeboten.** Sperren löscht eine Datei aus jedem Ticket des
  Projekts, darf also nicht neben dem Nachweis stehen. Zwei Grenzen in den Einstellungen
  entscheiden, für welche Anhänge Bearbeitern der Button überhaupt erscheint: eine Positivliste
  von Dateitypen (Endungen wie `gif, png` oder MIME-Typen wie `image/gif`, `image/*`; `*` erlaubt
  alles) und eine Obergrenze für die Dateigröße, standardmäßig die Bildformate von Logos und
  100 KB. Ein Signaturlogo ist das Größte, was sich zu sperren lohnt – Screenshots fangen
  üblicherweise darüber an –, also bekommt eine `.eml`, eine `.msg`, ein PDF oder ein Log den
  Button gar nicht erst, und ein Bild oberhalb der Grenze ebenso wenig. Die Grenzen verkleinern
  die Reichweite des Buttons, sie bewerten keine Inhalte: Ein kleiner Screenshot als PNG bleibt
  sperrbar, die Rückfrage ist die letzte Kontrolle. Beides wird zentral unter *Administration → Plugins* gesetzt, ist je Projekt
  überschreibbar und wird serverseitig erneut geprüft: Eine Seite, die seit der Änderung offen
  steht, kann dem Server keine Datei unterschieben, die er nun ablehnt.
  Die Einträge gelten **je Projekt** und stehen unter *Projekt-Einstellungen → expert Helpdesk →
  Gesperrte Anhänge*, mit Name und Größe der gesperrten Kopie, wer sie gesperrt hat und wie oft
  der Filter seither eine Datei verworfen hat – so ist sichtbar, welcher Eintrag sich nicht lohnt,
  und er lässt sich wieder entfernen. Sperren erfordert `manage_helpdesk`; das Projekt stammt
  immer vom Ticket, an dem der Anhang hängt, nie aus einem Parameter. Migrationen 057–058.

## [0.12.0] - 2026-09-17

### Hinzugefügt

- **Die KI entwirft jetzt auch die Antwort an den Kunden, nicht nur die Zusammenfassung für die
  Bearbeiter.** Alle bisherigen KI-Funktionen zeigten nach innen: Die Zusammenfassung verdichtet
  die Kundenmail für den Bearbeiter, die Vollständigkeitsprüfung bewertet sie, und die
  Wissensbasis legt *„Netzteil getauscht, Firmware 2.14 geflasht“* ab — eine Reparaturnotiz für
  Kolleginnen und Kollegen. Die einzige kundengerichtete Funktion, die Antwortvorlagen, ist
  statisch und weiß nichts über das Ticket, das gerade offen ist. Jede echte Antwort wurde also
  weiterhin von Hand geschrieben, auch wenn derselbe Fall im letzten Monat schon gelöst und
  abgelegt worden war.
  Neben *Zitieren* und *Vorlagen* sitzt in der Werkzeugleiste des Notizfeldes jetzt ein dritter
  Knopf: **KI-Antwort**. Er formuliert für dieses Ticket eine Antwort an den Kunden — was *er*
  tun soll, der Reihe nach — gestützt auf die Wissensbasis des Projekts, und fügt sie in das
  Notizfeld ein, das zugleich der Text der ausgehenden Mail ist. Vier Varianten: Standardantwort,
  Schritt-für-Schritt-Anleitung, Kurzfassung und eine Rückfrage nach fehlenden Angaben. Gesendet
  wird nie automatisch: Der Entwurf wird eingefügt, gelesen, bearbeitet und über das normale
  Antwortformular verschickt.
  **Ohne Treffer in der Wissensbasis gibt es keinen Entwurf.** Eine Antwort ohne Grundlage ist
  genau der Text, der einen Reparaturtermin erfindet; die drei Varianten, die eine Lösung
  vorschlagen, verweigern deshalb und verweisen auf die Antwortvorlagen. Ausnahme ist *Fehlende
  Angaben erfragen* — diese Variante schlägt nichts vor, braucht also keine Grundlage und
  funktioniert vom ersten Tag an, auch bei leerer Wissensbasis.
  **Internes bleibt intern.** Anders als der Wissens-Extraktor, dessen Ergebnis das Projekt nie
  verlässt, bekommt der Entwurf weder interne Notizen noch Anhänge zu sehen, und die Fälle aus
  der Wissensbasis werden ohne Ticketnummern übergeben — eine fremde Ticketnummer in einer
  Kundenmail verrät die Existenz und damit indirekt den Inhalt des Tickets eines anderen Kunden.
  Der Prompt verbietet Preise, Termine, Fristen, Lieferanten- und Kollegennamen, interne
  Werkzeuge sowie jede Zusage zu Reparatur, Austausch oder Kulanz, die nicht schon im Ticket
  steht. Auf welchen Tickets der Entwurf beruht, steht in der Statuszeile der Werkzeugleiste —
  nie im Mailtext.
  Der Entwurf weiß außerdem, was beim Versand um ihn herum gesetzt wird: Kopf- und Fußtext des
  Postfachs werden gerendert und dem Modell mitgegeben, damit der Kunde nicht zwei Anreden oder
  zwei Signaturen erhält. Eingefügter Text wird durch einen Warnhinweis über dem Feld
  gekennzeichnet; wer einen unbearbeiteten Entwurf abschickt oder speichert, wird vorher gefragt.
  **Wie gut ein Treffer sein muss, ist einstellbar.** `ai_answer_min_score` (Standard 0,65) legt
  fest, ab welcher Ähnlichkeit ein Wissensbasis-Eintrag einen kundengerichteten Entwurf tragen
  darf — zentral und wahlweise je Projekt. Ein Projekt mit 75 gepflegten Einträgen kann 0,65
  vertrauen, eines mit einer Handvoll sollte das nicht. Der Wert ist bewusst getrennt von
  `kb_min_score`, der die Vorschläge an die Bearbeiter innerhalb der Zusammenfassung steuert:
  Wer strenger werden will, was an Kunden geht, darf damit nicht zugleich die internen
  Vorschläge abwürgen. Wird ein Entwurf abgelehnt, nennt die Meldung jetzt den knappen Verfehler
  — *„bester Treffer 86 %, nötig sind 95 %“* — damit der Unterschied zwischen „die Hürde ist zu
  hoch“ und „dieser Fall ist wirklich neu“ sichtbar ist und nicht geraten werden muss.
  Standardmäßig aus und zweifach zu aktivieren — zentral unter *Administration → Plugins*, dann
  je Projekt unter *Einstellungen → expert Helpdesk*. Der Aufruf läuft als einziger KI-Aufruf des
  Plugins synchron und hat deshalb ein eigenes, kürzeres Zeitlimit (20 s) und ein eigenes
  Ausgabebudget. Entwürfe werden in `helpdesk_ai_requests` als `answer_draft` protokolliert —
  jetzt samt *anfragendem Bearbeiter* — und erscheinen in der KI-Statistik des Projekts.
  Migrationen 052–056.

### Behoben

- **Die Geheimnisse des Plugins stehen nicht mehr im Request-Log.** Jedes Geheimnis, das dieses Plugin
  speichert, landete im Klartext im Rails-Parameter-Log, sobald eine Administratorin das
  Einstellungsformular speicherte: der KI-Schlüssel, der Embedding-Schlüssel, der
  Qdrant-Schlüssel, die Schlüssel für die Fetch- und SLA-Endpunkte — und unter Redmine 5.1
  und 6.0 zusätzlich das Azure-`client_secret`, das nur unter 6.1 und 7.0 von der Filterliste
  der Anwendung selbst erfasst wird. In einer Container-Installation geht dieses Log
  dorthin, wohin stdout geht — mit einer Aufbewahrung, die mit den Ticketdaten nichts zu tun
  hat. Die beiden passenden Muster sind jetzt als Parameterfilter registriert, die Schlüssel
  erscheinen als `[FILTERED]`; gewöhnliche Einstellungen wie der Modellname oder
  `info_request_keywords` bleiben bewusst lesbar. **Betroffene Schlüssel bitte tauschen, wenn
  die Logs aufbewahrt wurden** — der Fix verhindert neue Einträge, kann alte aber nicht
  zurücknehmen.

## [0.11.0] - 2026-09-16

### Hinzugefügt

- **Die ursprünglichen Empfänger einer Kundenmail sind im Antwortformular jetzt einen Klick
  entfernt.** Eine Kundenmail geht oft an mehrere Personen — eine Kollegin, ein Team-Postfach,
  ein Kundenbetreuer in Cc. Das Antwortformular hat bisher nur den Kunden in *An* vorbelegt; wer
  die übrigen Beteiligten wieder in den Verlauf holen wollte, musste die Originalmail öffnen und
  die Adressen abtippen — und ließ sie in der Praxis weg: Die Antwort ging an eine Person, der
  Rest des Verlaufs erfuhr nie davon. Hinter den Feldern *An* und *CC* liegt nun ein Button
  **Originalempfänger**, der die Adressen der Mail auflistet, mit der das Ticket eröffnet wurde,
  jede mit einer Checkbox — Anhaken fügt sie ins Feld ein, Abwählen entfernt sie wieder. *An*
  bietet das ursprüngliche `To:`, *CC* das ursprüngliche `Cc:`, die Adressierung des Kunden
  bleibt also erhalten. Die eigene Postfachadresse und der Kunde werden herausgefiltert, eine
  Adresse aus beiden Headern wird einmal angeboten, und der Button fehlt ganz, wenn nichts übrig
  bleibt. Keine Migration und keine neue Einstellung — diese Adressen werden bei jeder
  eingehenden Mail ohnehin gespeichert. *BCC* hat keinen Button: Ein eingehendes `Bcc` entfernt
  der versendende Server, es stand nie zur Verfügung.

## [0.10.0] - 2026-09-14

### Hinzugefügt

- **Ein eigener Status für die Antwort auf ein *offenes* Ticket.** Bisher hatte ein Postfach genau
  einen Status für eingehende Kundenantworten, und der griff ausschließlich bei einem
  *geschlossenen* Ticket. Das setzt voraus, dass das Ticket geschlossen wird, während man auf den
  Kunden wartet — wer es stattdessen mit einem Status wie *Warten auf Kunde* oder *Zurückgestellt*
  offen lässt, hatte keine Möglichkeit, es durch die Antwort weiterzubewegen. Die
  Wiedereröffnungs-Einstellung hat deshalb ein Geschwister bekommen: Unter *Helpdesk → Postfach →
  Status bei Kundenantwort* stehen jetzt *Status (geschlossenes Ticket)* (der bisherige
  Wiedereröffnungsstatus, unverändert) und *Status (offenes Ticket)*; welcher greift, entscheidet der
  Zustand des Tickets beim Maileingang. Beide Felder sind optional und unabhängig voneinander; bleibt
  das neue leer, verhält sich das Postfach exakt wie bisher. Wie die Wiedereröffnung wird die
  Änderung als Statuswechsel an denselben Journaleintrag geschrieben, der die Kundenantwort trägt —
  ein Historieneintrag, keine zusätzliche Benachrichtigung. Als Wiedereröffnung zählt weiterhin nur
  der geschlossene Fall, und auch nur dann, wenn das Ticket in einem offenen Status landet: Ein
  Wiedereröffnungsstatus, der selbst geschlossen ist, wird gesetzt, aber nicht als
  *Wiedereröffnet* gekennzeichnet. Das gilt für die Ticket-Statistik wie für die Warte-Markierung. Über die REST-API als `open_reply_status_id` am
  `helpdesk_mailbox` les- und schreibbar. Migration 051.

## [0.9.3] - 2026-09-13

### Behoben
- **Der *Antworten*-Button hat Status und Bearbeiter nicht vorbelegt.** Wer *Als E-Mail an den
  Kunden senden* von Hand angehakt hat, bekam den konfigurierten Antwort-Status vorbelegt und das
  Ticket zugewiesen — über den *Antworten*-Button in der Kontextleiste, der genau dieses Häkchen
  selbst setzt, passierte das nicht. Er hat die Checkbox per Skript gesetzt, und eine Zuweisung an
  `.checked` löst kein `change`-Ereignis aus, sodass der Listener mit der Vorbelegung nie lief: Die
  Mail-Felder gingen auf, das Ticket behielt aber seinen alten Status und blieb ohne Bearbeiter. Der
  Button löst das Ereignis jetzt aus, beide Wege enden damit im selben Zustand.

## [0.9.2] - 2026-09-13

### Behoben
- **Gem-Voraussetzungen in der Dokumentation korrigiert.** Beide READMEs und der
  redmine.org-Eintrag behaupteten „keine zusätzlichen Gems erforderlich (nur
  Ruby-Standardbibliothek)“ — das stimmt nicht mehr, seit `PluginGemfile` `base64` enthält
  (erforderlich, seit Ruby 4.0 kein Default-Gem mehr — das offizielle Image `redmine:7` bringt Ruby 4.0 mit) sowie `pdf-reader` (optional,
  PDF-Text für KI-Zusammenfassungen). Sechs Stellen, alle korrigiert.
- **`release.yml` akzeptierte fehlerhafte Tags.** Die Semver-Prüfung erlaubte dem optionalen
  Suffix, mit `.` zu beginnen, womit `v1.2.3.4` durchging, und ließ leere Bezeichner wie
  `1.2.3-a..b` zu.


## [0.9.1] - 2026-09-11

### Geändert
- **„Status bei Antwort" wählt vor, statt zu erzwingen.** Der unter *Projekteinstellungen →
  expert Helpdesk → Antwort-Einstellungen* konfigurierte Status wurde bisher im Erfolgs-Callback
  des Versands in das Statusfeld geschrieben, eine Anweisung vor dem Absenden des Formulars — jede
  Antwort landete also darauf, und der Bearbeiter bekam die Entscheidung nie zu sehen, geschweige
  denn zu ändern. Gesetzt wird er jetzt, sobald *Als E-Mail an den Kunden senden* angehakt ist: als
  Vorauswahl im normalen Statusfeld, während die Antwort noch geschrieben wird. Wer einen anderen
  Status wählt, behält ihn; wer den Haken wieder entfernt, bekommt den ursprünglichen Status
  zurück. Genau das braucht die Antwort, die mit einer Rückfrage endet — ein Ticket, das auf den
  Kunden wartet, gehört aus der Liste der offenen Tickets heraus, in einen Status wie *Feedback
  geschlossen*, für die Wochen, die eine Antwort dauern kann, oder für immer, falls sie nie kommt.
  *Ticket bei Antwort mir zuweisen* wurde auf denselben Zeitpunkt verlegt und ist genauso
  umkehrbar. Ein konfigurierter Status, den der Workflow der handelnden Rolle nicht erlaubt, wird
  jetzt übersprungen, statt das Auswahlfeld zu leeren. Einstellung, Spalte und API-Feld bleiben
  unverändert, bestehende Konfigurationen funktionieren weiter — `reply_status_id` *bedeutet*
  jetzt aber „vorausgewählt statt gesetzt", und `API.md` sagt das auch.

## [0.9.0] - 2026-09-09

### Hinzugefügt

- **„Nie nach weiteren Informationen fragen“ je Kunde.** Die Vollständigkeitsprüfung bekommt einen
  zweiten, von Bearbeitern bedienbaren Weg, einen Absender auszunehmen: ein Haken direkt am Kunden
  (*Projekt → Kunden → bearbeiten*), neben der projektweiten Absenderliste, die ein Administrator
  pflegt. Wer einen Veeam-Bericht, einen Monitoring-Alarm oder eine Cronjob-Mail als Ticket sieht,
  markiert den Kunden sofort selbst, statt eine Änderung der Einstellungen anzufragen. Tickets
  entstehen weiterhin und werden weiterhin bewertet — unterdrückt wird nur die Rückfragemail, im
  regelbasierten wie im KI-Modus. Über die REST-API als `info_request_opt_out` am
  `helpdesk_contact` schreibbar. Migration 050.
- **„Nie fragen“ mit einem Klick aus dem Ticket.** Die Helpdesk-Leiste in der Ticket-Kopfzeile
  trägt denselben Schalter neben dem Kunden — die Entscheidung fällt dort, wo der Automat auffällt:
  im gerade erzeugten Ticket, ohne Umweg über die Kundenliste, und man landet wieder in diesem
  Ticket. Markierte Kunden tragen dort und in der Kundenliste die Kennzeichnung *keine Rückfrage*,
  daneben *wieder fragen*; eine ausbleibende Rückfrage wirkt damit nie wie ein Fehler. Der Link
  setzt das Recht *Kunden verwalten* voraus und erscheint nur, solange die Prüfung im Projekt
  läuft; die Kennzeichnung sieht jeder.

### Behoben

- **„Diese Absender nie fragen“ ist jetzt auch im KI-Modus bearbeitbar.** Das Feld lag im
  regelbasierten Block der Projekteinstellungen, den die Modusumschaltung ausblendet, sobald die
  Prüfung per KI läuft — die Liste griff weiterhin (der Job liest sie in beiden Modi), sie war dort
  nur unsichtbar und nicht pflegbar. Es steht jetzt bei den Vorlagen der Rückfrage, die sich beide
  Modi teilen.

## [0.8.1] - 2026-09-09

### Hinzugefügt

- **Sortierbare Kundenliste und Statistik-Tabellen.** Die Kundenliste des Projekts sortiert über
  die Spaltenköpfe nach jeder Spalte (Name, E-Mail, Firma, Telefon, Tickets, letztes Ticket),
  serverseitig und über Seiten und Suche hinweg. Die drei Tabellen der Ticket-Statistik
  (Verweildauer je Status, je Mitarbeiter, je Kunde) sortieren im Browser per Klick auf einen
  Spaltenkopf; Dauern und Prozentwerte sortieren als Zahlen, leere Zellen zuletzt.

## [0.8.0] - 2026-09-09

### Hinzugefügt

- **Reiter „Ticket-Statistik“ je Projekt.** Eine dritte Statistikseite neben SLA- und
  KI-Statistik, verfügbar für jedes Helpdesk-Projekt — mit oder ohne SLA — und freigeschaltet
  über die neue Mitglieds-Berechtigung **Ticket-Statistik ansehen**
  (`view_helpdesk_ticket_statistics`), gedacht für eine Rolle „Helpdesk-Manager“; ohne sie ist
  der Reiter unsichtbar und die Seite antwortet mit 403. Ausgewertet werden Helpdesk-Tickets
  (Vorgänge mit Ticket-Info-Zeile), die im gewählten Zeitraum erstellt wurden: Ticketvolumen,
  Ø/Median von Erstreaktion und Lösung, **Verweildauer je Status** (nur tatsächlich genutzte
  Status; abgeschlossene Aufenthalte plus die aktuell dort stehenden Tickets), Wiedereröffnungen,
  Tickets mit ausstehender Antwort, **Gesprächslänge** (eingehende Mails je Ticket, Antworten
  der Mitarbeiter, automatische Mails, Anteil der mit einer Antwort gelösten Tickets), eine
  Tabelle **je Mitarbeiter** (zugewiesen/offen/geschlossen, Antworten, Abschlüsse, Mediane von
  Erstreaktion und Lösung) und eine Tabelle **je Kunde** (Top 20 Kontakte), dazu Stoßzeiten nach
  Stunde und Wochentag. Zeitangaben in Kalenderzeit; bei aktivem SLA schaltet eine
  **Zeitbasis**-Auswahl dieselben Kennzahlen auf die Geschäftszeiten des Projekts um. Diagramme
  über das mitgelieferte Chart.js, kein CDN.

### Geändert

- **Die Erstreaktion wird für jedes Helpdesk-Ticket festgehalten, nicht nur bei SLA.** Ein
  öffentlicher Mitarbeiter-Kommentar oder eine Kundenantwort-Mail setzt `first_response_at` auf
  der Ticket-Info-Zeile jetzt unabhängig vom SLA-Schalter des Projekts; nur die
  Geschäftsminuten, die Fälligkeiten, die Überschreitungs-Mails und die SLA-Chips bleiben
  SLA-Funktionen. Ohne SLA wird dafür keine Ticket-Info-Zeile angelegt — der Zeitstempel landet
  nur auf Tickets, die bereits Helpdesk-Tickets sind. Kein Backfill: Tickets von Projekten ohne
  SLA, die vor dieser Version beantwortet wurden, zeigen keine Erstreaktionszeit.
  Der handelnde Benutzer wird als `first_response_by_id` mitgespeichert (Migration 049), damit
  die Erstreaktion je Mitarbeiter nicht davon abhängt, dass nach einer Antwortmail auch die Notiz
  gespeichert wurde; vorhandene Zeilen werden aus der öffentlichen Notiz zum erfassten Zeitpunkt
  nachgetragen, wo es eine gibt.
- Bucketing, Mittelwert/Median/Perzentil und die Stoßzeiten-Histogramme der Statistikseiten
  liegen jetzt in einem gemeinsamen Modul `StatisticsSupport`; das Filterformular ist ein
  gemeinsames Partial.

### Behoben

- **Die SLA-Statistik zählt wiedereröffnete Tickets nicht mehr als geschlossen.** Redmine behält
  `closed_on` nach einer Wiedereröffnung; die Seite leitet „geschlossen“ jetzt vom aktuellen
  Status ab.

## [0.7.2] - 2026-09-08

### Behoben

- **Die REST-API für Einstellungen schreibt die Felder der Vollständigkeitsprüfung.**
  `PUT …/helpdesk/settings` nahm jeden in `API.md` dokumentierten `info_request_*`-Schlüssel ohne
  Fehler entgegen und ignorierte ihn — die Antwort zeigte den unveränderten Wert, der Aufrufer merkte
  es erst beim Zurücklesen. Alle werden jetzt übernommen, partiell wie die übrigen Felder. Zwei Regeln,
  die das Formular stillschweigend korrigiert, antworten in der API stattdessen mit **422**: eine
  Schwelle unter 1 und ein Status, der geschlossen ist oder nicht existiert (#17).

## [0.7.1] - 2026-09-08

### Behoben

- **Die Vollständigkeitsprüfung liest die Betreffzeile.** Beide Modi werteten nur den Mailtext aus,
  sodass ein Ticket mit dem Betreff „Drucker HP 4050 im EG druckt nicht“ und einer einzeiligen Mail
  gefragt wurde, welches Gerät betroffen sei — das stand bereits im Betreff. Der Betreff (aus der
  archivierten `.eml`, sonst der Ticket-Betreff) zählt jetzt bei den regelbasierten Längen- und
  Begriffsprüfungen mit und wird dem KI-Modell als erste Zeile der Eingabe vorgelegt
  (`Betreff: …`); der Standard-Prompt behandelt ihn ausdrücklich als Information. Er wird erst nach
  dem Entfernen zitierter Verläufe angefügt, sodass ein Betreff, der wie ein Weiterleitungs-Header
  aussieht, nie abgeschnitten wird, und im KI-Modus erst nach dem Kürzen des Textes, sodass ein
  langer Verlauf ihn nicht verdrängen kann. Regelbasierte Schwellen, die auf den Text allein
  abgestimmt waren, können jetzt durch Betreff und Text zusammen erreicht werden.

- **Auch die KI-Zusammenfassung und die Wissensbasis lesen die Betreffzeile.** Der
  Zusammenfassungs-Job baute seine Modell-Eingabe nur aus dem Mailtext, sodass ein
  aussagekräftiger Betreff über einer einzeiligen Mail als „zu kurz“ übersprungen oder ohne das
  im Betreff genannte Gerät und den Fehler zusammengefasst wurde; die Wissensbasis-Extraktion
  bettete dieselben Tickets ohne ihn ein. Beide stellen jetzt `Betreff: …` als erste Zeile
  voran (aus der archivierten `.eml`, sonst der Ticket-Betreff), der Betreff zählt bei der
  Mindestlänge mit, und beide Standard-Prompts erklären die Zeile. Der Betreff steht am Anfang
  des Textes, das Eingabelimit kürzt also den Text, nicht den Betreff.

## [0.7.0] - 2026-09-03

### Hinzugefügt

- **Die Vollständigkeitsprüfung fragt keine Roboter mehr nach Informationen.** Veeam-Jobberichte,
  Cronjob-Mails und Monitoring-Alarme sind echte Tickets, aber dahinter steht niemand, der eine
  Rückfrage beantworten könnte — die Anfrage kam als unzustellbar zurück oder lief bei einem
  gesprächigen Absender in eine Schleife. Vor der Regelauswertung greifen jetzt zwei unabhängige
  Sperren (der KI-Modus verbraucht dafür also auch keinen Token): die neue projektspezifische
  Liste **Diese Absender nie fragen** (`info_request_sender_blacklist` — ein Eintrag pro Zeile:
  vollständige Adresse, reine Domain oder `@domain`) und die automatische Erkennung von Mails, die
  sich in ihren Headern selbst als maschinell kennzeichnen (`Auto-Submitted`, `Precedence: bulk`,
  `X-Auto-Response-Suppress` sowie die Exchange- und Autoresponder-Varianten). Unzustellbarkeits-
  berichte (NDR) sind von der Header-Regel bewusst ausgenommen — ein Bounce trägt dieselben Header,
  ist aber etwas, worauf das Plugin reagieren muss. Migration 048.

- **Die KI-Zusammenfassung bezahlt keine Vision-Tokens mehr für Signatur-Logos.** War *Anhänge →
  Bilder* aktiv, wurde jedes Bild der Mail base64-kodiert mitgeschickt — auch die Logos,
  Social-Media-Icons und Tracking-Pixel, die an fast jeder Geschäftsmail hängen. Bei nur vier
  Bild-Plätzen pro Anfrage konnte eine dreiteilige Signatur den eigentlichen Screenshot komplett
  aus dem Paket verdrängen. Bilder werden jetzt vorher gefiltert: unterhalb der neuen
  projektspezifischen **Mindestgröße für Bilder** (`ai_min_image_kb`, Standard 15 KB, `0`
  schaltet es ab), unter 64x64 Pixeln, oder inline eingebettet *und* byte-identisch mit einem
  Bild auf anderen Tickets (eine Signaturgrafik — ein eingefügter Screenshot ist zwar inline,
  aber einzigartig). Jede Stufe behält das Bild, wenn ihr Signal fehlt (unbekannte Größe,
  unlesbarer Header, unbekanntes Format) — der Filter kann so nur das Logo verlieren, nie den
  Screenshot. Die Abmessungen werden aus dem Datei-Header gelesen: kein neues Gem, kein
  ImageMagick. Die Größenprüfung teilt sich jetzt mit der Vollständigkeitsprüfung
  (`RedmineExpertHelpdesk::ImageRelevance`), die dasselbe Problem für „Anhang erforderlich"
  bereits gelöst hatte. Migration 047.

### Geändert

- **Die Erkennung maschineller Mails liegt an einer Stelle** (`RedmineExpertHelpdesk::AutomatedMail`).
  Bisher hatte nur `MailProcessor` die Header-Liste, um Auto-Replies vor der Ticketerstellung
  auszusortieren; die Vollständigkeitsprüfung braucht dieselbe Antwort auf „hat das ein Mensch
  geschrieben" aus dem umgekehrten Grund. `MailProcessor` delegiert jetzt, damit beide nicht
  auseinanderlaufen.

- **Eine zweizeilige Mail mit Signatur-Logo wird wieder übersprungen.** Die Abkürzung „zu kurz
  für einen KI-Call" greift nur, wenn kein Bild anhängt — jedes Logo hat sie ausgehebelt und die
  Mail trotzdem an den Anbieter geschickt. Mit den vorher herausgefilterten Logos funktioniert
  der Skip wie dokumentiert. Gefilterte Bilder stehen im KI-Debug-Log
  (`images issue=#… candidates=… sent=… dropped=…`).

## [0.6.0] - 2026-09-02

### Behoben

- **Eine automatische Notiz kann das „Wartet auf Bearbeitung“-Kennzeichen nicht mehr löschen.** Das
  Plugin schreibt mehrere Notizen selbst — Autoresponder, Phishing-Warnung und die neue Rückfrage —
  alle mit dem anonymen Benutzer als Autor. Das Löschen des Kennzeichens hing am Recht
  `send_helpdesk_reply` des Autors, was normalerweise genügt; ein Projekt, das dieses Recht der
  Rolle *Anonym* gibt, machte damit aber aus jeder dieser Notizen „ein Bearbeiter hat geantwortet“.
  Am schlimmsten bei der Phishing-Notiz: sie läuft im selben Abruf wenige Zeilen nach dem Setzen des
  Kennzeichens, das wartende Ticket verschwand also im selben Atemzug aus der Warteschlange. Anonym
  ist jetzt grundsätzlich ausgenommen — hier spricht das Plugin, nie ein Bearbeiter, Recht hin oder
  her. Echte Bearbeiter-Antworten sind nicht betroffen: Antwort-Controller und Web-Oberfläche laufen
  beide als angemeldeter Benutzer.

### Hinzugefügt

- **Eingehende Mails werden auf ausreichende Informationen geprüft, und der Kunde kann automatisch
  um die fehlenden Angaben gebeten werden.** Ein einzeiliges „Drucker geht nicht“ ohne Screenshot,
  ohne Fehlermeldung und ohne Systemangabe kostet den Bearbeiter den ersten Durchlauf allein für
  ein „Bitte teilen Sie uns mehr mit“ — und dieser Durchlauf läuft gegen die SLA. Die Prüfung
  bewertet die **erste** Mail eines neuen Tickets und schickt dem Kunden, wenn sie zum Loslegen
  nicht reicht, eine Rückfrage aus einer Vorlage, hält im Journal fest, was erfragt wurde (je
  Projekt öffentlich oder intern), und setzt das Ticket auf Wunsch auf einen Status wie
  „Warten auf Kunde“.

  Zwei Modi, konfiguriert **je Projekt** unter *Projekt → Konfiguration → expert Helpdesk*:

  - **Regelbasiert** — Mindestlänge in Zeichen und/oder Wörtern, „Anhang erforderlich“, eine Liste
    erwarteter Begriffe sowie eine Schwelle, wie viele dieser Regeln verletzt sein müssen, bevor
    nachgefragt wird. Zitierte Verläufe, Weiterleitungs-Header und Signaturen werden vor der
    Messung entfernt, damit eine Zwei-Wort-Antwort unter einem langen Verlauf nicht als
    ausführlich durchgeht. Benötigt keine KI.
  - **KI-gestützt** — das Modell liefert ein Urteil samt der konkret fehlenden Angaben, die direkt
    in die Rückfrage-Mail wandern. Der Standard-Prompt fordert bei Software-Problemen einen
    **Screenshot** und bei Hardware-Problemen ein **Foto** an und bekommt mitgeteilt, welche Dateien
    bereits anhängen — er verlangt also nie etwas, das der Kunde schon geschickt hat. Nutzt die
    vorhandene KI-Konfiguration und erscheint in der KI-Statistik als eigener Anfragetyp
    `completeness`.

  Bilder unterhalb einer konfigurierbaren Größe (standardmäßig 15 KB) zählen in beiden Modi nicht
  als Beweismaterial — Signatur-Logos und Tracking-Pixel hängen an fast jeder Mail und würden
  „Anhang erforderlich“ sonst immer erfüllen. Die Schwelle gilt nur für Bilder; ein kleines Log
  oder PDF zählt weiterhin.

  Die Rückfrage ist **SLA-neutral**: ihre Notiz stoppt die Reaktionsuhr nicht, und der optionale
  Statuswechsel kann das Ticket nie schließen — ein geschlossenes Ticket gilt überall als Reaktion
  und als Lösung, ein Abschluss an dieser Stelle hätte also beide Uhren auf „erfüllt“ gesetzt, bevor
  der Kunde geantwortet hat. Abschluss-Status werden nicht angeboten, nicht gespeichert und nicht
  geschrieben.

  Alles ist **standardmäßig aus**, hinter einem zentralen Hauptschalter unter *Administration →
  Plugins* und einem Projekt-Modus, der auf „Aus“ steht. Betreff und Text sind Vorlagen
  (`{{missing_info}}` fügt die Liste der fehlenden Angaben ein), zentral mit optionaler Übersteuerung
  je Projekt. Je Ticket wird **höchstens einmal** nachgefragt — ein erneuter Abruf, eine
  Wiedereröffnung oder ein manueller Neuanlauf können denselben Kunden nie zweimal anschreiben, und
  die Rückfrage wird vor dem Versand in einem Row-Lock beansprucht, sodass zwei gleichzeitig
  laufende Jobs desselben Tickets nicht beide durchkommen. Der
  KI-Modus **fällt sicher aus**: eine unlesbare oder fehlgeschlagene Modellantwort gilt als
  „vollständig“, es geht also bei einer kaputten Antwort keine Mail raus.


## [0.5.1] - 2026-09-02

### Hinzugefügt

- **Textbausteine, Fußzeilen und Autoresponder kennen deutlich mehr Makros.** Der Katalog wuchs von
  sieben auf 26 Einträge: neben `{{issue.id}}`, `{{issue.subject}}` und `{{issue.url}}` stehen jetzt
  `{{issue.status}}`, `{{issue.priority}}`, `{{issue.tracker}}`, `{{issue.author}}`,
  `{{issue.assignee}}`, `{{issue.category}}`, `{{issue.version}}`, `{{issue.start_date}}`,
  `{{issue.due_date}}`, `{{issue.created_on}}`, `{{issue.updated_on}}`, `{{issue.done_ratio}}`,
  `{{issue.description}}` und `{{issue.parent_id}}` zur Verfügung.
- **Makros für den antwortenden Agenten.** `{{user.firstname}}`, `{{user.lastname}}`,
  `{{user.login}}` und `{{user.mail}}` ergänzen das bisherige `{{user.name}}`, sodass sich eine
  Signatur aus dem tatsächlich sendenden Agenten bauen lässt. Zusätzlich gibt es
  `{{project.identifier}}` neben `{{project.name}}`.
- **Benutzerdefinierte Ticket-Felder als Makros, Freigabe pro Feld.** Ein Administrator schaltet
  einzelne Felder unter *Administration → Plugins → Helpdesk → Benutzerdefinierte Felder als Makros*
  frei; nur diese werden ersetzt. Jedes freigeschaltete Feld ist sowohl über die Id
  (`{{issue.cf.42}}`, überlebt eine Umbenennung) als auch über den Namens-Slug
  (`{{issue.cf.vertragsnummer}}`, lesbar in Vorlagen) ansprechbar. Zusätzlich greift die
  Redmine-Sichtbarkeit des Feldes: Was der antwortende Agent nicht sehen darf, bleibt leer — ein
  internes Feld kann so nicht über eine geteilte Vorlage in eine Kundenmail geraten.

- **Optionaler abweichender Absender für Postfächer über Redmines SMTP.** Ein Postfach mit dem
  Antwortweg *Redmine-SMTP* kann jetzt eine From-Adresse setzen, die von der Postfach-Adresse
  abweicht (Postfach-Formular → *Abweichender Absender (From)*). Leer lässt alles wie bisher.
  Für die Wege Graph und eigenes SMTP wird der Wert bewusst ignoriert: Beide authentifizieren
  sich als das Postfach und lehnen einen fremden Absender ab.
- **Optionales `Reply-To` zum abweichenden Absender.** Standardmäßig aus: Der Regelfall ist ein
  Verteiler, der zu einem Helpdesk-Postfach wurde — die Verteiler-Adresse stellt weiterhin in
  das Postfach zu, ein `Reply-To` würde nur die interne Adresse offenlegen. *Reply-To auf die
  Postfach-Adresse setzen* einschalten, wenn Mail an die Override-Adresse nicht zurückkommt.

### Behoben

- **Tabelle der benutzerdefinierten Felder in den Einstellungen war zerschossen.** Die
  Format-Spalte gab rohe i18n-Schlüssel aus (`label_string`), weil `cf.format.label` einen String
  und kein Symbol liefert; zusätzlich zog Redmines `.tabular label`-Float die Feldnamen aus ihren
  Tabellenzellen. Die Labels nutzen jetzt Redmines Klasse `inline`, der Formatname wird übersetzt.

### Geändert

- **Makros werden nur bei Bedarf aufgelöst.** Es werden ausschließlich die Makros ausgewertet, die
  tatsächlich in der Vorlage vorkommen; eine Fußzeile mit `{{issue.id}}` liest damit weder Status
  noch Bearbeiter oder benutzerdefinierte Felder.
- **Die Makro-Chipleiste liest ihre Liste aus dem Renderer.** Chips, Einstellungs-Hinweis und
  Renderer pflegten die Makroliste bisher dreifach von Hand und konnten auseinanderlaufen. Häufige
  Makros stehen weiter direkt in der Leiste, der Rest liegt hinter „weitere Makros“, nach Präfix
  gruppiert.


## [0.5.0] - 2026-09-01

### Hinzugefügt

- **Die Ticketliste kann eine Spalte „Kunden-E-Mail" anzeigen.** Die bestehende Spalte „Kunde"
  zeigt den Anzeigenamen des Kontakts, der bei vielen Absendern lang oder unklar ist — ein
  Anzeigename wie „Vorname Nachname | Firma | Abteilung" sagt einem Bearbeiter auf einen Blick
  weniger als die reine Adresse. Die neue optionale Spalte zeigt nur die E-Mail-Adresse des
  Kontakts und ist wie ihre Schwesterspalte sortierbar; der bestehende Filter „Kunde" (der Name
  **oder** E-Mail durchsucht) deckt sie mit ab, ein zweiter Filter ist nicht nötig. Der Wert ist
  bewusst reiner Text und kein `mailto:`-Link — Links in dichten Listen werden versehentlich
  angeklickt.

### Behoben

- **Spalte und Filter „Kunde" funktionieren jetzt auch für von Agenten erstellte Tickets mit
  zugewiesenem Kunden.** Beide lasen bisher nur den Absender der ersten *eingehenden* Mail, aber
  ein Ticket, das ein Agent anlegt und einem Kunden zuweist (Initial-Mail-Flow), hat bis zur
  Antwort des Kunden keine eingehende Mail — sein Kunde war in der Liste unsichtbar und über den
  Filter nicht auffindbar, obwohl die Ticket-Sidebar ihn zeigte. Spalte, Sortierung und Filter
  lösen den Kunden jetzt so auf wie der Rest des Plugins: zuerst die autoritative
  Ticket-Verknüpfung (`helpdesk_ticket_infos`), als Fallback für Alt-Tickets der erste eingehende
  Absender. Das Löschen eines Kontakts nullt jetzt auch seine Ticket-Verknüpfungen (wie schon
  immer bei den Nachrichten), und die Auflösung überspringt verwaiste Verknüpfungen aus früheren
  Löschungen, statt einen leeren Kunden anzuzeigen.

## [0.4.0] - 2026-08-13

### Hinzugefügt

- **Neue Tickets lassen sich pro Projekt einem festen Benutzer oder einer Gruppe zuweisen.** Bislang
  konnte das Plugin ein Ticket nur demjenigen Bearbeiter geben, der zufällig geantwortet hat: Ein per
  Mail eingegangenes Ticket entstand ohne Bearbeiter, und der einzige Weg, es irgendwohin zu lenken,
  war eine Postfach-Regel auf Betreff oder Absender. Teams, die aus einer gemeinsamen Warteschlange
  arbeiten – 2nd Level, eine Rufbereitschaft, eine Dispatch-Gruppe –, konnten das überhaupt nicht
  abbilden, weil nichts im Plugin eine **Gruppe** ansprechen konnte. Unter *Projekteinstellungen →
  expert Helpdesk → Antworteinstellungen* steht jetzt **Neue Tickets zuweisen an**, eine Auswahl der
  zuweisbaren Projektmitglieder, getrennt nach Benutzern und Gruppen und mit „Nichts“ vorbelegt – für
  bestehende Projekte ändert sich also nichts. Angewendet wird sie, wenn eine eingehende Mail ein
  Ticket erzeugt, und nur dann: Antworten weisen nie neu zu, die manuelle Entscheidung eines
  Bearbeiters bleibt damit immer bestehen. Zwei Dinge haben bewusst Vorrang: ein `Assigned to:`
  im Mailtext, das Redmines eigener `MailHandler` bereits berücksichtigt hat, bevor wir hinsehen,
  und eine passende Postfach-Regel, weil sie die spezifischere Aussage ist. Die Auswahlliste kommt
  aus `Project#assignable_users`, derselben Quelle wie im Ticketformular – wir können also gar
  keinen Bearbeiter anbieten, den Redmine ablehnen würde; Gruppen erscheinen entsprechend nur,
  solange in den Redmine-Einstellungen „Zuweisung von Tickets an Gruppen erlauben“ aktiv ist. Beim
  Zuweisen wird erneut gegen diese Liste geprüft: Wer später die Rolle verliert oder das Projekt
  verlässt, wird still nicht mehr verwendet, statt ungültige Tickets zu erzeugen.

- **Postfach-Regeln können an eine Gruppe zuweisen.** Die Regelaktion *Zuweisen an* löste ihren Wert
  gegen die Projektmitglieder auf und konnte damit immer nur einen Benutzer finden – die Regel-Engine
  konnte also nicht dasselbe ausdrücken wie die neue Projektvorgabe. Die Auswahl wird jetzt aus den
  zuweisbaren Projektmitgliedern gebaut, Gruppen sind in der Beschriftung als solche gekennzeichnet,
  und gespeichert wird die Principal-ID. Regeln aus früheren Versionen enthalten einen Login und
  lösen unverändert auf – der Login wird weiterhin zuerst probiert.

### Geändert

- **„Ticket nach Antwort mir zuweisen“ greift nur noch, solange das Ticket niemandem gehört.** Die
  Option überschrieb den Bearbeiter bei jeder einzelnen Antwort: Ein Ticket, das ein Dispatcher
  gerade an das 2nd Level gegeben hatte, übernahm still der erste Bearbeiter, der antwortete – und
  ein im selben Formular ausgewählter Bearbeiter ging beim Senden verloren. Übernommen wird das
  Ticket jetzt nur, wenn es niemand hält; genau das war der Zweck der Option. Bestehende
  Zuweisungen an Benutzer oder Gruppen bleiben unangetastet.

- **Regeln, die ein Ticket zuweisen, verwenden jetzt die zuweisbaren Projektmitglieder**
  (`assignable_users`) statt aller Mitglieder (`users`). Bisher konnte eine Regel ein Mitglied als
  Bearbeiter setzen, dessen Rolle gar nicht zuweisbar ist – im Ticketformular wäre das abgelehnt
  worden.

## [0.3.0] - 2026-08-13

### Hinzugefügt

- **Bisheriger Ticketinhalt lässt sich mit einem Klick in das Notizfeld zitieren.** Wer einem Kunden
  antwortete, kopierte den Verlauf bislang von Hand zusammen – dabei geht die `>`-Kennzeichnung
  verloren, mit der Mailprogramme ein Zitat einklappen, und schlimmer: es wandert mit, was gerade
  markiert war. Neben den Formatierungsicons des Notizfeldes steht jetzt ein **Zitieren**-Button mit
  drei Einträgen: *Originale Mail* zitiert die Ticketbeschreibung (die Mail, aus der `MailHandler`
  das Ticket gemacht hat, inklusive bereits aufgelöster Inline-Bilder), *Kompletter Verlauf* nimmt
  zusätzlich alle öffentlichen Journal-Notizen auf, *Mail-Verlauf* nur diejenigen, zu denen es eine
  tatsächlich mit dem Kunden ausgetauschte Mail gibt. **Private Notizen bleiben in allen drei Fällen
  außen vor, auch bei Bearbeitern, die sie lesen dürfen** – der Text ist für einen Kunden bestimmt,
  also zählt allein die Frage, ob der Kunde ihn sehen darf. Ebenso entfallen die Buchungsnotizen des
  Plugins (Autoresponder versendet, Phishing-Links entfernt): sie sind öffentlich und vom anonymen
  Benutzer verfasst, tragen aber keine `HelpdeskMessage` – genau daran unterscheiden sie sich von
  einer Kundenmail, die unter demselben Benutzer abgelegt wurde. Sehr lange Verläufe werden gekürzt,
  damit das Notizfeld bedienbar bleibt, und die Werkzeugleiste sagt das, statt es zu verschweigen.
  Zwischen den Einträgen steht eine Trennlinie, damit sich ein langer Verlauf beim Scrollen
  überblicken lässt, statt zu einer einzigen Wand aus zitiertem Text zu verschmelzen.

- **Antwortvorlagen sind jetzt eigenständige Objekte – global und je Projekt.** Supportfälle
  wiederholen sich, trotzdem wurde bisher jede Eingangsbestätigung, jede Rückfrage und jeder
  Abschlusstext neu getippt. Vorlagen liegen nun in einer eigenen Tabelle, der Button
  **Antwortvorlagen** steht neben dem Zitieren-Button; die Vorlagen des Projekts erscheinen zuerst,
  danach die globalen aus *Administration → Plugins* – ein Projekt kann eine zentrale Formulierung
  also überschreiben, indem es denselben Namen verwendet. Der Inhalt versteht dieselben
  `{{…}}`-Makros wie Autoresponder-, Kopf-/Fußzeilen- und Betreffvorlagen; ausgewertet werden sie
  **beim Einfügen auf dem Server**, denn ein Makro braucht das Ticket, dessen Kunden und den
  handelnden Benutzer – nichts davon kennt der Browser. Bewusst eine echte Tabelle statt eines Werts
  in den Plugin-Einstellungen: dieser Hash wird immer als Ganzes geschrieben, zwei gleichzeitig
  speichernde Administratoren würden sich die Vorlagenliste gegenseitig überschreiben, und es gäbe
  weder Validierung noch Reihenfolge noch projektbezogene Einträge.

- **Der Verbindungstest im Postfach-Formular kann die vollständige Meldung kopieren.** Meldungen von
  Anbietern sind lang und die Statuszeile bricht um – was auf dem Bildschirm lesbar ist, ist also
  nicht unbedingt das, was man in ein Ticket einfügen möchte. **Meldung kopieren** legt den
  vollständigen Text in die Zwischenablage; wo die Zwischenablage-API nicht zur Verfügung steht – ein
  internes Redmine über einfaches http ist kein sicherer Kontext –, wird der Text stattdessen
  markiert, statt stillschweigend nichts zu tun.

- **Eingebettete Bilder einer eingehenden Mail erscheinen jetzt im Ticket statt als `[cid:…]`-
  Markierung.** Redmines `MailHandler` speicherte jedes Inline-Bild zwar als Anhang, ließ aber die
  Referenz des Mailprogramms im Text stehen – eine Signatur kam damit als
  `[cid:image001.png@01DD2980.37ED1560]` an, wo die Mail ein Logo zeigte. Das neue
  `RedmineExpertHelpdesk::InlineImages` ersetzt diese Markierungen – Outlooks `[cid:…]`, Gmails
  `[image: …]`, `<img src="cid:…">` sowie die Textile-/Markdown-Varianten – durch die Bildsyntax der
  eingestellten Formatierung (`!name.png!` bzw. `![](name.png)`), die auf den soeben gespeicherten
  Anhang zeigt. Bei Mails, deren Text Redmine aus dem HTML-Teil erzeugt, werden die `<img>`-Tags
  vorher in dieselbe Markierung umgeschrieben, weil Redmines HTML-zu-Text-Parser Bilder spurlos
  verwirft. Die als `.eml` am Ticket archivierte Mail bleibt in beiden Fällen unverändert, und
  Markierungen ohne passenden Anhang bleiben stehen. Abschaltbar unter
  *Administration → Plugins → Redmine expert Helpdesk → Eingebettete Bilder*.

- **An Kunden gesendete Mails zeigen ihren Sendezeitpunkt jetzt auch in der Journalüberschrift** –
  so wie eingehende Mails das bereits taten. Das Badge einer ausgehenden Notiz endet mit
  `HelpdeskMessage.sent_at` (Tooltip *Gesendet am*), womit sich der gesamte Schriftwechsel auf
  einer Zeitachse verfolgen lässt, statt die ausgehende Seite am Zeitstempel des Journaleintrags
  ablesen zu müssen – der sagt, wann die Notiz gespeichert wurde, nicht wann die Mail rausging.
- **`scripts/README.md` + `scripts/README.de.md` beschreiben das Berechtigungsmodell in
  Microsoft 365.** Wie die tenantweiten Entra-Anwendungsberechtigungen und der
  Exchange-Online-RBAC-Scope zusammenwirken (und warum das Setup erst vollständig ist, wenn
  Erstere wieder entfernt sind), dazu ein Vergleich der vier Varianten der Postfach-Auswahl
  entlang der Frage, die tatsächlich zwischen ihnen entscheidet: wer das nächste Postfach
  aufnehmen kann und was er oder sie dafür braucht – von „eine Exchange-Administratorin führt
  das Skript aus“ (`EmailList`) bis „wer das freigegebene Postfach anlegt, setzt ein Attribut
  mit“ (`CustomAttribute`). Mit Migrationspfad zwischen den Varianten und einem Abschnitt zur
  Fehlersuche.

### Geändert

- **`-ListRoleAssignments` zeigt, welche Postfächer ein Scope tatsächlich abdeckt** – indem
  Exchange Online den Filter auswertet (`Get-Recipient -RecipientPreviewFilter`), statt ihn mit dem
  Auge zu lesen; bei einem `CustomAttribute`-, Domain- oder Gruppenfilter geht es gar nicht anders.
  Mit `-TestMailbox` wird zusätzlich ausgegeben, wie Exchange Online eine bestimmte Adresse
  einordnet – das ist die Diagnose für ein Graph-403 bei einem einzelnen Postfach: 403 heißt, der
  Filter trifft es nicht, es fehlt also in dieser Liste.
- **`-ListRoleAssignments` zeigt, woraus eine Umgebung besteht.** Nur lesend: die
  App-Registrierung samt ihrer Tags, die Rollenzuweisungen und jeder Scope, auf den sie zeigen,
  jeweils mit seinem Empfängerfilter – und bei einem Adresslisten-Scope die Postfächer einzeln
  aufgeführt. Außerdem werden Rollen-/Scope-Kombinationen gemeldet, die mehrfach zugewiesen sind.
- **Tabellenausgaben werden nicht mehr abgeschnitten.** `Format-Table` bemisst die Spalten an der
  Konsolenbreite – der Berechtigungsprüfung fehlte damit das Ende eines Scope-Namens
  (`Redmine-expert-Helpdes…`), und auf einem schmalen Terminal fielen die Spalten `ScopeType` und
  `InScope` ganz weg – also gerade die beiden, die sagen, ob das Postfach überhaupt erreichbar ist.
  Die Spalten richten sich jetzt nach ihrem Inhalt und werden so breit ausgegeben, dass nichts
  verloren geht – die Ausgabe bleibt also unabhängig von der Terminalbreite korrekt und auch dann,
  wenn sie woanders eingefügt wird. Die Bestätigungsdetails in `delete-app-registration.ps1`
  bekommen dieselbe Behandlung.
- **`-RemoveDuplicateRoleAssignments` räumt doppelte Rollenzuweisungen auf.** Behält je Rolle und
  Scope eine Zuweisung und entfernt die übrigen, damit `Test-ServicePrincipalAuthorization` jede
  Rolle nicht mehr mehrfach ausgibt. Für sich allein angegeben macht das Skript nur das und hört
  auf; zusammen mit einem normalen Lauf passiert das Aufräumen als Teil davon, und `-WhatIf` listet
  auf, was entfernt würde, ohne etwas zu entfernen. Zuweisungen auf verschiedenen Scopes gelten nie
  als Duplikate, eine DEV- und eine LIVE-Installation sind also voreinander sicher.
- **`scripts/setup-azure-app.ps1` kann Postfächer in ein bestehendes Setup aufnehmen.** Bisher
  brach das Skript ab, sobald eine App-Registrierung mit dem angegebenen Namen existierte – ein
  weiteres Projekt anzubinden hieß deshalb, entweder das gesamte Tenant-Setup abzuräumen und neu
  aufzubauen (mit neuem Client-Secret und entsprechender Änderung in Redmine) oder den Exchange
  Online Management-Scope von Hand zu bearbeiten. Das Skript ist jetzt durchgängig wiederholt
  ausführbar: vorhandene App-Registrierung, Service Principal, Client-Secret, EXO-Service-Principal,
  Management-Scope und Rollenzuweisungen werden weiterverwendet statt doppelt angelegt, und ein
  Lauf mit einer neuen Adresse in `-MailboxEmailList` nimmt diese in den bestehenden RBAC-Scope
  auf. Client-ID und Client-Secret bleiben gültig, unter *Administration → Plugins → Redmine
  expert Helpdesk* ändert sich also nichts.
- **`-MailboxEmailList` wirkt jetzt ergänzend.** Der Parameter beschrieb bisher den vollständigen
  Scope; er beschreibt jetzt die Adressen, die im Scope enthalten sein müssen, bereits vorhandene
  bleiben erhalten. Das alte Verhalten („genau diese Liste“) liefert das neue
  `-ReplaceMailboxList`, den Zugriff auf ein Postfach entzieht `-RemoveMailboxEmailList`.
- **Ein erneuter Lauf vergibt die Entra-Graph-Berechtigungen nicht noch einmal.**
  `Mail.ReadWrite`/`Mail.Send` wirken additiv zum RBAC-Scope, Schritt 5 des Setups entfernt sie
  bewusst wieder; sie beim Aufnehmen eines Postfachs erneut zu vergeben, gäbe der App
  stillschweigend wieder Zugriff auf jedes Postfach des Tenants. Vergeben werden sie deshalb nur
  noch, wenn der Lauf die App-Registrierung selbst angelegt hat oder das neue
  `-EnsureEntraGraphPermissions` es ausdrücklich verlangt. Aus demselben Grund legt ein erneuter
  Lauf ohne `-NewClientSecret` kein zweites Client-Secret an.
- **Weitere Ergänzungen im Skript:** `-WhatIf` zeigt eine Scope-Änderung vorab an (alter Filter,
  neuer Filter, aufgenommene und entfernte Adressen), ohne zu schreiben; `-TestMailbox` nimmt
  mehrere Adressen und verwendet standardmäßig die im Lauf hinzugekommenen; die Prüfung der
  Berechtigung wiederholt sich mehrfach, weil Exchange Online einen Moment braucht, bis eine
  Scope-Änderung repliziert ist, ein sofortiges `InScope: False` also noch kein Fehler ist;
  `-RbacScopeName` ist ein Parameter wie schon in `delete-app-registration.ps1`; und `-SelfTest`
  führt die Prüfungen des Scope-Filters offline aus, ohne Verbindung zu einem Tenant.

  Das Skript vergibt Zugriff auf Postfächer, es legt sie nicht an – die Postfächer müssen weiterhin
  im Tenant vorhanden sein.

- **Die Einrichtungsskripte finden ihre Ressourcen über eine Markierung statt über Namen.**
  Anzeigenamen waren der einzige Anker an einer Installation – eine von Hand unter einem anderen
  Namen als der Skriptvorgabe angelegte Einrichtung wurde damit gar nicht gefunden, und das Skript
  legte dann stillschweigend eine zweite, parallele App-Registrierung samt Scope an, statt die erste
  zu erweitern. `setup-azure-app.ps1` taggt die App-Registrierung jetzt (`Tags` enthält
  `RedmineExpertHelpdesk`, über `-ResourceTag` einstellbar) und sucht sie über dieses Tag; der
  Service Principal wird über die AppId aufgelöst; und welcher Management-Scope erweitert wird,
  steht in den vorhandenen Rollenzuweisungen der App – ein anders benannter Scope wird also
  erweitert statt verdoppelt. Installationen aus der Zeit vor dem Tag werden beim nächsten Lauf
  nachträglich markiert, das repariert sich also von selbst. `-AppDisplayName` und `-RbacScopeName`
  braucht es damit nur noch für die Ersteinrichtung oder zur Abgrenzung, und
  `delete-app-registration.ps1` findet sein Ziel auf demselben Weg. Mehrere Installationen in einem
  Tenant hält `-Environment` auseinander (siehe unten).
- **`-Environment` richtet eine Dev-Installation neben der Live-Installation ein.** Ein Dev-Stack
  braucht eine eigene App-Registrierung, damit seine Plugin-Instanz nicht an die
  Live-Helpdesk-Postfächer kommt – die beiden auseinanderzuhalten hieß bisher, bei jedem einzelnen
  Lauf passenden Anzeigenamen und Scope-Namen mitzugeben. `-Environment DEV` leitet jetzt alle drei
  Kennungen auf einmal ab – Tag `RedmineExpertHelpdesk:DEV`, App `redmine-expert-helpdesk-dev`,
  Scope `Redmine-expert-Helpdesk-Mailboxes-DEV` –, damit nichts kollidiert und ein Dev-Lauf nur noch
  `-Environment DEV` ist. Die Bezeichnung ist frei wählbar (`TEST`, `STAGING`, …) und
  Groß-/Kleinschreibung spielt keine Rolle; `delete-app-registration.ps1` nimmt sie ebenfalls, das
  Abräumen allein der Dev-Seite ist also `-Environment DEV`. Die Vorgabe `LIVE` erzeugt exakt die
  bisher verwendeten Namen, abgesichert durch einen Selbsttest, damit bestehende Installationen
  weiterhin gefunden werden. Jede Installation trägt zusätzlich das schlichte Tag
  `RedmineExpertHelpdesk`, über das sich unabhängig von der Umgebung alle Installationen eines
  Tenants auflisten lassen.

### Behoben

- **Bereits am Ticket hängende Bilder kamen beim Kunden nie an.** Zu Inline-Teilen der Mail wurden
  nur Bilder gemacht, die ein Bearbeiter gerade erst eingefügt oder hineingezogen hatte; alles, was
  schon am Ticket gespeichert war, blieb als `<img src="image001.png">` stehen – ein relativer Pfad,
  der in einem Mailprogramm nichts bedeutet, der Kunde sah also ein leeres Kästchen. Solange man ein
  Bild nur durch Einfügen in eine Antwort bekam, fiel das nicht auf; mit dem Zitieren, das die Bilder
  der Ursprungsmail mit einem Klick übernimmt, wurde es offensichtlich. Berücksichtigt werden jetzt
  auch die Bild-Anhänge des Tickets selbst; ein frisch eingefügtes Bild schlägt weiterhin ein
  gleichnamiges älteres, und Anhänge, deren Dateiname im Text gar nicht vorkommt, wandern nach wie
  vor nicht in die Mail. Die Auflösung liegt jetzt in `RedmineExpertHelpdesk::ReplyImages`, dem
  Gegenstück zu `InlineImages` für die ausgehende Richtung, und ist damit durch Tests abgedeckt,
  statt privat im Antwort-Controller zu stecken.

- **`-WhatIf` hielt die Entra-ID-Schreibzugriffe nicht auf.** Der Parameter war als Probelauf
  dokumentiert und sicherte die Exchange-Online-Aufrufe ab, die Microsoft-Graph-Aufrufe liefen aber
  trotzdem – `-RemoveEntraGraphPermissions -WhatIf` entfernte die Berechtigungen also wirklich,
  `-NewClientSecret -WhatIf` legte wirklich ein Secret an, das niemand notiert hat, und
  `-EnsureEntraGraphPermissions -WhatIf` vergab wirklich wieder tenantweiten Mailzugriff. Jeder
  Schreibzugriff ist jetzt ausdrücklich abgesichert, statt sich darauf zu verlassen, dass das
  Graph-SDK die Einstellung beachtet; die übrigen Anlagevorgänge sind unter `-WhatIf` gar nicht
  erreichbar, weil der Lauf vorher abbricht.
- **Werte wurden ohne Maskierung von Apostrophen in Exchange-Online-Empfängerfilter eingesetzt.**
  Ein Gruppen-DN (`O'Brien`) oder eine Adresse (`o'brien@example.com`) mit Apostroph hätte den
  Scope-Filter zerstört oder stillschweigend verändert, welche Postfächer er trifft. Alle vier
  Varianten maskieren jetzt, das Zurücklesen einer Adressliste versteht die maskierte Form, und die
  Maskierung ist idempotent – ein erneuter Lauf kann also keine weitere Ebene von Anführungszeichen
  hinzufügen. Für den Graph-`$filter` galt dieselbe Regel bereits.
- **`delete-app-registration.ps1` konnte in seinen Löschabfragen die falsche App benennen.** Wurde
  eine App über das Tag gefunden, nannte die Bestätigung dennoch den Parameter `-AppDisplayName` und
  suchte damit auch die vorläufig gelöschte Kopie und den Exchange-Service-Principal – bei einer
  Installation unter abweichendem Namen beschrieb die Abfrage also ein anderes Objekt als das
  gelöschte, und die Folgeschritte fanden nichts. Gearbeitet wird jetzt mit der tatsächlich
  gefundenen App (AppId für das Exchange-Objekt, echte Anzeigenamen sonst), und bei mehreren Apps
  mit demselben Tag bricht das Skript ab, solange nicht `-AppDisplayName` oder `-Force` sagt, welche
  gemeint ist.
- **Die Berechtigungsprüfung meldete Erfolg für ein Postfach, das gar nicht im Scope war.** Exchange
  Online liefert `InScope` als Zeichenkette `"False"`, und jede nicht-leere Zeichenkette ist in
  PowerShell wahr – die Prüfung kehrte sich damit um und meldete „All tested mailboxes are in scope“
  für ein Postfach, das die App nicht erreichen konnte. Da davon `-RemoveEntraGraphPermissions`
  abhängt, hätte ein Handeln darauf die tenantweiten Berechtigungen entfernt, während der
  RBAC-Scope das Postfach tatsächlich nicht abdeckte – das Postfach wäre unerreichbar geworden. Der
  Wert wird jetzt ausdrücklich ausgewertet, alles Unbekannte gilt als nicht im Scope, und das
  Ergebnis wird gezählt statt auf Wahrheitswert geprüft.
- **Dieselbe Rolle wurde bei jedem Lauf erneut auf den Scope zugewiesen.** Die Prüfung auf eine
  bestehende Zuweisung verglich `RoleAssigneeName`, einen Anzeigenamen, der nicht mit dem der
  App-Registrierung übereinstimmen muss; wich er ab, fand die Prüfung nichts und jeder Lauf legte
  eine weitere Zuweisung an. Zuweisungen werden jetzt über `-RoleAssignee` aufgelöst, und
  Duplikate aus früheren Läufen werden samt Befehl zum Entfernen gemeldet.
- **Den Parameter einer Scope-Variante anzugeben, ohne die Variante zu nennen, wurde stillschweigend
  ignoriert.** `-MailboxCustomAttributeValue "…"` ließ `-MailboxScopeOption` auf der Vorgabe
  `EmailList` stehen, der Parameter blieb also wirkungslos und der Lauf brach mit der Aufforderung
  nach `-MailboxEmailList` ab – dem Parameter einer anderen als der offensichtlich gemeinten
  Variante. Die Variante ergibt sich jetzt aus dem angegebenen Postfach-Parameter; Parameter zweier
  Varianten anzugeben oder einen, der einem ausdrücklichen `-MailboxScopeOption` widerspricht, ist
  ein Fehler statt einer stillschweigenden Entscheidung. Die `EmailList`-Meldung nennt außerdem die
  Parameter der übrigen Varianten, und die `-TestMailbox`-Meldung sagt, welchen Scope sie prüft.
- **Ein Apostroph in `-AppDisplayName` machte die Suche nach der App-Registrierung kaputt** – in
  beiden Skripten. Einfache Anführungszeichen begrenzen Zeichenketten in einem OData-Filter und
  müssen zum Maskieren verdoppelt werden; unmaskiert lief ein solcher Name entweder auf einen Fehler
  oder fragte stillschweigend etwas anderes ab – in `setup-azure-app.ps1` hätte das eine doppelte
  App-Registrierung bedeutet, in `delete-app-registration.ps1` eine nicht gefundene und damit nicht
  entfernte App.

### Behoben

- **Ein fehlgeschlagener Microsoft-Graph-Aufruf nennt jetzt, was Graph tatsächlich gemeldet hat.**
  Die Meldung endete beim HTTP-Status, ein 403 ließ sich damit nicht von einem anderen 403
  unterscheiden – `ErrorAccessDenied` (der Exchange-RBAC-Scope deckt dieses Postfach nicht ab) und
  `MailboxNotEnabledForRESTAPI` (das Postfach ist inaktiv, vorläufig gelöscht oder liegt
  on-premises) sehen so gleich aus und erfordern gegensätzliche Maßnahmen. Graph nennt den Grund im
  Antwortkörper, den die Ausnahme bereits mitführte, aber nie zeigte; Code und Meldung stehen jetzt
  darin. Nicht lesbare, leere oder HTML-Antworten ergänzen nichts, statt einen Fehler auszulösen.

## [0.2.4] - 2026-08-07

### Behoben

- **Der Reiter „KI-Statistik“ erscheint nicht mehr, wenn die KI abgeschaltet ist.** Er wurde in
  jedem Helpdesk-Projekt angezeigt, sobald jemand die globale Berechtigung *KI-Nutzungsstatistik
  ansehen* hatte – auch bei deaktivierten KI-Funktionen und deaktivierter Wissensbasis, wo er
  ausschließlich zu einer leeren Seite führte. Der Reiter erscheint jetzt, sobald mindestens eine
  der beiden Funktionen aktiv ist (die Seite weist sowohl KI-Zusammenfassungen als auch
  Wissensbasis-Anfragen aus, jede der beiden allein macht sie also sinnvoll); die Seite selbst
  antwortet bei beidem aus mit 403, statt über die direkte URL erreichbar zu bleiben.

- **Doppelte DOM-IDs bei jeder Checkbox in den Plugin-Einstellungen und im Postfach-Formular.**
  Vor jeder Checkbox steht ein verstecktes Feld mit ihrem Aus-Wert, und Rails leitete aus dem
  gemeinsamen Feldnamen für beide dieselbe ID ab – `getElementById` lieferte damit das unsichtbare
  versteckte Feld statt der Checkbox. Die versteckten Felder haben jetzt keine ID mehr (12
  Checkboxen in *Administration → Plugins → Redmine expert Helpdesk* und im Postfach-Formular).
  Das Absenden der Formulare war nie betroffen, weshalb es bisher nicht auffiel.

### Geändert

- **Nur noch eine Stelle entscheidet, ob die KI-Funktionen aktiv sind.** Die Prüfung auf
  `ai_enabled` / `kb_enabled` lag in acht Controllern, Jobs, Patches, Views und Rake-Tasks als
  Kopie vor – und fehlte beim Reiter „KI-Statistik“ vollständig, was zu obigem Fehler führte. Alle
  Stellen nutzen jetzt die neuen Prädikate in `RedmineExpertHelpdesk::AiFeatures`. Abgesehen von
  der Fehlerbehebung ändert sich das Verhalten nicht.

## [0.2.3] - 2026-08-06

### Added

- **Tickets, die auf Bearbeitung warten, sind jetzt sofort erkennbar.** Wenn ein Kunde per Mail
  geantwortet hat – oder eine Antwort ein geschlossenes Ticket wiedereröffnet hat – war nirgends
  markiert, dass das Ticket Aufmerksamkeit braucht; Mitarbeiter mussten sich mit dem SLA-Status
  behelfen. Ein Ticket wird nun als **Wartet auf Bearbeitung** markiert, sobald eine eingehende
  Antwort zu einem bestehenden Ticket eintrifft. Die Markierung entfällt, sobald ein Mitarbeiter
  öffentlich antwortet oder das Ticket schließt. Vier Oberflächen zeigen sie an: eine sortierbare
  Spalte **Wartet auf Bearbeitung** samt Filter in der Ticket-Liste, eine hervorgehobene Zeile,
  ein Zähler in der Seitenleiste der Ticket-Liste und ein Block *Helpdesk: Wartet auf Bearbeitung*
  für „Meine Seite". Private Notizen löschen die Markierung bewusst nicht – eine interne Notiz ist
  keine Antwort an den Kunden. Abschaltbar unter *Administration → Plugins → Redmine expert
  Helpdesk*.

- **Kurze Mails kosten keinen KI-Aufruf mehr.** Ein zweizeiliges „Bitte rufen Sie zurück" fasst
  sich selbst zusammen, trotzdem ging jede eingehende Mail an den Anbieter. Die neue zentrale
  Einstellung **Min. Eingabezeichen** (*Administration → Plugins → Redmine expert Helpdesk*,
  Standard 200) legt die Schwelle fest: darunter überspringt `HelpdeskAiSummaryJob` den Anbieter
  (und das Wissensbasis-Retrieval) und legt eine interne Notiz an, die festhält, dass die
  Zusammenfassung übersprungen wurde und warum. Die Notiz wird wie jede andere KI-Notiz
  protokolliert und behält damit ihr 🤖-Badge im Journal (0 Tokens); der eingesparte Aufruf
  taucht in der Nutzungsstatistik auf. Vor der Messung werden
  Leerzeichen normalisiert, damit Quoted-Printable-Umbrüche die Länge nicht aufblähen; Mails mit
  Bildern gehen immer an die KI, und `0` deaktiviert die Prüfung.
- **KI-Diagnose hat ein eigenes Log-Level.** Das neue `RedmineExpertHelpdesk::AiLogger`
  (Gegenstück zu `MailLogger`) schreibt die gemessene Eingabelänge und die Entscheidung als
  `[helpdesk][ai] length issue=#… chars=… min=… images=… decision=skip|summarize` – mit dem
  Schweregrad aus **Log-Level für KI-Diagnose** (*Logging*, Standard `debug`, `off` schaltet ab).
  Rails loggt in Produktion auf `:info` und würde eine `debug`-Zeile verschlucken – die
  Einstellung sähe kaputt aus –, deshalb wird eine Zeile unterhalb der Logger-Schwelle auf diese
  angehoben und trägt ihren Schweregrad stattdessen im Präfix. Ohne die Zeile ließe sich die
  Schwelle nur raten.

### Fixed

- **Die automatische Wiedereröffnung erscheint jetzt in der Ticket-Historie.** Der `MailProcessor`
  setzte den Wiedereröffnungs-Status per `save(validate: false)` ohne Journal – der Status sprang
  also von geschlossen auf offen, ohne Spur in Historie oder Aktivitäten. Der Statuswechsel wird
  nun als Detail an dem Journal vermerkt, das die eingehende Antwort ohnehin anlegt: ein
  Historien-Eintrag statt zwei, und keine zusätzliche Benachrichtigungsmail.

- **Graph wurde als Versandweg für IMAP-Postfächer angeboten, für die er nicht funktionieren kann.**
  Ein IMAP-Postfach über die zentrale Graph-Registrierung senden zu lassen, ist bei „Microsoft 365
  über IMAP" legitim (und in Tenants ohne SMTP-AUTH der einzige funktionierende Weg) — die Regel las
  dafür aber die **Spalte** `oauth_preset` des Postfachs, die gar nicht wirksam ist, wenn die
  Zugangsdaten aus den Plugin-Einstellungen kommen (Standard). Ein Postfach mit globalen
  Zugangsdaten wurde damit an einem Wert gemessen, den niemand benutzt: leer (die REST-API füllt ihn
  nie nach) verbot Graph für ein echtes Microsoft-Postfach, ein veraltetes `microsoft` erlaubte ihn
  auf einer Installation mit globaler Vorlage „Google". Zusätzlich wurde nie geprüft, ob überhaupt
  eine zentrale App-Registrierung existiert — auf einer reinen IMAP-Installation ließ sich `graph`
  auswählen und speichern und scheiterte erst beim Senden. `HelpdeskMailbox#microsoft_hosted?` fragt
  jetzt `MailboxCredentials.preset_for` nach der **wirksamen** Vorlage, und das neue
  `#graph_transport_available?` verlangt zusätzlich konfigurierte zentrale Zugangsdaten (ein
  Graph-Postfach bleibt ausgenommen — sein Backend ist ohnehin Graph, und die Forderung würde es
  unspeicherbar machen, solange die Azure-App noch eingerichtet wird). Das Postfach-Formular wendet
  dieselbe Regel an, die Option erscheint also nicht mehr, wo sie nicht funktionieren kann.

### Changed

- **Der Versandweg steht jetzt neben dem Mail-Anbieter im Postfach-Formular.** "Versandweg" saß im
  Abschnitt *Antwortvorlagen* zwischen Kopfzeile, Fußzeile und Signaturvorschau — eine technische
  Transportentscheidung unter Textbausteinen, und eine, die Antworten, Initialmails und den
  Autoresponder gleichermaßen betrifft, nicht nur Antworten. Er steht jetzt direkt unter
  *Anbieter* am Kopf des Formulars, wo "wie kommt Mail rein" und "wie geht Mail raus"
  zusammen gelesen werden. Gespeicherte Werte und Feldname (`reply_transport`) bleiben unverändert,
  es muss nichts neu konfiguriert werden.

### Added

- **Jede ausgehende Mail wird mit ihrem Transportweg protokolliert.** Ausgehende Mail verlässt das
  Plugin über drei Transportwege (Graph `sendMail`, eigener SMTP-Server des Postfachs, globales
  ActionMailer-SMTP von Redmine) aus vier Stellen (Agenten-Antwort, Initialmail, Autoresponder,
  SLA-Benachrichtigung) — bei einer vermissten Mail stand im Log nirgends, *auf welchem Weg* sie
  versendet wurde. Alle Sendestellen laufen jetzt über `RedmineExpertHelpdesk::MailLogger`, der pro
  Mail eine Zeile mit Route (inkl. SMTP-Host/Port), Postfach, Projekt, Ticket, Empfängern,
  Message-ID und Betreff schreibt. Fehlgeschlagene Sendungen werden auf **error**-Level samt
  Exception protokolliert und weitergeworfen, die bestehende Fehlerbehandlung bleibt unverändert.
  Das Log-Level der Erfolgsmeldung ist unter *Administration → Plugins → Redmine expert Helpdesk →
  Protokollierung* konfigurierbar (`mail_log_level`, Standard `info`; `debug` hält sie aus einem
  Produktiv-Log heraus).

## [0.2.2] - 2026-08-04

### Added

- **Postfächer in der REST-API.** Mit der generischen IMAP/SMTP-Unterstützung ist die
  Konfiguration eines Postfachs deutlich gewachsen (Backend-Auswahl, IMAP-/SMTP-Hosts,
  OAuth2-Grants und -Presets, Gesendet-Ordner) — erreichbar war davon über die API nichts:
  Postfächer waren reine UI-Angelegenheit, und die eingebettete Postfach-Referenz an einem Ticket
  verriet nicht einmal, über welches Backend die Mail hereingekommen war. Es gibt jetzt eine
  vollständige CRUD-Ressource: `GET`/`POST /projects/:id/helpdesk/mailboxes` und
  `GET`/`PUT`/`DELETE /helpdesk/mailboxes/:id`, dazu
  `POST /helpdesk/mailboxes/:id/test_connection`, um die gespeicherte Konfiguration zu prüfen und
  die Ordner aufzulisten. Lesen erfordert wie Schreiben `manage_helpdesk`, denn die Konfiguration
  legt Hosts, Benutzernamen und OAuth-Client-/Tenant-IDs offen. **Secrets sind
  schreibgeschützt-einseitig**: `mail_password`, `oauth_client_secret` und `oauth_sa_key` lassen
  sich setzen, werden aber nie zurückgeliefert — stattdessen enthalten die Antworten Booleans wie
  `mail_password_set` —, und ein `"-"` löscht ein gespeichertes Secret, genau wie das maskierte
  Feld in der Oberfläche. Der interaktive OAuth-Consent bleibt in der UI; `oauth_connected` zeigt
  einem API-Client, wenn er noch aussteht. Die eingebettete Postfach-Referenz an Tickets und
  Nachrichten führt jetzt `provider` mit. Siehe `API.md`.
- **KI- und Wissensbasis-Einstellungen in der Projekteinstellungs-API.** `GET`/`PUT
  /projects/:id/helpdesk/settings` hat sämtliche `ai_*`- und `kb_*`-Felder stillschweigend
  ausgelassen, KI-Zusammenfassung und RAG-Wissensbasis waren also nur über die Oberfläche
  konfigurierbar. Beide werden jetzt wie die SLA- und Phishing-Einstellungen gelesen und
  geschrieben.
- **`docs/redmine_org/` — gepflegte Vorlagen für das Plugin-Verzeichnis auf redmine.org.** Der
  Eintrag unter <https://www.redmine.org/plugins/redmine_expert_helpdesk> wird in Textile
  gerendert, nicht in Markdown. Die Beschreibung musste deshalb bei jeder Aktualisierung von Hand
  umgesetzt werden und war unbemerkt veraltet: Sie warb noch mit „nur Microsoft O365 wird
  unterstützt“, nachdem 0.2.0 längst das generische IMAP/SMTP-Backend mitbrachte.
  `description.textile`, `installation.textile` (das Verzeichnis führt beide in getrennten
  Feldern) und `releases/<version>.textile` enthalten nun den aktuellen Text, ohne Nacharbeit
  einfügbar. Das Aktualisieren gehört zum Erstellen
  eines Releases (dokumentiert in `CLAUDE.md` und `.github/copilot-instructions.md`); `docs/` ist
  von den Release-Archiven ausgenommen, es wird also nichts davon ausgeliefert.

### Fixed

- **Beide READMEs hatten kein Inhaltsverzeichnis.** Sie umfassen über 1150 Zeilen mit rund 20
  Hauptabschnitten; um herauszufinden, ob das Plugin etwa die Wissensbasis oder den
  Release-Prozess dokumentiert, musste man die ganze Datei durchscrollen. Beide beginnen jetzt
  mit einer Inhaltsübersicht in Dokumentreihenfolge, die drei Anbieter-Rezepte eingerückt unter
  *Mail-Anbieter*.
- **`README.de.md` war von der englischen Struktur abgewichen**, die die Sprachrichtlinie
  synchron halten möchte. Die Abschnitte zu KI-Zusammenfassung und Wissensbasis standen am Ende
  statt hinter der REST-API; die CI-Beschreibung war ein Unterabschnitt von *Tests ausführen*,
  wo das Englische ihr einen eigenen Abschnitt *Tests* gibt; und *Kunde einem bestehenden Ticket
  zuordnen* fehlte in der deutschen Datei komplett. Abschnittsreihenfolge und Anzahl der
  Unterabschnitte stimmen jetzt eins zu eins überein.
- **Die redmine.org-Quellen erwähnten die REST-API nicht.** `description.textile` führte jede
  andere Funktion auf, ließ die API aber bei einem blanken Link am Ende, und
  `installation.textile` dokumentierte nur die beiden per Schlüssel gesicherten
  Cron-Endpunkte — nirgends stand also, dass der REST-Webservice unter *Administration →
  Konfiguration → API* aktiviert sein muss oder dass die Postfach-Endpunkte auch zum Lesen
  `manage_helpdesk` verlangen. Beides ist jetzt beschrieben.
- **Die README hat das Plugin weiterhin als reine Microsoft-365-Lösung vorgestellt.** Der
  Einleitungssatz — „E-Mail-zu-Ticket-Plugin für Redmine mit Microsoft-365-Anbindung über die
  Microsoft Graph API" — stammte aus der Zeit vor dem generischen IMAP/SMTP-Backend; der
  Absatz, den die meisten Leser als einzigen sehen, widersprach damit der Funktionsliste
  direkt darunter. Es ist dieselbe stille Drift, die schon
  `docs/redmine_org/description.textile` nach dem Release von 0.2.0 noch „only Microsoft O365
  is supported" verkünden ließ. Ebenfalls korrigiert: der Punkt *Kundenantworten*, der den
  Graph-`sendMail`-Weg als einzigen Versandweg beschrieb, sowie ein Hinweis unter
  *Voraussetzungen*, dass `rake db:create RAILS_ENV=test` neben den RedmineUP-Plugins nicht
  funktionieren kann (der Task bootet Rails, und `redmine_contacts` ruft `table_exists?` gegen
  die noch nicht existierende Datenbank auf).
- **Die Phishing-Erkennung lief unter Ruby 4.0 (Redmine-7-Images) auf einen Fehler.** Der
  `PhishingScanner` hat mit `CGI.parse` das eingepackte Ziel aus Microsoft SafeLinks und anderen
  Redirect-Links geholt; Ruby 4.0 hat diese Methode entfernt. Jeder Link mit Query-String löste
  damit `NoMethodError: undefined method 'parse' for class CGI` aus — SafeLinks wurden nicht mehr
  aufgelöst und Redirect-Links nie markiert. Query-Strings werden jetzt über einen kleinen Helfer
  `query_pairs` mit `URI.decode_www_form_component` zerlegt. Bewusst nicht mit
  `URI.decode_www_form`: das wirft bei einem Segment ohne `=` und verwirft dann den ganzen
  Query-String samt der gültigen Paare, während `CGI.parse` tolerant war — und genau die
  Redirect-Links, für die dieser Code existiert, sind selten sauber gebaut.

## [0.2.1] - 2026-08-04

### Changed

- **Die Ordnerfelder im Postfach-Formular sind jetzt echte Auswahlfelder.** Alle fünf (Quelle,
  verarbeitet, übersprungen, fehlerhaft, gesendet) waren `<input list="…">` an einer gemeinsamen
  `<datalist>`. Browser zeichnen dieses Popup genau wie ihren eigenen Ausfüllverlauf — kein
  erkennbares Aufklapp-Element, nicht gestaltbar und in mehreren Browsern nur Präfix-Treffer —, ein
  wirklich aus dem Postfach gelesener Ordner war also nicht von einem früher eingetippten Wert zu
  unterscheiden. Jedes Feld hat nun einen `▾`-Schalter, der die vollständige Liste öffnet, beim
  Tippen nach Teilzeichenfolge filtert (`arbeit` findet also `Verarbeitet`) und Pfeiltasten, Enter,
  Escape sowie Mausauswahl unterstützt. Freitext bleibt gültig: ein noch nicht vorhandener Ordner
  wird als `+ "…" anlegen` angeboten und weiterhin beim Speichern erzeugt, der bestehende Ablauf
  bleibt also unverändert. Reines JavaScript, keine neue Abhängigkeit
  (`assets/stylesheets/helpdesk_mailbox_form.css`).

## [0.2.0] - 2026-08-04

### Added

- **Issue-Vorlagen für GitHub.** Fehlermeldungen und Feature-Wünsche werden jetzt über
  YAML-Formulare in `.github/ISSUE_TEMPLATE/` erfasst. Damit sind die Angaben, die bisher in den
  meisten Meldungen fehlten — Plugin-Version, die Tabelle aus Administration → Information und der
  betroffene Bereich — von vornherein Pflicht. Freie Issues sind deaktiviert; `config.yml`
  verweist stattdessen auf die README und `API.md`.
- **Generische IMAP/SMTP-Postfächer mit moderner Authentifizierung.** Bisher konnte das Plugin
  Mails ausschließlich über die Graph-API aus Microsoft 365 abholen — Google Workspace, Exchange
  On-Premises, selbst gehostete Dovecot-/Zimbra-Server und gewöhnliche Hoster waren damit außen
  vor. Ein Postfach wählt sein Backend jetzt über die neue Spalte `provider` (`graph` —
  unveränderte Vorgabe — oder `imap`). Eingehende Mails kommen über IMAP
  (`lib/redmine_expert_helpdesk/imap_client.rb`), ausgehende gehen über den eigenen SMTP-Server des
  Postfachs (`smtp_sender.rb`); beides kapselt `imap_provider.rb`. Migrationen `034` und `035`.
- **OAuth2 (XOAUTH2) als Standard-Anmeldung mit drei Verfahren.** `client_credentials`
  (nur Anwendung; Microsoft-IMAP benötigt `IMAP.AccessAsApp` / `SMTP.SendAsApp` im Tenant),
  `authorization_code` (einmalige interaktive Zustimmung, Refresh-Token verschlüsselt gespeichert —
  für Gmail und beliebige Identity Provider) und `jwt_bearer` (Google-Dienstkonto mit domainweiter
  Delegierung; die Assertion wird mit `OpenSSL::PKey::RSA` signiert, ein `jwt`-/`googleauth`-Gem
  ist also nicht nötig). Umgesetzt in `oauth_token_provider.rb`, der gemeinsame SASL-String liegt
  in `xoauth2.rb`. Benutzername/Passwort über TLS bleibt als zweite `auth_method` für Server ohne
  OAuth2 erhalten. **Keine neuen Gems** — `net/imap` und `net/smtp` sind bereits
  Laufzeitabhängigkeiten des von Redmine mitgelieferten `mail`-Gems.
- **OAuth-Zustimmungsablauf.** Neuer `HelpdeskOauthController` mit *einer festen* Callback-URL
  (`/helpdesk/oauth/callback`), weil Identity Provider nur exakt registrierte Redirect-URIs
  akzeptieren; die Postfach-ID steckt in einem signierten, zehn Minuten gültigen `state`
  (`Rails.application.message_verifier`) statt im Pfad. Das Postfach-Formular zeigt die URL
  schreibgeschützt neben einer Schaltfläche „Verbinden“/„Neu verbinden“ und dem Verbindungsdatum.
- **Verbindungsvorlagen** für Microsoft 365, Google Workspace und generische Server
  (`provider_presets.rb`) füllen Hosts, Ports, Endpunkte und Scopes vor. Sie greifen sowohl im
  Formular als auch serverseitig in `HelpdeskMailbox#apply_preset!`, damit auch über die API
  angelegte Postfächer sie erhalten, und **überschreiben nie einen manuell eingetragenen Wert**.
- **Schaltfläche „Verbindung testen“** im Postfach-Formular
  (`HelpdeskMailboxesController#test_connection`) meldet das Ergebnis der Anmeldung und listet die
  sichtbaren Ordner — für beide Provider.
- **Verschlüsselte Geheimnisse.** Postfach-Passwörter, Client-Secrets, Refresh-Tokens und
  Dienstkonto-Schlüssel werden über `secret_box.rb` gespeichert (`ActiveSupport::MessageEncryptor`
  auf Basis von `secret_key_base` — `ActiveRecord::Encryption` gibt es erst ab Rails 7, dieses
  Plugin unterstützt weiterhin Redmine 5.1). Werte tragen das Präfix `enc:v1:`; alles ohne dieses
  Präfix wird unverändert zurückgegeben, sodass bestehender Klartext lesbar bleibt und keine
  Datenmigration nötig ist. Achtung: Ein Wechsel von `secret_key_base` macht gespeicherte
  Geheimnisse unwiederbringlich — sie müssen dann neu eingegeben werden.
- **Ausgehende Mails werden als Kopie im Gesendet-Ordner des Postfachs abgelegt.** Graphs
  `sendMail` erledigt das von selbst, reines SMTP nicht — ein IMAP-Helpdesk-Postfach zeigte
  deshalb nur die eingehende Hälfte jeder Unterhaltung. `ImapClient#append_sent` legt die
  Nachricht jetzt als gelesen ab, unabhängig vom Versandweg — auch beim globalen Redmine-Relay,
  das nirgends etwas ablegt. Der Ordner stammt aus dem `\Sent`-Kennzeichen des Servers nach
  RFC 6154, dann aus der neuen Spalte `sent_folder`, dann aus der Vorlage (`Sent Items` /
  `[Gmail]/Sent Mail` / `Sent`); „Verbindung testen“ nennt den erkannten Ordner. **Ein
  fehlgeschlagenes APPEND wird protokolliert und verschluckt** — der Kunde hat die Mail zu diesem
  Zeitpunkt bereits, und ein Ablageproblem darf nie wie ein Versandfehler aussehen.

### Changed

- **`MailProcessor` ist jetzt providerneutral.** Er spricht mit einem `MailProvider` statt mit dem
  `GraphClient` und verarbeitet ein normalisiertes `MailProvider::MessageMeta`-Struct statt roher
  Graph-JSON-Schlüssel (`meta['subject']`, `meta.dig('from','emailAddress','address')`, …). Ein
  kompletter Abrufzyklus läuft in einem einzigen `provider.with_session`-Block, IMAP öffnet also
  eine Verbindung pro Abruf statt einer pro Nachricht. `GraphProvider` kapselt den **unveränderten**
  `GraphClient`; `GraphClient::GraphError` erbt nun von `MailProvider::ProviderError`, wodurch die
  bestehenden `rescue`-Stellen in `HelpdeskFetchController` und `HelpdeskRepliesController` ohne
  weiteren Umbau mitziehen.
- **Der Antwort-Transport kennt jetzt die Option `provider`** (`REPLY_TRANSPORTS`) und nutzt sie als
  Vorgabe für neue Postfächer: Antworten gehen über das, wofür das Postfach selbst konfiguriert ist
  — Graph oder eigener SMTP-Server. Die bisherigen Werte `graph` und `smtp` (globale
  ActionMailer-Einstellungen von Redmine) verhalten sich unverändert. Verdrahtet in
  `HelpdeskRepliesController` und `InitMailer#send_provider_mime`.
- **Die Herkunft der Zugangsdaten ist jetzt explizit.** `credentials_source` (`global` | `mailbox`)
  entscheidet, woher ein Postfach seine Zugangsdaten liest; leere Felder werden bewusst **nicht**
  aus der jeweils anderen Quelle ergänzt, weil ein halb gefülltes Postfach, das sich stillschweigend
  gegen den falschen Tenant anmeldet, genau der Fehlerfall ist, der zwei Wahrheitsquellen unhaltbar
  macht. `graph` + `global` verhält sich identisch zu vorher. Globale Vorgaben für
  IMAP/SMTP-Postfächer wurden in die Einstellungs-Partial und `init.rb` aufgenommen.
- **Der Cache-Schlüssel des Graph-Access-Tokens enthält jetzt einen Fingerabdruck der
  Zugangsdaten.** Ein gewechseltes Client-Secret hinterließ bisher bis zu eine Stunde lang ein
  veraltetes Token im Cache.

### Fixed

- **Das Wechseln eines OAuth2-Client-Secrets verwarf das zwischengespeicherte Access-Token nicht.**
  Der Kommentar an `OauthTokenProvider#cache_key` versprach, dass „jede Änderung an den
  Zugangsdaten den Schlüssel ändert“ — der Fingerabdruck enthielt aber nur `client_id`,
  `tenant_id`, `token_url`, `scope` und das Grant, und keines davon ändert sich, wenn allein das
  Secret rotiert wird. Das zum abgelösten Secret ausgestellte Token blieb dadurch bis zu seinem
  Ablauf in Gebrauch (bis zu `expires_in - 120` Sekunden). Die Secrets sind jetzt Teil des
  Fingerabdrucks, der ein SHA-256-Digest ist — in den Cache-Schlüssel selbst gelangt also nichts
  Sensibles. Der vorhandene Test konnte das nie aufdecken: Redmines Testumgebung verwendet einen
  Null-Cache, das „zwischengespeicherte“ Token wurde stillschweigend verworfen und jeder Zugriff
  sah aus wie eine frische Anfrage.
- **Presets und globale Verbindungsvorgaben konnten weder Port noch Verschlüsselung setzen.**
  `HelpdeskMailbox#apply_preset!` weist nur dort zu, wo `self[attr].blank?` gilt. Migration `034`
  hatte `imap_port` / `imap_security` / `smtp_port` / `smtp_security` aber Spaltenvorgaben
  mitgegeben (993 / `ssl` / 587 / `starttls`), und eine Spaltenvorgabe ist nie leer — die Zuweisung
  wurde also jedes Mal übersprungen. Nur `imap_host` und `smtp_host`, die keine Spaltenvorgabe
  haben, funktionierten überhaupt. Die in `apply_preset!` dokumentierte Rangfolge (ein benanntes
  Preset schlägt die globalen Vorgaben, das Preset `generic` weicht ihnen) war damit für vier von
  sechs Feldern toter Code. Aufgefallen ist das nie, weil die Presets `microsoft` und `google`
  selbst 993/587 verwenden. Migration `037` entfernt die vier Vorgaben und gibt die Entscheidung an
  `apply_preset!` zurück; `ImapClient#port` und `SmtpSender#port` greifen bei leerer Spalte ohnehin
  je nach Sicherheitsmodus auf sinnvolle Werte zurück. Gespeicherte Werte bleiben unangetastet.
- **Ein neues IMAP-Postfach startete auf einem Antwort-Transport, den die eigene Validierung
  ablehnt.** `reply_transport` hatte die Vorgabe `graph` (Migration `014`, als Graph das einzige
  Backend war), während `#available_reply_transports` `graph` ausschließlich
  `microsoft_hosted?`-Postfächern anbietet — ein reines IMAP-Postfach musste den Wert also erst
  vom Formular überschreiben lassen, bevor es speicherbar war. Migration `037` ändert die Vorgabe
  auf `provider` („das eigene Backend dieses Postfachs“), das für jedes Postfach gültig ist; bei
  einem Graph-Postfach löst `#outgoing_route` es unmittelbar wieder nach `graph` auf.
- **Der Autoresponder ignorierte den Antwort-Transport des Postfachs.**
  `MailProcessor#send_autoresponder` rief bedingungslos `GraphClient#send_mail_mime` auf; ein auf
  SMTP eingestelltes Postfach verschickte seine automatischen Eingangsbestätigungen also trotzdem
  über die Graph-API — und ein IMAP-Postfach hätte sie überhaupt nicht versenden können. Jetzt wird
  wie bei allen anderen ausgehenden Pfaden der Provider des Postfachs verwendet.
- **Härtung: Die Ordner-AJAX-Endpunkte vertrauten einem beliebigen Parameter `mailbox_address`.**
  `HelpdeskMailboxesController#folders` / `#create_folder` / `#ensure_mailbox_folders` bauten daraus
  direkt einen `GraphClient`, sodass jede Person mit `manage_helpdesk` in irgendeinem Projekt die
  Ordner **jedes** Postfachs auflisten oder anlegen konnte, das die zentrale Azure-App-Registrierung
  erreicht. Der Provider wird nun aus dem übermittelten Formularzustand im Kontext des aktuellen
  Projekts oder aus dem gespeicherten Datensatz aufgebaut — dessen Geheimnisse nie an den Browser
  zurückwandern.
- **Startabbruch und ein wirkungsloser OAuth-Controller, beide durch das Autoloading verursacht.**
  `oauth_token_provider.rb` definierte `OAuthTokenProvider`, während Zeitwerk aus diesem Dateinamen
  `OauthTokenProvider` erwartet — Redmine brach beim Start mit einem `Zeitwerk::NameError` ab.
  Unabhängig davon hieß der neue Controller `HelpdeskOauthController`, genau wie der bereits in
  RedmineUPs `redmine_contacts_helpdesk` enthaltene; da sich alle Plugins einen Autoload-Pfad
  teilen, wurde ausschließlich deren Klasse geladen und das Postfach-Formular scheiterte an
  `undefined method 'callback_url'`. Unserer heißt jetzt `ExpertHelpdeskOauthController` mit den
  Route-Helfern `expert_helpdesk_oauth_*`. Der öffentliche Callback-Pfad
  `/helpdesk/oauth/callback` bleibt unverändert, beim Identity Provider muss also nichts neu
  hinterlegt werden.

- **Redundante und wirkungslose globale Einstellungen.** Die Plugin-Einstellungen boten *zwei*
  App-Registrierungen an — die seit jeher vorhandene `tenant_id`/`client_id`/`client_secret` und
  ein zweites Tripel `default_oauth_tenant_id`/`_client_id`/`_client_secret` — im Microsoft-Fall
  also dieselbe Entra-App, mit einer Vorrangregel, die auf dem Bildschirm nirgends erklärt war.
  Das zweite Tripel entfällt; es gibt jetzt genau eine zentrale Registrierung, die sich Graph und
  OAuth2-IMAP/SMTP teilen. Umgekehrt wurden `default_imap_host`/`_port`/`_security` und
  `default_smtp_host`/`_port`/`_security` zwar gespeichert, aber von keiner Codestelle gelesen —
  sie dienen jetzt als Rückfallwert der Vorlage „Andere / selbst gehostet“, sodass ein Betreiber
  mit einem einzigen Mailserver diesen einmal zentral statt an jedem Postfach einträgt. Eine
  benannte Vorlage (Microsoft, Google) hat weiterhin Vorrang, ein ausdrücklicher Wert am Postfach
  vor beidem.
- **„Netzwerkfehler“ statt Ordnerliste bei jedem gespeicherten Postfach.** Der gehärtete
  Ordner-Endpunkt schickt das gesamte Formular per `new FormData(form)` — auf einer
  Bearbeiten-Seite also samt Rails' verstecktem Feld `_method=put`. Rails wertete es aus, machte
  aus dem POST ein PUT auf die Member-Route und führte `#update` mit `id="folders"` aus: ein 404,
  an dessen HTML-Rumpf anschließend der JSON-Parser scheiterte, weshalb das Formular einen
  Netzwerkfehler meldete. Das Feld wird jetzt aus der Anfrage entfernt, und eine Antwort ohne JSON
  nennt ihren tatsächlichen HTTP-Status statt pauschal „Netzwerkfehler“. Betroffen waren „Ordner
  laden“, „Ordner anlegen“ und „Verbindung testen“ bestehender Postfächer; neue Postfächer
  funktionierten, weil ihr Formular kein `_method` enthält.

- **Die Passwort-Anmeldung für einfache IMAP/SMTP-Server handelt ihr Verfahren jetzt aus.** Beide
  Protokolle waren auf genau eines festgelegt: IMAP schickte immer das Kommando `LOGIN`, SMTP
  verlangte immer `AUTH LOGIN`. Ein Server, der `LOGINDISABLED` anzeigt (RFC 3501 verlangt das auf
  ungeschützten Verbindungen, Dovecot setzt es entsprechend) oder nur `PLAIN` bzw. `CRAM-MD5`
  anbietet, wies damit völlig korrekte Zugangsdaten wie einen Anmeldefehler ab. `ImapClient`
  weicht jetzt auf `AUTHENTICATE PLAIN`/`LOGIN` aus, wenn das einfache Kommando abgelehnt wird,
  und `SmtpSender` wählt das erste von `PLAIN`, `LOGIN`, `CRAM-MD5`, das der Server tatsächlich
  anbietet. Ist keines nutzbar, sagt die Fehlermeldung das und verweist auf die Verschlüsselung,
  statt falsche Zugangsdaten zu behaupten.
- **Die IMAP-Capability-Liste wird nach der Anmeldung neu gelesen.** Sie stammte aus der Antwort
  vor der Anmeldung, und `MOVE` sowie `UIDPLUS` werden häufig erst danach angezeigt — der Client
  konnte deshalb den destruktiven Weg über ein einfaches `EXPUNGE` gehen, obwohl der Server beides
  beherrscht.

- **Der Autoresponder ignorierte auch den Versandweg `smtp`.** Die vorige Korrektur löste ihn von
  seinem fest verdrahteten Graph-Aufruf und stellte ihn auf das Backend des Postfachs um — richtig
  für die Wege `provider` und `graph`, aber weiterhin an *SMTP (Redmine-Standard)* vorbei: Ein
  Postfach, das über Redmines eigene ActionMailer-Konfiguration versendet, schickte seine
  automatischen Eingangsbestätigungen trotzdem über die Graph-API oder den eigenen SMTP-Server.
  `MailProcessor#deliver_autoresponder` folgt jetzt derselben Dreiteilung wie Antworten und
  Erstmails, und `graph` meint auch dann die zentrale Registrierung, wenn die Mail über IMAP kam.

- **Ein IMAP-Postfach ließ sich auf den Versand über Microsoft Graph stellen.** Die Auswahl bot
  jedem Postfach alle drei Werte an, sodass ein Gmail- oder Dovecot-Postfach auf
  `POST /users/{adresse}/sendMail` gegen die zentrale Azure-Registrierung zeigen konnte — ein 404,
  der erst beim Versand auffiel, während die Antwort an den Kunden verloren war. `graph` wird
  jetzt nur noch für ein Postfach angeboten und akzeptiert, das Microsoft auch hostet: ein
  `graph`-Postfach oder ein `imap`-Postfach mit der Microsoft-Vorlage (das legitime Szenario
  „Microsoft 365 über IMAP“). Das Formular blendet die Option aus, und `HelpdeskMailbox` prüft
  dieselbe Regel, sodass auch die API sie nicht speichern kann.
- **Jeder Ausgangsweg entschied für sich, welcher Provider versendet.** Der Replies-Controller,
  `InitMailer` und `MailProcessor` hielten je eine eigene Kopie dieser Verzweigung, und jede war
  mindestens einmal falsch — zuletzt der Autoresponder. Es gibt jetzt genau ein
  `MailProvider.outgoing_for(mailbox)`, und `effective_reply_transport` heißt `outgoing_route`,
  denn es steuert Antworten, Erstmails und den Autoresponder gleichermaßen, nicht nur Antworten.

### Changed (Konfigurationsoberfläche)

- **Die Einstellungsseite zeigt nur noch die Felder, die der gewählte Anbietertyp wirklich
  braucht.** Die Vorlage steht an erster Stelle und steuert den Rest: die Tenant-ID erscheint nur
  bei Microsoft, die Authorize-/Token-URLs, der Scope und die IMAP/SMTP-Hosts nur bei „Andere /
  selbst gehostet“, die Callback-URL nur beim Verfahren „Einmalige Zustimmung“ und die
  Azure-Hinweise nur bei Microsoft. Die API-Keys der Cron-Endpunkte stehen jetzt in einem eigenen
  Abschnitt, denn mit Mail-Zugangsdaten haben sie nichts zu tun.
- **Das Postfach-Formular blendet seine eigenen Zugangsdaten-Felder aus, wenn das Postfach die
  Plugin-Einstellungen nutzt.** In diesem Modus werden sie vollständig ignoriert; sie stehen zu
  lassen, zeigte einen zweiten Satz Werte ohne jede Wirkung. Für die Tenant-ID und das Trio aus
  URLs und Scope gelten dieselben Vorlagenregeln wie oben. Der Knopf „Verbinden“ bleibt in beiden
  Fällen sichtbar — das Refresh-Token gehört zum Postfach, nicht zur App-Registrierung.

- **„Verbindung testen“ prüft den Weg, über den das Postfach tatsächlich versendet**, statt immer
  SMTP zu prüfen: SMTP beim eigenen Server, Graph beim Graph-Weg und nichts beim Redmine-Relay,
  dessen Zustand Redmines eigene Sache ist.

### Migration

- `036_add_sent_folder_to_helpdesk_mailboxes.rb` — `sent_folder`. Leer bedeutet „den Server
  fragen“, es ist also keine Konfiguration nötig.
- `034_add_provider_to_helpdesk_mailboxes.rb` — `provider`, `credentials_source`, `imap_host`,
  `imap_port`, `imap_security`, `imap_username`, `imap_verify_ssl`, `imap_unseen_only`,
  `imap_timeout`, `smtp_host`, `smtp_port`, `smtp_security`, `smtp_username`, `smtp_verify_ssl`,
  `auth_method`, `mail_password_enc`.
- `035_add_oauth_tokens_to_helpdesk_mailboxes.rb` — `oauth_preset`, `oauth_grant`,
  `oauth_tenant_id`, `oauth_client_id`, `oauth_client_secret_enc`, `oauth_authorize_url`,
  `oauth_token_url`, `oauth_scope`, `oauth_refresh_token_enc`, `oauth_token_expires_at`,
  `oauth_connected_at`, `oauth_sa_email`, `oauth_sa_key_enc`.
- Beide sind idempotent (`unless column_exists?`). Bestehende Postfächer erhalten
  `provider = 'graph'` und `credentials_source = 'global'`, es ist also **keine Änderung an der
  Konfiguration** bestehender Installationen nötig.

### Hinweise zum IMAP-Verhalten

- Durchgängig werden UIDs verwendet (`UID SEARCH`/`FETCH`/`STORE`/`MOVE`); Sequenznummern
  verschieben sich, sobald parallel auf das Postfach zugegriffen wird.
- Abrufe nutzen `BODY.PEEK[...]`, nie `BODY[...]` — letzteres würde stillschweigend `\Seen` setzen.
- Ordnernamen werden als lesbares UTF-8 mit `/` gespeichert und auf dem Transportweg in
  modifiziertes UTF-7 sowie das Trennzeichen des Servers übersetzt — deutsche Ordnernamen wie
  `Gelöschte Elemente` hängen davon ab.
- Verschoben wird mit `MOVE` (RFC 6851), sofern der Server es anbietet, sonst mit `COPY` +
  `\Deleted` + `UID EXPUNGE` (UIDPLUS). Server, die keines von beidem können, fallen auf ein
  einfaches `EXPUNGE` zurück, das auch **andere** bereits als `\Deleted` markierte Nachrichten im
  Quellordner entfernt; das wird als Warnung protokolliert und in der Oberfläche benannt.

## [Unreleased] 2026-07-24 (85)

### Added
- **Dokumentation: „Ablauf pro Postfachabruf" wieder mit `MailProcessor` synchronisiert.** Das
  Diagramm war veraltet: Es fehlten der Auto-Reply-Filter, die Phishing-Prüfung
  (quarantine vs. neutralize), die MIME-Vorverarbeitung (Thread-Header-Entfernung für das
  Wiedereröffnungs-Alterslimit, `Auto-Submitted`-Entfernung bei NDRs, Setzen von
  `In-Reply-To`/`References`), die Wiedereröffnung bei Antworten, die `HelpdeskTicketInfo`-
  Verknüpfung sowie das asynchrone Einreihen der KI-Zusammenfassung. Außerdem war von einem
  einzigen „Zielordner" die Rede, während der Code drei verwendet
  (`processed_folder` / `skipped_folder` / `failed_folder`, mit Fallbacks). Ergänzt Hinweise zu
  Zielordnern und zur Fehlerisolierung pro Nachricht. In `README.md` gespiegelt.
- **`LICENSE`-Datei (GPL-2.0-or-later)** – das Plugin steht nun ausdrücklich unter der GNU General
  Public License v2 oder später, also unter derselben Lizenz wie Redmine selbst. Ergänzt einen
  Copyright-/Lizenz-Header in `init.rb` sowie die Abschnitte **Lizenz** und **Komponenten von
  Drittanbietern** in `README.md` / `README.de.md` (dokumentiert das mitgelieferte, MIT-lizenzierte
  Chart.js 4.4.6 und chartjs-plugin-datalabels 2.2.0, beide lokal ausgeliefert – zur Laufzeit kein
  CDN-Aufruf).
- **KI-Nutzungsstatistik**: ein projektbezogener Reiter **„KI-Statistik"** (analog zur SLA-Statistik
  – Zeitraumauswahl, Kennzahlen auf einen Blick, Chart.js-Diagramme) mit Anfragevolumen, Token-
  Verbrauch, Aufteilung nach Anfragetyp/Provider-Modell, Erfolg/Fehler, Antwortzeit und Stoßzeiten.
  Grundlage ist ein neues, einheitliches **KI-Nutzungsprotokoll** (`helpdesk_ai_requests`, Migration
  033), das **jeden** KI-Aufruf erfasst – Zusammenfassungen, KB-Extraktion, Embeddings und RAG-
  Retrieval – inkl. Fehlversuchen (bislang nur geloggt) und Embedding-Token (bislang verworfen).
  Der Zugriff ist über eine neue **globale** Berechtigung `view_helpdesk_ai_statistics` geschützt
  (einer Rolle, z. B. „ai-admin", gewähren, um den Reiter in allen Helpdesk-Projekten zu sehen).
  Nur Token – noch keine Kosten/Preise.
- **Administrationsmenü**-Eintrag („expert Helpdesk", mit Headset-Icon), der direkt auf die
  Plugin-Einstellungen verlinkt – die Konfiguration ist so mit einem Klick über die
  Administrations-Sidebar und die Administrations-Übersicht erreichbar, statt über den Umweg
  *Plugins → Konfigurieren*. Das Icon ist versionsabhängig: SVG-Sprite-Icon aus dem Plugin auf
  Redmine 6/7, klassisches `icon-*`-CSS-Icon auf Redmine 5 (`init.rb`, `assets/images/icons.svg`).

### Fixed
- Ticket-Listenansicht: Der per JavaScript eingefügte Button **„Neues Helpdesk-Ticket"**
  (neben „Neues Ticket") wurde unter Redmine 7 „zerhackt" dargestellt – er nutzte noch die alte
  `icon icon-*`-CSS-Klasse, die Redmine 7 entfernt hat, sodass kein Icon mehr geliefert wurde.
  Der Button stellt jetzt – wie die übrigen JS-erzeugten Buttons – das SVG-Sprite-Icon über
  `window.hdSpriteIcon('email')` voran (Fallback auf reines Label, wenn nicht verfügbar)
  (`lib/redmine_expert_helpdesk/hooks.rb`).

### Changed
- **Dokumentationsbeispiele verwenden jetzt neutrale Platzhalter**: Die Microsoft-Graph-/Exchange-
  Beispiele in `README.md`, `README.de.md` und `scripts/setup-azure-app.ps1` nutzen durchgängig
  `helpdesk.example.com` / `@example.com`, und der Abschnitt zum Entwicklungs-Workflow in
  `CLAUDE.md` verweist relativ auf das Repository-Wurzelverzeichnis statt über einen absoluten
  Pfad. Damit sind die Beispiele für jede Installation direkt übernehmbar –
  `-MailboxDomainSuffix` / `-MailboxEmailList` sind ohnehin installationsspezifische Parameter
  und mussten immer gesetzt werden. Keine funktionale Änderung.
- **Bildschirmfotos in beiden READMEs**: `README.md` und `README.de.md` beginnen jetzt mit einer
  kurzen Galerie der wichtigsten Ansichten (SLA-Statistik, KI-Statistik, Kundenliste, Ticketseite)
  und enthalten Bildschirmfotos in den Abschnitten zu Kunden, KI-Zusammenfassungen und
  Wissensbasis – so lässt sich das Plugin beurteilen, ohne es vorher zu installieren. Die Bilder
  liegen unter `docs/screenshots/{en,de}/` und sind **aus den Release-Archiven ausgeschlossen**
  (`--exclude='docs'` in `.github/workflows/release.yml`), das Installationspaket wächst also nicht.
- **Neue Hilfsskripte** `scripts/seed_screenshot_demo.rb` und `scripts/teardown_screenshot_demo.rb`
  erzeugen und entfernen das synthetische Demo-Projekt, aus dem die Bildschirmfotos stammen
  (Kontakte, Tickets mit realistischer SLA-Verteilung, KI-Protokoll, Wissensbasis-Einträge). Beide
  arbeiten ausschließlich innerhalb eines Projekts, schreiben keine globalen Einstellungen und sind
  – wie der übrige `scripts/`-Ordner – nicht Teil der Release-Archive.

## [Unreleased] 2026-07-23 (84)

### Added
- Tag-gesteuerte GitHub-Releases (`.github/workflows/release.yml`): Beim Pushen eines
  semver-Tags (`git tag vX.Y.Z && git push origin vX.Y.Z`) baut ein Workflow das Plugin als
  `redmine_expert_helpdesk-<version>.zip` **und** `.tar.gz` (Top-Level-Ordner
  `redmine_expert_helpdesk/`, Dev-/CI-Dateien ausgeschlossen) und veröffentlicht ein
  GitHub-Release mit diesen Archiven. Die Version wird in `init.rb` gepflegt (Single Source of
  Truth); vor dem Tag setzt der Maintainer `version '...'` in `init.rb`, der Workflow **prüft**
  nur, dass die init.rb-Version zum Tag passt (sonst bricht er ab). Die Release-Notes stammen aus
  den seit dem letzten Tag neu hinzugekommenen CHANGELOG-Einträgen. Releases entstehen
  ausschließlich auf Tags, nicht bei normalen Pushes/PRs.

## [Unreleased] 2026-07-23 (83)

### Changed
- Ticket-Seitenleiste: Die KI-/Wissensbasis-Bedienelemente (🤖 KI-Zusammenfassung neu erzeugen,
  💡 KB-Lösungsvorschläge und manuelle KB-Kuratierung) sind nicht mehr in die Kundenkarte
  eingebettet, sondern stehen in einer eigenen Karte **„KI-Assistent"** direkt unterhalb der
  Kundenkarte (sie beziehen sich auf das Ticket, nicht auf den Kunden). Die Karte erscheint nur,
  wenn für das Projekt tatsächlich KI/KB aktiv ist. Der **🤖-Neu-erzeugen-Button** berücksichtigt
  jetzt zusätzlich den projektbezogenen Schalter *KI-Zusammenfassungen für dieses Projekt erzeugen*
  (`ai_summary_enabled`) – nicht mehr nur den globalen `ai_enabled`
  (`app/views/helpdesk/_issue_sidebar.html.erb`, neuer i18n-Key `label_helpdesk_ai_assistant`).

## [Unreleased] 2026-07-23 (82)

### Fixed
- Kompatibilität mit RedmineUP `redmine_contacts_helpdesk`: In Umgebungen mit diesem Plugin
  führte das Öffnen der Projekteinstellungen zu **HTTP 500**
  („super: no superclass method 'project_settings_tabs'"). Ursache war die Kollision unseres
  `prepend`/`super`-Patches mit deren `alias_method_chain`-Patch derselben Methode.
  `ProjectsHelperPatch` erweitert `project_settings_tabs` jetzt per **UnboundMethod-Capture**
  (statt prepend/super) und koexistiert reihenfolgeunabhängig mit alias_method_chain-Plugins
  (`lib/redmine_expert_helpdesk/patches/projects_helper_patch.rb`, `init.rb`).
- Kompatibilität mit RedmineUP `redmine_contacts_helpdesk` (Fortsetzung): Bei aktivem RedmineUP-
  Helpdesk-Modul im Projekt schlug die **Ticket-Liste mit HTTP 500** fehl
  („super: no superclass method 'column_content'") — dieselbe prepend/super-vs-alias_method_chain-
  Kollision auf `QueriesHelper#column_content`. `QueriesHelperPatch` nutzt jetzt ebenfalls
  **UnboundMethod-Capture**; die SLA-Ampel-Spalten koexistieren mit RedmineUPs Spalten-Rendering
  (`lib/redmine_expert_helpdesk/patches/queries_helper_patch.rb`, `init.rb`).
- Namenskollisionen mit RedmineUP behoben: beide Plugins meldeten einen Einstellungs-Reiter namens
  `helpdesk` an (gleiche DOM-ID → nur ein Reiter zeigte den korrekten Inhalt), und beide zeigten
  Modul **und** Reiter mit dem identischen Anzeigenamen „Helpdesk". Behoben:
  - Reiter-Name jetzt **`expert_helpdesk`** (interne Redirects in
    `helpdesk_fetch`/`helpdesk_mailboxes`/`helpdesk_project_settings` angepasst).
  - Anzeigenamen jetzt **„expert Helpdesk"** für den Reiter (neuer i18n-Key
    `label_expert_helpdesk`) und das Projektmodul (`project_module_helpdesk`), damit sie sich vom
    RedmineUP-„Helpdesk" unterscheiden. Der Modul-Bezeichner bleibt `:helpdesk` (kein Daten-
    Migrationsbedarf; RedmineUP nutzt `:contacts_helpdesk`).
  (`lib/redmine_expert_helpdesk/patches/projects_helper_patch.rb`, `config/locales/{en,de}.yml`).

## [Unreleased] 2026-07-23 (81)

### Changed
- SLA-Statistik: **fertige Zeitraum-Auswahl** (Letzte 7/30/90 Tage, 6/12 Monate, 5 Jahre,
  Benutzerdefiniert). Die Datumsfelder erscheinen nur noch bei „Benutzerdefiniert". Der
  Gruppierungswechsel verengt breite Presets weiterhin auf ein passendes Fenster (ersetzt die
  bisherige Datums-Klemme). Server berechnet die Daten aus dem Preset; explizite Datums-Links
  gelten weiterhin als „Benutzerdefiniert" (`helpdesk_sla_statistics_controller.rb`,
  `index.html.erb`, `helpdesk_sla_stats.js`).

## [Unreleased] 2026-07-23 (80)

### Fixed
- SLA-Statistik: Beim Wechsel der Gruppierung (Tag/Woche/Monat/Jahr) wurde der zuvor gewählte
  (breite) Zeitraum übernommen — z. B. zeigte „Tag" nach der Monatsansicht ein ganzes Jahr an
  Tagesbalken. Der Zeitraum wird beim Gruppierungswechsel jetzt auf ein passendes Fenster
  begrenzt (Tag 30 Tage, Woche 12 Wochen, Monat 12 Monate, Jahr 5 Jahre; Enddatum bleibt); eine
  bereits engere Auswahl bleibt erhalten (`assets/javascripts/helpdesk_sla_stats.js`).

## [Unreleased] 2026-07-23 (79)

### Changed
- Docker-Image-Smoke-Test (`.github/workflows/docker-image.yml`): **Redmine 7.0** in die Matrix
  aufgenommen (offizielles Image `redmine:7.0` ist jetzt veröffentlicht) – getestet werden nun die
  Tags `5.1`, `6.0`, `6.1`, `7.0`. README-Tag-Listen entsprechend ergänzt.

## [Unreleased] 2026-07-22 (78)

### Added
- **Wissensbasis (RAG) aus KI-Zusammenfassungen.** Aus geloesten Tickets wird per KI ein
  `{Problem, Loesung}`-Paar extrahiert, als Embedding in einem **externen Vektor-Store**
  abgelegt und bei kuenftigen Zusammenfassungen fuer **Loesungsvorschlaege** aus aehnlichen
  frueheren Faellen genutzt.
  - **Vektor-Store zentral waehlbar** (`kb_backend`): **Qdrant** (reines HTTP, kein Zusatz-Gem)
    oder **Postgres + pgvector** (benoetigt das `pg`-Gem im Deployment; `PgvectorStore` laedt es
    LoadError-gekapselt). Beide hinter einer `KnowledgeStore`-Schnittstelle
    (`lib/redmine_expert_helpdesk/knowledge_store.rb`).
  - **Strikte Projekt-Isolation:** Qdrant eine Collection je Projekt (`helpdesk_kb_p<id>`),
    pgvector ein zwingendes `WHERE project_id = $1` – ein Projekt sieht nie das Wissen eines anderen.
  - **Pro-Projekt-Optionen:** Beitrag `kb_ingest_mode` = off/auto/**manual** (manuell: beim
    Schliessen entsteht ein `pending`-Eintrag, Freigabe per Seitenleisten-Button) und Anzeige
    `kb_proposal_display` = off/summary/sidebar/both.
  - **Aufnahme** beim Schliessen (via `Issue#after_save` in `patches/issue_patch.rb`, damit auch
    Sammel-Updates (Bulk) und API-/Skript-Aenderungen erfasst werden – nicht nur Einzel-Updates;
    async `HelpdeskKnowledgeIngestJob`) und per Batch-Rake `redmine_expert_helpdesk:kb_backfill`;
    `kb_reembed` baut die Vektoren nach Modellwechsel neu.
  - **Embeddings** zentral konfiguriert (OpenAI oder self-hosted OpenAI-kompatibel – Anthropic
    hat keine Embeddings-API; Fallback auf den Chat-Key bei gleichem Anbieter). Neuer
    `AiClient#embed`, `KnowledgeExtractor`, Modelle `HelpdeskKnowledgeEntry`/`HelpdeskKbProposal`,
    Migrationen `030`–`032`, i18n (de/en), Unit-Tests. Default **deaktiviert**; Datenschutz-Hinweis
    (Problem-/Loesungstext geht an den Embeddings-Anbieter – self-hosted fuer rein lokalen Betrieb).

## [Unreleased] 2026-07-21 (77)

### Added
- Projekt-KI-Einstellungen: Option **„Kompletten Ticketverlauf einbeziehen"** – statt nur der
  auslösenden Mail wird der gesamte Verlauf (Beschreibung + Notizen) an die KI gegeben; die
  eigenen KI-Zusammenfassungs-Notizen werden ausgeschlossen (keine Rekursion). Zusätzliche
  Unteroption **„Auch private Notizen einbeziehen"** (Standard aus; Datenschutz-Hinweis: private
  Notizen gehen dann ebenfalls an den Anbieter). Migration `029`
  (`ai_include_journal`, `ai_include_private_notes`).

## [Unreleased] 2026-07-21 (76)

### Fixed
- KI-Zusammenfassung mit OpenAI **GPT-5-/o-Modellen** (z. B. `gpt-5-nano`) schlug mit
  `HTTP 400 – Unsupported parameter: 'max_tokens' ... Use 'max_completion_tokens' instead`
  fehl. Der OpenAI-Provider sendet jetzt `max_completion_tokens` (funktioniert auch für
  ältere Modelle wie `gpt-4o-mini`); der `custom`-Provider bleibt bei `max_tokens`
  (self-hosted Ollama/vLLM/LocalAI verstehen meist nur diesen Parameter).
- KI-Fehler protokollieren jetzt zusätzlich den **Antwort-Body des Providers** (gekürzt) –
  dort steht der eigentliche Grund (falsches Modell, nicht unterstützter Parameter,
  Kontextlänge …), statt nur „HTTP 400".

### Added
- Button **„KI-Zusammenfassung neu erzeugen"** in der Ticket-Seitenleiste
  (`HelpdeskAiController#regenerate`, Berechtigung `send_helpdesk_reply`): stößt die
  Zusammenfassung der Erstmail manuell an (`force`, unabhängig von der projektspezifischen
  Aktivierung/Umfang) – nützlich für Tickets, deren KI-Lauf zuvor fehlschlug oder die vor
  Aktivierung der Funktion eingingen. Erzeugt eine neue private Notiz inkl. Token-Badge.
- **Modell-Hinweis** in den zentralen Einstellungen: empfohlene, schnelle/günstige Modelle je
  Provider (OpenAI `gpt-4o-mini`/`gpt-5-nano`, Anthropic `claude-haiku-4-5`, self-hosted
  `llama3.1`), Vision-Hinweis und Hinweis, bei Reasoning-Modellen „Max. Ausgabe-Tokens" nicht zu
  niedrig zu setzen.

## [Unreleased] 2026-07-21 (75)

### Added
- **KI-Zusammenfassungen eingehender Mails (pro Projekt).** Bei aus eingehenden Mails
  erzeugten Tickets (optional auch bei Journal-Antworten) fasst eine KI das Anliegen des
  Kunden zusammen – hilfreich bei schwer verständlichen Mails oder weitergeleiteten
  Verläufen mit verstreuten Informationen. Die Zusammenfassung wird als **private
  (interne) Journal-Notiz** ans Ticket gehängt.
  - **Zentrale Konfiguration** (*Administration → Plugins*): Anbieter (OpenAI /
    Anthropic / Eigener OpenAI-kompatibler Endpunkt für self-hosted wie Ollama, vLLM,
    LocalAI, LM Studio), API-Key, Endpunkt, Modell, Standard-Prompt (guter Default
    mitgeliefert) sowie Limits (Eingabezeichen / Ausgabe-Tokens / Timeout).
  - **Projekt-Konfiguration** (Helpdesk-Tab): aktivieren, Umfang (nur Erstmail vs. auch
    Antworten), Prompt erben/erweitern/ersetzen, und **pro Projekt wählbar**, welche
    Anhänge an die KI gehen: Dateinamen/Metadaten, extrahierter Text (PDF via optionalem
    `pdf-reader`, Textdateien) und/oder Bilder (Vision-Modell nötig).
  - **Asynchron** via ActiveJob (`HelpdeskAiSummaryJob`) – KI-Latenz/-Fehler blockieren
    den Mailabruf nicht; scheitert der Call, wird das Ticket dennoch erzeugt (Fehler wird
    nur geloggt). Neuer `lib/redmine_expert_helpdesk/ai_client.rb`, Migration `027`,
    Einstellungs- und Projekt-UI, i18n (de/en). Default **deaktiviert** (Opt-in pro
    Projekt); Datenschutz-Hinweis in READMEs (Mailinhalt + gewählte Anhänge gehen an den
    Anbieter – Eigener Endpunkt ermöglicht rein lokalen Betrieb).
  - **Token-Verbrauch** wird je Zusammenfassung protokolliert (neues Modell/Tabelle
    `HelpdeskAiSummary`, Migration `028`) und – analog zu den Empfänger-Badges (An/CC/BCC) –
    als 🤖-Badge im Journal-Header der Zusammenfassungs-Notiz angezeigt (Tooltip:
    Eingabe-/Ausgabe-Tokens + Modell). `AiClient#last_usage` liest die `usage`-Angaben der
    Provider (OpenAI/kompatibel: `prompt_tokens`/`completion_tokens`; Anthropic:
    `input_tokens`/`output_tokens`).

## [Unreleased] 2026-07-21 (74)

### Added
- Zweite CI-Workflow-Datei `.github/workflows/docker-image.yml`: Smoke-Test gegen die
  **offiziellen Redmine-Docker-Images** (https://hub.docker.com/_/redmine) — also die
  Images, mit denen wir deployen. Matrix über die aktuell veröffentlichten Tags
  `5.1`, `6.0`, `6.1`. Pro Tag wird das offizielle Image mit frischer MariaDB gestartet,
  das Plugin read-only eingehängt und via `REDMINE_PLUGINS_MIGRATE=1` migriert; ein
  erfolgreiches `/login` (HTTP 200) beweist, dass Plugin-`init.rb` und alle Migrationen im
  Produktions-Image sauber laden. Zusätzliche Prüfung, dass das Plugin wirklich erkannt/
  migriert wurde. Ergänzt die quellbasierte `ci.yml` (Unit-/Integrationstests). CI-Badge in
  `README.md` / `README.de.md` ergänzt. ('7.0'/'7' ergänzen, sobald das offizielle Image
  Redmine 7 anbietet.)

## [Unreleased] 2026-07-16 (73)

### Fixed
- Testsuite unter CI grün gemacht (der erste CI-Lauf deckte 6 Failures + 4 Errors auf,
  identisch über alle Redmine-Versionen — die CI-Umgebung selbst war korrekt):
  - **Bugfix Code:** `PhishingDatabaseSync#build_rows` änderte den Feed-String per
    `force_encoding` in-place und scheiterte an eingefrorenen Strings
    (`can't modify frozen String`). Jetzt wird vor der Verarbeitung dupliziert
    (`lib/redmine_expert_helpdesk/phishing_database_sync.rb`).
  - **Testfix:** `TemplateRendererTest` und `HelpdeskRuleTest` nutzten Mocha
    `mock(attr => val)` (erwartet *genau ein* Aufruf) für Felder, die der Code
    berechtigterweise mehrfach bzw. wegen Kurzschluss gar nicht liest (`issue.id`,
    `issue.project`, `project.trackers`, `user.id`). Auf tolerante `stubs` umgestellt.
  - **Testfix:** `HelpdeskApiTest#test_api_disabled_rejects_key` erwartete 401; Redmine
    antwortet bei deaktivierter REST-API in `require_login` (format.api) jedoch mit
    403 Forbidden. Erwartung auf `:forbidden` korrigiert.

## [Unreleased] 2026-07-16 (72)

### Added
- GitHub-Actions-CI (`.github/workflows/ci.yml`): führt die MiniTest-Suite (unit +
  integration) bei jedem Push und Pull Request gegen **alle aktuell unterstützten
  Redmine-Versionen** in sauberer Umgebung aus. Build-Matrix: Redmine 5.1-stable (Ruby 3.2),
  6.0-stable (Ruby 3.3), 6.1-stable (Ruby 3.3), 7.0-stable (Ruby 3.4). Pro Matrix-Eintrag
  wird Redmine frisch ausgecheckt, das Plugin einkopiert, eine leere MariaDB (utf8mb4,
  READ-COMMITTED, wie in Produktion) migriert und danach `redmine:plugins:migrate` +
  `redmine:plugins:test` gestartet. CI-Badge und Test-/CI-Abschnitt in `README.md` /
  `README.de.md` ergänzt.

## [Unreleased] 2026-07-16 (71)

### Added
- GitHub-Copilot-Instructions-Datei (`.github/copilot-instructions.md`): dieselben
  Projektregeln und Architektur-Orientierung wie in `CLAUDE.md`, damit auch GitHub Copilot
  die harten Vorgaben kennt (kein `docker exec`; Änderungen erfordern CHANGELOG-/README-Pflege;
  deutsche Kommentare/i18n; keine ausgelieferten Migrationen editieren; Rebuild via
  `docker-compose ... up --build`, da das Plugin ins Image kopiert wird). `CLAUDE.md` und
  `.github/copilot-instructions.md` sind synchron zu halten.

## [Unreleased] 2026-07-13 (70)

### Added
- „Antworten"-Button jetzt auch am Seitenende — inline in der **unteren Kontextleiste**
  (`div.contextual` unter dem Verlauf, neben „Bearbeiten"/„Aufwand buchen"/…), genau wie
  oben, statt als separate randumrahmte Leiste. Nach dem Durchlesen des Verlaufs muss man
  nicht mehr nach oben scrollen. Aktiviert wie oben die Mail-Antwort und scrollt zum
  Antwort-Panel (`app/views/helpdesk/_reply_in_edit.html.erb`).

### Changed
- Aktivitäts-Feed: Icon ausgehender Helpdesk-Mails ist jetzt hellblau (`#4a90c7`)
  statt rot (`assets/stylesheets/helpdesk_activity.css`).

## [Unreleased] 2026-07-13 (69)

### Fixed
- **„Neues Helpdesk-Ticket": hochgeladene Datei-Anhaenge wurden nicht mitgeschickt.** Die
  initiale Mail (`InitMailer`) band nur inline eingefuegte Bilder ein; regulaere Anhaenge
  des Tickets (PDFs/Dokumente/nicht inline referenzierte Bilder) fehlten. Jetzt werden alle
  nicht-inline Issue-Anhaenge mitgesendet — analog zum Antwort-Flow, in beiden Transporten:
  - `lib/redmine_expert_helpdesk/init_mailer.rb` neue `regular_attachments`-Ermittlung;
    SMTP haengt sie via `Mail#add_file` an, Graph-MIME umschliesst multipart/related mit
    multipart/mixed und fuegt die Anhaenge (`Content-Disposition: attachment`) hinzu.
  - Die versendeten Dateien werden zudem auf der `HelpdeskMessage` gespeichert
    (`sent_attachments`) und in der Info-Leiste des Tickets angezeigt
    (`app/views/helpdesk/_issue_header_bar.html.erb`, „Gesendet an"), wie bei Antworten.

### Fixed
- **Redmine 5.1 bootete nicht mehr** (`uninitialized constant ApplicationRecord`): Redmine 5.x
  kennt `ApplicationRecord` nicht. Behoben durch die versionsabhaengige Basisklasse
  `HelpdeskApplicationRecord` (siehe (66)); Plugin bootet nun unter Redmine 5.1, 6.x und 7.x.
- **Journal-Badges (Empfänger An/CC/BCC, EML-Links) fehlten unter Redmine 6/7.** Redmine 6
  hat das Journal-DOM geändert: die Notiz liegt jetzt in `<div id="change-<journal.id>">` mit
  `<h4 class="journal-header">` statt `#journal-<id>-notes` / `<h4 class="note-header">`. Die
  JavaScript-Injektion in `app/views/helpdesk/_issue_sidebar.html.erb` (`noteHeaderFor`) fand
  den Header nicht mehr und hängte keine Badges an. Jetzt versionsuebergreifend: Redmine 6/7
  über `#change-<journal.id>` + `h4.journal-header`, Redmine 5 weiterhin über
  `#journal-<id>-notes` + `h4.note-header`. Das Badge wird unter Redmine 6/7 in
  `.journal-info` (neben Autor/Zeit) eingehängt statt ganz rechts (Flex-Layout).

## [Unreleased] 2026-07-13 (67)

### Fixed
- **Aktivitäts-Feed: kaputte/gekachelte Richtungsicons unter Redmine 6/7.** Redmine 6
  rendert Aktivitäts-Icons als SVG-Sprite (`activity_event_type_icon` → `sprite_icon`),
  während die alten `icon icon-*`-CSS-Klassen bestehen bleiben. Die früheren
  `background-image`-Regeln kachelten dadurch über die ganze Zeile.
  - `init.rb` registriert den Aktivitäts-Provider ab Redmine 6 mit
    `:plugin => 'redmine_expert_helpdesk'`, damit `Redmine::Activity.plugin_name` greift
    und die Icons aus dem Plugin-Sprite geladen werden.
  - Sprite von `assets/icons.svg` nach `assets/images/icons.svg` verschoben, damit
    Redmine es als `plugin_assets/redmine_expert_helpdesk/icons.svg` ausliefert
    (nur `assets/{stylesheets,javascripts,images}` werden gemappt).
  - `assets/stylesheets/helpdesk_activity.css` alte `background-image`-Klassen entfernt;
    stattdessen Richtungsfarbe je Uhr (grün eingehend / rot ausgehend / grau Erstkontakt)
    auf das `fill`-basierte Sprite-Icon.

### Changed
- **Redmine 7 / Ruby 4 Vorbereitung: `base64` explizit deklariert.** `base64` ist ab
  Ruby 4.0 kein Default-Gem mehr und steht in Redmines 7-Gemfile nicht; das Plugin nutzt
  `Base64.*` (Graph-Client, Antwort-/Initial-Mail-MIME). Neue `PluginGemfile` mit
  `gem 'base64'` (von Redmine automatisch geladen; unter Redmine 5/6 auf Ruby 3.x
  unschädlich).
- **Redmine 7 Icons: Umstellung von den entfernten `icon-*`-CSS-Klassen auf den
  SVG-`sprite_icon`-Helper.** In Redmine 7 wurden die alten `icon-*`-Klassen entfernt;
  Buttons/Icons blieben sonst leer.
  - `app/helpers/helpdesk_icons_helper.rb` (neu) `hd_icon_label(icon, label)` nutzt
    `sprite_icon` (Redmine 6/7) und faellt unter Redmine 5 auf das reine Label zurueck
    (dort liefert die `icon icon-*`-Klasse noch das Icon). In `ApplicationHelper`
    eingebunden (Redmine setzt `include_all_helpers = false`), damit in allen Views verfuegbar.
  - Alle server-gerenderten Icon-Buttons/-Spans/-Links auf `hd_icon_label` umgestellt.
  - `lib/redmine_expert_helpdesk/hooks.rb` stellt ab Redmine 6 einen JS-Helfer
    `window.hdSpriteIcon(name)` bereit (SVG aus dem Icon-Sprite), damit auch per
    JavaScript erzeugte Icons (Antwort-Button, Kunden-Seitenleiste) korrekt erscheinen.

## [Unreleased] 2026-07-10 (65)

### Fixed
- **Redmine 6 Kompatibilität: Boot-Absturz `undefined method 'acts_as_event' for
  class HelpdeskMessage`.** Redmine 6 bindet die `acts_as_*`-DSLs (event,
  activity_provider, positioned …) nicht mehr in `ActiveRecord::Base`, sondern in
  `ApplicationRecord` ein (`Rails.application.reloader.to_prepare`). Die Plugin-Modelle
  erbten direkt von `ActiveRecord::Base` und verloren dadurch diese Methoden beim
  Zeitwerk-Eager-Load.
  - Alle Modelle erben jetzt von einer gemeinsamen abstrakten Basis
    `HelpdeskApplicationRecord` (`app/models/helpdesk_application_record.rb`), die
    versionsabhaengig `ApplicationRecord` (Redmine 6/7, dort liegen die `acts_as_*`)
    oder `ActiveRecord::Base` (Redmine 5.x, das `ApplicationRecord` **nicht** kennt)
    waehlt. So bootet das Plugin unter Redmine 5.1, 6.x und 7.x.

## [Unreleased] 2026-07-09 (64)

### Added
- **REST-API (JSON + XML)** für Automatisierungen, konsistent mit der Redmine-Kern-API
  (Authentifizierung per `X-Redmine-API-Key`, nur bei aktivem REST-Webservice;
  Autorisierung über bestehende Berechtigungen):
  - **Kontakte** (Kunden) — volles CRUD, projektbezogen:
    `GET/POST /projects/:id/helpdesk/contacts.{json,xml}`,
    `GET/PUT/DELETE /helpdesk/contacts/:id.{json,xml}`. Lesen: `view_helpdesk_info`,
    Schreiben: `manage_helpdesk_contacts`.
  - **Tickets** (Redmine-Issues mit Helpdesk-Zusatzdaten: Kunde, Postfach,
    SLA-Zustand, Nachrichtenverlauf) — volles CRUD:
    `GET/POST /projects/:id/helpdesk/tickets.{json,xml}`,
    `GET/PUT/DELETE /helpdesk/tickets/:id.{json,xml}`. Issue-Persistenz delegiert an
    das Kern-Issue-Modell; Autorisierung über `view/add/edit/delete_issues`. Anlegen/
    Ändern kann per `contact_email`/`contact_id` direkt einen Kunden zuordnen;
    `?include=messages` liefert den Nachrichtenverlauf.
  - **Projekt-Einstellungen** (Antwort-/Phishing-/SLA-Konfiguration inkl. Prioritäts-
    Overrides) — Singleton je Projekt, `GET/PUT /projects/:id/helpdesk/settings.{json,xml}`
    (partielles Update). Lesen: `view_helpdesk_info`, Schreiben: `manage_helpdesk`;
    nach dem Speichern werden die SLA-Fälligkeiten neu berechnet.
  - `lib/redmine_expert_helpdesk/api_serializers.rb` (neu) gemeinsame Serialisierer
    für den `api`-Builder; `app/controllers/helpdesk_{contacts,tickets}_api_controller.rb`
    (neu) mit `accept_api_auth`; `app/views/helpdesk_{contacts,tickets}_api/*.api.rsb`
    (neu) Templates für JSON/XML; Routen in `config/routes.rb`; Paginierung über
    `api_offset_and_limit`/`api_meta`.
  - `test/integration/helpdesk_api_test.rb` (neu) Integrationstests (API-Key, JSON);
    create-faehige Routen im vollen Zyklus (anlegen → verifizieren → löschen).
    Änderung/Löschung antworten mit `204 No Content`.
  - `API.md` (neu) ausführliche API-Referenz (alle Parameter, Beispiele je Fall)
    inkl. Abschnitt „Not yet available via REST" (was noch nicht per API geht);
    README verweist nur noch mit Endpunktliste + kurzem curl-Beispiel darauf.

## [Unreleased] 2026-07-09 (63)

### Added
- **Projektauswahl beim Legacy-Kontaktimport** statt „alles importieren" öffnet der
  Import-Knopf jetzt eine Auswahlseite mit den Projekten, die Alt-Kontakte haben
  (je Projekt aufgeschlüsselt nach Kontakten **mit Tickets** und **ohne Tickets**,
  plus einem „kein Projekt"-Bucket); nicht mehr genutzte alte Projekte lassen sich
  abwählen. Es werden dann nur die gewählten Projekte importiert — sowohl Kontakte
  als auch Ticket-Verknüpfungen.
  - `lib/redmine_expert_helpdesk/legacy_contacts_import.rb` Konstruktor-Filter +
    `selected?`, Filter in `import_contacts`/`link_issues`, neue Klassenmethode
    `legacy_project_options` (Projekte mit Alt-Kontaktzahl).
  - `app/controllers/helpdesk_legacy_import_controller.rb` neue `new`-Action
    (Auswahlseite), `import` liest `params[:project_ids]` (leer → Fehlermeldung).
  - `app/views/helpdesk_legacy_import/new.html.erb` (neu) Auswahlformular mit
    „Alle auswählen"; `config/routes.rb` GET-Route `helpdesk/legacy_import/select`.
  - `app/views/settings/_helpdesk_settings.html.erb` Knopf verlinkt auf die
    Auswahlseite (GET) statt direktem POST.
  - `config/locales/de.yml`, `config/locales/en.yml` neue `*_legacy_*`-Schlüssel.
  - `test/unit/legacy_contacts_import_test.rb` (neu) Tests für `selected?`.

## [Unreleased] 2026-07-08 (62)

### Fixed
- **Reaktionsuhr lief auf geschlossenen Tickets ohne erfasste Erstreaktion ewig
  weiter** und konnte so nie erfüllt/überschritten sein. Jetzt endet die Reaktion
  spätestens beim Lösen/Schließen: liegt keine Erstreaktion vor, gilt der
  Schließzeitpunkt (`closed_on`) als Abschluss — dadurch kann die Reaktion bei
  gelösten Tickets korrekt erfüllt **oder überschritten** sein. Konsistent in
  Ticket-Kopf, Grid-Spalte/-Filter/-Sortierung und SLA-Statistik.
  - `lib/redmine_expert_helpdesk/sla.rb` (`state_for`),
    `lib/redmine_expert_helpdesk/patches/issue_patch.rb` (`helpdesk_sla_reaction`),
    `lib/redmine_expert_helpdesk/patches/issue_query_patch.rb` (Rank-SQL, `COALESCE`),
    `lib/redmine_expert_helpdesk/sla_statistics.rb` (`reaction_status`).

## [Unreleased] 2026-07-08 (61)

### Fixed
- **„Offen überschritten" in der SLA-Statistik zählte auch geschlossene Tickets**
  und konnte dadurch größer als die Anzahl offener Tickets sein: Die Reaktionsuhr
  eines geschlossenen Tickets ohne erfasste Erstreaktion erschien fälschlich als
  „offen überschritten". Offene Uhr-Zustände (laufend/Warnung/offen überschritten)
  werden jetzt nur noch für **offene** Tickets gezählt — sowohl in der KPI-Kachel
  als auch in der Erfüllungs-Textzeile.
  - `lib/redmine_expert_helpdesk/sla_statistics.rb` `totals` und `clock_compliance`.

## [Unreleased] 2026-07-08 (60)

### Added
- **Werte- und Prozentbeschriftungen in den SLA-Statistik-Diagrammen** (auch ohne
  Hover — wichtig auf Mobilgeräten):
  - `assets/javascripts/chartjs-plugin-datalabels.min.js` (neu) chartjs-plugin-datalabels
    v2.2.0 (MIT) lokal gebundelt; wird pro Diagramm registriert.
  - `assets/javascripts/helpdesk_sla_stats.js` Volumen/Stoßzeiten zeigen die
    absolute **Anzahl** auf den Balken (Prozentanteil im Tooltip); die SLA-Erfüllung
    ist ein **Erfüllungsquoten-Balken (met%, 0–100%)** je Uhr passend zur Textzeile.
    Bewusst keine Segment-Anteil-Beschriftung, damit bei Daten in nur einem
    Bucket/Segment keine irreführenden „100%" entstehen. Fehlt das Plugin, rendern
    die Diagramme weiterhin (nur ohne Beschriftungen).
  - `app/views/helpdesk_sla_statistics/index.html.erb` bindet das Plugin ein.

## [Unreleased] 2026-07-08 (59)

### Changed
- **SLA-Statistik nutzt jetzt interaktive Chart.js-Diagramme** statt statischer
  CSS-Balken responsiv/mobiltauglich, mit Tooltips und Legenden:
  - `assets/javascripts/chart.umd.min.js` (neu) Chart.js v4.4.6 (MIT) lokal
    gebundelt (kein CDN, offline-/CSP-tauglich).
  - `assets/javascripts/helpdesk_sla_stats.js` (neu) rendert Volumen- (Balken),
    Durchschnittszeiten- (Linien), Erfüllungs- (gestapelte Balken) und
    Stoßzeiten-Diagramme; Daten aus einem JSON-Insel-Element (kein inline-Script).
  - `app/views/helpdesk_sla_statistics/index.html.erb` `<canvas>`-Container +
    JSON-Dateninsel, bindet Chart.js über `content_for :header_tags` ein;
    KPI-Kacheln bleiben als HTML.
  - `assets/stylesheets/helpdesk_activity.css` `hd-stats-*`-Balkenstyles durch
    `hd-chart-box`-Container ersetzt.
  - `app/helpers/helpdesk_sla_statistics_helper.rb` nicht mehr benötigte
    CSS-Balken-Helfer entfernt (Zeitformat/Wochentagsname bleiben).

## [Unreleased] 2026-07-08 (58)

### Added
- **Projekt-Reiter „SLA-Statistik"** (nur bei aktivem SLA sichtbar) mit Kennzahlen
  und CSS-Balkendiagrammen über die SLA-relevanten Tickets, gruppierbar nach
  Tag/Woche/Monat/Jahr mit Zeitraum-Auswahl:
  - Ticketvolumen (erstellt/geschlossen), SLA-Erfüllung (erfüllt vs. überschritten
    je Reaktions-/Lösungsuhr + offene Überschreitungen), Durchschnitts- und
    Median-Zeiten (Erstreaktion/Lösung), Stoßzeiten nach Stunde und Wochentag.
  - `lib/redmine_expert_helpdesk/sla_statistics.rb` (neu) reiner Aggregations-Service
    (Buckets/Volumen/Ø/Median/Erfüllung/Stoßzeiten), Zeit-Buckets in lokaler
    Serverzeit; wiederverwendet `Sla.clock_status_from` und die vorberechneten
    Fälligkeiten/Geschäftsminuten aus `helpdesk_ticket_infos`.
  - `app/controllers/helpdesk_sla_statistics_controller.rb` (neu) mit SLA-Guard
    (403, wenn SLA inaktiv), Perioden-/Zeitraum-Parameter.
  - `app/views/helpdesk_sla_statistics/index.html.erb` +
    `app/helpers/helpdesk_sla_statistics_helper.rb` (neu) CSS-Balken/KPI-Kacheln.
  - `assets/stylesheets/helpdesk_activity.css` neue `hd-stats-*`-Styles.
  - `init.rb` neue Berechtigung `view_helpdesk_sla_statistics` und SLA-gegateter
    Projektmenü-Eintrag; `config/routes.rb` Route `helpdesk_sla_statistics`.
  - `config/locales/de.yml`, `config/locales/en.yml` neue `label_helpdesk_stats_*`-
    und `label_helpdesk_sla_statistics`-Schlüssel.
  - `test/unit/sla_statistics_test.rb` (neu) Tests für Mittelwert/Median/Buckets.

## [Unreleased] 2026-07-08 (57)

### Fixed
- **SLA-Geschäftszeiten wurden in UTC statt lokaler Zeit interpretiert** dadurch
  waren Reaktions-/Lösungs-Fälligkeiten falsch (z. B. Ticket 09:26 Uhr → „fällig
  bis 10:10" statt 09:36): Die konfigurierten Bürozeiten (z. B. 08:00–17:00) sind
  lokale Zeiten, wurden aber über `Time.zone` ausgewertet, das in Hintergrundjobs
  und für Benutzer ohne Zeitzonen-Einstellung UTC ist (08:00 UTC = 10:00 lokal).
  - `lib/redmine_expert_helpdesk/business_hours.rb` `time_on` baut die Bürozeiten
    jetzt in der lokalen Serverzeit (`Time.local`); Tages­grenzen über `getlocal`.
    Konsistent mit der Anzeige (lokale Zeit).
  - `test/unit/business_hours_test.rb` Eingaben ebenfalls in lokaler Zeit.
  - Hinweis: Die vorberechneten Fälligkeiten der Grid-Spalten werden beim nächsten
    SLA-Cron-Lauf (`helpdesk/sla_check`) bzw. bei Ticket-Bearbeitung neu berechnet.

## [Unreleased] 2026-07-07 (56)

### Added
- **SLA-Status als Ticket-Grid-Spalten „SLA Reaktion" und „SLA Lösung"** je
  sortier- und filterbar, damit sich Tickets nach SLA-Status überblicken und
  eingrenzen lassen. Da der Status geschäftszeit-/zeitabhängig ist (nicht direkt
  SQL-fähig), werden die absoluten Fälligkeiten vorberechnet und gespeichert; der
  Grid-Status ergibt sich dann aus reinem Zeitstempel-Vergleich gegen die aktuelle
  Zeit (immer aktuell):
  - `db/migrate/026_add_sla_deadlines_to_helpdesk_ticket_infos.rb` (neu) vier
    Spalten `sla_reaction_due_at`, `sla_reaction_warn_at`, `sla_solution_due_at`,
    `sla_solution_warn_at` (warn_at = Fälligkeit bei 80 % der Zielzeit)
  - `lib/redmine_expert_helpdesk/sla.rb` neu `refresh_deadlines!` (berechnet/leert
    die Fälligkeiten via `BusinessHours#due_at`), `clock_status_from` (günstige
    Statusableitung ohne Geschäftszeit-Schleife), `refresh_project_deadlines!`
  - `lib/redmine_expert_helpdesk/patches/issue_query_patch.rb` zwei sortierbare
    Spalten + zwei Listen-Filter; Status als CASE-Rang-Subquery über die
    gespeicherten Zeitstempel vs. `UTC_TIMESTAMP()` (MariaDB)
  - `lib/redmine_expert_helpdesk/patches/issue_patch.rb` `after_save`-Refresh der
    Fälligkeiten (nur bei neu/Prioritätswechsel/fehlend) sowie Anzeige-Accessoren
    `helpdesk_sla_reaction` / `helpdesk_sla_solution`
  - `lib/redmine_expert_helpdesk/patches/queries_helper_patch.rb` (neu) rendert die
    beiden Spalten als farbige Ampel-Chips (Wiederverwendung der `hd-sla-*`-Styles)
  - `lib/redmine_expert_helpdesk/sla_breach_check.rb` frischt beim Lauf die
    Fälligkeiten aller SLA-Projekte auf (Backfill/Aktualisierung der Grid-Werte)
  - `app/controllers/helpdesk_project_settings_controller.rb` berechnet die
    Fälligkeiten offener Tickets nach Speichern der SLA-Einstellungen neu
  - `config/locales/de.yml`, `config/locales/en.yml` neue Schlüssel
    `label_helpdesk_sla_running`, `label_helpdesk_sla_warning`,
    `label_helpdesk_sla_reaction_col`, `label_helpdesk_sla_solution_col`
  - `init.rb` Registrierung des neuen QueriesHelper-Patches

## [Unreleased] 2026-07-07 (55)

### Added
- **Eigener CronJob-Endpunkt für die SLA-Prüfung** die SLA-Überschreitungsprüfung
  kann jetzt unabhängig vom Mailabruf über eine eigene URL ausgelöst werden
  (`GET`/`POST /helpdesk/sla_check?key=API-KEY`), gesichert per eigenem API-Key:
  - `config/routes.rb` neue Route `helpdesk/sla_check`
  - `app/controllers/helpdesk_fetch_controller.rb` neue Action `sla_check` (timing-sicherer
    Key-Vergleich, ruft `SlaBreachCheck.run_if_due`, liefert JSON `{checked_at, notified}`
    bzw. `{checked_at, skipped:true}` wenn bereits ein Lauf aktiv ist); gemeinsamer Helper
    `valid_api_key?` für `fetch_all` und `sla_check`
  - `init.rb` neue Plugin-Einstellung `sla_api_key`
  - `app/views/settings/_helpdesk_settings.html.erb` Eingabefeld für den SLA-API-Key
  - `config/locales/de.yml`, `config/locales/en.yml` Schlüssel `label_helpdesk_sla_api_key`,
    `text_helpdesk_sla_api_key_info`

### Changed
- **SLA-Prüfung nicht mehr huckepack im `fetch_all`** der Piggyback-Aufruf wurde aus
  `fetch_all` entfernt; die SLA-Prüfung wird jetzt ausschließlich über den neuen
  `sla_check`-Endpunkt ausgelöst (kein doppeltes Auslösen mehr). `fetch_all` führt weiterhin
  Mailabruf und Phishing-Feed-Sync aus.
  - `lib/redmine_expert_helpdesk/sla_breach_check.rb` `run_if_due` liefert jetzt die Anzahl
    versendeter Benachrichtigungen zurück (statt `true`), bzw. `false` bei gehaltenem Lock

## [Unreleased] 2026-07-06 (54)

### Fixed
- **Empfänger der initialen Helpdesk-Mail wurden nirgends angezeigt** — gespeichert wurden sie korrekt (per DB verifiziert), aber die initiale Mail hat kein Journal (sie entsteht mit dem Ticket selbst), daher griff das Journal-Badge-System nicht, und die Info-Leiste am Ticketkopf behandelte nur eingehende Mails:
  - `lib/redmine_expert_helpdesk/hooks.rb` — `view_issues_show_details_bottom` übergibt bei Tickets ohne eingehende Mail die erste ausgehende/init-Nachricht als `outbound` an die Info-Leiste
  - `app/views/helpdesk/_issue_header_bar.html.erb` — neuer Abschnitt „Gesendet an": erste An-Adresse + „+N"-Tag (Tooltip mit vollständiger Liste), CC-/BCC-Tags mit Tooltip, Sendezeitpunkt rechts; Tag-Styling `hih-addr-tag` analog zu den Journal-Badges
  - `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `label_helpdesk_sent_to`

## [Unreleased] 2026-07-06 (53)

### Added
- **Initiale Helpdesk-Mail an mehrere Empfänger** — das „Neues Helpdesk-Ticket"-Formular (und das Zuordnungsformular für Bestandstickets) unterstützt jetzt mehrere An-Adressen (kommagetrennt) sowie neue CC- und BCC-Felder, jeweils mit Kontakt-Autocomplete:
  - `app/views/helpdesk/_init_section.html.erb` — CC/BCC-Zeilen in beiden Varianten; Autocomplete tokenbasiert (ersetzt nur das letzte Komma-Token, Vorschläge je Token); Platzhalter-Hinweis „Mehrere Adressen mit Komma trennen"
  - `lib/redmine_expert_helpdesk/init_mailer.rb` — `contact_email` akzeptiert kommagetrennte Liste (erster Empfänger wird als Kundenkontakt verknüpft), neue Parameter `cc:`/`bcc:`; SMTP-Versand setzt to/cc/bcc am Mail-Objekt; Graph-MIME erhält `Cc:`- und `Bcc:`-Header (Exchange entfernt Bcc beim Versand); `HelpdeskMessage` speichert `recipient_to/cc/bcc` vollständig
  - `app/controllers/helpdesk_init_controller.rb`, `lib/redmine_expert_helpdesk/hooks.rb` (`controller_issues_new_after_save`) — parsen Adresslisten, validieren die erste An-Adresse, reichen cc/bcc durch
  - `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `text_helpdesk_multi_recipients_hint`

### Fixed
- `app/views/helpdesk/_init_section.html.erb` — Checkbox-Beschriftung „Initiale E-Mail an Kunden senden" ragte links aus dem sichtbaren Bereich (nur „…en senden" sichtbar): Redmines `.tabular label`-Regel setzt `margin-left:-180px`, der CSS-Override im Init-Abschnitt überschrieb `float`/`width`, aber nicht `margin`; ergänzt um `margin: 0 !important`

## [Unreleased] 2026-07-06 (52)

### Added
- **SLA-Funktion (Reaktions- und Lösungszeit in Geschäftsminuten)** — pro Projekt aktivierbar, Zielzeiten optional je Priorität überschreibbar; Uhren laufen nur innerhalb konfigurierter Arbeitszeiten (Wochentage + Zeitspanne); Ampel-Anzeige am Ticket; optionale Benachrichtigung bei Überschreitung
- `lib/redmine_expert_helpdesk/business_hours.rb` (neu) — Geschäftszeit-Rechner: `elapsed_minutes` (Minuten innerhalb der Arbeitszeiten zwischen zwei Zeitpunkten, Wochenenden/Randzeiten geclampt) und `due_at` (Fälligkeitszeitpunkt nach N Geschäftsminuten); tolerant gegen ungültige Zeitformate (Fallback 08:00–17:00)
- `lib/redmine_expert_helpdesk/sla.rb` (neu) — `targets_for` (Prio-Override → Projekt-Default), `clock_state`/`state_for` (Status `:met`/`:breached_done`/`:running`/`:warning` ab 80 %/`:breached` mit due_at), `enabled_for?` (SLA gilt nur für Tickets nach Aktivierung — `sla_enabled_at`-Guard verhindert, dass Bestandstickets beim Einschalten rot werden), Tracking-Methoden `record_first_response!` und `sync_solution!` (setzt Lösungsminuten aus `issue.closed_on`, Reset bei Reopen)
- `lib/redmine_expert_helpdesk/sla_breach_check.rb` (neu) — prüft offene Tickets in SLA-Projekten auf Überschreitungen (Piggyback in `fetch_all`, Cache-Lock); benachrichtigt einmalig (notified_at-Marker) per `HelpdeskSlaMailer` an Eskalations-E-Mail und/oder Projekt-User
- `app/mailers/helpdesk_sla_mailer.rb` + `app/views/helpdesk_sla_mailer/sla_breach.text.erb` (neu) — Benachrichtigungs-Mail mit Ticket-Link, betroffenen Uhren und Ist/Ziel-Minuten
- `app/models/helpdesk_sla_priority.rb` (neu) — Zielzeit-Overrides je Priorität (leer = Projekt-Default)
- `app/views/helpdesk/_sla_box.html.erb` (neu) — SLA-Anzeige am Ticketkopf: zwei Chips (Reaktion/Lösung): grün „erfüllt (Xm/Ym)“, blau „fällig bis …“, gelb ab 80 %, rot „überschritten“; wird unabhängig vom Kundenkontakt gerendert
- `app/views/projects/settings/_helpdesk.html.erb` — eigenes SLA-Formular: Aktiv-Schalter, Zielzeiten, Wochentag-Checkboxen, Arbeitszeit-Spanne, Prio-Override-Tabelle (je aktiver IssuePriority), Benachrichtigung (Checkbox + Eskalations-E-Mail + User-Select)
- `app/controllers/helpdesk_project_settings_controller.rb` — Update-Action in `update_reply_settings`/`update_sla_settings` aufgeteilt (Marker `sla_form`, damit das zweite Formular die Antwort-Einstellungen nicht zurücksetzt); `sla_enabled_at` wird beim Einschalten gesetzt; Prio-Overrides werden upserted, leere Zeilen gelöscht
- `lib/redmine_expert_helpdesk/hooks.rb` — `controller_issues_edit_after_save` erweitert: öffentlicher Kommentar stoppt Reaktionsuhr (`record_first_response!`), Statuswechsel synchronisiert Lösungszeit (`sync_solution!`); `view_issues_show_details_bottom` rendert die SLA-Box (auch ohne Kontakt)
- `app/controllers/helpdesk_replies_controller.rb` — Kundenantwort stoppt die Reaktionsuhr ebenfalls (dedupe über `||=`-Semantik in `record_first_response!`)
- `app/controllers/helpdesk_fetch_controller.rb` — `SlaBreachCheck.run_if_due` nach dem Mailabruf
- `app/models/helpdesk_project_setting.rb` — `sla_work_days_array`, Validierungen (HH:MM-Format, positive Minuten)
- `assets/stylesheets/helpdesk_activity.css` — Chip-Styles (`hd-sla-met/running/warning/breached`)
- `config/locales/de.yml`, `config/locales/en.yml` — ~25 neue Schlüssel (Formular, Chips, Mailtexte)
- `test/unit/business_hours_test.rb` (neu, 14 Tests) — Clamping, mehrtägig, Wochenend-Skip, due_at-Randfälle (Start vor Arbeitsbeginn/am Wochenende), Fallback bei ungültigem Zeitformat; Kernlogik zusätzlich standalone verifiziert (11/11 Checks)
- `test/unit/sla_test.rb` (neu, 7 Tests) — Statusberechnung met/warning/breached/breached_done, Minuten-Berechnung bei fehlendem Stored-Wert

### Migration
- `023_add_sla_settings_to_helpdesk_project_settings.rb` — `sla_enabled`, `sla_enabled_at`, `sla_reaction/solution_minutes`, `sla_work_days` (Default `1,2,3,4,5`), `sla_work_start/end` (Default 08:00/17:00), `sla_notify_enabled/email/user_id`
- `024_create_helpdesk_sla_priorities.rb` — Tabelle `helpdesk_sla_priorities` (project_id + priority_id unique, reaction/solution_minutes)
- `025_add_sla_tracking_to_helpdesk_ticket_infos.rb` — `first_response_at`, `reaction/solution_business_minutes`, `sla_reaction/solution_notified_at` an `helpdesk_ticket_infos`

## [Unreleased] 2026-07-06 (51)

### Added
- `app/views/helpdesk/_issue_sidebar.html.erb` — Eingehend-Badges zeigen jetzt auch die Empfänger der Mail: „An"- und „CC"-Tags (Stil wie bei den Ausgehend-Badges) mit vollständiger Adressliste im Tooltip; bei mehreren Adressen wird „+N" angezeigt; Datenfelder `to`/`cc` im `hdIncoming`-Array ergänzt (gespeichert wurden `recipient_to`/`recipient_cc` für eingehende Mails bereits seit Migration 009 — es fehlte nur die Anzeige)

## [Unreleased] 2026-07-06 (50)

### Changed
- **Heuristik-Audit umgesetzt: alle Zuordnungen auf explizite Verknüpfungen umgestellt**

- **1. Autoritative Ticket-Zuordnung (`HelpdeskTicketInfo`)** — ersetzt die Konvention „Kontakt der ersten HelpdeskMessage = Kunde des Tickets" (5 Lesestellen):
  - `app/models/helpdesk_ticket_info.rb` (neu) — eine Zeile pro Ticket (`issue_id` unique): `helpdesk_contact_id` (Kunde), `helpdesk_mailbox_id` (Ursprungspostfach); `for_issue`, `link!` (überschreibt gesetzte Werte nicht — Erstkontakt bleibt Kunde)
  - Schreibstellen: `mail_processor.rb` (bei jedem Mail-Eingang), `init_mailer.rb` (manuelles Zuordnen/Erstellen), `legacy_contacts_import.rb` (Import + Reparatur)
  - Lesestellen umgestellt: `hooks.rb` (Info-Leiste, Kundenkarte/Zuordnungsformular, Antwortformular), `helpdesk_replies_controller.rb` (Mailbox/Kontakt-Ermittlung, Fallback-Kette entfernt), `_issue_sidebar.html.erb` (origin_mailbox)
- **2. Ausgehende Antworten: deterministische Journal-Verknüpfung** — ersetzt das 30s-Timestamp-Matching der Ausgehend-Badges:
  - `helpdesk_replies_controller.rb` — liefert `helpdesk_message_id` im JSON zurück
  - `_reply_in_edit.html.erb` — injiziert die ID als Hidden-Field `hd_sent_message_id` in das Issue-Formular vor dem Submit
  - `hooks.rb` — neuer Hook `controller_issues_edit_after_save`: verknüpft das entstehende Journal exakt per ID mit der versendeten Message (`journal_id`), mit Issue-Verifikation
  - `_issue_sidebar.html.erb` — beide Badge-Typen (ein-/ausgehend) nutzen jetzt ausschließlich `journal_id` (gemeinsamer Helper `noteHeaderFor`); `THRESHOLD_MS`, `hdJournals`-Array und `journals_with_notes`-Local komplett entfernt
- **3. Toten Code entfernt** — `app/views/helpdesk/_issue_panel.html.erb` gelöscht (wurde von keinem Hook mehr gerendert, enthielt ein veraltetes Duplikat des Badge-JS inkl. Timestamp-Matching)

### Migration
- `022_create_helpdesk_ticket_infos.rb` — Tabelle `helpdesk_ticket_infos` (issue_id unique + Index, helpdesk_contact_id + Index, helpdesk_mailbox_id, timestamps); **Backfill**: bestehende Tickets erhalten Kunde/Postfach aus ihrer jeweils ersten Nachricht

## [Unreleased] 2026-07-06 (49)

### Changed
- `app/views/helpdesk/_issue_sidebar.html.erb` — Timestamp-Fallback für Eingehend-Badges entfernt (nur Demo-/Testdaten im Einsatz, keine Bestandsdaten vor Migration 021); Zuordnung ausschließlich über `journal_id`, ungenutztes `createdAt`-Feld aus dem Datenarray entfernt

## [Unreleased] 2026-07-06 (48)

### Changed
- **Eingehende Mail-Badges: direkte Journal-Verknüpfung statt Timestamp-Heuristik** — das Timestamp-Matching (Badge-Zuordnung über „Journal wurde innerhalb von 30s zur HelpdeskMessage erstellt") war ein Workaround für die fehlende Verknüpfung; für eingehende Mails ist es unnötig, da `MailHandler.receive` das Journal-Objekt direkt liefert:
  - `lib/redmine_expert_helpdesk/mail_processor.rb` — speichert `journal_id` (= `object.id` wenn Journal) an der eingehenden `HelpdeskMessage`
  - `app/views/helpdesk/_issue_sidebar.html.erb` — Badge-Injektion nutzt bevorzugt `journalId` (exakt); Timestamp-Fallback bleibt nur für Bestandsdaten vor Migration 021 erhalten
  - Ausgehend-Badges behalten das Timestamp-Matching: dort entsteht das Journal durch Redmines separaten Issue-Update-Request, der Reply-Controller kennt die Journal-ID nicht

### Migration
- `021_add_journal_id_to_helpdesk_messages.rb` — Spalte `journal_id` (integer, Index) an `helpdesk_messages`

## [Unreleased] 2026-07-06 (47)

### Fixed
- **Mail-Kopfzeile in Journal-Einträgen** — der Ansatz aus Eintrag (46) funktionierte nicht: Redmines Wiki-Sanitizer entfernt `class`-Attribute aus HTML in Journal-Notizen (per DOM-Analyse bestätigt: `<div>` ohne Klasse), serverseitiges Markup ist daher nicht stylebar. Umstellung auf clientseitige Badge-Injektion analog zu den bestehenden Ausgehend-Badges:
  - `lib/redmine_expert_helpdesk/mail_processor.rb` — schreibt kein HTML mehr in die Journal-Notiz; `received_mail_header`-Methode und Locale-basierte Kopfzeile entfernt
  - `app/views/helpdesk/_issue_sidebar.html.erb` — neues `hdIncoming`-Datenarray (created_at für Timestamp-Matching, Kontaktname/-mail, EML-URL/-Größe, Empfangszeit) und `buildIncomingBadge()`: injiziert „✉ Name (email) 📎 Original E-Mail (Größe) Zeit" in den `h4.note-header` des passenden Journals (Matching über `HelpdeskMessage.created_at` ≈ Journal-Erstellungszeit, 30s-Schwellwert, gemeinsame used-Map mit den Ausgehend-Badges); `inbound_msgs` lädt jetzt auch `:helpdesk_contact`
  - `assets/stylesheets/helpdesk_activity.css` — toten `.hd-received-bar`-Style wieder entfernt

## [Unreleased] 2026-07-06 (46)

### Changed
- `lib/redmine_expert_helpdesk/mail_processor.rb` — Journal-Einträge eingehender Mails erhalten statt des nackten „📎 Original E-Mail"-Links eine **einzeilige Mail-Kopfzeile** (neue Methode `received_mail_header`): E-Mail-Icon, „Empfangen von *Name* (email)" mit mailto-Link, Büroklammer-Icon + „Original E-Mail (Größe)"-Downloadlink, rechtsbündiger Empfangszeitstempel; HTML-escaped via `ERB::Util.html_escape`
- `assets/stylesheets/helpdesk_activity.css` — neue Styles `.helpdesk-mail-header.hd-received-bar`: hellblaue Balken-Optik (Flexbox, eine Zeile), Icons 16px, Zeitstempel per `margin-left:auto` rechtsbündig
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `label_helpdesk_received_from` („Empfangen von" / „Received from")

## [Unreleased] 2026-07-02 (45)

### Fixed
- `app/views/helpdesk_contacts/index.html.erb` — Pagination der Kundenliste wurde als ungestyle Aufzählungsliste dargestellt: `pagination_links_full` liefert nur `<ul class="pages">`, Redmines CSS greift aber nur innerhalb von `.pagination`; Aufruf jetzt wie in den Core-Views in `<span class="pagination">` gewrappt

## [Unreleased] 2026-07-02 (44)

### Fixed
- `app/views/helpdesk/_issue_sidebar.html.erb`, `app/views/helpdesk/_issue_header_bar.html.erb` — Klick auf den Kundennamen im Ticket führte zu `helpdesk_contacts?search=<email>`, die Liste unterstützte den Parameter aber nicht (zeigte ungefiltert alle Kunden); verlinkt jetzt direkt auf die Kunden-Detailseite (`edit_helpdesk_contact_path`), da die Kontakt-ID bekannt ist

### Added
- `app/controllers/helpdesk_contacts_controller.rb` — Kundenliste unterstützt jetzt den `search`-Parameter: Freitextsuche über Name, E-Mail und Firma (case-insensitive, LIKE mit `sanitize_sql_like`); Trefferzahl und Pagination berücksichtigen den Filter
- `app/views/helpdesk_contacts/index.html.erb` — Suchfeld mit Anwenden/Zurücksetzen oberhalb der Liste; Pro-Seite-Links erhalten den Suchbegriff
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `label_helpdesk_contact_search`

## [Unreleased] 2026-07-02 (43)

### Added
- **Reparatur-Button für Alt-Anhänge (EML-Original-Mails)** — das alte Plugin redmine_contacts_helpdesk speicherte Original-Mails als Attachments mit `container_type = 'HelpdeskTicket'` und `container_id` = HelpdeskTicket-ID; nach der Deinstallation sind diese auf den Tickets unsichtbar (DB-Analyse: 178.514 betroffene Anhänge, davon 176.724 über `helpdesk_tickets` einem Ticket zuordenbar)
- `lib/redmine_expert_helpdesk/legacy_contacts_import.rb` — neue Methode `fix_attachments` (Bulk-SQL): hängt Anhänge per `UPDATE ... INNER JOIN helpdesk_tickets` auf `container_type='Issue'`/`container_id=issue_id` um; verknüpft anschließend EMLs (`content_type='message/rfc822'`) mit synthetischen Import-Messages ohne EML-Verweis (`eml_attachment_id`), sodass der „Original-Mail"-Link auf Alt-Tickets erscheint; verwaiste Anhänge (kein helpdesk_tickets-Eintrag) bleiben unangetastet; neue Klassenmethode `misplaced_attachment_count`; `FixResult`-Struct (fixed/orphaned/linked)
- `app/controllers/helpdesk_legacy_import_controller.rb` — Aktion `fix_attachments` mit Ergebnis-Flash
- `config/routes.rb` — Route `POST helpdesk/legacy_fix_attachments`
- `app/views/settings/_helpdesk_settings.html.erb` — Button „EML-Anhänge jetzt reparieren" mit Info (Anzahl betroffener Anhänge); Legacy-Abschnitt erscheint jetzt auch, wenn nur Alt-Anhänge (ohne contacts-Tabelle) vorhanden sind
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `text/button_helpdesk_legacy_fix*`, `notice/error_helpdesk_legacy_fix*`

## [Unreleased] 2026-07-02 (42)

### Fixed
- `lib/redmine_expert_helpdesk/legacy_contacts_import.rb` — **Tickets bekamen falsche Kontakte zugeordnet**: der Import nutzte `contacts_issues`, das in redmine_contacts aber nur die generische „zugeordnete Kontakte"-Tabelle ist (mehrere Kontakte pro Ticket, oft ohne den eigentlichen Kunden — per DB-Analyse bestätigt: 185.759 `helpdesk_tickets`-Zeilen vs. 115.490 `contacts_issues`-Zeilen, 20.993 Tickets mit mehreren Kontakten, Kunde häufig nicht enthalten). Der Import nutzt jetzt die **autoritative Kunden-Zuordnung aus `helpdesk_tickets`** (redmine_contacts_helpdesk); `contacts_issues` nur noch als Fallback wenn `helpdesk_tickets` fehlt
- **Reparatur früherer Import-Läufe**: bestehende synthetische Import-Messages (ohne `helpdesk_mailbox_id`) mit abweichendem Kontakt werden per `update_columns` auf den korrekten Kunden umgestellt (neuer Zähler `issue_links_repaired`); echte Mail-Verläufe (mit Mailbox) werden nie angefasst
- Zusätzlich übernimmt der Import jetzt `message_id` (ohne spitze Klammern) und `ticket_date` aus `helpdesk_tickets` in die synthetische `HelpdeskMessage` — verbessert das Antwort-Threading für Alt-Tickets
- `app/controllers/helpdesk_legacy_import_controller.rb`, `config/locales/de.yml`, `config/locales/en.yml` — Ergebnis-Flash um `%{repaired}` erweitert; Info-Texte auf helpdesk_tickets als Quelle aktualisiert

## [Unreleased] 2026-07-02 (41)

### Added
- **Import aus redmine_contacts / redmine_contacts_helpdesk** — übernimmt Altdaten des RedmineUP-Plugins aus den noch vorhandenen Tabellen `contacts`, `contacts_projects`, `contacts_issues`
- `lib/redmine_expert_helpdesk/legacy_contacts_import.rb` (neu) — Importer-Service, liest die Alttabellen per Raw-SQL (Plugins nicht mehr installiert):
  - Kontakte: E-Mail (erste Adresse bei kommagetrennten Listen), Name (Vor-/Mittel-/Nachname bzw. Firmenname bei `is_company`), Firma, Telefon (erste Nummer), Notizen (aus `background`); Projekt-Zuordnung aus `contacts_projects` **plus** Projekten verknüpfter Tickets; ein `HelpdeskContact` pro (E-Mail, Projekt)
  - Ticket-Verknüpfungen: pro Eintrag in `contacts_issues` wird eine synthetische `HelpdeskMessage` (direction `in`, ohne Mailbox/Message-ID, `sent_at` = Ticket-Erstellung) angelegt, damit Kundenkarte und Info-Leiste auf den alten Tickets erscheinen
  - Idempotent: vorhandene Kontakte (E-Mail+Projekt) und Tickets mit bestehendem Helpdesk-Verlauf werden übersprungen; Kontakte ohne E-Mail werden gezählt und übersprungen; gelöschte Projekte/Tickets werden ignoriert
  - `available?`/`legacy_contact_count` für die bedingte Anzeige in den Einstellungen
- `app/controllers/helpdesk_legacy_import_controller.rb` (neu) — Admin-only Import-Aktion mit Ergebnis-Flash (angelegt/vorhanden/verknüpft/übersprungen)
- `config/routes.rb` — Route `POST helpdesk/legacy_import`
- `app/views/settings/_helpdesk_settings.html.erb` — Abschnitt „Import aus redmine_contacts" mit Info (Anzahl gefundener Alt-Kontakte) und Import-Button; nur sichtbar wenn Altdaten vorhanden sind
- `init.rb` — Require für den Importer
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `label/button/text_helpdesk_legacy_import*`, `notice/error_helpdesk_legacy_import*`

## [Unreleased] 2026-07-02 (40)

### Fixed
- `app/views/helpdesk_mailboxes/_form.html.erb` — Fußzeilen-Vorschau saß außerhalb der Formularzeile: `<pre>` ist ein Block-Element und in `<p>` nicht erlaubt, der Browser schloss das `<p>` daher vorzeitig (leeres `<p>` im DOM, Vorschau linksbündig unter dem Label); ersetzt durch `<span>` mit `white-space:pre-wrap` und `font-family:monospace` — gleiche Darstellung, valides HTML, korrekte Ausrichtung neben dem Label

## [Unreleased] 2026-07-02 (39)

### Changed
- `app/views/helpdesk_mailboxes/_form.html.erb` — Fußzeilen-Vorschau: feste Breite 460px (passend zu den Textareas, verhindert Umbruch unter das Label), hellblauer Hintergrund (`#eaf4fd`) mit blauem Rahmen statt grau

## [Unreleased] 2026-07-02 (38)

### Added
- `app/views/helpdesk_mailboxes/_form.html.erb` — Live-Vorschau „Vorschau effektive Fußzeile“ unterhalb des Fußzeilen-Felds: zeigt die Kombination aus Postfach-Fußzeile und zentraler Signatur gemäß gewähltem Fußzeilen-Modus (JS, aktualisiert bei Modus-Wechsel und Eingabe; zentrale Signatur wird als data-Attribut eingebettet); zeigt „Kein(e)“ wenn leer
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `label_helpdesk_footer_preview`, `text_helpdesk_footer_preview_info`

### Fixed
- `app/views/helpdesk/_macro_chips.html.erb` — Makro-Chips lösen nach dem Einfügen jetzt ein `input`-Event aus, damit Live-Vorschauen (Fußzeilen-Vorschau) den eingefügten Makrotext sofort anzeigen

## [Unreleased] 2026-07-02 (37)

### Added
- **Zentrale Signatur (Fußzeile)** — globale Signatur in den Plugin-Einstellungen, die an ausgehende Kundenantworten und initiale Mails angehängt wird; pro Postfach über den neuen „Fußzeilen-Modus" kombinierbar
- `app/models/helpdesk_mailbox.rb` — Konstante `FOOTER_MODES` (`inherit`/`prepend`/`override`) mit Inclusion-Validierung; neue Methode `effective_footer_template`: `inherit` = zentrale Signatur (Fallback auf Postfach-Fußzeile solange keine zentrale gepflegt ist → abwärtskompatibel für Bestandspostfächer), `prepend` = Postfach-Fußzeile + Leerzeile + zentrale Signatur, `override` = nur Postfach-Fußzeile; `footer_mode` in `safe_attributes` aufgenommen
- `init.rb` — Settings-Default `global_footer` (leer)
- `app/views/settings/_helpdesk_settings.html.erb` — Abschnitt „Zentrale Signatur" mit Textarea und Makro-Chips
- `app/views/helpdesk_mailboxes/_form.html.erb` — Auswahl „Fußzeilen-Modus" oberhalb des Fußzeilen-Felds
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `label/field_helpdesk_global_footer`, `text_helpdesk_global_footer_info`, `field_helpdesk_footer_mode`, `label_helpdesk_footer_mode_{inherit,prepend,override}`, `text_helpdesk_footer_mode_info`
- `test/unit/helpdesk_mailbox_test.rb` (neu) — 7 Tests: inherit mit/ohne zentrale Signatur, leerer Modus = inherit, override, prepend (auch mit leerer Postfach-Fußzeile), Validierung

### Changed
- `app/controllers/helpdesk_replies_controller.rb`, `lib/redmine_expert_helpdesk/hooks.rb`, `lib/redmine_expert_helpdesk/init_mailer.rb` — verwenden `mailbox.effective_footer_template` statt `mailbox.reply_footer` (alle drei Stellen, an denen die Fußzeile gerendert wird: Kundenantwort, Antwortformular-Vorschau, initiale Mail)

### Migration
- `020_add_footer_mode_to_helpdesk_mailboxes.rb` — Spalte `footer_mode` (string(20), default `inherit`, not null) an `helpdesk_mailboxes`

## [Unreleased] 2026-07-02 (36)

### Added
- **Heuristiken für verschleierte Links** (file: `lib/redmine_expert_helpdesk/phishing_scanner.rb`) — drei neue Erkennungen, die Links nicht entfernen, sondern mit einer gelben Warnbox markieren:
  1. **Weiterleitungs-Links**: URL trägt eine zweite, url-kodierte Ziel-URL im Query-Parameter (z. B. `redirect-url.email/?link=https%3A%2F%2F...`); die eingebettete Ziel-URL wird dekodiert, in der Warnbox angezeigt („tatsächliches Ziel: …") und zusätzlich gegen den Feed-Spiegel geprüft — ist das Ziel dort bekannt, wird der Link als voller Treffer neutralisiert
  2. **Kurz-URL-Dienste**: Konstante `SHORTENER_DOMAINS` (bit.ly, tinyurl.com, t.co, …); Warnbox „Ziel nicht erkennbar"
  3. **Anchor-Mismatch**: HTML-Anchors, deren sichtbarer Linktext eine andere Domain zeigt als das href-Ziel (`<a href="evil.net">www.paypal.com</a>`); Subdomain-Verhältnisse gelten nicht als Mismatch
- Verdachtsfälle erhalten in HTML eine Warnbox hinter dem Anchor (nie in Attribute geschrieben), in Plaintext einen `[⚠ …]`-Zusatz hinter der URL; zusätzlich gelbes Warnbanner am Mail-Anfang (rotes Banner weiterhin nur bei bestätigten Treffern); SafeLinks gelten nicht als Weiterleitungs-Verdacht
- `lib/redmine_expert_helpdesk/mail_processor.rb` — Verdachtsfälle werden nie quarantänisiert (zu viele legitime Fälle wie Newsletter-Tracking), auch bei Aktion `quarantine` wird nur bei bestätigten Treffern quarantänisiert; Journal-Notiz um Abschnitt „verschleierte Links" erweitert (`add_phishing_note` nimmt jetzt hits + suspicions)
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `text_helpdesk_phishing_suspicion_banner`, `..._redirect`, `..._shortener`, `..._anchor`, `note_helpdesk_phishing_suspicions`
- `test/unit/phishing_scanner_test.rb` — 6 neue Tests: Redirect-Verdacht (Beispiel-Link aus realer Phishing-Mail), Redirect mit bekanntem Phishing-Ziel = voller Treffer, Kurz-URL-Verdacht, Anchor-Mismatch (mit Warnbox-Assertion), übereinstimmender Linktext kein Verdacht, SafeLinks kein Redirect-Verdacht

### Changed
- `PhishingScanner.scan` liefert jetzt `{ :mime, :hits, :suspicions }` (vorher ohne `:suspicions`)

## [Unreleased] 2026-07-02 (35)

### Added
- **Phishing.Database als zweiter Feed** (github.com/Phishing-Database/Phishing.Database) — optionaler Community-Feed mit aktiven Phishing-URLs (Plain-Text, kein Key nötig), zusätzlich zum PhishTank-Spiegel
- `lib/redmine_expert_helpdesk/phishing_database_sync.rb` (neu) — Download der Plain-Text-Liste (`phishing-links-ACTIVE.txt`), Zeilen-Parsing (Kommentare/Leerzeilen überspringen, Zeilen ohne Schema als `http://` interpretieren), gzip-Erkennung, Import als Quelle `phishing_database` (phish_id/target = nil)
- `lib/redmine_expert_helpdesk/phishing_feeds.rb` (neu) — Orchestrator für alle Feeds: `run_if_stale` (pro Quelle Intervall-geprüft, Cache-Lock gegen Doppelläufe) und `run_all` (manueller Sync, liefert Ergebnisse und Fehler pro Quelle)
- `test/unit/phishing_database_sync_test.rb` (neu) — Zeilen-Parsing, Schema-Ergänzung, Quellen-Trennung beim Ersetzen, per-Source-Staleness

### Changed
- `app/models/helpdesk_phishing_url.rb` — Konstante `SOURCES`; `stale?(interval, source)` prüft pro Quelle; neue Klassenmethoden `replace_source!` (transaktionaler Voll-Import einer Quelle, Duplikate über Quellen hinweg werden per Unique-Index übersprungen) und `with_utf8mb4_connection` (aus PhishtankSync hierher verschoben)
- `lib/redmine_expert_helpdesk/phishtank_sync.rb` — auf `replace_source!` umgestellt (löscht nur noch eigene Quelle statt `delete_all`); Rows enthalten `:source => 'phishtank'`; `run_if_stale`, Lock und utf8mb4-Handling in `PhishingFeeds` bzw. Modell verschoben
- `lib/redmine_expert_helpdesk/phishing_scanner.rb` — Treffer enthalten `:source_label` („PhishTank #ID" bzw. „Phishing.Database"); Ersetzungstext und Log nutzen das Label
- `lib/redmine_expert_helpdesk/mail_processor.rb` — Journal-Notiz nutzt `source_label` statt fest „PhishTank #ID"
- `app/controllers/helpdesk_fetch_controller.rb` — ruft `PhishingFeeds.run_if_stale` auf
- `app/controllers/helpdesk_phishtank_controller.rb` — Button synchronisiert alle aktivierten Feeds (`PhishingFeeds.run_all`), Flash zeigt Ergebnis/Fehler pro Quelle
- `lib/tasks/helpdesk_phishtank.rake` — synchronisiert alle aktivierten Feeds
- `init.rb` — Requires für `phishing_database_sync`/`phishing_feeds`; neue Settings-Defaults `phishing_database_enabled` (`0`), `phishing_database_feed_url` (GitHub-Raw-URL)
- `app/views/settings/_helpdesk_settings.html.erb` — Checkbox + Feed-URL für Phishing.Database; Statuszeile jetzt pro Quelle (Anzahl + letzter Import); Button-Beschriftung generalisiert
- `config/locales/de.yml`, `config/locales/en.yml` — neue Schlüssel (`field_helpdesk_phishing_database_*`, `text_helpdesk_phishing_source_status`, `notice/error_helpdesk_phishing_sync_*`); `text_helpdesk_phishing_link_removed` nutzt `%{source}` statt `%{phish_id}`; veraltete Schlüssel entfernt
- `README.md`, `README.de.md`, `ROADMAP.md` — Phishing.Database als umgesetzt dokumentiert

### Migration
- `019_add_source_to_helpdesk_phishing_urls.rb` — Spalte `source` (string(30), default `phishtank`, not null) mit Index an `helpdesk_phishing_urls`

## [Unreleased] 2026-07-02 (34)

### Fixed
- `lib/redmine_expert_helpdesk/phishing_scanner.rb` — Scan brach mit `invalid byte sequence in UTF-8` ab (dadurch blieb der Phishing-Link im Ticket): `decoded_body` erzwang blind UTF-8, aber Outlook-Mails deklarieren oft windows-1252/iso-8859-1; jetzt wird der Body vom deklarierten Part-Charset nach UTF-8 konvertiert (`encode` mit `:invalid/:undef => :replace`) und abschließend `scrub` angewendet, sodass der Regex-Scan nie mehr an ungültigen Bytes scheitert
- `lib/redmine_expert_helpdesk/phishing_scanner.rb` — `rewrite_part` setzt jetzt `part.charset = 'UTF-8'`, da der neu geschriebene Body UTF-8 ist; vorher hätte ein Empfänger die Bytes im alten Charset interpretiert (Mojibake)

## [Unreleased] 2026-07-02 (33)

### Added
- `lib/redmine_expert_helpdesk/phishing_scanner.rb` — ausführliches Logging im Scan: Anzahl/Typen der Mail-Parts, Anzahl extrahierter URLs pro Part, SafeLink-Auflösungen (info), Treffer (warn, mit PhishTank-ID), Nicht-Treffer inkl. berechnetem Hash (debug, zum Abgleich mit `url_hash` in der DB), Abschluss-Zusammenfassung (geprüfte URLs / Treffer)
- `lib/redmine_expert_helpdesk/mail_processor.rb` — `phishing_check_enabled?` loggt jetzt den konkreten Übersprung-Grund (global deaktiviert / im Projekt deaktiviert / Spiegel leer) bzw. „Prüfung aktiv" mit konfigurierter Aktion

## [Unreleased] 2026-07-02 (32)

### Fixed
- `lib/redmine_expert_helpdesk/phishtank_sync.rb` — PhishTank-Import schlug weiterhin mit `Incorrect string value` fehl, obwohl die Tabelle bereits utf8mb4 war (Migration 018): Redmines `database.yml` nutzt `encoding: utf8` (= utf8mb3), daher lehnte der Server 4-Byte-UTF-8 bereits auf **Verbindungsebene** ab; neue Methode `with_utf8mb4_connection` stellt die Session während des Imports per `SET NAMES utf8mb4` um und stellt danach den vorherigen Charset wieder her (No-Op bei Nicht-MySQL-Adaptern oder wenn die Verbindung bereits utf8mb4 ist)

## [Unreleased] 2026-07-02 (31)

### Fixed
- PhishTank-Import schlug fehl mit `Mysql2::Error: Incorrect string value: '\xF0\x9D\x90\xA2...'` — PhishTank-URLs enthalten 4-Byte-UTF-8-Zeichen (Homoglyphen-Domains mit z. B. mathematischen Buchstaben, ein gängiger Phishing-Trick), die Tabelle war aber mit Redmines Standard-Charset utf8mb3 angelegt

### Migration
- `018_convert_helpdesk_phishing_urls_to_utf8mb4.rb` — konvertiert `helpdesk_phishing_urls` per `ALTER TABLE ... CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci` (nur bei MySQL/MariaDB-Adapter; kein Down-Path, da utf8mb4 abwärtskompatibel ist)

## [Unreleased] 2026-07-02 (30)

### Changed
- `lib/redmine_expert_helpdesk/phishtank_sync.rb` — Feed-URL ist jetzt konfigurierbar: Konstante `DEFAULT_FEED_URL` (`https://data.phishtank.com/data/{key}/online-valid.json.gz`, https statt http) ersetzt `ANONYMOUS_URL`/`KEYED_URL`; Konstruktor nimmt `feed_url_template` als zweiten Parameter; Platzhalter `{key}` wird durch den App-Key ersetzt, ohne Key wird das Pfadsegment `/{key}` entfernt (anonymer Endpunkt)
- `init.rb` — neuer Settings-Default `phishtank_feed_url`
- `app/views/settings/_helpdesk_settings.html.erb` — Eingabefeld „Feed-URL" mit Voreinstellung
- `app/controllers/helpdesk_phishtank_controller.rb`, `lib/tasks/helpdesk_phishtank.rake` — übergeben die konfigurierte Feed-URL an `PhishtankSync`
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `field_helpdesk_phishtank_feed_url`, `text_helpdesk_phishtank_feed_url_info`

### Fixed
- PhishTank-Download schlug mit HTTP 404 fehl (http://-Endpunkt); Default nutzt jetzt `https://data.phishtank.com` und die URL kann bei künftigen Endpunkt-Änderungen ohne Code-Anpassung korrigiert werden

## [Unreleased] 2026-07-02 (29)

### Added
- `app/controllers/helpdesk_phishtank_controller.rb` (neu) — Admin-only Controller (`require_admin`) für den manuellen PhishTank-Sync; führt `PhishtankSync#run` aus und meldet Erfolg (Anzahl importierter URLs) bzw. Fehler per Flash; Weiterleitung zurück zu den Plugin-Einstellungen; bei deaktivierter Integration Fehlermeldung
- `config/routes.rb` — Route `POST helpdesk/phishtank_sync` (`helpdesk_phishtank_sync_path`)
- `app/views/settings/_helpdesk_settings.html.erb` — Button „PhishTank-Datenbank jetzt herunterladen" unterhalb der Statuszeile (mit Bestätigungsdialog, da der Download einige Minuten dauern kann)
- `config/locales/de.yml`, `config/locales/en.yml` — Schlüssel `button_helpdesk_phishtank_sync`, `text_helpdesk_phishtank_sync_confirm`, `notice_helpdesk_phishtank_sync_done`, `error_helpdesk_phishtank_sync_failed`, `error_helpdesk_phishtank_disabled`

## [Unreleased] 2026-07-02 (28)

### Added
- **PhishTank-Integration (Phishing-Link-Erkennung)** — optionale, pro Projekt aktivierbare Prüfung eingehender Mails gegen einen lokalen Spiegel der PhishTank-Datenbank; Microsoft SafeLinks werden lokal dekodiert (kein HTTP-Request)
- `app/models/helpdesk_phishing_url.rb` (neu) — Modell für den lokalen PhishTank-Spiegel; `normalize` (Schema/Host lowercase, Fragment weg, Trailing-Slash weg), `hash_for`/`lookup` (SHA-256-Hash-Lookup über Unique-Index), `stale?(interval_hours)` für die Intervall-Prüfung
- `lib/redmine_expert_helpdesk/phishtank_sync.rb` (neu) — Download von `online-valid.json.gz` (anonym oder mit App-Key), gunzip + JSON-Parse, Voll-Import in Transaktion (delete_all + insert_all in 1000er-Batches, Duplikat-Filterung); `run_if_stale` mit Rails.cache-Lock gegen parallele Downloads; bei Fehlern bleiben alte Daten erhalten
- `lib/redmine_expert_helpdesk/phishing_scanner.rb` (neu) — scannt text/plain- und text/html-Parts auf URLs, dekodiert SafeLinks (`*.safelinks.protection.outlook.com` → Query-Parameter `url`), prüft gegen den Spiegel und ersetzt Treffer durch Warnhinweis (`[LINK ENTFERNT – Phishing-Verdacht (PhishTank #ID)]`) plus Warnbanner am Body-Anfang; multipart-sicher (Base64-Re-Encoding je Part); Fehler führen zu unverändertem MIME (fail-open)
- `lib/tasks/helpdesk_phishtank.rake` (neu) — Rake-Task `redmine_expert_helpdesk:phishtank_sync` für manuellen/Cron-Trigger
- `lib/redmine_expert_helpdesk/mail_processor.rb` — Phishing-Prüfung in `process_message` nach dem Auto-Reply-Filter: bei Aktion `quarantine` wird die Mail ohne Ticket in den Skipped-Ordner verschoben; bei `neutralize` läuft die Verarbeitung mit umgeschriebenem MIME weiter und `add_phishing_note` hinterlegt eine Journal-Notiz mit allen entfernten URLs (inkl. aufgelöster SafeLinks-Ziele und PhishTank-IDs); neue Helper `phishing_check_enabled?`, `phishing_action`, `project_setting`, `add_phishing_note`
- `app/controllers/helpdesk_fetch_controller.rb` — `fetch_all` triggert `PhishtankSync.run_if_stale` nach dem Mailabruf (Piggyback auf den Cron-Aufruf); Fehler beim Sync beeinträchtigen den Mailabruf nicht
- `app/views/settings/_helpdesk_settings.html.erb` — neues PhishTank-Fieldset: Aktiv-Checkbox, App-Key (optional), Download-Intervall, Statusanzeige (Anzahl URLs + letzter Import)
- `app/views/projects/settings/_helpdesk.html.erb` — Projekt-Optionen (nur sichtbar wenn global aktiviert): Checkbox „Phishing-Prüfung aktivieren" + Auswahl der Aktion (neutralisieren/Quarantäne)
- `app/controllers/helpdesk_project_settings_controller.rb` — speichert `phishing_check_enabled` und `phishing_action` (Whitelist-geprüft)
- `app/models/helpdesk_project_setting.rb` — Konstante `PHISHING_ACTIONS` (`neutralize`, `quarantine`), Inclusion-Validierung, `effective_phishing_action` mit Fallback auf `neutralize`
- `init.rb` — Requires für `phishtank_sync` und `phishing_scanner`; neue Settings-Defaults `phishtank_enabled` (`0`), `phishtank_app_key` (``), `phishtank_interval_hours` (`6`)
- `config/locales/de.yml`, `config/locales/en.yml` — 15 neue Schlüssel (PhishTank-Labels, Projekt-Optionen, Warnbanner, Journal-Notiz, Statuszeile)
- `ROADMAP.md` (neu) — geplante Anti-Phishing-Maßnahmen: weitere Feeds (URLhaus, OpenPhish, Google Safe Browsing), URL-Heuristiken (Punycode, IP-Literale, Anchor-Mismatch), SPF/DKIM/DMARC-Auswertung, URL-Shortener-Auflösung, Anhang-Scanning (ClamAV/VirusTotal), Meldeworkflow, Eskalation, Reporting
- `test/unit/helpdesk_phishing_url_test.rb` (neu) — Normalisierung (Case, Trailing-Slash, Fragment), Lookup, `stale?`
- `test/unit/phishing_scanner_test.rb` (neu) — SafeLinks-Dekodierung, Treffer in Plaintext/Multipart-HTML, MIME-Rewrite, saubere Mail unverändert, fehlertolerantes Verhalten
- `test/unit/phishtank_sync_test.rb` (neu) — Import mit gestubbtem Download, Duplikat-Filterung, Voll-Ersetzung, Fehlerfall erhält Altdaten
- `test/unit/helpdesk_project_setting_test.rb` — Tests für `phishing_action`-Validierung und `effective_phishing_action` ergänzt

### Migration
- `016_create_helpdesk_phishing_urls.rb` — neue Tabelle `helpdesk_phishing_urls` (`url` TEXT, `url_hash` VARCHAR(64) mit Unique-Index, `phish_id` mit Index, `target`, `imported_at`)
- `017_add_phishing_settings_to_helpdesk_project_settings.rb` — `phishing_check_enabled` (boolean, default false) und `phishing_action` (string, default `neutralize`) an `helpdesk_project_settings`

## [Unreleased] 2026-06-30 (27)

### Fixed
- `lib/redmine_expert_helpdesk/mail_processor.rb` — `HelpdeskMessage.message_id` wurde mit spitzen Klammern gespeichert (`<id@host>`), aber `find_referenced_issue` suchte ohne Klammern (via `scan(/<([^>]+)>/)`); dadurch schlug der Lookup fuer `ensure_thread_reference` immer fehl und Antworten auf den Autoresponder wurden als neue Tickets angelegt; Fix: `meta['internetMessageId'].to_s.delete('<>').strip` beim Speichern

## [Unreleased] 2026-06-30 (26)

### Fixed
- `lib/redmine_expert_helpdesk/mail_processor.rb` — Autoresponder schlug mit HTTP 400 fehl, weil Microsoft Graph `internetMessageHeaders` im JSON-`sendMail`-Body ablehnt; Umstellung auf `send_mail_mime` (MIME-Endpunkt), der vollstaendige Header-Kontrolle erlaubt; `send_autoresponder` bekommt jetzt `in_reply_to_message_id` (= `meta['internetMessageId']` der Kundenmail), setzt `In-Reply-To` und `References` auf die Message-ID der urspruenglichen Kundenmail; Antworten des Kunden auf den Autoresponder enthalten diese ID in ihrer `References`-Kette, sodass `find_referenced_issue` und Redmines MailHandler das Ticket korrekt zuordnen

## [Unreleased] 2026-06-30 (25)

### Fixed
- `lib/redmine_expert_helpdesk/mail_processor.rb` — Antworten auf den Autoresponder erzeugten ein neues Ticket, weil MailHandler die Mail nicht dem richtigen Ticket zuordnen konnte (fehlender `[#id]`-Betreff oder unbekannte Message-ID). Drei-Schichten-Fix:
  1. `send_autoresponder`: synthetische Redmine-Message-ID (`redmine.issue-{id}.autoresponder.{ts}@helpdesk`) als `References`-Header im ausgehenden Autoresponder gesetzt; Exchange/Outlook propagiert diesen Header in Antworten, Redmines MailHandler erkennt `redmine.issue-(\d+)\.` darin
  2. `send_autoresponder`: synthetische ID wird in `HelpdeskMessage.message_id` gespeichert, sodass `find_referenced_issue` Antworten auch ohne Betreff-Match zuordnen kann
  3. Neue Methode `ensure_thread_reference(mime)`: wird in `process_message` vor `MailHandler.receive` aufgerufen; injiziert `[#id]` in den Betreff wenn `find_referenced_issue` ein Ticket findet und der Betreff kein `[#id]` enthaelt – Fallback fuer alle anderen Faelle (geaenderter Betreff, fehlende Header-Propagierung)

## [Unreleased] 2026-06-30 (24)

### Added
- `lib/redmine_expert_helpdesk/mail_processor.rb` — nach erfolgreichem Autoresponder-Versand wird `Journal.create!` aufgerufen und eine interne Notiz am Ticket hinterlegt ("Automatische Bestätigungsmail an <email> versendet."); Notiz erscheint nur wenn der Versand erfolgreich war (vor dem `rescue GraphClient::GraphError`)
- `config/locales/de.yml`, `config/locales/en.yml` — Schluessel `note_helpdesk_autoresponder_sent` hinzugefuegt

## [Unreleased] 2026-06-30 (23)

### Changed
- `assets/stylesheets/helpdesk_activity.css` — `padding-bottom: 2px !important` zu allen drei Icon-Klassen hinzugefuegt, um unteren Abschnitt des Pfeil-Kreises sichtbar zu halten

## [Unreleased] 2026-06-30 (22)

### Fixed
- `assets/stylesheets/helpdesk_activity.css` — Pfeil-Kreis der Bootstrap-Icons erstreckt sich bis y=16 (untere Kante des 16px-ViewBox); SVGs fuer `in` und `out` auf `viewBox="0 0 16 18"` umgestellt (2 Einheiten Puffer unten), sodass der Kreis bei gerenderten 18px auf y≈16px endet und nicht abgeschnitten wird; `background-position` fuer alle drei Icons auf `0 0` vereinheitlicht

## [Unreleased] 2026-06-29 (21)

### Fixed
- `assets/stylesheets/helpdesk_activity.css` — SVG-Data-URI auf Base64-Kodierung umgestellt (`data:image/svg+xml;base64,...`) fuer zuverlaessige Browser-Darstellung; `background-position: left center` und `padding-left: 22px !important` explizit gesetzt um Abschneiden des Icons zu verhindern

## [Unreleased] 2026-06-29 (20)

### Changed
- `assets/stylesheets/helpdesk_activity.css` — Eingehende Pfeil-Icons auf Gruen (`%232e7d32`) geaendert, ausgehende auf Rot (`%23c62828`); `background-size` fuer beide von 16px auf 18px erhoeht fuer bessere Sichtbarkeit

## [Unreleased] 2026-06-29 (19)

### Added
- `assets/stylesheets/helpdesk_activity.css` (neu) — CSS-Regeln fuer `.icon-helpdesk-message-in`, `.icon-helpdesk-message-out`, `.icon-helpdesk-message-init` mit inline-SVG als `background-image` Data-URI (Bootstrap Icons, MIT); Redmine 5.x rendert Aktivitaets-Feed-Icons via CSS-Klassen, nicht SVG-Sprites
- `lib/redmine_expert_helpdesk/hooks.rb` — `view_layouts_base_html_head`-Hook hinzugefuegt, der `helpdesk_activity.css` per `stylesheet_link_tag(..., :plugin => 'redmine_expert_helpdesk')` in den HTML-Head jeder Seite einbindet

## [Unreleased] 2026-06-29 (18)

### Fixed
- `app/models/helpdesk_message.rb` — `acts_as_event` rief ebenfalls standardmaessig `self.description` auf (fuer `event_description`); Fehler: `undefined method 'description'`; behoben durch `:description => Proc.new { nil }` im `acts_as_event`-Aufruf

## [Unreleased] 2026-06-29 (17)

### Fixed
- `app/models/helpdesk_message.rb` — `acts_as_event` rief standardmaessig `self.author` auf (fuer `event_author`), die Methode existiert in `HelpdeskMessage` aber nicht; Fehler: `undefined method 'author'`; behoben durch explizite Option `:author => Proc.new { nil }` im `acts_as_event`-Aufruf

## [Unreleased] 2026-06-29 (16)

### Fixed
- `init.rb` — `Redmine::Activity.register` warf `ArgumentError: Unknown key: :plugin` beim Start; `:plugin => :redmine_expert_helpdesk` entfernt, da Redmine 5.1.4 diesen Schluessel nicht kennt (gueltige Schluessel: `:class_name`, `:default`)

## [Unreleased] 2026-06-29 (15)

### Added
- `app/models/helpdesk_message.rb` — added `acts_as_event` (Ereignisdarstellung im Aktivitaets-Feed: Titel `[#id] Betreff`, Zeitstempel `sent_at || created_at`, Verlinkung auf das Ticket, Typ `helpdesk-message-{in|out|init}`, Gruppierung nach Issue) und `acts_as_activity_provider` (Typ `helpdesk_messages`, Timestamp `created_at`, Permission `view_helpdesk_info`, Scope mit JOIN auf Issue und Project); `scope :visible` fuer allgemeine Modellabfragen; `def project` als Hilfsmethode fuer `acts_as_event`
- `init.rb` — `Redmine::Activity.register :helpdesk_messages` mit `:class_name => 'HelpdeskMessage'`, `:default => true` und `:plugin => :redmine_expert_helpdesk`; registriert eingehende, ausgehende und initiale Helpdesk-Nachrichten als eigenen Aktivitaets-Typ im Feed
- `assets/icons.svg` (neu) — SVG-Sprite mit drei Symbolen: `icon--helpdesk-message-in` (Briefumschlag mit Pfeil nach unten, eingehend), `icon--helpdesk-message-out` (Briefumschlag mit Pfeil nach oben, ausgehend), `icon--helpdesk-message-init` (geoffneter Briefumschlag, Erstkontakt); basiert auf Bootstrap Icons v1.11 (MIT); wird von `sprite_icon(..., plugin: 'redmine_expert_helpdesk')` geladen
- `config/locales/de.yml`, `config/locales/en.yml` — Schluessel `label_helpdesk_message_plural` hinzugefuegt ("Helpdesk-Nachrichten" / "Helpdesk Messages"); wird in der Aktivitaets-Seitenleiste als Checkbox-Label angezeigt

### Ergebnis
- Im Redmine-Aktivitaets-Feed erscheinen Helpdesk-Nachrichten als eigene Kategorie mit drei verschiedenen Icons je nach Richtung (eingehend = Pfeil runter, ausgehend = Pfeil hoch, Erstkontakt = offener Umschlag); die Kategorie kann in der Seitenleiste ein-/ausgeblendet werden; sichtbar fuer Nutzer mit `view_helpdesk_info`-Berechtigung in Projekten mit aktiviertem Helpdesk-Modul

## [Unreleased] 2026-06-29 (14)

### Changed
- `app/models/helpdesk_mailbox.rb` — added `after_initialize :set_defaults, if: :new_record?`; pre-fills `autoresponder_subject` (`[#{{ticket_id}}] {{ticket_subject}}`), `autoresponder_body` (German confirmation template with ticket number, subject and project name), and `reply_footer` (`--\n{{project_name}}`) for new mailboxes only; existing records are not affected

## [Unreleased] 2026-06-29 (13)

### Added
- `app/views/helpdesk/_macro_chips.html.erb` (new partial) — renders a row of clickable macro chips for any input/textarea; clicking a chip inserts the macro text at the current cursor position; CSS + click handler JS are injected once into the page `<head>` via `content_for :header_tags` (guarded by `@hd_macro_chips_assets_loaded` to avoid duplicates)
- `config/locales/de.yml`, `config/locales/en.yml` — added `label_helpdesk_macros` key ("Makros" / "Macros") used as chip-bar label

### Changed
- `app/views/helpdesk_mailboxes/_form.html.erb` — replaced static `<em class="info">` macro hint on `autoresponder_body` and `reply_footer` with `_macro_chips` partial; added `_macro_chips` partial to `autoresponder_subject` and `reply_header` fields (previously had no macro hint at all)
- `app/views/projects/settings/_helpdesk.html.erb` — added `_macro_chips` partial after the `reply_subject_template` text field

## [Unreleased] 2026-06-29 (12)

### Changed
- `README.md` — added **Running the Tests** section: prerequisites (`db:create`, `db:migrate`, `redmine:plugins:migrate`), full-suite rake command, single-file and multi-file ruby invocations, guidance on when to run tests, and a `docker-compose.test.yml` example for the no-`docker-exec` container workflow
- `README.de.md` — same section added in German; also fixed truncated trailing bullet point in the *Hinweise* section

## [Unreleased] 2026-06-29 (11)

### Changed
- `test/unit/helpdesk_rule_test.rb` — expanded: added `test_equals_on_subject_case_insensitive`, `test_sender_contains`, `test_unknown_operator_returns_false`; validation tests for `condition_field`, `operator`, `action_type`, `action_value`, `condition_value`; `apply_to` tests for all six branches (`set_priority`, `set_tracker`, `set_category`, `set_assignee`, `ignore`, not-found cases) using Mocha stubs; defined `IssueStub` Struct to avoid DB for apply_to tests
- `test/unit/mail_processor_filter_test.rb` — replaced bare `Object.new` graph stub with typed `NullGraph` null-object class; added MIME constants (`AUTO_REPLY_MIME`, `AUTO_REPLY_WITH_MONITORING_MIME`, `NDR_MIME`); added five new tests for `auto_reply_filtered?`: disabled-by-default, filters auto-reply, NDR passthrough, sender-whitelist bypass, header-whitelist bypass; `processor_for` accepts optional extra mailbox attrs
- `test/unit/template_renderer_test.rb` — added `test_renders_issue_dot_notation`, `test_renders_contact_object`, `test_renders_user_object` (all using Mocha mocks); `test_issue_url_uses_setting` (stubs `Setting.host_name`/`protocol`); `test_legacy_and_dot_notation_are_equivalent` (asserts both notations produce identical output)

### Added
- `test/unit/helpdesk_message_test.rb` (new) — tests `DIRECTIONS` constant membership and size; direction inclusion validation; issue presence validation; `incoming` and `outgoing` scopes (with `fixtures :all` and real DB records)
- `test/unit/helpdesk_contact_test.rb` (new) — tests `display_name` fallback logic; `find_or_create_for` creates/reuses contacts, normalises email to lowercase, fills in blank name without overwriting existing name, scopes contacts by project
- `test/unit/helpdesk_project_setting_test.rb` (new) — tests `DEFAULT_SUBJECT_TEMPLATE` constant value; `effective_subject_template` returns default for nil/blank/whitespace-only input, returns custom template otherwise

## [Unreleased] 2026-06-30 (10)

### Changed
- Hook `view_issues_sidebar_queries_bottom` (Datei: `lib/redmine_expert_helpdesk/hooks.rb`): Zeigt jetzt das "Kunde zuordnen"-Formular (`_init_section`) in der Seitenleiste an, wenn noch kein Kontakt zugeordnet ist (statt in der Ticket-Bearbeitungsform). Erfordert `send_helpdesk_reply`-Berechtigung und mind. ein aktives Postfach.
- Hook `view_issues_edit_notes_bottom` (Datei: `lib/redmine_expert_helpdesk/hooks.rb`): Gibt jetzt `''` zurueck wenn kein Kontakt vorhanden ist (frueheres Zuordnungsformular wurde in die Seitenleiste verschoben).


### Fixed
- Partial `helpdesk/_init_section.html.erb`: Redmines `.tabular label { float:left; width:180px; text-align:right }` hat den Checkbox-Label des Init-Formulars im neuen Ticket-Formular zu einem schmalen Float-Streifen am linken Rand gemacht. Fix: Eigene `<style>`-Sektion mit `#hd-init-section label { float:none !important; ... }` und `clear:both` am Container. Ersetzt das `<label>`-Element durch strukturierte `<div>`-Elemente.
- Partial `helpdesk/_init_section.html.erb`: Alle benoetigten CSS-Klassen (`.hd-init-input`, `.hd-init-row` etc.) sind jetzt selbst in der Partial definiert und haengen nicht mehr von `_reply_in_edit.html.erb` ab, das auf der Neues-Ticket-Seite nicht geladen wird.
- Partial `helpdesk/_reply_in_edit.html.erb`: Fehlender CSS-Selektor `#hd-reply-section` vor den Hintergrundstil-Deklarationen ergaenzt (war zuvor ein ungültiger Block ohne Selektor).

### Changed
- Partial `helpdesk/_init_section.html.erb` – UX-Neugestaltung fuer bestehende Tickets (`in_new_form: false`): E-Mail- und Namensfeld sind jetzt **immer sichtbar** (nicht mehr hinter der Checkbox versteckt). Nutzer kann Kontakt zuordnen ohne eine Mail zu senden. Checkbox "Als E-Mail an Kunden senden" blendet nur noch das optionale Nachrichten-Textarea ein/aus.
- Hook `controller_issues_new_after_save` (Datei: `lib/redmine_expert_helpdesk/hooks.rb`): Verknuepft jetzt auch ohne `send_mail=1` einen Kontakt, wenn eine E-Mail-Adresse angegeben wurde. `send_mail` wird als Boolean an `InitMailer` weitergegeben.
- Neue Uebersetzungsschluessel: `label_helpdesk_assign_kunde` (de: "Kunde zuordnen", en: "Assign Customer").


### Added
- Neuer Service `RedmineExpertHelpdesk::InitMailer` (Datei: `lib/redmine_expert_helpdesk/init_mailer.rb`) – kapselt das Erstellen eines Kundenkontakts und das optionale Versenden einer initialen Mail. Unterstützt beide Transportwege (SMTP und Graph-API/MIME). Wird von `HelpdeskInitController` und dem `controller_issues_new_after_save`-Hook verwendet.
- Neuer Controller `HelpdeskInitController` (Datei: `app/controllers/helpdesk_init_controller.rb`) – verarbeitet `POST /projects/:project_id/issues/:issue_id/helpdesk_init`. Verknüpft einen Kundenkontakt mit einem bestehenden Ticket und sendet optional eine initiale Mail. Erfordert die Berechtigung `send_helpdesk_reply`.
- Neues Partial `helpdesk/_init_section.html.erb` – zeigt ein Kontaktzuordnungs- und Initialmail-Formular. Wird sowohl im Ticket-Erstellungsformular (innerhalb des Hauptformulars, `in_new_form: true`) als auch im Ticket-Bearbeitungsformular für Tickets ohne Kundenkontakt (eigenes `<form>`-Tag, `in_new_form: false`) verwendet. Enthält Single-Value-Autocomplete für das E-Mail-Feld mit automatischer Befüllung des Namensfeldes. Mailbox-Auswahl wird bei mehreren Postfächern eingeblendet. Für bestehende Tickets: optionales Nachrichtentext-Textarea (sonst: Ticket-Beschreibung).
- Neuer Hook `view_issues_form_details_bottom` in `hooks.rb` – injiziert das `_init_section`-Partial in das Ticket-Erstellungsformular, wenn das Projekt ein aktives Postfach hat und der Nutzer `send_helpdesk_reply`-Berechtigung besitzt. Nur für neue Tickets (`issue.new_record?`).
- Neuer Hook `controller_issues_new_after_save` in `hooks.rb` – sendet nach erfolgreichem Anlegen eines Tickets eine initiale Mail, wenn `helpdesk_init[send_mail]=1` als Formularparameter übergeben wurde. Fehler werden geloggt, brechen die Ticket-Erstellung aber nicht ab.
- Neuer Hook `view_issues_index_bottom` in `hooks.rb` – fügt per JavaScript einen Button „Neues Helpdesk-Ticket" in den Kontextbereich der Ticket-Liste (neben „Neues Ticket") ein. Verlinkt auf das Ticket-Erstellungsformular mit `?helpdesk_init=1`.
- Neue Route `POST /projects/:project_id/issues/:issue_id/helpdesk_init` als `issue_helpdesk_init_path` (Datei: `config/routes.rb`).
- `helpdesk_init => [:create]` zur Berechtigung `send_helpdesk_reply` hinzugefügt (Datei: `init.rb`).
- `require_relative` für `init_mailer` in `init.rb` ergänzt.
- Neue Übersetzungsschlüssel (de.yml / en.yml): `label_helpdesk_send_initial_mail`, `label_helpdesk_contact_name_optional`, `label_helpdesk_initial_mail_body`, `label_helpdesk_initial_mail_body_hint`, `text_helpdesk_init_uses_description`, `button_helpdesk_assign_contact`, `button_helpdesk_new_ticket`, `notice_helpdesk_init_mail_sent`, `notice_helpdesk_contact_assigned`, `error_helpdesk_invalid_email`, `error_helpdesk_no_mailbox`.

### Changed
- Hook `view_issues_show_details_bottom` (Datei: `lib/redmine_expert_helpdesk/hooks.rb`): Kontaktsuche verwendet jetzt **alle** HelpdeskMessages (nicht mehr nur `direction='in'`). `inbound` wird als `nil` übergeben, wenn das erste Ticket nicht eingehend war – zeigt dann Kontaktname/-mail ohne EML-Link.
- Hook `view_issues_sidebar_queries_bottom` (Datei: `lib/redmine_expert_helpdesk/hooks.rb`): Kontaktsuche verwendet jetzt alle HelpdeskMessages statt nur `HelpdeskMessage.incoming`. Die Seitenleiste wird jetzt auch für manuell zugeordnete Kontakte angezeigt.
- Hook `view_issues_edit_notes_bottom` (Datei: `lib/redmine_expert_helpdesk/hooks.rb`): Wenn kein Kontakt verknüpft ist, wird das `_init_section`-Partial angezeigt statt einfach leerzurückgeben. Kontaktsuche ebenfalls auf alle Messages erweitert. Mailbox-Fallback auf `first_msg.helpdesk_mailbox` statt `inbound_msg.helpdesk_mailbox`.
- Partial `helpdesk/_issue_header_bar.html.erb`: Zugriffe auf `inbound.recipient_to`, `inbound.recipient_cc`, `inbound.eml_attachment_id` und `inbound.sent_at` sind jetzt nil-sicher (`inbound&.`), damit kein Crash auftritt wenn `inbound` nil ist (manuell zugeordneter Kontakt).
- `direction='init'` als neuer Wert für `helpdesk_messages.direction` – wird gesetzt wenn ein Kontakt ohne Mailversand manuell zugeordnet wird. Keine DB-Migration nötig (String-Spalte ohne ENUM).


### Added
- Message-ID wird für alle ausgehenden Antworten generiert und in `helpdesk_messages.message_id` gespeichert. Format: `<uuid@domain>` (Domain aus der Absenderadresse des Postfachs). Gilt für beide Transportwege: Graph-API-MIME (Message-ID in MIME-Header) und SMTP (über `mail_obj.message_id`). Ermöglicht zuverlässige Zuordnung von Kundenantworten via `In-Reply-To`. (Datei: `app/controllers/helpdesk_replies_controller.rb`)
- Neue private Hilfsmethode `generate_message_id(from_address)` im `HelpdeskRepliesController`. (Datei: `app/controllers/helpdesk_replies_controller.rb`)


### Fixed
- Autocomplete: Display-Namen mit Komma (z. B. "Flak, Krystian") werden jetzt RFC 2822-konform gequotet (`"Flak, Krystian" <email>`), damit der MIME-Parser sie nicht als Trennzeichen interpretiert. (Datei: `app/controllers/helpdesk_contacts_controller.rb`)
- Beim Absenden werden nachgestellte Kommas in den Adressfeldern (An/CC/BCC) entfernt — sowohl im JavaScript (Client) als auch im Controller (Server). Verhindert "Invalid address"-Fehler (501 5.1.3) durch leere Empfänger nach dem letzten Komma. (Datei: `app/views/helpdesk/_reply_in_edit.html.erb`, `app/controllers/helpdesk_replies_controller.rb`)


### Added
- Kontakt-Autocomplete in den Adressfeldern (An / CC / BCC) des Antwortformulars: Beim Tippen (ab 2 Zeichen) werden passende Kontakte des Projekts per Dropdown vorgeschlagen. Unterstützt kommagetrennte Mehrfacheingabe; Auswahl per Maus, Pfeiltasten oder Enter/Tab. Ergebnisse werden gecacht. (Datei: `app/views/helpdesk/_reply_in_edit.html.erb`)
- Neuer API-Endpunkt `GET /projects/:project_id/helpdesk_contacts/autocomplete?q=...` sucht Kontakte nach Name und E-Mail (Teilstring, case-insensitive, max. 10 Ergebnisse). Gibt JSON-Array zurück. (Datei: `app/controllers/helpdesk_contacts_controller.rb`, `config/routes.rb`)
- Berechtigung `send_helpdesk_reply` und `manage_helpdesk_contacts` um Aktion `autocomplete` erweitert. (Datei: `init.rb`)


### Added
- Paginierung der Kundenliste (`index`-Aktion): Kontakte werden seitenweise geladen statt alle auf einmal. Pro-Seite-Switcher (10 / 25 / 50 / 100) über der Tabelle; aktive Auswahl wird fett hervorgehoben. Seitennavigation via `Redmine::Pagination::Paginator` + `pagination_links_full`. (Datei: `app/controllers/helpdesk_contacts_controller.rb`, `app/views/helpdesk_contacts/index.html.erb`)
- Ticket-Limit in der Kundendetailansicht (`edit`-Aktion): Zeigt nur noch die letzten N Tickets. Wenn weitere Tickets existieren, erscheint ein Hinweistext "Zeigt die N neuesten von X Tickets". (Datei: `app/controllers/helpdesk_contacts_controller.rb`, `app/views/helpdesk_contacts/edit.html.erb`)
- Neue Plugin-Einstellungen `contacts_per_page` (Standard: 25) und `contact_ticket_limit` (Standard: 10) im Bereich „Anzeigeeinstellungen" der Plugin-Konfiguration. (Datei: `init.rb`, `app/views/settings/_helpdesk_settings.html.erb`)
- Neue Übersetzungsstrings für Anzeigeeinstellungen in `de.yml` und `en.yml`: `label_helpdesk_display_settings`, `label_helpdesk_contacts_per_page`, `text_helpdesk_contacts_per_page_info`, `label_helpdesk_contact_ticket_limit`, `text_helpdesk_contact_ticket_limit_info`, `label_helpdesk_showing_latest_n`.


- **Kritischer Bug: falscher Token-Wert an Controller übergeben** (file: `app/views/helpdesk/_reply_in_edit.html.erb`) — Das JS sendete den **Zähler** (z. B. `"1"`, `"2"`) aus dem Input-`name`-Attribut (`attachments[1][token]`), nicht den echten Token-String (`"ID.DIGEST"`) aus dem Input-`value`. `Attachment.find_by_token("1")` liefert immer `nil`, weil der Digest-Teil fehlt. Fix: Selektor auf `[name$="][token]"]` eingeschränkt (nur Token-Inputs) und `inp.value` statt `m[1]` verwendet.

### Changed
- **Graph-API-Versand auf MIME-Endpunkt umgestellt** (files: `app/controllers/helpdesk_replies_controller.rb`, `lib/redmine_expert_helpdesk/graph_client.rb`) — Der JSON-basierte `sendMail`-Aufruf wurde für den Graph-Pfad vollständig durch den MIME-Endpunkt ersetzt (`Content-Type: text/plain`, Body = Base64-kodierte RFC-2822-MIME-Nachricht). Hintergrund: Exchange Online schreibt den HTML-Body bei JSON-Requests um und entkoppelt dabei CID-Referenzen (`cid:...`) von den `isInline`-Anhängen, sodass Inline-Bilder in Outlook immer kaputt erscheinen. Mit dem MIME-Endpunkt bleibt die gesamte MIME-Struktur erhalten. Data-URI-Ansatz verworfen, da Outlook Desktop (Word-Rendering-Engine) Data-URIs nicht rendert.
- **`build_cid_mime` eingeführt** (file: `app/controllers/helpdesk_replies_controller.rb`) — Baut eine vollständige RFC-2822-MIME-Nachricht mit korrekter `multipart/related`-Struktur (HTML-Teil + Inline-Bild-CID-Parts) und optional `multipart/mixed` für reguläre Datei-Anhänge. Zeilenenden: CRLF. Base64-Kodierung mit 76-Zeichen-Zeilenumbruch (RFC 2045).
- **`build_cid_map` eingeführt** (file: `app/controllers/helpdesk_replies_controller.rb`) — Ersetzt `src="filename"` im HTML durch `cid:img{id}x{i}@helpdesk.local` und gibt die CID-Map zurück. Nur Bilder mit Regex-Match werden eingebettet.
- **`mime_encode_subject` und `mime_base64` eingeführt** (file: `app/controllers/helpdesk_replies_controller.rb`) — RFC-2047-Kodierung des Betreffs für Nicht-ASCII-Zeichen; binärsichere Base64-Kodierung für MIME-Parts.
- **`send_mail_mime` in GraphClient eingeführt** (file: `lib/redmine_expert_helpdesk/graph_client.rb`) — Führt einen direkten `Net::HTTP`-POST an `/users/{mailbox}/sendMail` mit `Content-Type: text/plain` und Base64-kodiertem MIME-Inhalt durch.
- **`embed_inline_images` behalten** (file: `app/controllers/helpdesk_replies_controller.rb`) — Weiterhin für SMTP-Pfad zuständig (Data-URI-Einbettung + reguläre Datei-Anhänge).

### Changed
- **Inline-Bild-Einbettung: CID durch Base64-Data-URI ersetzt** (file: `app/controllers/helpdesk_replies_controller.rb`) — Der bisherige CID-Ansatz (`isInline: true` + `contentId` im Graph-API-JSON) wurde aufgegeben, da Outlook die CID-Referenzen nicht korrekt auflöste (Bilder wurden als kaputt angezeigt). Neuer Ansatz: `embed_inline_images` liest die Bilddatei ein, erzeugt einen `data:MIME;base64,...`-URI und ersetzt das `src`-Attribut im HTML-Body direkt. Das Bild erscheint dadurch an der richtigen Stelle im Mailtext (wo es eingefügt wurde). Zusätzlich wird dasselbe Bild als regulärer `fileAttachment` mitgeschickt (Fallback für Mail-Clients, die Data-URIs blockieren).
- **`build_inline_cids` entfernt, `embed_inline_images` eingeführt** (file: `app/controllers/helpdesk_replies_controller.rb`) — Umbenennung und vollständiger Rewrite der Hilfsmethode. Rückgabe: `[processed_html, [embedded_attachment_objects]]`. Nur Bilder, deren Dateiname im `src`-Attribut gefunden wird (Regex-Match), werden eingebettet und als Anhang gesendet.
- **`send_reply_smtp` vereinfacht** (file: `app/controllers/helpdesk_replies_controller.rb`) — `cid_pairs`-Parameter entfernt, stattdessen `embedded_atts`-Array. Kein multipart/related mehr für CID-Parts. HTML-Body enthält Data-URIs; alle Anhänge (reguläre + eingebettete Bilder) werden als normale Datei-Anhänge gesendet.

## [Unreleased] 2026-06-25

### Added
- **Antworten-Button im Ticket-Kopf** (files: `app/views/helpdesk/_issue_header_bar.html.erb`, `config/locales/de.yml`, `config/locales/en.yml`) — Grüner „Antworten"-Link (Icon `icon-email`) wird per JS in das `.contextual`-Div des Issue-Show-Seite injiziert. Beim Klick bleibt die Seite erhalten (`showAndScrollTo('update','hd-send-mail-cb')`), das Inline-Bearbeitungsformular wird geöffnet, die Checkbox „Als E-Mail an Kunden senden" automatisch aktiviert und die Empfängerfelder sichtbar geschaltet. Selektor auf `#content > div.contextual` eingegrenzt, um die Sidebar-`.contextual` (Beobachter-Hinzufügen) zu vermeiden.
- **Eingefügte / per Drag-Drop hochgeladene Bilder im Antwort-E-Mail** (files: `app/views/helpdesk/_reply_in_edit.html.erb`, `app/controllers/helpdesk_replies_controller.rb`) — JS sammelt alle pending-Attachment-Tokens (`attachments[TOKEN][filename]`-Hidden-Inputs im Formular) und übergibt sie als `inline_attachment_tokens[]` an den Controller. Der Controller sucht die zugehörigen `Attachment`-Records per `Attachment.find_by_token(token)` (Redmine-6-Token-Format: `"id.digest"`, kein eigenes Datenbankfeld) und filtert nach `author_id == User.current.id`. Die gefundenen Attachments werden sowohl beim Graph-API- als auch beim SMTP-Versand an die E-Mail angehängt.

### Fixed
- **Empfängerfelder nicht sichtbar bei Auto-Aktivierung** (file: `app/views/helpdesk/_reply_in_edit.html.erb`) — Das `dispatchEvent('change')` wurde vor der Registrierung des `change`-Listeners aufgerufen, daher blieb `#hd-mail-extra` unsichtbar. Gefixt durch direktes Setzen von `extra.style.display = ''` in der Auto-Aktivierungslogik statt via Event-Dispatch.
- **Falscher `.jstBlock`-Selektor** (file: `app/views/helpdesk/_reply_in_edit.html.erb`) — `document.querySelector('.jstBlock')` traf die Beschreibungs-Textarea (im `display:none`-Container), nicht den Kommentar-Editor. Korrigiert zu `document.querySelector('#add_notes .jstBlock')`.


### Added
- **Status und Bearbeiter nach Antwort automatisch setzen** (files: `db/migrate/015_add_reply_actions_to_helpdesk_project_settings.rb`, `app/models/helpdesk_project_setting.rb`, `app/controllers/helpdesk_project_settings_controller.rb`, `app/views/projects/settings/_helpdesk.html.erb`, `lib/redmine_expert_helpdesk/hooks.rb`, `app/views/helpdesk/_reply_in_edit.html.erb`, `config/locales/de.yml`, `config/locales/en.yml`) — Neue Spalten `reply_status_id` (integer, FK auf `issue_statuses`) und `reply_assign_to_sender` (boolean, default false) in `helpdesk_project_settings`. Im Projekteinstellungs-Tab zwei neue Felder: Dropdown „Status nach Antwort" und Checkbox „Ticket nach Antwort mir zuweisen". Nach erfolgreichem Mail-Versand setzt das JS im Antwortformular das Status-Select (`issue[status_id]`) und/oder das Bearbeiter-Select (`issue[assigned_to_id]`) auf die konfigurierten Werte, bevor `issueForm.submit()` aufgerufen wird. Die Änderungen landen damit im selben Journal-Eintrag wie die Notiz.

## [Unreleased] 2026-06-24 (3)

### Added
- **Versandweg je Postfach konfigurierbar (Graph API oder SMTP)** (files: `db/migrate/014_add_reply_transport_to_helpdesk_mailboxes.rb`, `app/models/helpdesk_mailbox.rb`, `app/controllers/helpdesk_replies_controller.rb`, `app/views/helpdesk_mailboxes/_form.html.erb`, `config/locales/de.yml`, `config/locales/en.yml`) — Neue Spalte `reply_transport` (string, default `'graph'`) in `helpdesk_mailboxes`. Im Formular (Fieldset „Antwortvorlagen") neues Dropdown „Versandweg": „Microsoft Graph API (Exchange)" oder „SMTP (Redmine-Standard)". Der Reply-Controller verzweigt nach `mailbox.reply_transport`: bei `smtp` wird `send_reply_smtp` aufgerufen, das eine `Mail`-Instanz baut und über `ActionMailer::Base.delivery_method`/`smtp_settings` zustellt; bei `graph` (Standard) wie bisher über `GraphClient#send_mail`. Anhänge werden für SMTP via `mail_obj.add_file` als MIME-Parts gehängt; für Graph API weiterhin als base64-`fileAttachment`. Fehler beider Pfade werden als `{ success: false, error: ... }` an den Client zurückgegeben.

## [Unreleased] 2026-06-24 (2)

### Fixed
- **NDR-Mails wurden fälschlicherweise als Auto-Reply gefiltert** (file: `lib/redmine_expert_helpdesk/mail_processor.rb`) — `auto_reply_headers_present?` hat Exchange-NDRs (Unzustellbarkeitsbenachrichtigungen) bisher als Auto-Replies eingestuft, weil sie `Auto-Submitted: auto-generated` und `X-MS-Exchange-Generated-Message-Source` enthalten. Zwei Korrekturen: (1) Neue frühe Rückgabe `false` wenn `X-MS-Exchange-Message-Is-NDR: True` gesetzt ist. (2) `X-MS-Exchange-Generated-Message-Source` wird jetzt nur noch als Auto-Reply-Indikator gewertet, wenn der Wert **nicht** `NonDeliveryReport` ist — damit werden NDRs nie als Auto-Reply eingestuft, OOO-Antworten und andere Exchange-generierte Nachrichten jedoch weiterhin gefiltert.

## [Unreleased] 2026-06-24

### Added
- **Zielordner automatisch anlegen beim Speichern** (files: `lib/redmine_expert_helpdesk/graph_client.rb`, `app/controllers/helpdesk_mailboxes_controller.rb`, `config/locales/de.yml`, `config/locales/en.yml`) — Nach dem Speichern einer Postfach-Konfiguration (create/update) werden die konfigurierten Zielordner (`processed_folder`, `skipped_folder`, `failed_folder`) im Exchange-Postfach automatisch angelegt, falls sie noch nicht existieren. Neue Methode `find_or_create_folder(mailbox, folder_name)` in `GraphClient`: versucht zunächst `resolve_folder_id`; bei `GraphError` (Ordner nicht gefunden) wird `create_folder` aufgerufen und der Folder-Cache geleert. Im Controller neue private Methode `ensure_mailbox_folders` ruft dies für alle drei Zielordner auf; Fehler werden als `flash[:warning]` angezeigt, ohne den Speichervorgang zu blockieren.

### Fixed
- **`sprite_icon` in Plugin-Views** (file: `app/views/helpdesk_mailboxes/_form.html.erb`) — `sprite_icon('reload', 'Ordner laden')` wurde durch `<span class="icon icon-reload">Ordner laden</span>` ersetzt, da `sprite_icon` in Plugin-Controller-Views nicht verfügbar ist.

## [Unreleased] 2026-06-23 (6)

### Added
- **Migration 013** (file: `db/migrate/013_add_sent_attachments_to_helpdesk_messages.rb`) — Neue Spalte `sent_attachments` (text, nullable) in `helpdesk_messages` zur Speicherung der komma-getrennten Dateinamen versendeter Anhänge.

### Changed
- **Journal-Badge: Korrektes E-Mail-Icon** (files: `app/views/helpdesk/_issue_panel.html.erb`, `app/views/helpdesk/_issue_sidebar.html.erb`) — `buildBadge()` verwendet jetzt `<span class="icon icon-email">` (Redmine CSS-Klassen-Icon) statt `\u2709` (Unicode-Zeichen). Separater `<span class="hd-recipient">` für den Adresstext. Neues CSS `.helpdesk-mail-header .icon` setzt `width: 16px; height: 16px; padding: 0` damit das Icon korrekt in der Flex-Zeile dargestellt wird.
- **Journal-Badge: Anhänge anzeigen** (files: `app/views/helpdesk/_issue_panel.html.erb`, `app/views/helpdesk/_issue_sidebar.html.erb`, `app/controllers/helpdesk_replies_controller.rb`) — `buildBadge()` erhält neuen Parameter `attachments`. `hdMessages`-JSON enthält jetzt `attachments`-Feld aus `sent_attachments`. Bei versendeten Anhängen wird `<span class="icon icon-attachment">` plus ein Badge mit Dateiname (oder „N Anhänge" bei mehreren) angezeigt.
- **Controller: Dateinamen bei Anhang-Versand speichern** (file: `app/controllers/helpdesk_replies_controller.rb`) — `sent_filenames`-Array wird während der Attachment-Verarbeitung befüllt und als komma-getrennte Zeichenkette in `HelpdeskMessage.sent_attachments` gespeichert.

## [Unreleased] 2026-06-23 (5)

### Added
- **Anhänge an Kundenantwort anhängen** (files: `app/views/helpdesk/_reply_in_edit.html.erb`, `app/controllers/helpdesk_replies_controller.rb`, `config/locales/de.yml`, `config/locales/en.yml`) — Im Antwortformular werden alle bestehenden Ticket-Anhänge als Checkboxliste (mit Dateiname und Größe) angezeigt, sofern das Ticket Anhänge hat. Aktivierte Anhänge werden per `attachment_ids[]` an den Controller übermittelt. Der Controller prüft, dass die IDs tatsächlich zum Ticket gehören (Sicherheits-Whitelist via `@issue.attachments.pluck(:id)`), liest die Dateien binär ein, kodiert sie als Base64 und hängt sie als `#microsoft.graph.fileAttachment`-Objekte an die Graph-API-Nachricht. Neue Locale-Schlüssel: `label_helpdesk_reply_attachments`.

## [Unreleased] 2026-06-23 (4)

### Added
- **Empfänger-Tooltip am E-Mail-Icon der Info-Leiste** (files: `lib/redmine_expert_helpdesk/mail_processor.rb`, `app/views/helpdesk/_issue_header_bar.html.erb`) — Beim Verarbeiten eingehender Mails werden die `To`- und `CC`-Header der MIME-Nachricht geparst (`Mail.read_from_string(mime)`) und in den Spalten `recipient_to` / `recipient_cc` der `HelpdeskMessage` gespeichert. Das E-Mail-Icon in der Helpdesk-Info-Leiste zeigt bei Hover einen Browser-Tooltip mit „An: …" und „CC: …" (sofern vorhanden). Bestehende Nachrichten ohne gespeicherte Empfänger zeigen keinen Tooltip.

## [Unreleased] 2026-06-23 (3)

### Added
- **Helpdesk-Info-Leiste am Ticket-Kopf** (files: `app/overrides/issues_show_helpdesk_header.rb`, `app/views/helpdesk/_issue_header_bar.html.erb`) — Via Deface-Override wird direkt unterhalb der Autorenzeile (`<p class="author">`) eine schmale Info-Leiste eingeblendet, die Absender (Name + E-Mail), EML-Download-Link (mit Dateigröße) und Empfangszeitstempel der ersten eingehenden Helpdesk-Mail zeigt. Sichtbar nur wenn Helpdesk-Modul aktiv und Berechtigung `view_helpdesk_info` vorhanden. Nur auf der Ticket-Detailseite (Deface `virtual_path: issues/show`).

### Changed
- **Aktionswert-Feld in Automatisierungsregeln** (file: `app/views/helpdesk_mailboxes/edit.html.erb`) — Das freie Textfeld für den Aktionswert ist jetzt ein dynamisches Dropdown, das sich je nach gewähltem Aktionstyp anpasst. Optionen werden serverseitig als JSON in ein `data-action-options`-Attribut eingebettet und via Plain-JS beim `change`-Event des Aktionstyp-Selects aufgebaut: `set_priority` → aktive Prioritäten (Name), `set_tracker` → Tracker des Projekts (Name), `set_category` → Kategorien des Projekts (Name), `set_assignee` → Projektmitglieder (Anzeigename → Login als Wert), `ignore` → kein Wertfeld. In der Regelliste wird bei `set_assignee` der vollständige Name des Benutzers statt des Logins angezeigt.

### Added
- **Ticket-Wiederöffnung bei eingehender Antwort** (file: `lib/redmine_expert_helpdesk/mail_processor.rb`) — Neue Methode `reopen_if_closed(issue)`: Wenn eine Antwort einem geschlossenen Ticket zugeordnet wird und `reopen_status_id` am Postfach konfiguriert ist, wird das Ticket auf diesen Status gesetzt (`issue.save(:validate => false)`). Wird nur bei Antworten aufgerufen (nicht bei neuen Tickets).
- **Neues Ticket bei zu alten geschlossenen Tickets** (file: `lib/redmine_expert_helpdesk/mail_processor.rb`) — Neue Methoden `maybe_strip_thread_for_new_issue(mime)` und `find_referenced_issue(msg)`: Ist `reopen_max_age_days` konfiguriert und das referenzierte Ticket älter als dieses Limit (gemessen an `updated_on`), werden `In-Reply-To`-, `References`-Header und das `[#ID]`-Muster im Betreff aus der MIME-Nachricht entfernt, bevor sie an den Redmine `MailHandler` übergeben wird. Dieser legt daraufhin ein neues Ticket an. Ticket-Referenz wird zuerst über `[#ID]` im Betreff gesucht, als Fallback über `HelpdeskMessage.message_id` aus `In-Reply-To`/`References`.
- **Migration 012** (file: `db/migrate/012_add_reopen_settings_to_helpdesk_mailboxes.rb`) — Neue Spalten `reopen_status_id` (integer, FK auf `issue_statuses`) und `reopen_max_age_days` (integer, nullable) in `helpdesk_mailboxes`.
- **Postfach-Formular** (file: `app/views/helpdesk_mailboxes/_form.html.erb`) — Neues Fieldset „Ticket-Wiederöffnung" mit Dropdown für den Wiederöffnungs-Status und Zahlenfeld für das maximale Alter in Tagen.
- **Model** (file: `app/models/helpdesk_mailbox.rb`) — `belongs_to :reopen_status, :class_name => 'IssueStatus'`; `safe_attributes` um `reopen_status_id` und `reopen_max_age_days` ergänzt.
- **Lokalisierung** (files: `config/locales/de.yml`, `config/locales/en.yml`) — Neue Schlüssel: `label_helpdesk_reopen`, `field_helpdesk_reopen_status`, `text_helpdesk_reopen_status_info`, `field_helpdesk_reopen_max_age_days`, `text_helpdesk_reopen_max_age_days_info`.

### Added
- **Separate Zielordner für übersprungene und fehlgeschlagene Mails** (file: `lib/redmine_expert_helpdesk/mail_processor.rb`) — Neue Methoden `move_skipped` und `move_failed`. Übersprungene Mails (Blacklist-/Ignorier-Regel-Treffer, Auto-Reply-Filter, MailHandler-Ablehnung) werden jetzt in den konfigurierbaren `skipped_folder` verschoben; Mails, bei deren Verarbeitung eine Exception aufgetreten ist, in den `failed_folder`. Beide Ordner fallen auf `processed_folder` zurück, wenn sie leer sind. Fehler-Exception in `process_all` ruft nun `move_failed` auf, so dass keine Mails unverarbeitet im Quellordner verbleiben.
- **Migration 011** (file: `db/migrate/011_add_skipped_and_failed_folder_to_helpdesk_mailboxes.rb`) — Neue Spalten `skipped_folder` (string) und `failed_folder` (string) in `helpdesk_mailboxes`. Bestehende Postfächer nutzen automatisch `processed_folder` als Fallback.
- **Postfach-Formular** (file: `app/views/helpdesk_mailboxes/_form.html.erb`) — Neue Eingabefelder „Zielordner (übersprungen)" und „Zielordner (Fehler)" direkt nach dem bestehenden Zielordner-Feld; beide Felder nutzen die vorhandene Ordner-Datalist mit Autocomplete.
- **Lokalisierung** (files: `config/locales/de.yml`, `config/locales/en.yml`) — Neue Schlüssel: `field_helpdesk_skipped_folder`, `text_helpdesk_skipped_folder_info`, `field_helpdesk_failed_folder`, `text_helpdesk_failed_folder_info`.
- **Model** (file: `app/models/helpdesk_mailbox.rb`) — `safe_attributes` um `skipped_folder` und `failed_folder` ergänzt.

### Added
- **Auto-Reply-Filter** (file: `lib/redmine_expert_helpdesk/mail_processor.rb`) — Neue Methode `auto_reply_filtered?`, die nach dem MIME-Download die Mail-Header auf bekannte Auto-Reply-Kennzeichnungen prüft: `auto-submitted` (RFC 3834, Wert != `no`), `x-auto-response-suppress`, `x-ms-exchange-generated-message-source`, `x-autorespond`, `x-autoreply`, `x-autoresponder`, `precedence: bulk/list/junk`. Erkannte Auto-Replies werden übersprungen und in den Zielordner verschoben (identisches Verhalten wie Blacklist-Treffer). Der Check läuft nach dem MIME-Download, aber vor dem Redmine `MailHandler`.
- **Absender-Whitelist für Auto-Reply-Filter** (file: `lib/redmine_expert_helpdesk/mail_processor.rb`) — Methode `auto_reply_header_whitelist_matches?`: Absender, die in `auto_reply_sender_whitelist` eingetragen sind, werden vom Auto-Reply-Filter ausgenommen. Format: eine E-Mail-Adresse oder Domain pro Zeile (gleiche Syntax wie allow_list/deny_list).
- **Header-Whitelist für Auto-Reply-Filter** (file: `lib/redmine_expert_helpdesk/mail_processor.rb`) — Methode `auto_reply_header_whitelist_matches?`: Bestimmte Header:Wert-Paare heben den Auto-Reply-Filter auf. Format je Zeile: `Header-Name: Wert` oder `Header-Name: *` für beliebigen Wert. Nützlich, wenn ein bekanntes System (z. B. ein CRM) Auto-Reply-ähnliche Header setzt, dessen Mails aber verarbeitet werden sollen.
- **Migration 010** (file: `db/migrate/010_add_auto_reply_filter_to_helpdesk_mailboxes.rb`) — Neue Spalten `auto_reply_filter_enabled` (boolean, default false), `auto_reply_sender_whitelist` (text), `auto_reply_header_whitelist` (text) in `helpdesk_mailboxes`. Bestehende Postfächer bleiben unverändert (Filter standardmäßig deaktiviert).
- **Postfach-Formular** (file: `app/views/helpdesk_mailboxes/_form.html.erb`) — Neues Fieldset „Auto-Reply-Filter" mit Checkbox zur Aktivierung, Absender-Whitelist-Textarea und Header-Whitelist-Textarea, jeweils mit erklärenden Hinweistexten.
- **Lokalisierung** (files: `config/locales/de.yml`, `config/locales/en.yml`) — Neue Schlüssel: `label_helpdesk_auto_reply_filter`, `field_helpdesk_auto_reply_filter_enabled`, `text_helpdesk_auto_reply_filter_info`, `field_helpdesk_auto_reply_sender_whitelist`, `text_helpdesk_auto_reply_sender_whitelist_info`, `field_helpdesk_auto_reply_header_whitelist`, `text_helpdesk_auto_reply_header_whitelist_info`.
- **Model** (file: `app/models/helpdesk_mailbox.rb`) — `safe_attributes` um `auto_reply_filter_enabled`, `auto_reply_sender_whitelist`, `auto_reply_header_whitelist` ergänzt.

## [Unreleased] 2026-06-18 (5)

### Fixed
- **Makros im Betreff wurden nicht ersetzt** (file: `lib/redmine_expert_helpdesk/template_renderer.rb`) — `TemplateRenderer.render` verwendete die Regex `\w+`, die Punkte nicht matcht. Das Default-Template (`Re: [#{{issue.id}}] {{issue.subject}}`) und die Projektkonfiguration nutzen aber Punkt-Notation. Fix: Regex auf `[\w.]+` erweitert; Replacements-Hash um Punkt-Notation (`issue.id`, `issue.subject`, `contact.name`, `contact.email`, `user.name`, `project.name`, `issue.url`) ergänzt. Legacy-Notation (`ticket_id`, `ticket_subject` usw.) bleibt weiterhin unterstützt.
- **Empfänger-Info fehlte im Journal-Eintrag** (file: `app/views/helpdesk/_reply_in_edit.html.erb`) — Nach der Umstellung auf Redmines eigenes Notizfeld wurde `build_recipients_header` entfernt, womit die "✉ An: …"-Zeile im Journal verschwand. Behoben: Die JS-Funktion `hdBuildRecipientHeader()` baut das `<div class="helpdesk-mail-header">…</div>`-HTML serverseitig zusammen und injiziert es in den Notiz-Textarea-Inhalt unmittelbar vor dem Formular-Submit. Die bestehende `moveHelpdeskHeaders()`-Funktion verschiebt das Element dann ans `h4.note-header`-Element.

## [Unreleased] 2026-06-18 (4)

### Changed
- **`_reply_in_edit.html.erb` komplett neu geschrieben** (file: `app/views/helpdesk/_reply_in_edit.html.erb`) — Entfernt doppelten Inhalt (alter Rich-Text-Editor-Ansatz und neuer Note-Content-Ansatz waren beide vorhanden). Jetzt eine saubere einzige Implementierung: Checkbox "Als E-Mail an Kunden senden", bei Aktivierung An/CC/BCC-Felder und optionale Signatur-Vorschau. Kein eigener Rich-Text-Editor mehr — Redmines natives `issue_notes`-Textarea wird als E-Mail-Inhalt verwendet. Stil: blaues Panel (`#edf2fa` / `#c8d8ec`) passend zum Screenshot-Referenzdesign.
- **Controller-Aufräumung** (file: `app/controllers/helpdesk_replies_controller.rb`) — Nicht mehr benötigte private Methoden entfernt: `build_recipients_header`, `html_to_wiki`, `walk_node`, `li_contents`, `process_inline_images`, `save_image_attachment`. Diese wurden bei der Umstellung auf Redmines eigenes Notizfeld als E-Mail-Inhalt überflüssig.

### Added
- **Keine-docker-exec-Regel** (file: `.github/copilot-instructions.md`) — Abschnitt "Container Management" ergänzt: Nie `docker exec` verwenden; Code-/Migrations-Änderungen durch Container-Neubau anwenden. Copilot soll nach Implementierung darauf hinweisen.

## [Unreleased] 2026-06-18 (3)

### Changed
- **`HelpdeskRepliesController#create` komplett umgebaut** (file: `app/controllers/helpdesk_replies_controller.rb`) — Statt eines eigenen HTML-Editors wird jetzt Redmines eigenes Wiki-Notizfeld verwendet. Eingabe: `params[:note_content]` (Wiki-Markup aus `#issue_notes`). Wiki → HTML-Konvertierung via `Redmine::WikiFormatting.formatter.new(text).to_html`. Kein `process_inline_images` mehr. Kein separates Journal-Eintrag mehr im Reply-Controller (das erledigt das normale Formular). Betreff kommt aus Projekteinstellungen mit Makro-Auswertung. Antwort immer als JSON.
- **`_reply_in_edit.html.erb` vereinfacht** (file: `app/views/helpdesk/_reply_in_edit.html.erb`) — Kein eigener Rich-Text-Editor mehr. Nur Checkbox + An/CC/BCC + Signatur-Vorschau. JS liest `#issue_notes`-Wert und sendet ihn per `fetch()` an den Reply-Endpunkt. Checkbox-Standardzustand kommt aus Projekteinstellung `send_reply_by_default`.
- **`hooks.rb` erweitert** (file: `lib/redmine_expert_helpdesk/hooks.rb`) — `view_issues_edit_notes_bottom` übergibt jetzt `footer_text` und `send_by_default` als Locals an das Partial.

### Added
- **Migration 008** (file: `db/migrate/008_create_helpdesk_project_settings.rb`) — Neue Tabelle `helpdesk_project_settings` mit `project_id`, `send_reply_by_default boolean default true`, `reply_subject_template string`.
- **Model `HelpdeskProjectSetting`** (file: `app/models/helpdesk_project_setting.rb`) — `belongs_to :project`, `for_project(project)` gibt vorhandene oder neue (ungespeicherte) Zeile zurück, `effective_subject_template` liefert Vorlage oder Default.
- **Controller `HelpdeskProjectSettingsController#update`** (file: `app/controllers/helpdesk_project_settings_controller.rb`) — Speichert Projekteinstellungen; erreichbar via `PUT /projects/:project_id/helpdesk_project_setting`.
- **Route** (file: `config/routes.rb`) — `resource :helpdesk_project_setting, :only => [:update]` unter `projects/:project_id`.
- **Projekteinstellungen-View** (file: `app/views/projects/settings/_helpdesk.html.erb`) — Fieldset „Antworteinstellungen" am Anfang des Helpdesk-Tabs: Checkbox „Antworten standardmäßig als E-Mail senden" + Betreff-Vorlage-Feld mit Makro-Hinweis.
- **Lokalisierungsschlüssel** (file: `config/locales/de.yml`, `config/locales/en.yml`) — `label_helpdesk_reply_settings`, `label_helpdesk_send_reply_by_default`, `label_helpdesk_reply_subject_template`, `text_helpdesk_subject_template_hint`, `label_helpdesk_mail_footer_preview`.

## [Unreleased] 2026-06-18 (2)

### Changed
- **Antwortformular ins Bearbeitungsformular verschoben** (file: `app/views/helpdesk/_issue_panel.html.erb`, `app/views/helpdesk/_reply_in_edit.html.erb` neu, `lib/redmine_expert_helpdesk/hooks.rb`) — Das bisherige `<details>`-Antwortformular wurde aus dem Kunden-Info-Panel (`_issue_panel.html.erb`) entfernt. Stattdessen erscheint unterhalb der Notizen-Textarea im Standard-Bearbeitungsformular eine Checkbox „Als E-Mail an Kunden senden". Wenn aktiviert, werden An/CC/BCC/Betreff-Felder und der Rich-Text-Editor eingeblendet. Beim Absenden des Formulars wird zunächst per `fetch()` (JSON) die Mail an den Kunden gesendet; erst bei Erfolg wird das normale Issue-Formular (Notiz → Journal) abgeschickt. Bei Fehler erscheint ein `alert()` und das Formular wird nicht abgesendet.
- **Neuer View-Hook `view_issues_edit_notes_bottom`** (file: `lib/redmine_expert_helpdesk/hooks.rb`) — zusätzlich zum bestehenden `view_issues_show_description_bottom`-Hook. Prüft Modul, Berechtigung `send_helpdesk_reply` und Vorhandensein eines Helpdesk-Kontakts; rendert bei Erfolg `helpdesk/_reply_in_edit`.
- **`HelpdeskRepliesController#create` unterstützt JSON** (file: `app/controllers/helpdesk_replies_controller.rb`) — `respond_to` für `html` (Redirect mit Flash) und `json` (JSON-Response `{success: true, message: ...}` bzw. `{success: false, error: ...}` mit HTTP 422). Ermöglicht den `fetch()`-Aufruf aus dem Bearbeitungsformular.

### Added
- **`label_helpdesk_send_as_mail`** (file: `config/locales/de.yml`, `config/locales/en.yml`) — neuer Lokalisierungsschlüssel für die Checkbox-Beschriftung.

## [Unreleased] 2026-06-18

### Added
- **Kunden-Tab im Projekt-Menü** (file: `init.rb`, `config/routes.rb`, `app/controllers/helpdesk_contacts_controller.rb`, `app/views/helpdesk_contacts/index.html.erb`, `app/views/helpdesk_contacts/edit.html.erb`) — neuer Menüpunkt „Kunden" in der Projektnavigation (nach „Tickets"). Zeigt alle Kontakte des Projekts mit Name, E-Mail, Firma, Telefon, Ticket-Anzahl und letztem Ticket. Editierbar (Name, Firma, Telefon, Notizen), löschbar. Auf der Edit-Seite werden die letzten 20 Tickets des Kunden aufgeführt.
- **Berechtigung `manage_helpdesk_contacts`** (file: `init.rb`) — steuert Zugriff auf `HelpdeskContactsController` (index, edit, update, destroy).
- **`phone`-Feld für Kontakte** (file: `app/models/helpdesk_contact.rb`, `db/migrate/007_add_project_to_helpdesk_contacts.rb`) — Telefonnummer je Kontakt.
- **Projekt-Kontext für Kontakte** (file: `app/models/helpdesk_contact.rb`, `lib/redmine_expert_helpdesk/mail_processor.rb`) — `HelpdeskContact` gehört jetzt zu einem Projekt. `find_or_create_for` nimmt `project` als dritten Parameter; `MailProcessor` übergibt `@mailbox.project`. Unterschiedliche Projekte führen separate Kundenlisten mit eigenen Metadaten.
- **Spalte „Kunde" in der Issue-Liste** (file: `lib/redmine_expert_helpdesk/patches/issue_patch.rb`, `lib/redmine_expert_helpdesk/patches/issue_query_patch.rb`) — neue sortierbare Spalte und Textfilter in `IssueQuery`. Suche auf Name und E-Mail-Adresse des Kontakts. Operatoren: `~` (enthält), `!~`, `=`, `!`.
- **Letzter Fehler je Postfach** (file: `app/views/projects/settings/_helpdesk.html.erb`, `lib/redmine_expert_helpdesk/mail_processor.rb`, `db/migrate/006_add_last_error_to_helpdesk_mailboxes.rb`) — Fehlerspalte in der Postfachliste. Graph-Abruffehler und Mail-Verarbeitungsfehler werden in `last_error` / `last_error_at` gespeichert. Nach erfolgreichem Abruf werden beide Felder geleert. Fehlertext wird auf 60 Zeichen gekürzt, vollständige Meldung + Zeitstempel im `title`-Attribut (Hover).
- **Hinweis „Entra-Berechtigungen entfernen" erweitert** (file: `README.md`) — Warnblock enthält jetzt vollständigen PowerShell-Befehl zum Entfernen von `Mail.ReadWrite` und `Mail.Send` aus Entra ID nach EXO-RBAC-Einrichtung, inkl. Verifikationshinweis im Azure-Portal.
- **Empfänger-Header und EML-Link im Journal-Header** (file: `app/views/helpdesk/_issue_panel.html.erb`, `app/controllers/helpdesk_replies_controller.rb`, `lib/redmine_expert_helpdesk/mail_processor.rb`) — `<div class="helpdesk-mail-header">` statt `<p>`; JavaScript verschiebt diese Divs per `insertAdjacentElement('afterend', ...)` direkt nach das `h4.note-header`-Element, sodass sie im Header-Bereich des Journal-Eintrags erscheinen, nicht im Notiztext.

### Changed
- **`HelpdeskContact#find_or_create_for`** — Signatur erweitert um `project`-Parameter (breaking: alle Aufrufer müssen Projekt übergeben). Eindeutigkeit jetzt per `[email, project_id]` statt nur `email`.
- **`MailProcessor#process_all`** — Graph-Listaufruf ist jetzt in eigenen `rescue`-Block gefasst; Netzwerkfehler beim Abruf selbst werden als `last_error` gespeichert und mit frühem `return` abgebrochen. Bei Teilerfolg (einzelne Nachrichten fehlerhaft) wird der letzte Fehler gespeichert, `last_fetched_at` aber trotzdem aktualisiert. Vorher: einziger `update_column(:last_fetched_at)` am Ende, kein Fehler-Tracking.
- **`build_recipients_header`** (file: `app/controllers/helpdesk_replies_controller.rb`) — gibt jetzt `<div>` statt `<p>` zurück, damit das Element als Block-Element korrekt per JS aus dem `.wiki`-Bereich herausgezogen werden kann.
- **EML-Link in `mail_processor.rb`** — ebenfalls `<div class="helpdesk-mail-header">` statt `<p>`.

### Migration
- `006_add_last_error_to_helpdesk_mailboxes.rb` — fügt `last_error (text)` und `last_error_at (datetime)` zur Tabelle `helpdesk_mailboxes` hinzu.
- `007_add_project_to_helpdesk_contacts.rb` — fügt `project_id (integer)` und `phone (string)` zur Tabelle `helpdesk_contacts` hinzu. Bestehende Kontakte erhalten `project_id` aus dem ersten verknüpften Ticket-Projekt. Doppelte Kontakte per `(email, project_id)` werden zusammengeführt. Alter `UNIQUE`-Index auf `email` wird durch zusammengesetzten Index `[email, project_id]` ersetzt.
