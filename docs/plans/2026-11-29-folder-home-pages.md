---
status: implemented
---

# Folder home pages
**Date**: 2026-11-29
**Status**: Implemented 2026-11-29
**Touches**: docs/decisions/2026-11-29-folder-home-pages.md, docs/how-it-works/folder-home.md (new), docs/how-it-works/dom-folder.md, docs/how-it-works/sorter.md, docs/how-it-works/folders-and-search.md, docs/how-it-works/inbox-and-filing.md, docs/how-it-works/mac-app.md, docs/how-it-works/upcoming.md, docs/design/screens.md

Five phases, each its own commit and pull request, built in order: data and rules in `DomCore`; reading and deadline reminders in `DomSorting`; the folder home screens; the letter page; then "Read folder again" across all three. Each phase builds and passes the checks on its own.

## TL;DR
- Built on topic folders as merged (`TopicList`, `payment`, tidy-up); facts steps run before `tidyIfIdle()`.
- Each letter's details get optional `facts`: a kind, the thing it is about, typed fields, up to 3 extra facts.
- Six kinds from one table in `DomCore` (fields, labels, types, tile rows, deadline). Schema stays 1.
- Folder home is computed from letters: current facts in the folder tree, grouped by thing.
- Replacement suggestions are computed in `DomCore` (kind + thing + provider); only the owner's answers are stored.
- A Replace counts once the new letter is out of Inbox; the old letter is never touched.
- Main model call gains `keepTrack`; when it isn't `none`, `factsPending` is saved and a second call asks that kind's fields.
- The facts step resumes from `factsPending` after a crash, an iCloud wait or Ollama going away.
- Deadlines are pure functions; insurances and contracts roll forward yearly, at most 2 years past the stated end.
- Dom Sorter alone keeps deadline reminders in its own list, reconciled every pass; made once, completed once.
- Deadline reminders carry `dom://deadline/<id>` in their notes, so they never collide with a letter's to-do reminder.
- Mac: the folder home fills the right side while no letter is picked. iPhone: on top of the folder screen.
- Letter page: Replace / Keep both question, Facts section, "Replaced by … ›", facts in Edit.
- Read folder again: a separate `readFactsAgain` request old sorters ignore; 3 letters per pass, after everything else.
- Logs: short IDs and steps only; never facts, things, amounts or names.

## Context
The owner wants to open Car or Apartment and see what they have now (plate, insurance, rent, size, cost, next deadline) without opening letters. Brainstorm v2 accepted on 2026-11-29 with all recommendations; decision `docs/decisions/2026-11-29-folder-home-pages.md`; mockups and copy in `.solidvibes/visuals/folder-home-pages.html`.

Today a folder screen lists subfolders and letters; the Mac's right side says "No letter selected" while nothing is picked. Dom Sorter asks Ollama one question per letter (`ReadingRequest`, `ModelAnswer`), makes the to-do reminder and the due-date event once (`Sorter.finish`), and reads a letter again on request (`readAgain`, decision `2026-11-29-read-again-and-new-subfolders.md`).

**Built on topic folders** (merged to `master` in 66c6980; decision `docs/decisions/2026-11-29-topic-folders.md`, plan `docs/plans/2026-11-29-topic-folders.md`). What this plan builds against, as it is on `master`:
- **Details**: `DocumentDetails` already has `payment` (`PaymentMark`: `toPay`, `paid`) and `paymentByOwner`; this plan's fields go beside them (all optional, schema 1).
- **Main call**: `ReadingRequest(topics:folders:labels:today:)` offers `choices` (leaf topics, `<Area>/+ new topic`, `Work/+ new employer`); `ModelAnswer.fieldNames` holds `… "newSubfolder", "payment", "labels"` and `ReadResult` has `payment`. `keepTrack` is one more field and one more `ReadResult` property.
- **Pass order** (`Sorter.sortInbox`): Inbox files, `readAgainAsked()`, then `publish`, then `tidyIfIdle()` (topic guesses, only when nothing waits). This plan adds, after `readAgainAsked()` and before `publish`: pending facts steps, up to 3 `readFactsAgain` letters (Phase 5), then the deadline step. `tidyIfIdle()` also returns while a letter has `factsPending` or `readFactsAgain`, so guesses never hold back facts.
- **Payment mark**: Paid turns off only the letter's to-do reminder (found by `dom://document/<id>`); deadline reminders (`dom://deadline/<id>`) are never touched by it.
- **Folders**: subfolders are topics from `.dom/topics.json` (`TopicList`, `TopicStore`; `Car/Insurance`, `Apartment/Rent`), Work is `Work › <employer> › <topic>`, and old sender folders (`Car/Kestrel`) stay until the owner's tidy-up (`Tidier` → `Filer`) moves letters out. Facts move with a letter, so the tidy-up needs nothing from this plan. A top folder's home groups by thing across its topic subfolders (the VW Golf group gathers `Car/Insurance` and `Car/Repairs & Service`).
- **Screens**: the Tidy up group sits on the Folders screen above Labels (`FoldersView`), and an old folder's own `TidyCard` sits at the top of `FolderDetailView`; on the iPhone the folder home comes after that card. `UndoOffer` already carries filings or a tidy-up (`tidy: TidyResult?`); a replacement answer is added the same way.
- **Fixture**: `DomUITests/Fixture/Dom` has only `Car/Kestrel` (2 tidy-up letters with details) and `.dom/tidy.json` for `TidyUpTests`, beside the older letters. None of this plan's topic folders exist yet; `FixtureLetters` creates them.
## Constraints
- Always-on rules: `AGENTS.md`. Load-bearing here:
  - Documents never leave the devices: the only model call stays Ollama on this Mac.
  - Never delete or overwrite an original; the sorter renames only inside Inbox, at most once; nothing here moves or renames a file.
  - Never pay, sign or reply; only remind. A deadline reminder says when to decide; Dom never cancels anything.
  - Apple's apps keep their data: reminders live in Reminders; details hold only their IDs. Dom touches only its own list ("Dom"; "Dom Test" in the test app).
  - Never log file names, document text, amounts, things, providers or fact values; only short IDs and steps.
  - Factory `layers`: `DomCore` ← `DomSorting` ← `Apps/DomSorter`; `DomCore` ← `Apps/Dom`. Facts, deadlines, replacement matching and the folder home live in `DomCore`, so both apps and the sorter share one truth.
- Topic rules: `.agents/skills/dom-folder/SKILL.md` (details writes: "write details only when a field really changed"; Dom Sorter writes thumbnails). `.agents/skills/opening-documents/SKILL.md` does not apply.
- Decisions that bind this plan: `2026-10-31-details-next-to-the-pdf.md`, `2026-10-31-apple-apps-keep-their-data.md`, `2026-11-01-macbook-does-the-reading.md`, `2026-11-01-prod-and-test-sorter.md`, `2026-11-28-no-to-dos-for-past-dates.md`, `2026-11-29-read-again-and-new-subfolders.md`, `2026-11-29-everything-happens-in-dom.md`, `2026-11-29-design-direction.md`, `2026-11-29-folder-home-pages.md`.
- Craft skills the coder loads: `accessibility` (`~/.claude/plugins/cache/solid-vibes/sv/0.1.12/skills/accessibility/SKILL.md`) and `writing` (`…/skills/writing/SKILL.md`) for Phases 3–5 (tiles, question, lists, every word); `security-basics` for Phase 2 (model output from untrusted letters).
- Packs: `docs/stack.md` lists none. The `sv-pro` `ios-native` pack applies in spirit (XcodeGen, logic in the package with `swift test`, Swift Testing with written-out expected values, `os.Logger` only at decision points, injected clock). Swift tools 6.2, language mode 5, as in the code today; no new targets, entitlements or usage strings (Reminders full access already covers writing and completing).
- **Risk areas (contract `risk`)**: none touched directly. Nearest: Dom Sorter completes (never deletes) reminders in its own list, and Read folder again writes many details files at once. Nothing is sent to another service; no sign-in, payments or secrets.
- **Security Step 1 — who could be hurt, and how (only the owner):**
  1. A letter's text steers the model into odd facts → kinds and units are enums; every field is typed and checked by `FactRules` (dates 1950 to today + 30 years, amounts as in `ModelAnswer`, text cleaned of control characters and capped); a bad field is dropped, never retried forever.
  2. A wrong suggestion hides the real policy → nothing is replaced without the owner's tap; Undo for 8 seconds; the old letter is never moved or deleted.
  3. Dom touches a reminder it didn't make → deadline reminders are found by their recorded ID, then only by the `dom://deadline/<id>` link in the Dom list; completed once, never deleted.
  4. Reminders pile up from old mail → none for a past deadline; roll forward stops 2 years past the stated end; none for the older letter of an unanswered suggestion; none new while its folder is being read again; one per letter.
  5. An older Dom Sorter misreads a new request → Read folder again uses its own key (`readFactsAgain`), which older sorters ignore.
  6. Logs: short IDs and step names only.

## Approach

### Facts on the letter (`DomCore`)
Additive optional fields on `DocumentDetails`, schema 1 (old apps keep unknown keys when they write, `DetailsStore.write`):

| Key | Shape | Written by |
|---|---|---|
| `facts` | `{ "kind": "insurance", "thing": "VW Golf · K-AB 1234", "fields": { "insurer": "Kestrel", "costPerYear": {"minor": 61200, "currency": "EUR"}, "end": "2027-12-31", "noticePeriod": {"count": 1, "unit": "month"} }, "extra": [{"label": "Parking space", "value": "no. 14"}] }` | Dom Sorter; the owner in Edit |
| `factsEdited` | `true` only | the app, in the same write as the owner's changed facts |
| `factsPending` | a kind (`insurance`, …) | Dom Sorter, with the read result; cleared when the facts step ends |
| `replaces` | document ID | the app, on Replace |
| `keepsBoth` | list of document IDs | the app, on Keep both |
| `readFactsAgain` | date | the app, on Read folder again (Phase 5); cleared by Dom Sorter |
| `deadlineReminder` | `{ "deadline": "2027-11-30", "externalID": "…", "completed": true }` (`completed` only when true) | Dom Sorter only |

- `Facts` keeps `fields` as raw `[String: JSONValue]` and reads them through typed accessors from the kind table, so a field a newer Dom adds survives every write, and a value that doesn't read for its type counts as not set (as for any optional field today). `facts` and `deadlineReminder` join `knownNestedKeys`, so unknown sibling keys are kept too. A `facts` object with a kind this Dom doesn't know doesn't decode, counts as not set and is kept as it was (existing `unreadKeys` path). Empty fields are left out.
- One table, `FactKind.fields`, holds each kind's fields in order: key, label, type (`text`, `day`, `amount`, `number`, `period`), whether it shows on the tile, and the kind's provider field, tie-break field and deadline. Kinds and keys:

| Kind (`kind`) | Fields (`fields` keys) | Provider (match) | Tie-break | Deadline |
|---|---|---|---|---|
| Insurance (`insurance`) | `insurer`, `covers`, `policyNumber`, `costPerYear`, `start`, `end`, `noticePeriod` | insurer | covers, policy number | last day to cancel: `end` − notice |
| Contract (`contract`) | `provider`, `what`, `customerNumber`, `costPerMonth`, `start`, `minimumTermUntil`, `noticePeriod` | provider | what, customer number | last day to cancel: `minimumTermUntil` − notice |
| Lease (`lease`) | `landlord`, `address`, `sizeSquareMetres`, `rooms`, `rent`, `extraCosts`, `deposit`, `start`, `noticePeriod` | landlord | address | none |
| Vehicle (`vehicle`) | `makeAndModel`, `plate`, `vin`, `firstRegistration` | plate, else VIN | — | none |
| Check due (`checkDue`) | `what`, `lastDone`, `nextDue` | what | — | `nextDue` |
| Expires (`expires`) | `what`, `expiresOn` | what | — | `expiresOn` |

- `FactPeriod` = `count` (1–36) and `unit` (`day`, `week`, `month`, `year`). `Day.adding(months:)` clamps to the month's end, so 31 Dec − 1 month = 30 Nov.
- `FactRules` cleans and checks one value of a type, a thing (≤ 60 characters) and extra facts (≤ 3; label ≤ 30, value ≤ 60). It is the one boundary check for both the model answer and the owner's edit.

### Deadlines (`DomCore/Deadline.swift`)
- `Deadline.next(for: facts, today:)` → `{ day, title }` or `nil`. Last day to cancel = end (or minimum term) minus the notice period; without a notice period, the end itself. Insurance and Contract roll forward a whole year at a time until the day is today or later, but never past the stated end + 2 years; beyond that, `nil` (a long-ended contract with no newer letter stops reminding). Check due and Expires don't roll: a past one is `nil`. Lease and Vehicle have none.
- Reminder due day = the later of deadline − 28 days and today; none when the deadline is before today.
- Titles (English; names as written on the letter): "Last day to cancel Kestrel car insurance" / "Last day to cancel Stadtwerke Köln electricity"; "Book TÜV" (Check due: "Book " + what); "Passport expires" (Expires: what + " expires"). The reminder title adds the date: "Last day to cancel Kestrel car insurance: 30 Nov 2027". The Coming up row shows the title and the date.

### Replacements (`DomCore/Replacement.swift`)
- Match key: kind + normalised thing + normalised provider (lowercased, letters and digits only). No provider on either side → no match. `covers` / `what` and the number fields only break a tie between several candidates (free text worded differently each year must not stop a renewal matching). The facts prompt lists providers already in use per kind (like things), so the same insurer keeps one spelling.
- `suggestion(for:among:)` always takes the whole library (Inbox included): the newest other letter with the same key, an older document date, not replaced by anyone, not in either letter's `keepsBoth`, and only while the new letter has no `replaces`. Computed live: it appears after a read, an edit or a filing, and disappears once answered.
- `replacedBy(_:among:)`: the letter whose `replaces` is this ID **and that is out of Inbox** (filed, or moved in Finder). A Replace answered in Inbox counts once the new letter is filed, so the old tile never vanishes from Car before the new one arrives. A letter with facts is **current** when nothing replaces it in that sense.
- Why computed, not stored by Dom Sorter: the answer depends only on facts already in the details; computing it keeps the iPhone, the Mac and the sorter in step without another field to keep true, and the Read folder again list falls out of it.

### Folder home (`DomCore/FolderHome.swift`)
`FolderHome(path:, items:, topics: TopicList, folders:, today:)` from `Library.items(under: path)` (Inbox is never under a folder), with the whole library for replacements:
- **Groups**: current letters with facts, grouped by normalised thing (shown with the newest spelling); letters without a thing go under the folder's own name, first. Inside a group, tiles in kind order (Vehicle, Lease, Insurance, Contract, Check due, Expires), then newest first. A group whose letters all sit in one subfolder below `path` that is **not** a topic on the list (an employer under Work, an old sender folder, a folder made in Finder) carries that subfolder's path as a muted line ("Work › Norvik GmbH"); topic subfolders (`Car › Insurance`) get no line, since the thing already says what it is.
- **Tile**: header (kind label, e.g. "Car insurance" from covers, else "Insurance"; and the provider or what), up to 3 rows from the table plus a derived "Cancel by" / "Next due" / "Expires" row, extra facts as one small line ("Also: Parking space no. 14"), and the source ("From Kestrel · Insurance policy, Nov 2026 · replaces 2025").
- **Coming up**: each current letter's next deadline, soonest first.
- **To check**: every unanswered suggestion whose new letter is in the tree.
- **Reading again** (Phase 5): how many letters in the tree still carry `readFactsAgain`.

### Deadline reminders (Dom Sorter, `DomSorting/DeadlineReminders.swift`)
Dom Sorter is the only writer, as it is for a letter's first reminder today (`2026-11-01-macbook-does-the-reading.md`): one place decides, it works for edits and answers made on the iPhone, and it rolls deadlines forward without the apps open. At the end of every pass (about once a minute, and at once when the Mac app nudges it), for each letter with facts:
1. `deadlineReminder.completed` → nothing, ever again (an untick by the owner stays).
2. Replaced (by a letter out of Inbox) → complete the recorded reminder and record `completed`; never make one.
3. A recorded open reminder and `Deadline.next` is `nil` (the owner removed the date, or roll forward ended) → complete it and record `completed`. Never deleted.
4. The older letter of an unanswered suggestion, or a letter whose top folder has `readFactsAgain` requests waiting → make or move nothing yet (completions above still run).
5. `Deadline.next` is `nil` → nothing.
6. `deadlineReminder.deadline` equals the deadline → nothing (made once, even after a restart or after the owner removed it in Reminders).
7. A recorded deadline that has passed (rolled forward) or none recorded → make a new reminder and record it (`completed` cleared).
8. A recorded deadline still ahead but different (the owner edited the facts) → update that reminder's title and due day (found by ID, else by link; made again if gone).
- Reminders: in the Dom list, title as above, due on the reminder due day, alert at 09:00 that same day (`DeadlineItem.alarmDate`, not the to-do's day before), notes `<file name>\ndom://deadline/<id>`, `url` `dom://document/<id>` (opens the letter from Reminders and Upcoming). No calendar event.
- `ToDoWriter` gains `saveDeadlineReminder`, `updateDeadlineReminder`, `completeDeadlineReminder`. `ToDoItem.find` takes a notes matcher, so the to-do path passes `DomLink.notes(_:contain:)` (matches only `dom://document/`) and the deadline path `DomLink.deadlineNotes(_:contain:)`; `isOwnDeadline` guards updates and completes. Access off → nothing recorded; tried on the next pass.
- Upcoming: a Dom-list reminder whose notes carry `dom://deadline/` (`ReminderItem.isDeadline`) shows as a Dom to-do (blue dot, Open letter) but doesn't hide the letter's due-date event (`UpcomingFeed`, `UpcomingDays` dedupe).

### Reading facts (Dom Sorter)
- Main call: `ReadingRequest` adds `keepTrack` (enum `insurance`, `contract`, `lease`, `vehicle`, `checkDue`, `expires`, `none`) with one prompt line naming what each is and "payslips, bills, bank statements and tax letters are none". A value outside the enum reads as `none` (no retry).
- When `keepTrack` isn't `none`, the same write that saves the read result sets `factsPending = <kind>`. Nothing pending means nothing to do, so letters read before this change never get the extra call.
- **Facts step**, for any known letter with `factsPending` (wherever it is, filed or not), each pass after Inbox's new letters: `FactsRequest(kind:, thingsInUse:, providersInUse:, today:)` with that kind's fields only (dates YYYY-MM-DD, "the first day of the month when only a month is given"; money as value and currency; notice as count and unit), `thing` ("what this is about: a car as 'make model · plate', a home by its street address, or null; reuse one of these when it is the same: …", up to 40), the provider ("reuse one of these when it is the same: …", up to 40 for that kind), `extra` (up to 3). `FactsAnswer.validate` uses `FactRules`; a bad field is dropped; an answer that isn't JSON or misses `fields` is asked once more. Success, a second failure or a timeout all clear `factsPending` (no facts: log short ID, "facts: none"); Ollama unreachable keeps it for a later pass. The letter is never marked "needs a look" for this. A new letter runs it right after `finish` in the same pass; a crash, `WaitingForICloud` or a Blocked Ollama in between just leaves `factsPending` for the next pass.
- A full Read again → main call; `factsPending` set when `keepTrack` isn't `none`, then the facts step. It also clears a waiting `readFactsAgain`.
- Facts are written only after reading the details again just before the write, and never when `factsEdited` is set (any read: new, full, facts-only), so the owner's fixes always win, including over an iCloud field merge. A read never removes facts; only Edit does.
- **Facts-only read again** (Phase 5, `readFactsAgain`): uses the kept text (else reads the PDF), asks a kind-only question (`FactsRequest.kindOnly`), then the facts step. Writes only `facts` and clears `readFactsAgain`. Never renames, moves, re-tags, makes a thumbnail, sets `rereadAt` (that would offer "Move to …") or `readAgainFailed`, or touches to-dos, reminders or events. A letter with `factsEdited` is skipped (request cleared). A failure just clears the request (log only). At most 3 per pass, after Inbox, full Read again requests and pending facts steps, oldest document first, so new scans and a single Read again never wait behind a whole folder. Not part of `ReadAgainStatus` or the heartbeat's `queue`, so letter cards say nothing.

### Screens (`Apps/Dom`)
- **Folder home** (`FolderHomeView`, shared): title (Mac) and "What you have now, from 3 letters" muted; To check list (each row "Kestrel · Insurance policy, 12 Nov 2026" over "Replaces 10 Nov 2025?", with **Replace** and **Keep both**); groups with their heading and tiles (Mac: two columns, one column at accessibility text sizes; iPhone: one column); Coming up (Surface group, "Coming up" with count, rows title + date, tap opens the letter); **Read folder again** (Phase 5). Tap a tile → the letter.
- **Empty** (no current facts and nothing to check): "Nothing to keep track of yet" / "Insurance cards, contracts and check-ups you file here show up on this page." On the iPhone as a compact Surface card above the letters, only when the folder has letters (an empty folder keeps "Nothing in … yet").
- **Mac**: the right side shows the folder home for the folder in the middle column (last `.folder` in `listPath`, else the sidebar's folder) while `selection` is `nil`; labels, To put away, Inbox, Search keep "No letter selected". Picking a letter replaces it; deselecting brings it back.
- **iPhone**: `FolderDetailView` shows the home as the first section, above subfolders.
- **Answers**: Replace and Keep both (folder home and letter page) show "Replaced" / "Kept both" with Undo for 8 seconds. `UndoOffer` gets an optional replacement answer beside its `tidy`, so `UndoToast` and the undo in `AppModel` handle it.
- **Letter page** (Phase 4): under the summary card, the **replace question** while a suggestion is open ("Replaces your 2025 Kestrel car insurance?" / "Car will show this one. The old letter stays where it is." / **Replace**, **Keep both**), in Inbox and after filing; in Inbox, "Car will show this one once you file it." A **Facts** section after Details: the kind as heading, the thing, every set field, extra facts small, and "Replaces Kestrel · Insurance policy, 10 Nov 2025 ›" or "Replaced by Kestrel · Insurance policy, 12 Nov 2026 ›" (opens that letter). No facts: no section.
- **Edit** (Phase 4): a Facts group after the existing fields: Kind (None plus the six), Thing, the kind's fields (text fields; date pickers with a clear button; amount like today's Amount field; number; notice as count + unit), Extra facts (up to 3 label/value rows, Add and remove). Changing the kind keeps fields whose key exists in the new kind. Saving changed facts sets `factsEdited` in the same write. A Replaces row with Remove, so a wrong Replace can be undone later.
- Copy follows the `writing` skill; every tile is one VoiceOver element ("Car insurance, Kestrel. Per year €612.00. Runs until 31 Dec 2027. Cancel by 30 Nov 2027. From Kestrel insurance policy, November 2026."), hint "Opens the letter."; buttons 44 pt; numbers and dates tabular.

### Alternatives ruled out
- A per-folder summary file (owner's decision 1).
- Dom Sorter storing suggestions: a second field to keep true; the apps compute the same answer from facts.
- The app writing deadline reminders: two writers (iPhone and Mac) could make two; rolling forward would need the app open.
- All six kinds' fields in the main call: a much longer schema for every payslip; a small model gets less reliable.
- `readAgain` plus a "facts only" flag: an older Dom Sorter would take it for a full read again (re-tag, new labels, "Move to …") on a whole folder.
- A calendar event for each deadline: the owner asked for reminders only.

## Files

### Phase 1 — Data and rules (`DomCore`, no EventKit)
- `Packages/DomCore/Sources/DomCore/DocumentDetails.swift` — the seven fields; `knownNestedKeys` for `facts` and `deadlineReminder`.
- `Packages/DomCore/Sources/DomCore/Facts.swift` — new: `FactKind`, field table, `Facts`, `FactPeriod`, `ExtraFact`, typed accessors.
- `Packages/DomCore/Sources/DomCore/FactRules.swift` — new: value, thing and extra checks shared by sorter and editor.
- `Packages/DomCore/Sources/DomCore/Day.swift` — `adding(months:)`, clamped.
- `Packages/DomCore/Sources/DomCore/Deadline.swift` — new: deadline, roll forward with the 2-year cap, reminder due day, titles.
- `Packages/DomCore/Sources/DomCore/Replacement.swift` — new: key, tie-break, suggestion, replaced-by (out of Inbox), current.
- `Packages/DomCore/Sources/DomCore/FolderHome.swift` — new: groups, tiles, coming up, to check.
- `Packages/DomCore/Sources/DomCore/DetailsEditor.swift` — `DetailsEdit.facts`, `factsEdited`, `answerReplacement`, `undoReplacementAnswer`, `removeReplaces`.
- Tests (`Packages/DomCore/Tests/DomCoreTests/`): `FactsTests.swift`, `FactRulesTests.swift`, `DeadlineTests.swift`, `ReplacementTests.swift`, `FolderHomeTests.swift`, `DayTests.swift` (new); `DetailsStoreTests.swift`, `DetailsEditorTests.swift`.
- `docs/how-it-works/dom-folder.md` — Planned lines stay true to the end state.

### Phase 2 — Reading facts and deadline reminders (`DomSorting`, plus the EventKit and Upcoming bits)
- `Packages/DomCore/Sources/DomSorting/ReadingRequest.swift` — `keepTrack` in `schema` and `systemPrompt` (beside `payment`).
- `Packages/DomCore/Sources/DomSorting/ModelAnswer.swift` — `keepTrack` (unknown → none); `ReadResult.keepTrack`; `fieldNames` gains `keepTrack`.
- `Packages/DomCore/Sources/DomSorting/FactsRequest.swift` — new: per-kind prompt and schema, things and providers in use, retry message.
- `Packages/DomCore/Sources/DomSorting/FactsAnswer.swift` — new: validation through `FactRules`.
- `Packages/DomCore/Sources/DomSorting/DeadlineReminders.swift` — new: the reconcile rules above.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — `factsPending` with the read result; the facts step each pass and after `finish`; full Read again; deadline step after `readAgainAsked()`, before `publish`; `tidyIfIdle()` returns while facts work waits; `ToDoWriting` gains the deadline methods.
- `Packages/DomCore/Sources/DomCore/DomLink.swift` — `deadlineURL(for:)`, `deadlineNotes(_:contain:)`.
- `Packages/DomCore/Sources/DomCore/ToDoWriter.swift` — `DeadlineItem` (same-day alarm), `ToDoItem.find` with a notes matcher, `isOwnDeadline`, save / update / complete a deadline reminder.
- `Packages/DomCore/Sources/DomCore/Upcoming/CalendarSource.swift` — `ReminderItem.isDeadline`.
- `Packages/DomCore/Sources/DomCore/Upcoming/UpcomingFeed.swift`, `UpcomingDays.swift` — deadline reminders don't hide a letter's event.
- Tests: `DomSortingTests/FactsRequestTests.swift`, `FactsAnswerTests.swift`, `DeadlineRemindersTests.swift` (new); `ReadingRequestTests.swift`, `ModelAnswerTests.swift`, `SorterTests.swift`, `ReadAgainTests.swift`, `OllamaLiveTests.swift`; `DomCoreTests/DomLinkTests.swift`, `ToDoWriterTests.swift`, `UpcomingFeedTests.swift`, `UpcomingDaysTests.swift`.
- `docs/how-it-works/sorter.md`, `upcoming.md` — Planned lines stay true.

### Phase 3 — Folder home (`Apps/Dom`)
- `Apps/Dom/Folders/FolderHomeView.swift` — new: home, empty state, groups, Coming up.
- `Apps/Dom/Folders/FactTile.swift` — new: one tile, one VoiceOver element.
- `Apps/Dom/Folders/ReplacementsToCheck.swift` — new: the To check list with Replace / Keep both.
- `Apps/Dom/Folders/FolderDetailView.swift` — home on the iPhone, after an old folder's `TidyCard`, above subfolders.
- `Apps/Dom/Mac/MacRootView.swift` — folder home in the detail column while nothing is selected.
- `Apps/Dom/AppModel.swift` — `answerReplacement`, `UndoOffer` replacement answer, undo, Mac nudge (`sortSoon`) after an answer.
- `Apps/Dom/Root/RootTabView.swift` — `UndoToast` for both kinds.
- `Apps/Dom/Theme/DomTheme.swift` — `DomFormat.period`, `DomFormat.number`, `DomFormat.month`.
- `Packages/DomCore/Tests/DomSortingTests/FixtureLetters.swift` — new, skipped unless `DOM_MAKE_FIXTURE_LETTERS=1`: writes the made-up PDFs, their details and thumbnails into `DomUITests/Fixture/Dom/` (generated files, not hand-written).
- `DomUITests/FolderHomeTests.swift` — new; `DomUITests/AccessibilityAuditTests.swift` — audit the folder home.
- `docs/how-it-works/folder-home.md`, `folders-and-search.md`, `mac-app.md`, `docs/design/screens.md`, `CHANGELOG.md` — Built for the folder home.

### Phase 4 — Letter page (`Apps/Dom`)
- `Apps/Dom/Document/ReplacementPrompt.swift` — new: the question on the letter.
- `Apps/Dom/Document/FactsSection.swift` — new: facts, Replaces / Replaced by.
- `Apps/Dom/Document/FactsEditor.swift` — new: the Facts group in Edit.
- `Apps/Dom/Document/DocumentView.swift` — adds the question, the section and the editor.
- `DomUITests/FolderHomeTests.swift` — question, Facts, Edit cases; `DomUITests/AccessibilityAuditTests.swift` — the letter with the question.
- `docs/how-it-works/inbox-and-filing.md`, `docs/design/screens.md`, `CHANGELOG.md` — Built.

### Phase 5 — Read folder again (all three)
- `Packages/DomCore/Sources/DomCore/DetailsEditor.swift` — `requestFactsReadAgain(for: [DocumentID])` (sets `readFactsAgain`; skips letters with a full `readAgain` waiting).
- `Packages/DomCore/Sources/DomCore/FolderHome.swift` — reading-again count.
- `Packages/DomCore/Sources/DomSorting/FactsRequest.swift` — `kindOnly` question.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — facts-only step, 3 per pass, after pending facts steps and before the deadline step and `tidyIfIdle()`.
- `Apps/Dom/Folders/FolderHomeView.swift` — Read folder again button, confirmation, progress line.
- `Apps/Dom/Folders/FolderDetailView.swift` — the same in the iPhone toolbar's ⋯ menu.
- `Apps/Dom/AppModel.swift` — `readFolderAgain(_:)`, Mac nudge.
- Tests: `DetailsEditorTests.swift`, `FolderHomeTests.swift`, `ReadAgainTests.swift`, `DeadlineRemindersTests.swift`; `DomUITests/FolderHomeTests.swift`.
- `docs/how-it-works/folder-home.md`, `sorter.md`, `CHANGELOG.md` — Built.

## Steps

### Phase 1 — Data and rules
- [x] 1. `DocumentDetails` fields, `Facts` with the kind table, `FactPeriod`, `ExtraFact`, `knownNestedKeys`. Tests in `DetailsStoreTests` (round trip; old files decode; unknown kind kept as it was; unknown field inside `fields` kept; unknown key beside `fields` kept; conflict merge of `facts`) and `FactsTests` (accessors; a value of the wrong type reads as not set).
- [x] 2. `FactRules` and `Day.adding(months:)`. Tests `FactRulesTests` (control characters, caps, dates out of range, negative or huge amounts, bad currency, period 0 or 37, fourth extra fact dropped) and `DayTests` (31 Jan + 1 month = 28 Feb; 29 Feb − 12 months; 31 Dec − 1 month = 30 Nov).
- [x] 3. `Deadline`. Tests `DeadlineTests` (end − 3 months; no notice → end; rolled forward one and two years; three years past the end → nil; check due and expires past → nil; lease and vehicle → nil; reminder due = deadline − 28 or today; titles).
- [x] 4. `Replacement` and `FolderHome`. Tests `ReplacementTests` (same key newest older; differently worded `covers` still matches; tie-break picks the same `covers`; provider missing → none; keepsBoth either way; already replaced; letter with `replaces` gets none; chain 2023 ← 2024 ← 2025; a replacing letter still in Inbox doesn't replace yet) and `FolderHomeTests` (top folder includes subfolders; subfolder only its own; groups span topic subfolders; subfolder line only for a non-topic subfolder; replaced letters left out; old tile stays while the new letter is in Inbox; grouping by normalised thing; no thing under the folder name; subfolder line; tile rows per kind; coming up order; to check list).
- [x] 5. `DetailsEditor` (facts in `DetailsEdit`, `factsEdited` only when facts changed and in the same write, `answerReplacement`, undo, `removeReplaces`). Tests `DetailsEditorTests`.
- [x] 6. Docs: `dom-folder.md` Planned lines checked against the code.

### Phase 2 — Reading facts and deadline reminders
- [x] 1. `ReadingRequest.keepTrack` and `ModelAnswer`. Tests: schema has the enum; unknown value → none, no retry; an answer without the field retries as a missing field.
- [x] 2. `FactsRequest` and `FactsAnswer`. Tests: one kind's fields only; things and providers in use capped at 40; each bad field dropped; not JSON → retry once; prompt says the text is data, not instructions.
- [x] 3. `Sorter`: `factsPending` saved with the read result; facts step after `finish` and each pass for any letter with `factsPending`; full Read again; `factsEdited` never overwritten; never removes facts. Tests in `SorterTests` (a payslip makes exactly one model call; stop between `finish` and the facts call (new `Sorter`) → the next pass asks; Ollama Blocked keeps `factsPending`; a filed letter with `factsPending` gets its facts) and `ReadAgainTests` (full read clears `readFactsAgain`; `factsEdited` facts stay).
- [x] 4. `DomLink` deadline link; `ToDoWriter` deadline methods with the matcher and same-day alarm; Upcoming dedupe. Tests `DomLinkTests` (a deadline note never matches `notes(_:contain:)`), `ToDoWriterTests` (find by ID, then by deadline link only; alarm 09:00 on the due day), `UpcomingFeedTests`, `UpcomingDaysTests`.
- [x] 5. `DeadlineReminders` at the end of every pass, with a fake `ToDoWriting`. Tests `DeadlineRemindersTests`: one reminder, a second pass makes none, a restart (new `Sorter`) makes none; past deadline → none; rolled forward → a new one; past the 2-year cap → open one completed; edited deadline → updated; deadline removed in Edit → completed; replaced (new letter filed) → completed once, a second pass makes no `ToDoWriting` call; replaced while the new letter is in Inbox → nothing yet; older side of an open suggestion → none; access off → nothing recorded, made on the next pass with access.
- [x] 6. `OllamaLiveTests` on a made-up car insurance policy (facts with insurer, end, notice) and a made-up payslip (`keepTrack` none). Docs `sorter.md`, `upcoming.md`.
- [ ] 7. Export only the test sorter (`scripts/export-sorter.sh test`). The prod sorter waits for the Phase 4 apps.

### Phase 3 — Folder home
- [x] 1. `AppModel` (answers, `UndoOffer` replacement answer, undo, nudge), `UndoToast`; `DomFormat` additions.
- [x] 2. `FactTile`, `ReplacementsToCheck`, `FolderHomeView` with its empty state; iPhone section in `FolderDetailView`; Mac detail in `MacRootView`.
- [x] 3. Fixture letters with `FixtureLetters`; `FolderHomeTests`; accessibility audit. Check each state by eye in the simulator and on the Mac (Dom Test), light and dark, largest text.
- [x] 4. Docs to Built for the folder home; `screens.md`; `CHANGELOG.md`.

### Phase 4 — Letter page
- [x] 1. `ReplacementPrompt`, `FactsSection`, `FactsEditor`, wired in `DocumentView`.
- [x] 2. UI tests and audit; by eye as in Phase 3.
- [x] 3. Docs to Built (`inbox-and-filing.md`, `screens.md`); `CHANGELOG.md`.
- [ ] 4. Owner installs the apps on the iPhone and Mac, then the prod sorter (`scripts/export-sorter.sh prod`).

### Phase 5 — Read folder again
- [x] 1. `DetailsEditor.requestFactsReadAgain`, `FolderHome` reading count. Tests.
- [x] 2. `Sorter` facts-only step. Tests in `ReadAgainTests`: name, folder, labels, to-do, reminder and event IDs, `rereadAt`, `readAgainFailed`, tags and thumbnail unchanged; `factsEdited` skipped; failure clears the request only; oldest document first; at most 3 per pass and only after Inbox, full requests and pending facts steps; `ReadAgainStatus` and the heartbeat queue unaffected. `DeadlineRemindersTests`: no new reminder in a top folder while requests wait there.
- [x] 3. Button, confirmation ("Read 14 letters again?" / "Dom Sorter on your MacBook reads each letter in Car again for facts and adds reminders for deadlines it finds. Names, folders and to-dos stay as they are." / **Read 14 Letters Again**, Cancel), progress line ("Reading Car again: 9 letters left." or the reader-away line). UI test on the fixture.
- [ ] 4. Docs to Built; export the test sorter and try it on `~/Documents/Dom Test`; then the owner installs the apps and the prod sorter (older sorters ignore `readFactsAgain`, so the order is safe either way).

## Decisions
1. **mine** — Every folder (top and sub) gets a home page; Mac: right side while no letter is picked; iPhone: top of the folder. A top folder includes its subfolders; a subfolder only its own tree.
2. **mine** — Facts live on each letter's details file, never a per-folder file; the home page is computed; moving a letter moves its facts; no facts without a letter.
3. **mine** — Six kinds with fixed fields (Insurance, Contract, Lease, Vehicle, Check due, Expires), extendable later; any kind in any folder; up to 3 extra facts per letter, shown small; payslips, bills, statements get no kind; money as cents + currency.
4. **mine** — Each fact set names its thing (a car by plate, a home by address); the home groups by thing; no thing → under the folder's name; the owner fixes kind, thing and fields in Edit.
5. **mine** — Replacement: suggested, confirmed on the new letter (also in Inbox) with Replace / Keep both; new letter gets `replaces`; old shows "Replaced by … ›"; home shows only letters nothing replaces; old letter never deleted or moved.
6. **mine** — Deadline reminders in the Dom list ("Dom Test" in the test app), 4 weeks before, due that day; cancel-by = end or minimum term − notice; next due; expires on; none for a passed deadline; self-renewing rolls forward a year until a new letter; on Replace the old letter's open deadline reminders are completed, never deleted; Coming up shows these deadlines.
7. **mine** — Read folder again on a folder home: re-reads every letter in the tree, oldest first, only for facts and replacements; names, folders, to-dos and existing reminders/events untouched; replacements among old letters come as a list to confirm.
8. **mine** — Reading in Dom Sorter with local Ollama; an extra question only for letters that look like a policy, contract, lease, vehicle paper, check-up or expiry; nothing sent elsewhere; logs only short IDs.
9. **mine** — Empty home copy: "Nothing to keep track of yet" / "Insurance cards, contracts and check-ups you file here show up on this page."
10. **mine** — Out of scope: money and balances, a cross-folder overview, facts without a letter.
11. **agent's (hard to undo)** — Storage shape: one `facts` object per letter (`kind`, `thing`, `fields` keyed by the table's names, `extra`), plus `replaces`, `keepsBoth`, `factsEdited`, `factsPending`, `readFactsAgain`, `deadlineReminder` (with `completed`). Schema stays 1 (additive; old apps keep unknown keys). Several fact sets per letter would mean reading a second shape later.
12. **agent's (hard to undo)** — Field keys and kind names in the files are English camelCase (`costPerYear`, `minimumTermUntil`, `checkDue`); renaming one later means reading both names.
13. **agent's (hard to undo)** — Deadline reminders are found by `dom://deadline/<id>` in their notes (with `url` the document link); a letter's to-do lookup keeps matching only `dom://document/<id>`. Changing the link later orphans the reminders already made.
14. **agent's (hard to undo)** — Read folder again is its own key, `readFactsAgain`, not `readAgain` with a flag, so older Dom Sorters ignore it instead of re-reading a whole folder fully.
15. **agent's** — Replacement suggestions are computed in `DomCore` from facts (kind + thing + provider; covers/what only as tie-break), not stored; only the owner's answers are stored. A Replace counts once the new letter is out of Inbox.
16. **agent's** — Dom Sorter alone creates, updates and completes deadline reminders, reconciled at the end of every pass; the apps never write them. One per letter, recorded in `deadlineReminder`, made once per deadline day, completed once (`completed`), never deleted.
17. **agent's** — No new deadline reminder for the older letter of an unanswered suggestion, nor in a top folder while Read folder again requests wait there.
18. **agent's** — Reminder due = the later of deadline − 28 days and today; alert 09:00 that day; no calendar event.
19. **agent's** — The main call gains one `keepTrack` field and saves `factsPending`; the facts call runs only then, after the letter is named, and resumes on a later pass if interrupted.
20. **agent's** — A read never removes facts and never writes them over `factsEdited`; only Edit does.
21. **agent's** — Facts-only reads don't set `rereadAt` or `readAgainFailed`, aren't shown on letter cards, and run 3 per pass after everything else.
22. **agent's** — Replace or Keep both shows Undo for 8 seconds; a later fix is the Replaces row's Remove in Edit. A reminder already completed stays completed.
23. **agent's** — Tiles show up to 3 key rows plus the deadline and the source; every field shows on the letter's Facts section.
24. **agent's** — The Mac folder home follows the folder in the middle column; label, To put away, Inbox and Search keep "No letter selected".
25. **agent's** — Read folder again asks once, with the letter count, since it keeps the MacBook busy.
26. **agent's (default for the owner to check)** — Roll forward stops 2 years past the stated end, so years-old letters don't remind about long-ended contracts.
27. **agent's** — Prod sorter installs after the Phase 4 apps.

## Verification
Per phase, the contract `checks` pass: fast (`solidvibes lint . && swift test --package-path Packages/DomCore`), then full (the `xcodegen`, `DomSorter`, `DomSorterTest`, `Dom` and `DomTest` builds for iOS Simulator and macOS, and `xcodebuild test -project Dom.xcodeproj -scheme DomTest -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' -collect-test-diagnostics never`). Then:
1. **Phase 1**: the unit tests in its steps.
2. **Phase 2**: unit tests; `DOM_TEST_MODEL=<installed model> swift test --package-path Packages/DomCore --filter OllamaLiveTests` with Ollama running. Then the contract's `run` (Dom Sorter Test only, `~/Documents/Dom Test`, "Dom Test" list) with a few made-up letters: the policy gets facts and one reminder in "Dom Test" due 4 weeks before its last day to cancel; the payslip none (log shows one model call); quit Dom Sorter Test while a policy is being read for facts, reopen → its facts arrive; quit and reopen → no second reminder; a listing of the Dom Test folder before and after shows only the Inbox renames and `.dom/` changes.
3. **Phases 3 and 4**: fixture (made-up, made by `FixtureLetters`, creating the topic folders `Car/Insurance`, `Car/Repairs & Service`, `Car/Purchase & Leasing`, `Apartment/Rent`, `Apartment/Insurance`; `TidyUpTests`' `Car/Kestrel` letters and `tidy.json` stay as they are). Dates of letters are ordinary; every deadline is in 2035 or later, so the tests don't age: Kestrel car insurance of 10 Nov 2025 (thing "VW Golf · K-AB 1234", end 31 Dec 2035, notice 1 month) and of 12 Nov 2026 (end 31 Dec 2036), no answer yet; TÜV Süd report in `Car/Repairs & Service` (Check due, next due 1 Mar 2036); KBA registration in `Car/Purchase & Leasing` (Vehicle); the two Kestrel policies in `Car/Insurance`; a lease in `Apartment/Rent` (Lindenstr. 12, 72 m², rent, deposit, 3 months notice) and a Heimschutz home insurance in `Apartment/Insurance` (thing "Seeweg 3", end 31 Aug 2036). The existing HKV letter and topic folders' `Car/Kestrel` tidy-up letters stay without facts; `Work/Norvik GmbH` payslips stay without facts for the empty home. Inbox counts unchanged. `FolderHomeTests`: Car home shows the VW Golf group with Vehicle, both insurances and Inspection; To check with the Kestrel pair; Coming up "Book TÜV"; Replace → Undo shows; afterwards the 2025 tile is gone and (Phase 4) its letter says "Replaced by …"; Keep both on a fresh copy keeps both and clears To check; Apartment shows the Lindenstr. 12 and Seeweg 3 groups (no subfolder line, both are topics); the `Apartment/Insurance` home shows only Seeweg 3; the VW Golf group on Car gathers letters from three topic folders; Norvik GmbH shows "Nothing to keep track of yet"; (Phase 4) the question on the 2026 letter, and Edit a fact on the TÜV letter → the tile follows. Accessibility audits pass. By eye: light, dark, largest text, iPhone and Mac (Dom Test).
4. **Phase 5**: unit tests; UI test: Read folder again on Car writes `readFactsAgain` to every letter with details under Car (HKV and the `Car/Kestrel` letters included; count taken from the fixture, not a fixed number) and to none in Inbox or other folders. Dom Sorter Test on `~/Documents/Dom Test` re-reads a made-up folder oldest first, 3 per pass, while a new scan dropped meanwhile is read first and no tidy guess runs until the batch is done: names, folders, tags, to-do reminders and events unchanged (listing and "Dom Test" list compared before and after), facts filled.
5. **Owner only**: install the new Dom on the iPhone and Mac, then the prod Dom Sorter; open Car on real letters; check one reminder in Reminders › Dom; run Read folder again on one folder and answer its replacements.

## Deviations
- Phase 1: `FolderHome(path:items:topics:today:)` takes no `folders`: the subfolder line asks `TopicList.topics(in:)` whether the one child folder is a topic, so the folder list on disk isn't needed.
- Phase 2: `saveDeadlineReminder` finds a reminder made already by its deadline link **and** its title (which carries the date), not by the link alone, so a rolled-forward deadline gets a new reminder instead of reusing last year's; update and complete find by recorded ID, else the open reminder with the link.
- Phase 2: the facts step writes facts only when the answer has a thing, a field or an extra fact; an empty answer counts as none. It skips the model call when `factsEdited` is already set.
- Phase 2: the older-letter and Read-folder-again hold-backs are worked out once per pass (`DeadlineReminders.heldBack`), and the Read folder again hold-back is in already (Phase 5 only adds the requests).
- Phase 2: `FileReadinessTests.changingFileWaits` looks for 2 s instead of 0.3 s: with the new tests the parallel run kept its writer from starting in time (it failed on every full run, never alone).
- Phases 1–2: the compile checks ran with `CODE_SIGNING_ALLOWED=NO`, since the worktree has no `Config/Local.xcconfig` (the team); the signed builds run in the final verify.
- Phase 2: step 7 (export the test sorter) is left for the final verify / owner: it notarises and installs, outside this worktree.

- Phase 3: `FolderHomeRows` (iPhone, rows in the folder screen's list) and `FolderHomeView` (Mac, a scroll view with two columns) share `FactTile`, `ReplacementsToCheck`, `ComingUpCard` and `FactGroupHeading`; the Mac's middle-column `FolderDetailView` shows no home. The Mac home with nothing to show is a centred empty state for any folder, empty or not.
- Phase 3: `Replace` is the ink main button and `Keep both` a secondary button of the same size (`SecondaryButtonStyle(isMain:)`); `DocumentDetails.letterDay` became public for the To check words.
- Phase 3: the folder home docs stay `Planned` and the screens file keeps its "planned" wording until the final flip; the CHANGELOG line is in. The "by eye" checks in step 3 (simulator, Mac, light and dark, largest text) and the UI test run are left for the final verify, as asked.

- Phase 4: `ReplacementButtons` (Replace and Keep both with the answer) is shared by To check and the question on the letter. The question sits in its own Surface section under the summary card and labels; Facts follows Details, and in Edit the Facts group follows To do.
- Phase 4: an edit whose facts clean back to the stored ones no longer sets `factsEdited` (an added, still empty extra fact must not stop Dom Sorter reading the letter); `DetailsEditor` change with a test.
- Phase 4: the Replaces row's Remove in Edit saves at once (as a label's ✕ does), not with Done, because `replaces` is not part of `DetailsEdit`; Dom Sorter gets a nudge on the Mac.
- Phase 4: a day field in the Facts editor reads "Add runs until" (the field's label lowercased, as for every date field in Edit).
- Phase 4: docs stay `Planned` and step 2's by-eye checks and UI test run are left for the final verify, as in Phase 3; step 4 is the owner's.

- Phase 5: `FolderHome` carries `lettersToReadAgain` (every letter in the tree with details, none still being read or with a full Read again waiting) and `readingAgain`; the confirmation's count and `AppModel.readFolderAgain(_:)` both use that list, and `requestFactsReadAgain` checks the full Read again again at the write.
- Phase 5: the kind-only question (`FactsRequest.KindOnly`) asks only `keepTrack`, with the main call's own line (`ReadingRequest.keepTrackLine`); a value outside the list reads as none, an answer that isn't JSON or has no `keepTrack` is asked once more. The facts question after it is the facts step's own (`askFacts`, shared with pending facts).
- Phase 5: a facts-only letter whose PDF isn't on this Mac and has no kept text starts its download and waits for a later pass without counting toward the 3; a request made again while a letter was read (a newer `readFactsAgain`) stays for the next pass, as for Read again.
- Phase 5: Read folder again and the reading line also show under the iPhone's "Nothing to keep track of yet" card (a folder of letters read before facts existed is where it's needed); iPhone's ⋯ entry is a `.secondaryAction` toolbar item. The confirmation names the sorter by its flavour ("Dom Sorter Test" in the test app), as every other sorter line does.
- Phase 5: step 3's UI test is written but not run here, and step 4 (docs to Built, the test sorter on `~/Documents/Dom Test`, the owner's installs) is left for the final verify and the owner.
- Verification: live Ollama test with mistral:latest (7B, the only model installed) sometimes misses the notice period; owner to try a stronger model before release. Dom Sorter Test live run and Mac screenshots left to the owner (no Documents/screen permission in the agent shell).

## Rule gaps
- "Deadline reminders are found by their recorded ID, then by `dom://deadline/<id>`; never by the document link; completed once, never deleted" — code rule for a new reminders rule (end state; a new rule file, so it waits for the implementing run and the owner's yes).
- "`DomLink.notes(_:contain:)` is a substring match: any new link that starts with `dom://document/<hex>` would be taken for the letter's to-do" — gotcha that is already true; it belongs with reminder code, which has no rule file yet, so it stays here.
- "Fact values are checked only by `FactRules`, at the model answer and the owner's edit; stored fields stay raw JSON" — code rule (end state).
- "A read-again variant that can't change the suggested folder never sets `rereadAt`; a new kind of request gets its own key, never a flag on `readAgain`, so older sorters ignore it" — code rule for the sorter (end state).
- "A step that runs after `finish` keeps its own pending field in the details, so a crash or a Blocked pass resumes it" — code rule for the sorter (end state).
