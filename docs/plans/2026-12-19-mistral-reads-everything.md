---
status: implemented
---

# Mistral reads every field; you correct fields under the scan; "Sort this folder"
**Date**: 2026-12-19
**Status**: Implemented 2026-12-19
**Touches**: `docs/how-it-works/choosing-the-ai.md` (online reading reads every field; first open), `docs/how-it-works/sorter.md` (what an online answer must pass), `docs/how-it-works/inbox-and-filing.md` (fields on the letter page), `docs/how-it-works/capture.md` (fields after a scan), `docs/how-it-works/dom-folder.md` (`.dom/corrections/`), `docs/how-it-works/folders-and-search.md` (Sort this folder), `docs/how-it-works/settings.md` (key page line), `docs/how-it-works/website.md` (privacy words), `.agents/skills/sorter/SKILL.md`, `.agents/skills/dom-folder/SKILL.md`

## TL;DR
- Binding: decision `2026-12-19-mistral-reads-everything` (mine). Amends `2026-12-16-choose-your-ai`, `2026-12-05-iphone-reads-more`, `2026-11-28-backlog-through-inbox`.
- P1: online readers get a wider prompt and schema; local readers' request stays byte for byte the same.
- P1: one call returns amount with VAT, pay by, object by, pay to, IBAN, BIC, reference, direct debit, summary, plus today's fields and folder.
- P1: Dom only checks: IBAN checksum, every amount, date (letter date too), number and name printed in the letter; a failed field stays empty; a broken IBAN falls back to Dom's own IBAN reading.
- P1: online answers skip Dom's own labelled-value fallbacks (they picked the net amount on the test bill).
- P1: Mistral model pinned to Mistral 5 Flash's dated id, checked on Mistral's docs at build time.
- P2: `.dom/corrections/<id>.json`, written only by the apps, per-field newest wins; the reader applies it right before each write; the apps lay it over what they show.
- P2: a correction also updates the details and moves Dom's own reminder, as Edit does today.
- P3: "What Dom read" block on the letter page (iPhone and Mac) and on the iPhone's "Letter saved" screen.
- P4a: first open (Mac and iPhone) lists Mistral first and sets up a local reader for Health and Me papers; key page says Mistral is not zero data retention.
- P4b (a brief): site, README and intent words change to "your choice".
- P5a/P5b: "Sort this folder" reads the folder's letters again on the device you tap it on (iPhone or Mac; a Mac seen lately when this device can't), ends after a time limit, then one list of new names and places to untick and Apply, with Undo.
- P5a: Apply renames and moves only Dom's letters, never replaces a file; a taken name stays and is reported.
- Risk areas: sends data to another service (P1, P4a, P5a, P5b), moving or renaming people's data (P5a, P5b), secrets (P4a key page words only).
- Out of scope: new local reading rules, several reminders per letter, sorting your own files Dom didn't bring in.

## Context
A made-up-for-testing look at a real two-page register-fee bill (a digital PDF with clean text; details not repeated here) showed Dom's own checks fail where the AI succeeds:

| Field | Dom's own checks (`TextFindings.find`, `LetterPayment.find`) | Mistral, one prompt |
|---|---|---|
| Amount | Net amount: picked "Netto-Rechnungsbetrag"; label and number sit on separate lines | Gross total, right |
| Pay by | None: the letter says only "Zahlbar ohne Abzüge innerhalb von 14 Tagen" | Letter date + 14 days, and said so |
| Object by | None | Right; flagged that it counted from the letter date |
| Reference | Only the Rechnungsnummer; the letter boxes Rechnungsnummer and Kundennummer under "bei Zahlungen und Rückfragen bitte angeben" | Both, each with its label |
| Pay to | None (no Empfänger label; the sender only later) | The sender whose account is printed |
| BIC | None (printed "BIC-CODE …") | Right |

Mistral got every field right. Tuning seen: to-dos and summary too long, IBAN with spaces, objection counted from the letter date. The owner decided (19 Dec) to let Mistral read every field, check its answer against the letter, show the fields under the scan for correcting, list Mistral first on first open, and add "Sort this folder".

What the code has today:
- `DomSorting/ReadingRequest.swift`: one `systemPrompt` and `schema` for every reader; `budget` shrinks it for Apple's AI; `excluded` hides folders from online readers. Fields: sender, senderFull, addressee, type, subject, documentDate, amount, dueDate, dueWithin, appointmentStart/End, toDo, suggestedFolder, newSubfolder, payment.
- `DomSorting/OnlineMessages.swift`: `OnlineSchema.strict`, `MistralMessages` (`model = "mistral-medium-3-5"`, json_schema strict, temperature 0), `ClaudeReadingMessages`.
- `DomSorting/OnlineReader.swift`: `MistralReader`, `ClaudeReader`; the only places (with `ClaudeClient`) that send anything out (guard 4).
- `DomSorting/ModelAnswer.swift`: `validate` checks each field; a due date only when printed (`TextFindings.mentions`) or a `dueWithin` the letter states, counted by Dom from the letter date; amount must be printed; `paymentDetails` always from `LetterPayment.find` (no model); for To pay, `TextFindings.find` fills a missing amount or pay-by; for a non-payment letter, `LetterObjection.period` sets dueDate from the scan day.
- `DomSorting/Sorter.swift`: `ask` builds the request (online iff `ReaderKind(model:).isOnline`), validates, then `DocumentDetails.apply(_:)` writes every model field; `ReadAgainUpdate` (in `ReadAgainWait.swift`) does the same on Read again, keeping only the owner's payment mark, "Not for you?" and number answers. Owner edits of amount or due date are overwritten by Read again today.
- `DomCore/DetailsEditor.swift`: the apps already write details (Edit: From, Type, Subject, Date, Amount, To do, Due date; payment mark; "Not for you?"), rename on a name change through `Filer.rename`, and move or remove Dom's own reminder and event.
- `DomCore/Filer.swift`: `file`, `fileAllAsSuggested`, `undo`, internal `rename`; never replaces (" (2)").
- `DomCore/Tidier.swift`: bulk moves on the owner's tap, rechecked at the tap, a taken name stays, Undo.
- Read again on a filed letter updates details and `suggestedFolder` without renaming or moving; the letter page offers the new folder.
- Apps: `Apps/Dom/Document/{DocumentView,SummaryCard,DetailsSection,PaymentSection}.swift`, `Apps/Dom/Scan/LetterSavedView.swift`, `Apps/Dom/Onboarding/{FirstRunView,ReadingSetupView}.swift`, `Apps/Dom/Reading/ReadingSettings.swift`, `Apps/Dom/Folders/FolderDetailView.swift`.
- Words still promising "nothing leaves": `site/src/pages/index.astro` (lines 9, 65, 158), `site/src/pages/privacy.astro` (short version, How Dom reads them), `README.md` line 9 and the "How it works" table, `docs/intent.md` lines 39 and 53, `FirstRunView` welcome rows, `ReadingSetupView` "On this Mac, private". App Store text is not in this repo.

## Constraints
- Rules (load them): `AGENTS.md` (non-negotiables, code principles: never log file names, text, amounts, numbers, keys; only short IDs; only `ClaudeClient` and `OnlineReader.swift` send anything out), `.agents/skills/sorter/SKILL.md` (P1, P2, P5), `.agents/skills/dom-folder/SKILL.md` (P2, P5; its `appointment` line changes in P2, see Rule gaps), `.agents/skills/app-models/SKILL.md` (P3, P5), `.agents/skills/concurrency/SKILL.md` (P1, P2, P5), `.agents/skills/ui-tests/SKILL.md` (P3, P5).
- Craft skills the coder loads: `~/.claude/plugins/cache/solid-vibes/sv/0.1.19/skills/security-basics/SKILL.md` (P1, P4, P5), `.../accessibility/SKILL.md` (P3, P4a, P5), `.../writing/SKILL.md` (P3, P4a, P4b, P5).
- Packs: none listed in `docs/stack.md`. Swift 6, SwiftUI, XcodeGen.
- Layers: `DomCore` ← `DomSorting` ← apps. `Corrections` (the file, merge, and the overlay on `DocumentDetails`) and `FolderSort` are pure `DomCore`. The overlay on a `ReadResult` lives in `DomSorting` (`CorrectedResult.swift`), because `ReadResult` does; it uses the same per-field rules. Screens are `Apps/Dom`.
- Non-negotiables that bind (as amended on this branch): a photo or PDF never leaves; only a letter's saved text, only with the person's own key, only for allowed folders. In Inbox, Dom renames once when it reads; outside Inbox it renames or moves only what the owner approved in a list, with Undo; nothing deleted or overwritten; moves fail rather than replace. Never pay, sign or reply. Apple's apps keep their data: Dom writes and moves its own reminder, keeps no copy.
- **Risk areas** (contract `risk`): anything that sends data to another service (P1 wider fields from the same text; P4a Mistral listed first; P5 reading many letters again at once); moving or renaming people's data (P5a, P5b); secrets (P4a touches the key page's words only).
- **security-basics Step 1 (what could go wrong, for whom):**
  - More of a letter leaves than before → no: the same saved text goes out as today; only the question and the answer's shape grow. The gate, excluded folders and claims are unchanged. Tests prove the local request is unchanged.
  - A made-up IBAN or amount from the AI ends up in a GiroCode → every value must be printed in the letter's own text or Vision's reading (never runner-ups); IBAN checksum; a failed field is empty, never guessed.
  - People choose Mistral without seeing what leaves → nothing is sent until a key is added on the key page, which says the text goes to Mistral and that Mistral is not zero data retention yet.
  - "Sort this folder" sends a whole folder's letters to Mistral → a count and the sentence "Their text goes to Mistral" before the tap; excluded folders and health and ID words stay local by the gate; Read again only.
  - A wrong proposal renames or moves a filed paper → nothing moves without Apply; each row can be unticked; never replaces; Undo; checked again at the tap.
  - A correction lost to an iCloud conflict with the reader's write, or not yet synced to the reading Mac → the corrections file has one writer kind (the apps) and merges per field; the reader re-applies it right before each write; the apps lay it over the details wherever they show or use a corrected field, so it never shows reverted.
- Never log the corrections, the proposal names or folders; logs say `id.short`, counts and enum values (guard 2).
- Code in a risk area is written and reviewed on the strongest model (`.solidvibes/agents.md`).

## Approach

### Why this shape
- **Extend, don't fork.** The online path already exists (`ReadingRequest` → `OnlineSchema.strict` → `MistralReader` → `ModelAnswer.validate`). A flag on the request, `readsEverything`, set by `ask` exactly when it already sets `excluded` (the reader is online), adds the new prompt lines and schema fields. Local readers get today's request unchanged, so no local behavior moves (decision: no new local rules).
- **Dom counts the dates, the AI reads the periods.** The existing `dueWithin` pattern stays: the AI returns a printed date or a period; Dom checks the date or period is printed and counts it. Pay-by periods count from the letter date (as today). Object-by periods count from the scan day (as today, `TextFindings.scanDay`), which is the better stand-in for "Bekanntgabe" than the letter date Mistral used.
- **Corrections in their own file, applied by the reader.** Today Read again overwrites what the owner typed. A separate `.dom/corrections/<id>.json` written only by the apps cannot collide with the reader's writes to `.dom/<id>.json` (decision 2026-12-04, one writer per file). The reader reads it (never writes it) and lays it over each new answer before it writes details and makes reminders; the apps also write the corrected value into the details at once, as Edit does, so search, Upcoming and the GiroCode see it straight away.
- **"Sort this folder" reads again on the device you tap it on** (owner, 19 Dec: Sort must not need the Mac). The `Sorter` already runs on the iPhone (scope `.claimed`, `PhoneReader`) with the gate, doors, readers and `ReadAgainUpdate`. A new scope `.sortRun(ids)` reads the given letters again in process, the way Read again does (gate per letter, online reader for allowed letters, this device's local reader for the rest), without a `readAgain` request and without claims. Then the list comes from the updated details: each letter whose name (`FileNamer`) or place (its new suggestion) differs. Apply renames and moves through `Filer` on the same device. No new network code. When this device can't read at all but a Mac reader was seen in the last 30 minutes, Sort asks that Mac with Read again requests (today's path) and builds the same list.
- Ruled out: a reading call from the folder page outside the Sorter (its own gate, guard 4 changes); Read again requests only (needs the Mac, owner said no); copying papers back to Inbox (duplicates, decision alternative); a details field for "owner typed" (the reader and the apps would both write the same file, the collision the owner asked to avoid).

### The online answer (P1)
New fields, only when `readsEverything`:

| Field | Shape | Check in `ModelAnswer.validate` | Stored as |
|---|---|---|---|
| `amount` | as today; prompt says "the total to pay, with VAT (gross)" | printed (as today) | `amount` |
| `documentDate` | as today | **new for online:** kept only when printed (`TextFindings.mentions`), else `fallbackDate`; pay-by periods count from it | `documentDate` |
| `dueDate` / `dueWithin` | as today; prompt: "pay by; a period like 'within 14 days' is counted by Dom from the letter's date" | as today | `dueDate` |
| `objectBy` | date or null | printed (`TextFindings.mentions`) | `objectBy` (new) |
| `objectWithin` | period or null | printed (`LetterDates.mentions(period:)`), counted from `scanDay`; dropped for an old paper | `objectBy` |
| `payTo` | string or null, ≤ 70 | printed, case and spacing ignored | `paymentDetails.recipient` |
| `iban` | string or null | spaces removed, upper case, `LetterPayment.isValidIBAN`, printed in own text or Vision (never runner-ups). Missing or failing: the IBAN from `LetterPayment.find` (which can fix a one-character OCR slip from Vision's runner-ups), and only the IBAN | `paymentDetails.iban` |
| `bic` | string or null | BIC shape, printed | `paymentDetails.bic` |
| `reference` | string or null, ≤ 140 | every run of 4+ digits or letters-and-digits in it is printed | `paymentDetails.reference` |
| `directDebit` | bool | none (nothing to check against) | `paymentDetails.directDebit` |
| `summary` | string or null, one or two short sentences, ≤ 200 | cleaned to one line | `summary` (new) |

- `toDo` prompt for online: at most 6 words, "Pay Example GmbH €49.15", "Send the form to the tax office". One to-do per letter, as today.
- With `readsEverything`, `validate` skips `LetterPayment.find` (except the IBAN fallback above), the `TextFindings.find` To-pay fallbacks and `LetterObjection.period`; `readingsDiffer` is still set when Vision holds a different valid IBAN (a check, not a reading rule).
- Reminder date, unchanged rule: To pay → `dueDate`; otherwise, when there is an `objectBy` and no other due date, `dueDate = objectBy` and the to-do is `LetterObjection.toDo` (today's behavior for decisions).
- `ReadResult` gains `objectBy` and `summary`; `DocumentDetails` gains `objectBy: Day?` and `summary: String?` (optional, a field this build can't read becomes nil as today); `apply(_:)` writes them.
- Retry: one retry with the problem, as today. A wrong new field never causes a retry: it is dropped (left empty).
- Claude reads with `readsEverything` too. The strict schema grows to about 25 properties, most nullable or `anyOf`. At build time check Mistral's and Anthropic's structured-output limits (properties, optional fields, `anyOf`, enum size) on their docs, write them as constants next to `OnlineSchema.maxEnum`, and add a test that the online schema stays within both; if it doesn't, merge the payment fields into one nullable `payment` object first.
- `MistralMessages.model` → Mistral 5 Flash's dated id from Mistral's models page at build time, never `-latest`. `maxTokens` stays unless the answer is cut.

### Corrections (P2)
- File `.dom/corrections/<id>.json`, schema 1: `{"schema":1,"id":"<id>","fields":{"<name>":{"value":<JSON or null>,"updated":"<ISO>"}}}`. Names: `sender`, `amount`, `dueDate`, `objectBy`, `recipient`, `iban`, `reference`, `appointment` (`{"start":"HH:mm","end":"HH:mm"}`). `null` means "the owner removed it".
- Written only by the apps through `CorrectionStore` (DomCore): read, set one field, write whole and atomically (`Coordinated`); conflict versions and copies merge per field, newest `updated` wins; a broken or newer-schema file is never rewritten. Never deleted.
- `Corrections.applied(to: DocumentDetails)` (DomCore) and `CorrectedResult` over a `ReadResult` (DomSorting) use the same per-field rules: overlay each field; a corrected amount or sender also rewrites a "Pay …" to-do (`PaymentMark.toDo`); a corrected `dueDate` drops a model appointment unless `appointment` is corrected too.
- When the reader reads it: after the model call, inside the step that re-reads the details right before writing them (first read, `ReadAgainUpdate`, the iPhone's claimed read), so a correction made while the model was answering still counts; then `finish` makes reminders from the corrected values. A `.downloading` corrections file waits like the text does.
- The apps lay corrections over the details wherever they show or use a corrected field (the fields block, Payment section and GiroCode, the Inbox chips, reminder and event moves), so a correction not yet synced to the reading Mac never shows reverted.
- `DetailsEditor.correct(_ field:, for:, syncing:)`: writes the correction, then the details field, then moves or removes Dom's own reminder and event with the existing `save` path (only when the to-do or due date changed). An IBAN that fails its checksum is refused at input.
- A corrected appointment: `correct` writes `appointment` in the details (until now only the reader did; the rule changes) and moves Dom's own calendar event to the new times (`ToDoItem.event`, floating time), only the event Dom made. Clearing it falls back to an all-day event.
- A corrected From goes through Edit's own path: the file is renamed (`DetailsEditor.write` → `Filer.rename`), in Inbox and outside, as Edit does today. Sort's names (P5) come from the same details, so they agree.
- Edit keeps only Type, Subject and Date; From, Amount and Due date move to the fields block: one place and one path for them.

### Fields under the scan (P3)
- One view, `ReadFieldsSection`, used by the letter page (iPhone and Mac) and the iPhone's "Letter saved" screen.
- Rows in this order: From, Amount, Pay by (a letter not To pay: "Due"), Pay to, IBAN (groups of four), Reference, Object by, Appointment. Each row: label, value in ink, a muted "You corrected this" when it comes from a correction. Empty: value "Not found" muted and an "Add" button.
- Tap a row (or Add) opens a small sheet: one field (text, amount, date picker, two time pickers), Save and Cancel; Save is a success haptic and the row updates; a changed Pay by, Due or Object by moves Dom's reminder only when it is the date that reminder is for, and then says "Reminder moved to 18 Dec" for a moment.
- "Letter saved · 2 pages" screen (iPhone): under it "Reading with Mistral…" (a still hourglass under Reduce Motion) until the details arrive, then the block. Only when this iPhone reads the letter (online or Apple's AI chosen); otherwise "Your Mac reads it."
- The summary line shows under type · subject on the summary card, muted, when there is one. Search also finds words in it (`SearchIndex`).

### Sort this folder (P5a core, P5b screens)
- Folder page toolbar ⋯ › **Sort this folder…** (iPhone and Mac). It covers the folder and its subfolders, Dom's letters only (your own files are left as they are and counted).
- **Who reads.** This device, when it can: an online AI chosen and its key here, or a local reader ready here (Apple's AI; on the Mac its own AI or Ollama). Else a Mac reader seen in the last 30 minutes, asked with Read again requests. Else Sort is off with one line: "Add your Mistral key on this iPhone, or open Dom on your Mac, to sort here." (no AI chosen: "Choose how Dom reads in Settings › Reading first.").
- Confirm sheet: "Sort Car?" / "Dom reads 24 letters again and suggests a name and a place for each. 20 go to Mistral; 4 stay on your devices. Nothing moves until you tap Apply." with **Read 24 Letters** and Cancel (the split from `OnlineGate.check` per letter, without a model). With a local AI chosen it names that AI and drops the split. Letters read again in the last 24 hours aren't read again.
- On this device, letters the folder check keeps local are read by this device's local reader when one is ready (Apple's AI on the iPhone); else they count as not read.
- Waiting: "Reading 7 of 24 on this iPhone" (or "on this Mac", "on your Mac") with Cancel (stops after the letter being read; on the Mac path, withdraws the requests not started). The app keeps running the read while the sheet is open; leaving it cancels. The run ends when every letter is read again, or after a limit (2 minutes with no letter done, or 15 minutes in all): letters held for a local reader, waiting for iCloud or not done count as not read, and the list shows the rest with "4 letters weren't read again and stay as they are."
- A letter being read (state reading) or with a pending Read again request is skipped (not read). Read again on a filed letter marks it to be read for cards; the reading Mac does that later with its local AI, and card values you typed are never replaced.
- The list: one row per letter whose name or place would change: old name muted, new name in ink; "Car › Kestrel → Car › Insurance" (a new folder marked "New"); a tick on each, on by default. Footer: "18 letters already fit. 3 of your own files stay as they are." (plus the not-read line) **Apply 6** (count follows the ticks).
- Apply, on the same device: checked again per letter (still there, not changed since the list), then `Filer.renameAndMove` (new): one coordinated move to the new folder under the new name; a taken name stays where it is and is counted. Then "Sorted 6 letters" with Undo for 8 seconds, or "Sorted 5 of 6. 1 stayed in Car › Kestrel because a file with the same name is already in Car › Insurance."
- Undo puts each back under its old name and place, never replacing, as `Filer.undo` does. On the Mac, Finder tags follow as `Filer` does today; from the iPhone the Mac fixes tags later.
- The details' sender, type, subject and date already match the new name (the read wrote them); Apply changes only `folder`, `fileName` and `state`.

### First open (P4a)
- Mac and iPhone first open, "How should Dom read your letters?" (the iPhone gets the same screen after the folder, owner 19 Dec): **Online with Mistral** first, selected, "Best results. Needs your Mistral key. Each letter's text goes to Mistral." then On this Mac (Dom's own AI), Start now (Apple's AI), Ollama when found. Continue on Mistral opens the key page; nothing is chosen until Save Key. Claude stays on the key page as "Use Claude Instead".
- Key page adds: "Mistral keeps the text under its own terms. It isn't zero data retention yet." with a link to Mistral's terms.
- FirstRunView welcome row: "Sorted by the AI you choose" / "Mistral with your own key reads best; Dom's own AI keeps everything on your Mac." Built-on row keeps "Nothing goes to a server of ours."
- **Health and Me papers need a local reader.** After Save Key, first open sets one up: Apple's AI when this device has it (no download; "Health and Me papers are read by Apple's AI on this Mac." / "…on this iPhone."); else, on the Mac, one more screen, "Health and Me papers stay on your Mac" / "Dom's own AI reads them. One download, 6.8 GB." with **Download** and **Later**. Later: those letters wait in Inbox with today's line "1 letter stays off the online AI and waits for an AI on this Mac.", and Settings › Reading offers the download. On an iPhone without Apple's AI: "Health and Me papers wait for your Mac." They never go online.

### Words (P4b, a brief)
- Site: hero lines say documents stay in your iCloud; "Read on your devices" fact becomes "Your choice of AI"; privacy page gets "Reading with Mistral or Claude (optional)". README and `docs/intent.md` follow the decision.

## Files

### P1 — Online answer reads every field (DomSorting, DomCore)
- `Packages/DomCore/Sources/DomSorting/ReadingRequest.swift` — `readsEverything` (init param, default false); extra prompt lines and schema properties only when true.
- `Packages/DomCore/Sources/DomSorting/ModelAnswer.swift` — `fieldNames` for the online shape; checks for the new fields; skip the local fallbacks when online; `ReadResult.objectBy`, `summary`.
- `Packages/DomCore/Sources/DomSorting/OnlineMessages.swift` — Mistral 5 Flash id; Mistral's and Anthropic's schema limits as constants.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — `ask` passes `readsEverything` and `isRetry` as today; `DocumentDetails.apply` writes `objectBy`, `summary`.
- `Packages/DomCore/Sources/DomCore/DocumentDetails.swift` — `objectBy`, `summary` (CodingKeys, decode, known keys).
- `Packages/DomCore/Sources/DomCore/PaymentDetails.swift` — make `LetterPayment.ibans(in:)`/BIC shape reachable for the checks (no behavior change).
- `Packages/DomCore/Tests/DomSortingTests/ReadingRequestTests.swift`, `ModelAnswerTests.swift`, `OnlineMessagesTests.swift` — local request unchanged (snapshot), online fields, every check, an unprinted letter date falls back to `fallbackDate`, a one-character IBAN slip falls back to Dom's IBAN, the online schema within both providers' limits.
- `Packages/DomCore/Tests/DomSortingTests/GoldenAnswers/` + `GoldenLetterTests.swift` — one made-up register-fee bill ("Beispiel Verlag GmbH", €49.15 gross, €41.30 net, "innerhalb von 14 Tagen", two numbers to quote) with a recorded online answer.

### P2 — Corrections (DomCore, DomSorting)
- `Packages/DomCore/Sources/DomCore/Corrections.swift` (new) — the file's shape, `applied(to:)` for details, merge.
- `Packages/DomCore/Sources/DomCore/CorrectionStore.swift` (new) — read, set, merge versions; `.downloading`.
- `Packages/DomCore/Sources/DomCore/DomFolder.swift` — `corrections/` folder URL.
- `Packages/DomCore/Sources/DomCore/DetailsEditor.swift` — `correct(...)` for every field, the appointment and its calendar event included; Edit's `DetailsEdit` drops From, Amount and Due date.
- `Packages/DomCore/Sources/DomCore/SearchIndex.swift` — index `summary` (P1 field, searched from P2 on).
- `Packages/DomCore/Sources/DomSorting/Sorter.swift`, `ReadAgainWait.swift` — apply corrections inside the re-read right before the write, then finish.
- `Packages/DomCore/Sources/DomSorting/CorrectedResult.swift` (new, small) — `Corrections` over a `ReadResult` (ReadResult lives in DomSorting).
- Tests: `CorrectionStoreTests`, `CorrectionsTests`, `DetailsEditorTests` (reminder moves, a corrected appointment moves Dom's event, a From correction renames), `SearchIndexTests` (summary), `SorterTests`/`ReadAgainTests` (a correction survives Read again, lands in a first read's reminder, and one written after the read started, before the write, still wins).

### P3 — Fields under the scan (apps)
- `Apps/Dom/Document/ReadFieldsSection.swift` (new) — the rows, empty states, accessibility.
- `Apps/Dom/Document/CorrectFieldSheet.swift` (new) — one field, Save, Cancel.
- `Apps/Dom/Document/DocumentView.swift` — the block above Payment; Details keeps Type, Subject, Date.
- `Apps/Dom/Document/DetailsSection.swift` — From and Amount move to the block; Edit shows Type, Subject, Date, To do.
- `Apps/Dom/Document/PaymentSection.swift`, `Apps/Dom/Inbox/InboxRow.swift` — read details through the corrections overlay.
- `Apps/Dom/Document/SummaryCard.swift` — summary line.
- `Apps/Dom/Scan/LetterSavedView.swift`, `Apps/Dom/Scan/ScanSession.swift` — the saved letter's id; the block once read.
- `Apps/Dom/DetailsModel.swift` — `correct(...)`, the "Reminder moved" message.
- `DomUITests/CorrectFieldsTests.swift` (new), `DomUITests/PhoneReadingTests.swift` (Letter saved screen) and `DomUITests/Fixture/Dom` — a made-up bill with a missing IBAN; correct Pay by, add IBAN.
- `docs/design/screens.md` — the block on the letter page and the Letter saved screen.

### P4a — First open (apps)
- `Apps/Dom/Onboarding/ReadingSetupView.swift` — Mistral first and selected; words; the local reader screen for Health and Me papers.
- `Apps/Dom/Reading/ReadingSettings.swift` — key page retention line and link.
- `Apps/Dom/Onboarding/FirstRunView.swift` — welcome row words.
- `Apps/Dom/Onboarding/FirstRunView.swift` and `ReadingSetupView.swift` (iPhone flow, same files as above) — the reading question after the folder on iOS: Mistral, Apple's AI, Your Mac; no download screen.
- `Apps/Dom/Reading/ReadingChoiceModel.swift` — write the household choice from the iPhone's first open.
- `DomUITests/OnboardingTests.swift` — the new words; the iPhone question.

### P4b — Words (brief: site, README, intent)
- `site/src/pages/index.astro`, `site/src/pages/privacy.astro` — privacy words; "Last updated".
- `README.md` — line 9 and the How it works table row.
- `docs/intent.md` — lines 39 and 53 per the decision.
- `docs/how-it-works/website.md` — the Do/Don't line "Dom uses only models that run on your Mac".

### P5a — Sort core (DomSorting, DomCore)
- `Packages/DomCore/Sources/DomSorting/ReaderRole.swift` — `SorterScope.sortRun(ids:)`.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — the sort run: read each id again in process (`ReadAgainUpdate`, gate per letter, local reader or not read), outcome per letter, stop on cancel; no `sorter.json`, no claims, no upkeep.
- `Packages/DomCore/Sources/DomCore/FolderSort.swift` (new, pure) — proposals from details: new name (`FileNamer`), new place (suggestion), unchanged count, own files count, not-read count; recheck at the tap.
- `Packages/DomCore/Sources/DomCore/Filer.swift` — `renameAndMove(_:to:name:)` and its `undo`; a taken name stays.
- `Packages/DomCore/Sources/DomCore/DetailsEditor.swift` — `requestReadAgain(for ids:)` and `withdrawReadAgain(for ids:)` for the Mac path.
- Tests: `SorterSortRunTests` (new: allowed letter online, kept-local letter on a local reader or not read, a letter being read skipped, cancel), `FolderSortTests`, `FilerTests` (rename and move, taken name, undo), `DetailsEditorTests` (bulk request, withdraw).

### P5b — Sort screens (apps)
- `Apps/Dom/Folders/SortModel.swift` (new, `@Observable`) — who reads, the split, the run (this device or the Mac path), the time limits, Apply, Undo.
- `Apps/Dom/Folders/SortFolderView.swift` (new) — off line, confirm, waiting, list, Apply, result.
- `Apps/Dom/Folders/FolderDetailView.swift` — ⋯ › Sort this folder….
- `Apps/Dom/Reading/PhoneReader.swift`, `Apps/Dom/Mac/Reading/ReaderModel.swift` — start a sort-run `Sorter` with this device's readers and settings.
- `DomUITests/SortFolderTests.swift` (new; fake reader: confirm, list, untick, Apply, Undo).
- `.agents/skills/dom-folder/SKILL.md` — the `Filer` line (Rule gaps).

## Steps

### P1 — Online answer · risk: sends data to another service · size: ~10 files
- [x] 1. Check Mistral's models page for Mistral 5 Flash's dated id and its price; pin it in `MistralMessages.model`; note the id in `docs/stack.md`'s AI row.
- [x] 2. `ReadingRequest(readsEverything:)`; prompt lines and schema properties for the table above. Snapshot test: `readsEverything == false` gives today's prompt and schema exactly.
- [x] 3. `ModelAnswer.validate(..., readsEverything:)`: required names per shape; each check from the table (letter date only when printed); a failed new field is nil, never a retry; the IBAN falls back to `LetterPayment.find`'s; skip the rest of `LetterPayment.find`, the To-pay `TextFindings.find` fallback and `LetterObjection.period` when true; keep `readingsDiffer`.
- [x] 4. `ReadResult`/`DocumentDetails`: `objectBy`, `summary`; `apply(_:)`; old paper drops `objectBy` with the to-do (`forgetStale`).
- [x] 5. `Sorter.ask`: `readsEverything: ReaderKind(model: model).isOnline`.
- [x] 6. Build-time check of both providers' schema limits; the limits test.
- [x] 7. Golden letter and tests; `swift test`.

### P2 — Corrections · risk: none new (owner data, local files) · size: ~9 files
- [x] 1. `Corrections` and `CorrectionStore` with merge; tests for conflicts, a broken file, `.downloading`.
- [x] 2. Overlay on `ReadResult`; to-do and appointment rules; tests.
- [x] 3. Sorter and `ReadAgainUpdate` apply it in the re-read right before the write, then `finish`; the claimed iPhone read too; tests that Read again keeps a corrected amount, IBAN and pay-by, that a correction written before a first read lands in its reminder, and that one written after the read started still wins.
- [x] 4. `DetailsEditor.correct` (appointment and its event included; From renames); Edit drops From, Amount and Due date; reminder moves through the existing path; tests.
- [x] 5. `summary` in `SearchIndex`; test.
- [x] 6. Amend the `appointment` line in `.agents/skills/dom-folder/SKILL.md`.

### P3 — Fields under the scan · risk: none · size: ~9 files
- [x] 1. `ReadFieldsSection` with the rows and empty states; labels and values read as one VoiceOver element ("Pay by, 18 December 2026, you corrected this"); Add and the row tap are buttons ≥ 44 pt.
- [x] 2. `CorrectFieldSheet` per field kind; Save disabled until valid; IBAN checksum message "This IBAN doesn't check out. Check it against the letter."
- [x] 3. Letter page: block above Payment; Details and Edit keep Type, Subject, Date (and To do); summary on the card; Payment section, GiroCode and Inbox chips read through the overlay.
- [x] 4. Letter saved screen: reading state, then the block for the letter just saved.
- [x] 5. UI test on a fixture bill; screens doc.

### P4a — First open (Mac and iPhone) · risk: sends data (Mistral first), secrets (key page words) · size: ~8 files
- [x] 1. `ReadingSetupView`: order, selection, words; Continue on Mistral → key page; nothing chosen before Save Key.
- [x] 2. The local reader step for Health and Me papers (Apple's AI, else Dom's own AI download or Later).
- [x] 3. Key page line and link.
- [x] 4. The same question on the iPhone's first open, after the folder (Mistral, Apple's AI, Your Mac); it writes the household choice.
- [x] 5. `FirstRunView` words; Onboarding UI tests (Mac words, iPhone question).

### P4b — Words (a brief) · risk: none (words) · size: ~5 files
- [x] 1. Site, README, intent, website doc; every privacy sentence matches the code (website rule). Lands with or after P4a.
2. Owner-only: App Store description and App Privacy answers (not in this repo).

### P5a — Sort core · risk: moving or renaming people's data, sends data · size: ~8 files
- [x] 1. `Filer.renameAndMove` + undo; tests (taken name stays, never replaces, undo after a later change does nothing).
- [x] 2. `SorterScope.sortRun` in the `Sorter`: read again in process, gate per letter, local reader or not read, cancel; tests.
- [x] 3. `FolderSort` proposals and recheck; bulk Read again request and withdraw for the Mac path; tests.

### P5b — Sort screens · risk: moving or renaming people's data, sends data · size: ~6 files
- [x] 1. `SortModel`: who reads (this device, else a Mac seen in 30 minutes, else off), the online/local split, the run and its limits, Apply, Undo.
- [x] 2. `SortFolderView`: off line, confirm, progress ("on this iPhone", "on this Mac", "on your Mac"), list, Apply, Undo; VoiceOver: each row a toggle "Rename and move: old → new"; success haptic on Apply.
- [x] 3. Wiring in `PhoneReader` and `ReaderModel`; folder page menu; UI test (see Deviations); docs; dom-folder rule line.

## Decisions
1. Mistral reads every field in one call; Dom only checks; Mistral 5 Flash; fields under the scan; corrections apart and winning; Mistral first on first open; Sort this folder; the rename rule changes — **mine** (decision 2026-12-19).
2. The wider prompt and schema go only to online readers; local readers' request is unchanged, proven by a test — **agent's**.
3. Dom counts periods itself: pay-by from the letter date, object-by from the scan day (not the letter date Mistral used) — **agent's** (keeps decision 2026-12-05).
4. With an online answer, Dom's own labelled-value fallbacks are skipped; a failed field stays empty — **agent's** (decision: never guessed).
5. Pay to must also be printed in the letter; direct debit is taken as the AI says — **agent's**.
6. One reminder per letter, as today: pay by for a bill; object by shown as a field, its reminder only when there is nothing to pay — **mine** (A).
7. Corrections in `.dom/corrections/<id>.json`, apps only, per-field newest wins; the reader applies them on every read; the apps also write the details at once — **agent's**, hard to undo (a new file format in the shared folder).
8. From, Amount and Due date leave Edit for the fields block; every change there is a correction. A From correction renames the file as Edit does today. Appointment is correctable and moves Dom's own event (amends the dom-folder rule) — **agent's**.
9. Summary is stored, indexed for search and shown as one muted line on the summary card — **agent's**.
10. Sort must not need the Mac: it reads on the device you tap it on (online AI with its key, or a local reader there), and Apply moves there; a Mac seen lately is asked only when this device can't read; letters kept local with no local reader here count as not read — **mine** (C, changed by the owner). How: a `.sortRun` Sorter scope — **agent's**.
11. Sort covers subfolders and Dom's letters only, not your own files this round — **mine** (B). A taken name stays and is reported (like Tidy up), not " (2)" — **agent's**.
12. Sort works with whichever AI the household chose, not only Mistral — **mine** (H; amends decision item 7).
13. Undo after Apply is the usual 8-second Undo — **agent's**.
14. Online answers keep the letter date only when printed; the IBAN falls back to Dom's own reading when Mistral's is missing or fails — **agent's** (review).
15. Sort ends after a time limit (2 minutes without progress, 15 in all); letters not read stay as they are; Sort is off only when neither this device nor a Mac seen in 30 minutes can read — **agent's** (review, owner's C).
16. Mistral first sets up a local reader for Health and Me papers: Apple's AI when there, else Dom's own AI with Download or Later; Health and Me papers never go online — **mine** (G).
17. Claude also reads every field; the schema is tested against both providers' limits — **agent's** (review).
18. The fields block shows on the Mac's letter page too — **mine** (D).
19. The iPhone's first open also asks which AI reads — **mine** (E).
20. The owner changes the App Store text and App Privacy answers after P4 — **mine** (F).
21. Mistral and Sort are optional (a choice and a menu item); the owner tests them before relying on them — **mine**.

## Verification
- Checks per phase: fast (`solidvibes lint . && scripts/guards.sh && swift test --package-path Packages/DomCore`); changed builds; UI tests for the letter page (P3), onboarding (P4a), folder page (P5b). Full checks before merging (shared parts: sorting, the letter screen, folders).
- P1: the golden made-up bill gives gross amount, pay by = letter date + 14, both numbers in the reference with labels, pay to, BIC, IBAN without spaces; a recorded answer with a made-up IBAN or amount not in the text leaves that field empty; the local request snapshot is unchanged.
- P2: Read again with a recorded answer keeps every corrected field; a correction written mid-read wins; a corrected Pay by moves Dom's reminder and a corrected appointment Dom's event in the "Dom Test" list and calendar.
- P3: run Dom Test on the iPhone simulator (`scripts/run-app.sh`): open the fixture bill, correct Pay by, add an IBAN, see "You corrected this".
- P5: in the iPhone simulator with a fake online reader, on a copy of the made-up letters, Sort a folder: progress "on this iPhone", untick one, Apply, see the files renamed and moved in Files, Undo puts them back.
- **Owner only:** read one real bill with a Mistral key in Dom Test and compare the fields; read the key page and first open words; update the App Store description and App Privacy answers.

## Deviations
- P1: Mistral 5 Flash's id is `mistral-5-0-flash`. Mistral's model page (19 Dec) lists `mistral-5-flash` and `mistral-5-0-flash` for v5.0, public preview, $0.21 / $0.60 per million tokens; no dated id exists. The versioned id is pinned; the page doesn't label which is the alias, so that part is unconfirmed.
- P1: Anthropic allows 16 fields with `anyOf` or a type list and 24 optional ones per schema; Mistral publishes no limits. Instead of merging the payment fields into one object, `summary`, `payTo`, `iban`, `bic` and `reference` are plain strings, empty for none (12 union fields in all). A test keeps the schema within both limits.
- P1: the new fields are required in the schema but a missing one in the answer is left empty, never a retry (the old fields stay required), so old recorded answers and fakes still read.
- P1: an online answer's `payTo` isn't defaulted to the sender; a failing one leaves the GiroCode off until P2/P3 let the owner add it. Payment details are kept when any of IBAN, BIC, pay to, reference or direct debit checks out.
- P1: the made-up register fee bill lives in `GoldenLetterTests` (not the live eval list), and the local request snapshot is `GoldenAnswers/local request.txt` (already excluded from the test target).
- P2: the corrections are laid over the `ReadResult` before `ReadAgainUpdate` runs, not inside it; the same moment (right before the write), one place for the first read and Read again. A corrections file still coming from iCloud throws `DetailsStore.WaitingForICloud` there, after the model call, so the letter shows as syncing and is read on a later pass.
- P2: one rule set (`Corrections.applied(to: CorrectableFields)`) serves the details and a `ReadResult`, so the display overlay also writes a "Pay …" to-do again when sender or amount is corrected. A removed sender in a read keeps the model's (a read always has one). A corrected IBAN also drops the BIC read with the old one. A corrected appointment survives a corrected pay-by day only when it is newer; a corrected object-by never replaces a corrected pay-by (including a removed one).
- P2: `DetailsEdit` keeps `sender` read-only (for the live file name) and drops amount and due date. Until P3's block lands, the app's Edit has no From, Amount or Due date field; the file's name now comes from the saved details, so an Edit never renames back an older From.
- P2: `SearchMatch.DetailField` gets `.summary` ("Summary"); the label is in `SearchView`.
- P3: corrections are laid over the details in `Library.refresh` (DomCore), not view by view, so the letter page, Payment and GiroCode, Inbox chips, Upcoming and search all read corrected values; `Library.corrections` tells the rows which fields are yours. `PaymentSection.swift` and `InboxRow.swift` needed no change.
- P3: the fields block is one list row holding the rows (hairlines between them) so one sheet serves it and the same view fits a card on "Letter saved". It hides while a letter is being read. The Details section keeps a "Full sender" row when it differs from From, so that text isn't lost.
- P3: which rows show: From, Amount and Pay by always; Pay to, IBAN and Reference when the letter is To pay or has a value; Object by when an online AI read the letter or has a value (a local read never sets it); Appointment when there is a due day. A letter whose block lacks a row can't add that field (a local read's object-by day). Not in the plan.
- P3: the UI test adds a missing IBAN by editing its copy of the fixture's details, not a new fixture letter (the other tests count the fixture's letters), and corrects the IBAN and checks the file (a date picker in a sheet is too flaky to drive); there is no UI test of the "Letter saved" screen because it needs the camera. Both screens were checked by compiling only.
- P3: "Reminder moved to 18 Dec" shows when Dom's reminder exists and the due day changed (an object-by correction that moves a decision letter's reminder changes the due day too).
- P4a: the key page lives in `Apps/Dom/Reading/KeySheet.swift` (`KeyPage`), so the retention line and the "Mistral's terms" link (legal.mistral.ai/terms, where mistral.ai/terms leads) are there, not in `ReadingSettings.swift`. `ReadingChoiceModel` needed no change (`choose` already writes the household's choice).
- P4a: the Mac's Health and Me papers page names whichever local reader this Mac has ready, in Dom's order (Dom's own AI, Ollama, Apple's AI), not only Apple's AI, since that is the one that reads them; it shows only when this Mac reads (another Mac's reader isn't set up from here). Download goes on to "Getting Dom's AI", whose meanwhile line then says the online AI reads and Health and Me papers wait.
- P4a: the iPhone page's title is "Health and Me papers stay on your devices". The iPhone question shows the household's reader selected when there is one, like the Mac's; Your Mac picks the Mac's own reader (Dom's own AI or Ollama).
- P4a: UI tests cover the iPhone question and the key page words; the Mac's screens are checked by compiling only (UI tests run on the iPhone).
- P4b: the README's "How it works" diagram node and the "What you get" row also change ("The AI you choose"), since they said only a local model reads. The landing page's "At your desk" Settings drawing and its "Pick the model that reads" step still show only Ollama and Dom's own AI; true for that state, not a privacy sentence, so left for the owner. The privacy page says health and ID papers stay local "by default" (the folder list can change).

- P5a: the sort run shares one `reread` with Read again (`readAgain` now wraps it), so the gate, corrections and `ReadAgainUpdate` (`asked: nil`) are the same code. A sort run reads no cards; `ReadAgainUpdate` still marks a filed letter for cards, so the reading Mac reads them later. The Finder tag step (`done.tagged`) is Mac-only.
- P5a: the time limits and Cancel (`stopSortRun`) are checked between letters; a letter being read finishes or times out first. "No letter done" means no letter read again: letters skipped or failed don't reset the 2-minute clock. A block (no key, the AI away) ends the run at once; the rest count as not read.
- P5a: a name with " (2)" from an earlier clash counts as fitting while the place stays; a suggested folder whose top folder isn't there keeps the place (only the name can change); a missing subfolder below an existing top folder is "New" and made at Apply. Apply is `Filer.apply` (in `FolderSort.swift`) and refuses a letter that isn't filed.
- P5a: the Mac path's `requestReadAgain(for:now:)` asks only filed letters with no request waiting; `withdrawReadAgain(for:asked:)` takes back only requests still at that time, so an owner's own Read again stays.
- P5b: `DomUITests/SortFolderTests.swift` wasn't written in P5b (compile-only budget); the series review added it.
- P5b: the off line has two more forms the plan didn't name: an iPhone whose household chose a Mac-only AI ("Open Dom on your Mac to sort here.") and the Mac ("Choose how Dom reads in Settings › Reading to sort here."). When every letter was read again in the last day the sheet says so and offers **Show Suggestions** instead of reading.
- P5b: Cancel (and leaving the sheet) closes it; the read stops after the letter being read and letters already read keep their new details. Nothing moves. The progress number is the letter being read; letters skipped without a read don't move it.
- P5b: the Mac path checks the letters every 5 seconds through the app's refresh; a request answered with a failure counts as not read. Apply's "stayed" sentence is the Undo toast's message; when nothing moved it is a notice ("Nothing was moved"). Sort shows in the ⋯ menu only when the folder holds Dom's filed letters.
- Series review: `DomUITests/SortFolderTests.swift` added (fake reader: confirm, list, untick, Apply, Undo; run on the iPhone 17 Pro Max simulator). Undo of filings (Sort, File, Move) now goes letter by letter, as Tidy up's does, and says how many stayed. Dom's own AI loads its model once when Sort's Sorter and the one for new letters ask together. Apply's recheck lays the owner's corrections over, as the list did.
## Rule gaps
- After P2 (applied when the code lands): `.agents/skills/dom-folder/SKILL.md` — "`.dom/corrections/<id>.json` goes only through `CorrectionStore`, written by the apps only, never deleted; the reader only reads it and applies it before writing details."
- In P2: `.agents/skills/dom-folder/SKILL.md` `appointment` line — "`appointment` is written by the reader on every read and by the apps only through `DetailsEditor.correct` (a corrected appointment, which also moves Dom's own event) or cleared when the due date changes."
- After P1: `.agents/skills/sorter/SKILL.md` — "`readsEverything` is set only for an online reader; a local reader's request must stay byte-identical (snapshot test)."
- After P5: `.agents/skills/dom-folder/SKILL.md` — "A filed letter is renamed or moved only through `Filer`, on the owner's own edit, Move to…, Tidy up or an applied Sort list."
- `AGENTS.md` non-negotiable already updated on this branch.
