---
status: implemented
---

# Topic folders, sender labels, a payment mark and a tidy-up
**Date**: 2026-11-29
**Status**: Implemented 2026-11-29 (on feat/topic-folders, not merged)
**Touches**: docs/decisions/2026-11-29-topic-folders.md, docs/decisions/2026-11-29-subfolders-and-labels.md (amended), docs/how-it-works/sorter.md, docs/how-it-works/inbox-and-filing.md, docs/how-it-works/folders-and-search.md, docs/how-it-works/dom-folder.md, docs/how-it-works/mac-app.md, docs/design/screens.md, .agents/skills/dom-folder/SKILL.md

Five phases, each its own pull request: data in `DomCore`, the sorter in `DomSorting`, the screens in `Apps/Dom`, the tidy-up guesses in Dom Sorter (moves nothing), then the tidy-up moves in `DomCore` and the apps with their own risk review. Phases 1–4 ship without moving any existing letter.

## TL;DR
- Subfolders become topics from a list per area; senders become labels (decision 2026-11-29-topic-folders).
- Topic list lives in `.dom/topics.json`: Dom's own data, grow-only, synced by iCloud.
- Missing file = the starter list; any change writes the whole list; iCloud conflicts merge by union.
- A topic folder Dom makes (filing into a new topic, New subfolder) joins the list. That is the "confirm once".
- Work is `Work › <employer> › <topic>`; employers are the folders under Work; work topics are one shared list.
- The model picks from an enum of list places (not disk folders); `newSubfolder` is a new topic, never a company (except directly in Work: a new employer).
- Old sender folders drop out of the model's choices.
- The sender is always the first label, even when it is part of the folder.
- New details field `payment` (`toPay` / `paid`, missing = none) plus `paymentByOwner` (only `true`). Schema stays 1.
- The model sets the mark; To pay without a to-do gets "Pay <sender> <amount>".
- Owner switches it from the letter screen; Paid turns Dom's reminder off, To pay makes sure there is a to-do.
- Read again sets the mark only when the owner never switched it.
- Tidy-up: Dom Sorter guesses a topic per letter in an old folder (local model, saved text) into `.dom/tidy.json`; it never moves.
- The apps group the guesses into cards "Move N letters from Car › Kestrel to Car › Insurance"; a tap moves them through `Filer`, adds the label "Kestrel", with Undo.
- Old apps and the old sorter keep the new keys (unknown keys are kept); install apps first, then the sorter.

## Context
Car insurance letters ended up in four sender folders because the model named a new subfolder after the company; a payment letter wasn't marked because "payment" competed for the 3 label spots. The owner decided (2026-11-29, mine): topics, not senders; a starter list per area that grows with his confirmation; Work by employer then topic; a fixed payment mark; a suggested tidy-up per old sender folder, only on his tap. Today `ReadingRequest` gives the model every folder on disk as an enum plus one free new name, and `ModelAnswer` even prefers a child folder named like the sender: both make sender folders.

## Constraints
- Rules: `AGENTS.md` (always-on), `.agents/skills/dom-folder/SKILL.md` (every phase: Filer, FolderEditor, FolderPath, LabelTags, PathUpkeep, DetailsEditor), `.agents/skills/opening-documents/SKILL.md` (only if a phase opens a document; none planned).
- Packs: none listed in `docs/stack.md`.
- Craft skills: `sv:security-basics` (Phases 2 and 4: model output from untrusted letters; moving files), `sv:accessibility` and `sv:writing` (Phases 3 and 4: chips, mark control, picker, tidy-up card, every word).
- Non-negotiables that carry weight here: documents never leave the devices (Ollama on localhost only, the tidy guess included); never delete or overwrite an original; the sorter renames only inside Inbox, at most once, and never moves or makes folders (the tidy guess only writes `.dom/tidy.json`); moves go through `Filer`, never replace (" (2)"), empty folders stay; never pay, sign or reply (the mark only reminds); Apple's apps keep their data (the mark lives in Dom's details; only Dom's own reminder is switched); English everywhere; logs hold short IDs, counts and states, never folder names, topics, labels, text or amounts.
- Contract risk areas: **moving people's data** (Phase 5 tidy-up moves filed letters; Phase 1 topic join on folder creation; Phase 3 File all into list topics if the owner agrees, see Decision 14). **Sending data to another service**: none added. Phase 5 ends with a `review` security-lens pass on its diff before its PR.
- Details, `topics.json`, `tidy.json` and Finder tags are a shared contract between the sorter, the iPhone app and the Mac app. Install order: apps first, then the sorter (Verification).
- UI tests run on "iPhone 17 Pro Max" against a copy of `DomUITests/Fixture/Dom`; tests never touch the real Dom folder, real Reminders or Calendar (Dom Test list and calendar, fakes in unit tests).

**Security Step 1 — who could be hurt, and how:**
1. A letter steers the model into a path or a company topic → the folder is an enum of list places; the one new name is a single cleaned part (no `/`, `›`, leading dot, Inbox, ≤ 40 characters), dropped when it matches the sender or full sender (either containing the other, ignoring case), allowed as a company only directly inside the employer area.
2. The tidy-up moves the wrong letters → nothing moves without a tap; only Dom's own letters with details, state `filed`, whose details still say the card's `from` folder at the moment of the tap (re-read per letter); the owner's own files never; each move through `Filer` (coordinated, never replacing); Undo for 8 seconds; the old folder stays, even when empty; Dom deletes nothing.
3. A confirmed topic is lost in an iCloud conflict → `topics.json` only grows and conflict versions merge by union.
4. An old app or the old sorter erases the mark → `DetailsStore` keeps keys it doesn't know; an unreadable `payment` value reads as not set and stays in the file.
5. Logs: counts and short IDs only, also in the tidy guess.

## Approach

### Topic list (`DomCore/TopicList.swift`, `.dom/topics.json`)
- Value `TopicList { topics: [String: [String]] /* area → topics */, employerArea: String /* "Work" */, workTopics: [String] }`. `static let starter` holds the decision's list: Car: Insurance, Repairs & Service, Tax & Fees, Purchase & Leasing, Fines · Apartment: Rent, Energy, Internet & Phone, Insurance, Building · Health: Insurance, Bills, Results & Prescriptions · Bank & Tax: Bank, Tax, Pension, Insurance · Other: none · work topics: Payroll, Contract, Expenses, Certificates.
- File (schema 1): `{"schema":1,"topics":{…},"employerArea":"Work","workTopics":[…]}`. Missing or broken → `starter`. A newer schema → read as `starter`, never written. Written whole, atomically, through `Coordinated.replace`.
- `TopicStore(folder:)` in DomCore: `read()`, `add(_ topic: FolderPath)` (adds when the path is at topic level and not on the list, case-insensitively; writes only when something changed), `renameArea(_:to:)`. Read and write both resolve iCloud conflict versions by union per area, like `DetailsStore.read` does (same `ConflictVersions` seam; a version not on this device yet that is newer → read what is here, write nothing, like details). Siblings iCloud may make when two devices create the file before syncing (`topics 2.json`) are unioned in on read and never deleted. While only the iCloud placeholder is here (`.topics.json.icloud`, `CloudPlaceholder`), read = starter, ask iCloud for it, and write nothing (a write would replace the real list). A write keeps top-level keys it doesn't know (like details). Grow-only: nothing in this round removes a topic; an old area key left by a rename and brought back by a union is harmless (no top folder has that name).
- Places, worked out from the list plus the folders on disk (`DomFolder.folderPaths()`): for each top folder `A` ≠ employer area: `A` and `A/<topic>` for each topic of `A` (an area not in the file has no topics yet); for the employer area: `Work`, `Work/<e>` for each folder under Work on disk, `Work/<e>/<topic>` for each work topic. A place need not exist on disk; where a folder on disk differs only in case or cleaned characters, the place takes the disk spelling (`FolderPath.matched(in:)`), so `Car/insurance` made in Finder is the place, never an old folder next to it.
- `isOnList(path)`: the path is a place (ignoring case). `isOldFolder(path)`: a folder below a top folder that is not a place (`Car/Kestrel`, `Car/Insurance/Kestrel`, `Work/Norvik GmbH/Misc`). A top folder and `Work/<e>` are never old.
- `FolderEditor.addSubfolder` (used by New subfolder and by `Filer` when it makes a folder) calls `TopicStore.add` after the folder is made, when it is at topic level (`A/<x>` with `A` ≠ employer area, or `Work/<e>/<x>`). A new employer (`Work/<x>`) needs no write: employers are the disk. So "confirm once" = the folder Dom makes on the owner's tap. A topic write that fails or has to wait for iCloud never fails the folder or the filing (logged as a count); that folder then stays an old folder (accepted gap, rare).
- Known limit: filing into a folder that already exists but isn't on the list (made in Finder, or an old sender folder a letter was suggested before Phase 2) joins nothing; Dom only treats folders it makes as confirmed.
- `FolderEditor.rename` of a top folder calls `TopicStore.renameArea` (and moves `employerArea` when it was Work).

### Payment mark (`DocumentDetails`)
- `public enum PaymentMark: String, Codable { case toPay, paid }`; `payment: PaymentMark?` (missing = none); `paymentByOwner: Bool?` written only as `true`. Both added to `CodingKeys` and decoded with `optional(...)`, so an odd value reads as not set and is kept as it was. Old apps and the old sorter keep both keys (`DetailsStore.write` keeps unknown keys).
- `DetailsEditor.setPayment(_ mark: PaymentMark?, for item:, syncing:)`: re-reads, sets `payment` and `paymentByOwner = true`, then:
  - `toPay` with no to-do → to-do "Pay <sender> <amount>" (amount when known; sender else "Pay this letter"), saved through the existing `save(_:for:syncing:)` path, so the reminder follows today's rules (a turned-off reminder stays off).
  - `paid` with Dom's reminder → `setReminder(false)` (removes only Dom's own reminder, remembered as `reminderOff`).
  - `toPay` while `reminderOff` is set → `setReminder(true)`: the owner's tap on To pay means "remind me", whatever turned it off (no hidden memory of why it was off).
  - A due date already past: the to-do is written, no reminder is made (same as decision 2026-11-28-no-to-dos-for-past-dates); the owner can still switch it on by hand.
  - The mark is written first; when Reminders access is off (`setReminder` returns `nil`) the mark stays and the reminder is left as it was.
  - none → only the mark.
  - The to-do text and calendar event stay as they are in every case.

### Sorter (`DomSorting`)
- `ReadingRequest(places:, folders:, labels:, today:)`: `suggestedFolder` is an enum of `places` (top folders always kept, cap 100). Hints for top folders stay (`DomFolder.builtInFolders`). Prompt changes:
  - "Folders are topics, never companies: pick the topic where it lives. Car insurance goes to Car/Insurance, whoever sent it."
  - "newSubfolder: a new topic inside suggestedFolder, 1 to 3 words, only when no listed topic fits; never a company or person. Directly inside Work it is the employer's name."
  - "payment: toPay when the owner has to pay this, paid when it says it is paid, none otherwise."
  - "labels: up to 3; the sender is added for you, so give a person or a topic."
  - New required field `payment` (enum `toPay`, `paid`, `none`).
- `ModelAnswer.validate(…, places:, folders:, …)`:
  - `suggestedFolder` not in places → Other, new name dropped (as today).
  - The "child named like the sender" rule now applies only directly inside the employer area (`Work/<e>`).
  - `newSubfolder` is kept only when the parent is a top folder or `Work/<e>`, it passes `FolderPath.cleanName`, and (outside the employer area's top) it does not match the sender or full sender (either containing the other, ignoring case, for names of 4+ characters). Equal to a listed topic → that topic.
  - `payment` must be one of the three, or the answer is retried.
  - Labels: the sender first when `LabelRules.clean` accepts it, even when it is a folder part; then the model's labels with today's rules; dedupe; 3.
  - To pay with no to-do → "Pay <sender> <amount>" (amount in `en` currency format).
  - `ReadResult` gains `payment: PaymentMark?`.
- `Sorter.apply(_:)` writes `payment`. In `readAgain`, when `paymentByOwner == true`, the mark and the to-do are left as the owner set them; otherwise the new mark is written. New letters: unchanged flow (to-do → reminder, due date → event).
- `Sorter.ask` reads `TopicStore.read()` and `folderNames()` for each letter, so a topic confirmed on the iPhone is used on the next letter.

### Tidy-up
- **Guess, on the Mac** (`DomSorting/TidyUpkeep.swift`, `TopicGuess.swift`): after the Inbox pass and read-again requests, only when nothing waits and Ollama answers, at most 20 letters per 10 minutes on its own timer (`lastTidy`, not `lastUpkeep`, since it runs at the end of the pass). Between letters it stops as soon as a rescan was requested (`passRequested`) or the Sorter is paused, so a new scan never waits behind the tidy guesses; each call uses the settings' answer timeout. Candidates: Dom letters with details, state `filed`, in an old folder whose area has topics (Other and owner-made areas without topics are skipped, no call), with no guess for their current folder and topic list. One small model call per letter:
  - system: "Pick the topic folder for this letter from the list, or none";
  - user: sender, type, subject and the first 2,000 characters of `.dom/text/<id>.txt` inside `<document>` tags (no text → details only);
  - schema `{topic: enum [topics…, "none"]}` with the old folder's area topics (work topics under `Work/<e>`). One retry on a bad answer; still bad → no guess, tried again after a restart (in memory, like `unrenderable`).
  - The guess goes to `.dom/tidy.json`, written only by Dom Sorter (whole, atomic): `{"schema":1,"guesses":{"<id>":{"folder":"Car/Kestrel","topic":"Insurance"|null,"list":"<hash of that area's topics>"}}}`. A guess whose letter left that folder is pruned on the next write; a `null` guess is asked again when the area's list hash changes. Never moves, renames or tags anything.
- **Show, in the apps** (`DomCore/TidyPlan.swift`): `TidyPlan.suggestions(library:, topics:, guesses:) -> [TidySuggestion]`. Each `TidySuggestion` is `(from: FolderPath, to: FolderPath, ids: [DocumentID])`: the letters whose details still say `from`, state `filed`, with a guess for that folder; target = the area (or `Work/<e>`) plus the guessed topic, matched to disk spelling; a `null` topic gives no card; a target that matches `from` (ignoring case) gives no card, so a letter is never moved onto its own folder; `isNew` when the target folder doesn't exist yet. Ordered by count. One card per (from, to); a folder split over two topics gives two cards. A missing or broken `tidy.json` → no cards.
- **Move, on the owner's tap** (`DomCore/Tidier.swift`): `move(_ suggestion:, items:) -> TidyResult { filings: [TidyFiling], left: Int }`. For each letter:
  - re-read details; skip unless state `filed`, `folder == from`, and the file was found in `from` (`item.folder == from`; `Library` also finds a letter by name in another folder);
  - `Filer.file(item, in: to)` (makes the topic folder when new; it is already on the list); a throw counts the letter in `left` and the loop goes on;
  - then put the old folder's last name first in `labels` (`LabelRules.clean`; dropped if invalid; dedupe; cap 3, so the last one goes); a label write that fails (e.g. waiting for iCloud) keeps the move and counts nothing extra;
  - on the Mac, mirror label tags at once (iPhone: upkeep within 10 minutes).
  - `undo(_:)` → per letter `Filer.undo([filing])`, going on past one that fails (today's `Filer.undo` stops at the first throw), then restores the labels it changed when they are still what it wrote; returns how many stayed. Only the letters that moved are in the filings, so Undo after a partial move puts back exactly those.
  - `AppModel`'s Undo for a tidy-up calls `Tidier.undo` (the toast's `UndoOffer` carries the tidy result), not `Filer.undo`, so the labels come back too.
  - Empty `from` stays.
- Old letters at the top of an area or directly in `Work/<e>` are not old folders and get no card in this round.

### Screens (layout per `docs/design/screens.md`)
- **Inbox card**: folder chip as today; "New" now means "not on disk and not on the list" (a new topic or employer): `→ New · Car › Parking`. A list topic whose folder isn't made yet shows plain `→ Car › Insurance`. A suggestion that exists on disk but isn't on the list (an old folder from a read before Phase 2, or one made in Finder) shows plain as today and joins nothing. Mark chip after the folder chip: `To pay` (`creditcard`, ink on Paper) or `Paid` (`checkmark.circle`, muted words); none → no chip. VoiceOver: "Payment: to pay."
- **Letter screen**: in the summary card, under the Amount/Due chips, a **Payment** menu button showing `To pay`, `Paid` or `No payment`; the menu lists the three with a checkmark on the current one. Saves at once, selection haptic, disabled while saving; a failed save shows the existing "Couldn't save" notice; while waiting for iCloud, the existing waiting message. Filing (in Inbox): Folder control as today; button `File in Insurance`, `File in new topic “Parking”`, or `File in new employer “Acme GmbH”`; under a new one a muted line "Parking joins the topics for Car, so Dom can use it next time." Filed letters: "Move to …" from Read again as today, with the same new-topic wording.
- **Folder picker**: Suggested on top; the tree is folders on disk plus list topics not made yet (muted "Made when you file"); old folders still listed (it's the owner's disk). New folder… footer: "A new folder in Car joins its topics." (in Work directly: "A new folder in Work is an employer.").
- **File all as suggested**: files letters whose suggestion exists on disk and, if the owner agrees (Decision 14), list topics not made yet; never a new topic or employer. With Decision 14 both `AppModel.fileableAsSuggested` and `Filer.fileAllAsSuggested` (which re-checks "exists on disk" today) change, and so does the `dom-folder` rule "File all as suggested … never make one".
- **Tidy-up card**: Surface card, `folder.badge.gearshape` icon.
  - Text: "Move 4 letters from Car › Kestrel to Car › Insurance"; muted line "They get the label “Kestrel”. Car › Kestrel stays."; when the target isn't made yet, "Car › Insurance is made when you move."
  - Ink button "Move 4 letters".
  - It shows in Folders under the top folders as a **Tidy up** group (hidden when none), and at the top of the old folder's own screen.
  - States: ready; moving (progress in the button, card disabled); done (the card leaves, "Moved 4 letters to Car › Insurance" toast with Undo for 8 seconds, success haptic); partial ("Moved 3 of 4 letters. 1 stayed in Car › Kestrel." notice); none (hidden).
- **Folder and label cards**: the mark joins the muted line ("30 Nov 2026 · €84.20 · To pay").
- **Mac**: the same card and control; sidebar under Folders: "Tidy up" with its count (hidden when none), opening the Tidy up list in the middle column.

### Alternatives ruled out
- Topics as the folders on disk: old sender folders would keep being offered.
- Topic list inside each details file: no single list.
- Starter folders made on disk up front: makes folders without a tap.
- Re-reading old letters for the tidy-up: would overwrite the owner's edits silently.
- Rules matching type words to topics: brittle across German letters.
- A per-letter `tidyTo` field in details: many writes and conflicts; one sorter-only file has a single writer.
- A "Payment" label: the decision says fixed mark.

## Files

### Phase 1 — Data (`DomCore`)
- `Packages/DomCore/Sources/DomCore/TopicList.swift` — new: starter list, places, `isOnList`, `isOldFolder`, `TopicStore` (read, add, renameArea, union merge).
- `Packages/DomCore/Sources/DomCore/DomFolder.swift` — `topicsURL` (`.dom/topics.json`), `tidyURL` (`.dom/tidy.json`).
- `Packages/DomCore/Sources/DomCore/DocumentDetails.swift` — `PaymentMark`, `payment`, `paymentByOwner`.
- `Packages/DomCore/Sources/DomCore/DetailsEditor.swift` — `setPayment`.
- `Packages/DomCore/Sources/DomCore/FolderEditor.swift` — topic join in `addSubfolder`, area rename in `rename`.
- `Packages/DomCore/Sources/DomCore/DetailsStore.swift` — expose the conflict-resolution helper to `TopicStore` if needed (internal).
- Tests: `TopicListTests.swift` (new), `DetailsStoreTests.swift`, `DetailsEditorTests.swift`, `FolderEditorTests.swift`, `FilerTests.swift`.
- `docs/how-it-works/dom-folder.md` — Planned lines: `topics.json`, `tidy.json`, `payment`, `paymentByOwner`.

### Phase 2 — Sorter (`DomSorting`)
- `Packages/DomCore/Sources/DomSorting/ReadingRequest.swift` — places enum, prompt lines, `payment` field.
- `Packages/DomCore/Sources/DomSorting/ModelAnswer.swift` — new-topic rules, sender rule only in Work, sender label first, `payment`, To pay to-do.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — pass places and topics; apply `payment`; Read again respects `paymentByOwner`.
- Tests: `ReadingRequestTests.swift`, `ModelAnswerTests.swift`, `SorterTests.swift`, `ReadAgainTests.swift`, `OllamaLiveTests.swift`.
- `docs/how-it-works/sorter.md` — Planned lines.

### Phase 3 — Screens (`Apps/Dom`)
- `Apps/Dom/AppModel.swift` — `suggestion(for:)` "new" from the topic list; `setPayment`; file-all filter; topics loaded with the library.
- `Packages/DomCore/Sources/DomCore/Filer.swift` — only with Decision 14: `fileAllAsSuggested` also files into list topics not made yet (test in `FilerTests`); `.agents/skills/dom-folder/SKILL.md` rule amended in the same PR.
- `Apps/Dom/Theme/DomTheme.swift` — `Chip.payment(_:)`.
- `Apps/Dom/Inbox/InboxRow.swift` — mark chip; label text.
- `Apps/Dom/Document/SummaryCard.swift` — Payment menu.
- `Apps/Dom/Document/PaymentControl.swift` — new: the menu button and its states.
- `Apps/Dom/Document/FilingSection.swift` — new topic / new employer wording and line.
- `Apps/Dom/Document/FolderPicker.swift` — list topics not made yet; form footer.
- `Apps/Dom/Folders/FolderDetailView.swift` — `DocumentCard` mark in the muted line.
- `Apps/Dom/Folders/LabelView.swift` — same card line (if it has its own card).
- `DomUITests/Fixture/Dom/.dom/*.json` — `payment` on two fixture letters (one To pay, one Paid).
- `DomUITests/InboxFlowTests.swift` — mark chip, switch the mark, new-topic wording.
- `docs/how-it-works/inbox-and-filing.md`, `folders-and-search.md`, `mac-app.md`, `docs/design/screens.md`, `CHANGELOG.md`.

### Phase 4 — Tidy-up guesses (`DomSorting`; moves nothing)
- `Packages/DomCore/Sources/DomSorting/TopicGuess.swift` — new: request, schema, validation.
- `Packages/DomCore/Sources/DomSorting/TidyUpkeep.swift` — new: candidates, cap, cache, writes `tidy.json`.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — run `TidyUpkeep` after the pass when idle; own timer; stop on rescan.
- Tests: `TopicGuessTests.swift`, `TidyUpkeepTests.swift` (DomSorting).
- `docs/how-it-works/sorter.md`, `dom-folder.md` — `tidy.json` lines; `CHANGELOG.md`.

### Phase 5 — Tidy-up moves (`DomCore` + `Apps/Dom`; risk area)
- `Packages/DomCore/Sources/DomCore/TidyPlan.swift` — new: `tidy.json` reader, `TidySuggestion`, grouping.
- `Packages/DomCore/Sources/DomCore/Tidier.swift` — new: move, label, undo.
- `Apps/Dom/Folders/TidyCard.swift` — new: the card and its states.
- `Apps/Dom/Folders/TidyUpView.swift` — new: the list (Mac middle column).
- `Apps/Dom/Folders/FoldersView.swift` — Tidy up group.
- `Apps/Dom/Folders/FolderDetailView.swift` — card at the top of an old folder.
- `Apps/Dom/Mac/MacRootView.swift` — sidebar row.
- `Apps/Dom/AppModel.swift` — `tidySuggestions`, `tidy(_:)`, undo through the existing toast.
- `Apps/Dom/Root/Routes.swift` — `Route.tidyUp`.
- Tests: `TidyPlanTests.swift`, `TidierTests.swift` (DomCore).
- `DomUITests/Fixture/Dom/Car/Kestrel/` — two made-up filed letters, details, and a fixture `.dom/tidy.json`.
- `DomUITests/InboxFlowTests.swift` (or new `TidyUpTests.swift`) — move and undo.
- `docs/how-it-works/*.md`, `.agents/skills/dom-folder/SKILL.md`, `CHANGELOG.md`.

## Steps

### Phase 1 — Data
- [x] 1. `dom-folder.md`: Planned lines for `topics.json` (starter, grow-only, union merge, missing = starter), `tidy.json` (Dom Sorter only, derived), `payment`, `paymentByOwner`.
- [x] 2. `TopicList` + `TopicStore` + `DomFolder` URLs. Tests:
  - missing, broken and newer-schema files read as starter;
  - `add` is case-insensitive and writes only on change;
  - a conflict version adds topics (union) on read and on write; a newer version not on the device blocks the write;
  - a `topics 2.json` sibling is unioned in and left in place;
  - only a placeholder here → starter, `add` writes nothing;
  - an unknown top-level key survives a write;
  - `Car/insurance` on disk is the place `Car/Insurance`, not an old folder;
  - places for a disk with `Work/Norvik GmbH`;
  - `isOldFolder` for `Car/Kestrel`, `Car/Insurance/Kestrel`, `Work/Norvik GmbH/Misc`, never `Car`, `Work/Norvik GmbH`, `Car/Insurance`;
  - an added top folder (no topics).
- [x] 3. `FolderEditor`: `addSubfolder` joins topic-level folders (not employers); `rename` renames the area key and `employerArea`. Tests in `FolderEditorTests`, `FilerTests` (filing into a new topic adds it; filing into an existing old folder adds nothing; a topic write that can't happen still files the letter).
- [x] 4. `payment` / `paymentByOwner` in details; `DetailsEditor.setPayment` (to-do filled for To pay; Paid turns Dom's reminder off; To pay turns it on when off; past due date → to-do but no reminder; access off → mark saved, reminder unchanged; none changes only the mark). Tests in `DetailsStoreTests` (old file without the keys; unknown value `"partly"` kept on write; old-schema writer keeps `payment`), `DetailsEditorTests` (fake `ToDoSyncing`).

### Phase 2 — Sorter
- [x] 1. `ReadingRequest`: places, prompt lines, `payment` field. Tests in `ReadingRequestTests` (old folders not in the enum; places past 100 keep top folders).
- [x] 2. `ModelAnswer`. Tests in `ModelAnswerTests`:
  - new topic equal to the sender is dropped;
  - a company new name inside Work is kept;
  - a new topic under `Car/Insurance` is dropped;
  - a listed topic in another case maps to it;
  - the sender child rule applies only in Work;
  - the sender label comes first, also when it is a folder part;
  - a 4-word sender gives no sender label;
  - `payment` missing or invalid → retry;
  - To pay without a to-do gets one.
- [x] 3. `Sorter`: places from `TopicStore` per letter; `payment` applied; Read again keeps an owner mark. Tests in `SorterTests`, `ReadAgainTests`.
- [x] 4. `OllamaLiveTests` on made-up letters: a car insurance letter from a broker → `Car/Insurance`, sender label, To pay with a to-do; a payslip with `Work/Norvik GmbH` existing → `Work/Norvik GmbH/Payroll`.
- [ ] 5. `sorter.md` Planned lines. Re-export only the test sorter (`scripts/export-sorter.sh test`); prod waits for the Phase 3 apps.

### Phase 3 — Screens
- [x] 1. `AppModel`: topics with the library (refresh reads `TopicStore`), `suggestion(for:)` new = not on list and not on disk, `setPayment`, file-all filter (Decision 14).
- [x] 2. Inbox mark chip; `Chip.payment`.
- [x] 3. Summary card Payment control; Filing wording and join line; picker with list topics and footer.
- [x] 4. Folder and label card line.
- [x] 5. Fixture marks; `InboxFlowTests`: the mark chip shows, switching to Paid updates the card, new-topic button wording. Check by eye in the simulator, light and dark, largest text.
- [x] 6. Docs to Built for Phases 1–3: `inbox-and-filing.md`, `folders-and-search.md`, `mac-app.md`, `dom-folder.md`, `sorter.md`, `docs/design/screens.md`; `CHANGELOG.md`.
- [ ] 7. Owner installs the apps on the iPhone and Mac, then the prod sorter.

### Phase 4 — Tidy-up guesses
- [x] 1. `TopicGuess` + `TidyUpkeep` + `Sorter` hook. Tests in `TopicGuessTests` (enum, `none`, bad answer → retry once) and `TidyUpkeepTests`:
  - cap 20;
  - skips while Inbox or read-again waits;
  - prunes guesses for letters that left;
  - re-asks a `null` guess after the list changes;
  - no file under the Dom folder is moved, renamed or tagged (compare a listing before and after);
  - nothing is logged but counts;
  - stops between letters when a rescan is requested; areas without topics get no call.
- [ ] 2. `sorter.md`, `dom-folder.md` `tidy.json` lines to Built (done); `CHANGELOG.md` (done). Human: re-export the test sorter; run it on `~/Documents/Dom Test`; prod sorter on the owner's go (the apps don't read `tidy.json` yet, so nothing shows).

### Phase 5 — Tidy-up moves
- [x] 1. `TidyPlan`. Tests: grouping by (from, to); a folder split over two topics; stale guesses ignored; `isNew` target; own files and non-filed letters left out; missing `tidy.json` → none.
- [x] 2. `Tidier`. Tests in `TidierTests`:
  - moves only filed Dom letters still in `from`;
  - a name clash in the target becomes " (2)", nothing replaced;
  - the owner's own file in `from` stays;
  - `from` stays when empty;
  - label added first, cap 3, invalid name skipped;
  - Undo puts files and labels back;
  - partial failure counts `left` and the rest still move;
  - Undo after a partial move puts back only the moved ones and goes on past one that fails;
  - a letter whose details say `from` but whose file sits elsewhere is skipped;
  - a guess whose target matches `from` (case) gives no card (`TidyPlanTests`).
- [x] 3. Apps: `TidyCard`, Tidy up group, old-folder screen card, Mac sidebar row and `TidyUpView`, `AppModel.tidy` with toast and Undo, partial notice.
- [x] 4. Fixture `Car/Kestrel` with `tidy.json` (check existing UI tests that count folders or letters still pass); UI test: the card shows "Move 2 letters from Car › Kestrel to Car › Insurance", Move, both letters in Car › Insurance with label "Kestrel", Undo puts them back, Car › Kestrel still listed.
- [x] 5. `review` with the security lens on the Phase 5 diff (moves, coordination, logs, untrusted model output); fix findings before the PR.
- [ ] 6. Docs to Built (`folders-and-search.md`, `dom-folder.md`, `mac-app.md`, `screens.md`); add the Rule gaps to `.agents/skills/dom-folder/SKILL.md`; `CHANGELOG.md`. Owner installs the apps.

## Decisions
1. **mine** — Subfolders are topics, not senders, everywhere; the sender becomes a label (decision 2026-11-29-topic-folders).
2. **mine** — Topics come from a starter list per area that grows; the AI may suggest a new topic only when none fits, never a company; confirmed once, then it is on the list.
3. **mine** — Work is employer › topic (Payroll, Contract, Expenses, Certificates); a new employer is the only new non-topic folder the AI may suggest; no year folders.
4. **mine** — Payment is a fixed mark (To pay, Paid, none), separate from the 3 labels, set by the AI, switchable with a tap; To pay always with a to-do.
5. **mine** — Old sender folders get a suggested tidy-up per folder, labelled with the old folder's name; nothing moves without a tap; moves never replace; empty folders stay.
6. **mine** — Not in this round: learning from moves, typing own labels, moving several letters by hand.
7. **agent's (hard to undo)** — The topic list lives in `.dom/topics.json` (schema 1): missing = starter; written whole; grow-only; iCloud conflicts merged by union. Dom's own data, synced by the Dom folder.
8. **agent's (hard to undo)** — "Confirm once" = a topic-level folder Dom makes on the owner's tap (filing into a new topic, New folder… in the picker, New subfolder) joins the list. Folders made in Finder or Files don't join.
9. **agent's** — Employers are the folders under Work on disk; work topics are one list shared by every employer.
10. **agent's (hard to undo)** — Details get `payment` (`toPay` / `paid`, missing = none) and `paymentByOwner` (only `true`); schema stays 1; unknown keys and values are kept by older apps and sorter.
11. **agent's** — The model's folder choice is an enum of list places, not disk folders; old sender folders are no longer offered; the "child named like the sender" rule only stays inside Work.
12. **agent's** — The sender is always the first label when it fits the label rules (≤ 30 characters, ≤ 3 words), even when it is part of the folder (so "Norvik GmbH" finds Work and Bank & Tax letters).
13. **agent's** — Read again writes the AI's mark unless the owner switched it (`paymentByOwner`); it then also keeps the owner's to-do from that switch.
14. **mine (amends my 2026-11-29 subfolders decision)** — "File all as suggested" may make a folder for a topic already on the list (no near-duplicate risk), never for a new topic or employer.
15. **agent's** — Paid turns Dom's reminder off (as the switch does, remembered); To pay turns it on whenever it is off (no past due date); the to-do text and calendar event stay.
16. **agent's** — Owner taps To pay on a letter with no to-do → Dom writes "Pay <sender> <amount>" as its to-do, through the normal edit path (reminder per today's rules).
17. **agent's (hard to undo)** — The tidy-up is worked out on the Mac by the local model, one small call per letter from its saved text and details, at most 20 letters per 10 minutes when idle. Results live in `.dom/tidy.json`, written only by Dom Sorter. The apps group them and do the moves on a tap through `Filer`.
18. **agent's** — An old folder = any folder below a top folder that isn't a list place. Letters at the top of an area or directly in `Work/<employer>` get no card this round.
19. **agent's** — No "dismiss" for a tidy-up card this round: a card the owner doesn't want simply stays in the Tidy up group. An existing old folder can't be turned into a topic in Dom this round (New subfolder fails on a name that exists).
20. **agent's** — The old folder's name becomes the first label; with 3 labels already, the last one drops. Undo restores the labels.
21. **agent's** — Picker still lists old folders (the owner's disk) and adds list topics not made yet.
22. **agent's** — Install order: test sorter after Phase 2; prod sorter only after the Phase 3 apps are on the iPhone and Mac; Phase 4 changes only the sorter (apps ignore `tidy.json`); Phase 5 changes only the apps.

## Verification
Per phase: the contract's fast checks (`solidvibes lint . && swift test --package-path Packages/DomCore`), then the full checks (XcodeGen, DomSorter and DomSorterTest builds, Dom and DomTest for iOS Simulator and macOS, `xcodebuild test … -scheme DomTest -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max'` on the fixture copy).
1. Phase 1: unit tests above, including union merge and mark preservation.
2. Phase 2: unit tests; `OllamaLiveTests` with Ollama on this Mac; run Dom Sorter Test on `~/Documents/Dom Test` with made-up letters (car insurance from two senders → both `Car/Insurance`, sender labels, To pay with a reminder in "Dom Test"); nothing renamed outside Inbox, no folder made.
3. Phase 3: UI tests on "iPhone 17 Pro Max"; screenshots of the Inbox card (each chip state), letter screen with each mark, picker with list topics, new-topic button; light, dark, largest text. `scripts/run-app.sh` only (Dom Test, fixture copy).
4. Phase 4: unit tests (no moves by the sorter); Dom Sorter Test on `~/Documents/Dom Test` with an old `Car/Kestrel` folder → `tidy.json` filled, a listing of the folder before and after is identical; a scan dropped in while guesses run is read first.
5. Phase 5: unit tests (Tidier never replaces, partial move and Undo); UI test move + Undo on "iPhone 17 Pro Max"; security-lens review clean.
6. **Owner only**: install the apps, then the prod sorter. Scan a car insurance letter → `→ Car › Insurance`, sender label, To pay. Switch it to Paid → the reminder goes. Open Folders › Tidy up, move one old folder, check in Finder that the letters sit in the topic folder with the label tag and the old folder is still there; try Undo once.

## Rule gaps
- "`.dom/topics.json` only grows: written whole through `TopicStore`, conflict versions merged by union; nothing removes a topic." Code rule for `.agents/skills/dom-folder/SKILL.md` (end-state; applied in Phase 1's PR).
- "`.dom/tidy.json` is written only by Dom Sorter and is derived; the apps only read it. The sorter never moves a letter for the tidy-up; moves happen in the apps on a tap through `Tidier` → `Filer`." Same rule file (end-state; Phases 4–5).
- "The model's folder is an enum of list places; a new name is one cleaned part that never matches the sender, except directly in the employer area." Candidate sorter rule (end-state; Phase 2). No sorter rule file exists yet; adding one is a new rule file, so this stays here until the owner wants it.

## Deviations
- Phase 1: "old-schema writer keeps `payment`" is covered by the existing `unknownKeysAreKept` test (an old app treats `payment` as a key it doesn't know); the new test checks an odd `payment` value is kept on write.
- Phase 1: a broken (not JSON) `topics.json` reads as the starter list and the next topic Dom adds writes a whole new file over it (the plan only said "missing or broken → starter"). A newer schema is never rewritten.
- Phase 1: `DetailsEditor.setPayment` returns `Saved` (details + `toDoFailed`), like `save(_:for:syncing:)`. The iCloud conflict merge moved from `DetailsStore` into `ConflictVersions.mergeAndResolve(_:merge:)`, shared with `TopicStore`; details behave as before.
- Phase 2: `ReadingRequest(topics: TopicList, folders:, labels:, today:)` works out the places itself (instead of taking `places:`), and exposes `places`, `folders` and `employerArea`; `ModelAnswer.validate(_:places:employerArea:folders:labels:today:fallbackDate:)` takes them.
- Phase 2: the prompt also names each employer folder ("an employer; pick one of its topics below") and says "In Work, pick the employer's folder and then its topic: a payslip goes to Work/<employer>/Payroll". Without it mistral put the made-up payslip in `Work/Norvik GmbH` about half the time.
- Phase 2: `sorter.md` describes the new behavior as built (not Planned): the code is in, and the old lines would be untrue. The test sorter isn't re-exported yet (step 5 stays open).
- Phase 3: UI tests are updated and compile; they were not run, and the by-eye check in the simulator (light, dark, largest text) is left for the end-of-series run. `AppModel.place` now means "new = not on disk and not on the list", so `FolderPath.prefix` became public. The Payment menu asks for Reminders and Calendar access only when the change would touch the reminder. VoiceOver says "New topic" or "New employer" on the chip, the Folder control and the picker (fixed in the series review).
- Phase 4: the `tidy.json` shape and its reader/writer (`TidyGuess`, `TidyGuesses`, `listHash`) live in `DomCore/TidyGuesses.swift`, not in `DomSorting`, so Phase 5's `TidyPlan` reads the same type; only `TidyUpkeep` calls `write(in:)`. Rule gap 2 (tidy.json) landed in `dom-folder/SKILL.md` in this phase; its "moves happen through `Tidier` → `Filer`" half waits for Phase 5.
- Phase 4: a call that times out ends the run (the letter is marked failed in memory), so one slow model never holds the sorter for 20 timeouts; Ollama going away ends it without marking anything. The timer (`lastTidy`) is put back when nothing could be asked, so the next pass tries again.
- Phase 4: step 2's "re-export the test sorter and run it on `~/Documents/Dom Test`" and the prod sorter are human steps, left open (they join Phase 2 step 5).
- Phase 5: a letter whose name is already used in the topic folder (a file or an iCloud placeholder) stays in the old folder and is counted as stayed, instead of moving as " (2)" (the overnight brief's hard rule "if the name is taken, that letter stays and Dom says so"). `Filer` would still never replace if a file appeared between the check and the move.
- Phase 5: `Tidier.move` re-reads `topics.json`, the folders and `tidy.json` at the tap: when the old folder is no longer old or the topic is gone from its list it throws `suggestionChanged` and moves nothing ("Nothing was moved" notice); a letter whose guess changed, or that is no longer filed in the old folder or whose file isn't there, is skipped (not counted as stayed). `TidyResult` has `left`, `nameTaken` and `skipped`.
- Phase 5: letters that stayed are named in a line on the card (which stays, since they are still in the old folder) instead of a notice, so it doesn't cover the Undo toast for the ones that moved; it is announced to VoiceOver.
- Phase 5: on the iPhone the Tidy up group in Folders shows the cards themselves; `TidyUpView` (its own file) is the Mac's middle column only; no `Route.tidyUp` (nothing on the iPhone would open it).
- Phase 5: no "Not this one" on the card (Decision 19: no dismiss this round; it would need a new file the apps write).
- Phase 5: the UI test is `TidyUpTests.swift` (move + Undo, and the card on the old folder's screen); it and the existing UI tests compile but were not run. The fixture's `Car/Kestrel` letters have no to-do or due date, so Upcoming tests don't change. Step 6's docs are done; the owner's install is left. Step 5 (security-lens review) is for the reviewer.
- Phase 2 (live prompt test, mistral): the model may only choose leaf places (areas and employer folders that have topics are dropped from the enum), the prompt says "always pick the most specific folder", words the payment mark more exactly and names Internet & Phone / Energy. Code checks in `ModelAnswer.validate`: Payroll never gets a mark, a "Pay " to-do makes To pay, "No action"/"None"/"Nothing to do" to-dos are dropped. A new topic or employer is an explicit choice in the enum ("<Area>/+ new topic" for each area with topics, "Work/+ new employer"); only then is `newSubfolder` used, in that area; a listed topic ignores it. A "+ new" choice without a usable name files to its area. On the eval (3 runs, mistral) letters 01–14 scored folder 14/14, label 13/14, mark 13/14 each run; the new employer was right 2 of 3, the parking contract and vet bill went to listed topics. A live eval (`EvalLiveTests`, 17 made-up letters) is kept next to `OllamaLiveTests`.
