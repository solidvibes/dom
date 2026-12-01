---
status: implemented
---

# App redesign: Warm Studio, simpler, with first-page pictures
**Date**: 2026-11-29
**Status**: Implemented 2026-11-29 (on feat/overnight, not merged)
**Touches**: docs/design/direction.md, docs/design/system.md, docs/design/screens.md, docs/decisions/2026-11-29-design-direction.md, docs/how-it-works/dom-folder.md, docs/how-it-works/sorter.md, docs/how-it-works/inbox-and-filing.md, docs/how-it-works/folders-and-search.md, docs/how-it-works/mac-app.md, docs/how-it-works/upcoming.md, docs/how-it-works/capture.md

Replaces `docs/plans/2026-11-29-document-screen.md` (its useful parts are folded in below). Builds **after** `docs/plans/2026-11-29-subfolders-and-labels.md` is built: that plan owns folder paths, labels and filing; this one restyles their controls and keeps their behaviour and words. It also builds after `docs/plans/2026-11-29-mac-fixes.md` (it touches Upcoming's access row and `AccessPrompt`; restyle what it leaves). Six phases, each its own pull request.

## TL;DR
- New look everywhere: warm paper, ink text and buttons, flat Surface cards, more space (`docs/design/system.md`).
- Blue stops meaning "tap": ink buttons, ink switches, ink Scan button; blue is the to-do dot and selection.
- Dom Sorter writes a small first-page picture, `Dom/.dom/thumbs/<id>.jpg`, when it reads a letter and in upkeep.
- The apps show that picture on letter cards, else a drawn placeholder page; the iPhone never downloads a PDF to list it.
- Inbox: a sentence ("Good evening. 2 letters are ready to file."), cards with thumbnails, full-screen "All sorted.".
- Folders, a folder, a label, Search, Upcoming: same cards and groups, thumbnails on letters.
- Document: flat summary card (no glass), big swipeable pages, Open PDF in the toolbar.
- Open PDF opens a read-only temporary copy (Quick Look on iPhone, the PDF app on Mac); the original is never handed out.
- Edit mode keeps the pages visible above the fields.
- Due and past-due logic moves into a pure `DomCore` helper that takes `today`; UI tests stop depending on the date.
- Mac: three columns; card and pages side by side when the detail is wide; ⌘O Open PDF; Labels in the sidebar (gate).
- Last phase: motion, haptics, accessibility audits on the new states, onboarding and sheets.
- Phases: theme and parts → thumbnails (sorter) → lists → Document → Mac → polish.

## Context
The owner asked for a better-looking app: the Document screen was "minimal and boring", the Mac window needed "more love". On 2026-11-29 the owner picked direction A · Warm Studio with changes: "warm studio, but simpler and more spacing. put some visuals on cards with PDFs as well." Kept from earlier notes: the iPhone Details list ("was fine"), the summary card, Open PDF, everything Apple-native (Liquid Glass tab bar, system fonts, native motion, haptics). The design is written down in `docs/design/` and decided in `docs/decisions/2026-11-29-design-direction.md`.

A review of the earlier Document screen plan (`2026-11-29-document-screen.md`) found blockers that this plan fixes: Open PDF on the Mac handed the original to Preview (which can autosave markup into it and change its SHA-256 ID, orphaning its details), Quick Look Markup on the iPhone, UI tests tied to a fixture date that has now passed, and edit mode hiding the pages.

## Constraints
- Always-on: `AGENTS.md`. Load-bearing here: documents never leave the devices; never delete or overwrite an original; never log file names, document text or amounts (only short IDs); Apple's apps keep their data; everything in English; premium, native feel.
- Design sources (the coder reads them before each phase): `docs/design/direction.md`, `docs/design/system.md`, `docs/design/screens.md`, and the "Dom Screens" mockups page.
- Behaviour owned by `docs/plans/2026-11-29-subfolders-and-labels.md`: folder path chip and its "New" marker, folder picker, the three File button wordings ("File in Norvik GmbH", "File in new folder “Norvik GmbH”", and the read-only "Filed in Work › Norvik GmbH"), labels row (up to 3, remove only; no adding by hand), Labels section, label screen, "Label: Payroll" in search. Restyle only; never change their behaviour or words.
- Rules: no `.agents/skills/` rule files exist yet. No stack packs in `docs/stack.md` (no `## Packs`).
- Craft skills for every coder: `sv:accessibility`, `sv:writing`, `sv:design-system` (values come from `system.md`), `sv:visual` for any page; `sv:security-basics` for Phase 2 and Phase 4 (original documents, a new file type in the Dom folder).
- Layers: `DomCore` ← `DomSorting` ← `Apps/DomSorter`; `DomCore` ← `Apps/Dom`. `DueState`, `InboxSentence`, `ReadOnlyCopy` and thumbnail paths live in `DomCore`; making thumbnails lives in `DomSorting` (macOS, PDFKit).
- Contract risk areas touched:
  - **Deleting or moving people's data:** Open PDF makes a copy of an original (read only) and Dom deletes only its own temporary copies; Dom Sorter writes a new file type (`.dom/thumbs/<id>.jpg`) next to the details and removes one only when its details file is gone. Originals are only read.
  - **Sending data to another service:** none added. Quick Look's share button on the iPhone can send the copy off the device, only when the owner taps it (as Folders and Search already allow).
- Keep: Edit / Cancel / Done, the paper copy picker, the reminder and calendar switches and their "off is remembered" behaviour, Reduce Motion and Reduce Transparency fallbacks, Dynamic Type, ⌘↩ on File, the pages' "Letter, 2 pages" label, the iCloud placeholder state, `Flavor.current.toDoName` for the list name in words, the TEST badge.
- UI tests run on iPhone 17 Pro Max, the simulator that is installed. Phase 1 changes the default in `scripts/run-app.sh` and the iPhone test line in AGENTS.md's Factory checks to it. Branch `fix/accessibility-audits` makes the same change but isn't merged; merging it is the owner's call.

**Security Step 1, who could be hurt and how:**
1. Preview or Quick Look changes an original (markup, rotation, autosave) → its SHA-256 changes and its details are orphaned, or the letter is altered for good. → Open PDF always opens a copy in the system temporary folder, file mode 0444; the original URL is never passed to another app.
2. A thumbnail write clobbers something → thumbnails go only to `.dom/thumbs/<id>.jpg`, named by the content ID, written atomically through `DomFolder.writeThumbnail(_:for:)` (which uses `Coordinated.replace`); the original is opened read-only by PDFKit; a thumbnail is never a source of truth (deleting the folder just brings placeholders back). Upkeep deletes a thumbnail only when no details file exists for its ID: it is Dom's own derived file, never an original.
3. Thumbnails hold page content → they stay in the owner's iCloud next to `text/<id>.txt`, which already holds the full text; never logged, never sent anywhere.
4. Temporary copies pile up with letter content → Dom empties its own `Dom Open` temporary folder at launch, on both platforms; only that folder, never anything in the Dom folder.

## Approach

### The look (Phase 1)
`DomTheme` gets the tokens from `system.md` (paper, surface, line, ink, muted, accent, error, success, chip, thumbnail paper and lines, test badge) as light/dark pairs, with the contrast list in its header comment. `PrimaryButtonStyle` becomes ink with the pressed, disabled and busy states; a `SecondaryButtonStyle` for Open PDF and Edit. `Chip` becomes neutral (Chip fill, ink text) with kinds: folder path, to-do (blue dot), amount, due, past, label; a large variant for the summary card; padding through `@ScaledMetric`. New parts: `LetterCard`, `Thumbnail` (placeholder only in Phase 1), `SectionHeader`, `AllSortedView`. App-wide: `.tint(DomTheme.ink)` for system controls; the asset catalog's AccentColor becomes Dom blue so system selection and focus rings stay blue; Paper behind every `List` and `Form` (`.scrollContentBackground(.hidden)` plus background), Surface row backgrounds, hidden separators where cards are used. The Scan button turns ink. Lists and forms stay `List` and `Form`: they keep swipe actions, keyboard handling, the Mac grouped look and VoiceOver order; a `ScrollView` of custom views was ruled out for that reason.

`DueState` (DomCore): `DueState.of(due: Day?, today: Day, hasReminder: Bool) -> .none | .upcoming | .pastWithReminder | .past`, and `showsPastLine(details:today:) -> Bool` = to-do present, no reminder ID, `reminderOff != true`, due before today. "Was due" grey chip only for `.past`; `.pastWithReminder` shows the normal "Due …" chip (the open reminder is the to-do). "Has a reminder" = the details hold a reminder ID; Dom keeps no copy of the reminder's state (decision `2026-10-31-apple-apps-keep-their-data.md`).

### Thumbnails (Phase 2)
Agent's decision, hard to undo (a new file type in the shared Dom folder): **Dom Sorter on the Mac writes `Dom/.dom/thumbs/<id>.jpg`**, the first page rendered 240 px wide (JPEG quality 0.7, about 10–20 KB), named by the letter's content ID.
- When: in the sorter's finish step after a letter is read (from the final PDF, so a photo's PDF counts), and in the 10-minute upkeep by a new `ThumbnailUpkeep`, called from `Sorter.upkeepIfDue`: every library item with details (Inbox and needs a look included) and no thumbnail, only when its PDF is already downloaded on the Mac, at most 50 per pass (a backlog of old mail fills in over a few passes). The same pass removes `thumbs/<id>.jpg` for any ID with no details file. `PathUpkeep` is not changed (it skips Inbox).
- How: `ThumbnailMaker` (DomSorting, macOS) opens the PDF read-only with PDFKit, renders page 1 (`PDFPage.thumbnail(of:for: .mediaBox)`), encodes JPEG with ImageIO, writes it through a new public `DomFolder.writeThumbnail(_ data: Data, for id: DocumentID)` in DomCore (`Coordinated` is internal; this uses `Coordinated.replace`, creating `thumbs/` when missing) and removes stale ones through `DomFolder.removeThumbnail(for:)`. A PDF that won't render or is locked gets no thumbnail (placeholder stays); no retry loop, no log beyond the short ID.
- Never: changes the original, writes outside `.dom/thumbs/`, deletes anything but a thumbnail whose details file is gone. The details schema does not change; a thumbnail is found by ID.
- Apps: `DomFolder.thumbnailURL(for: DocumentID)` (DomCore). `ThumbnailStore` (app, shared by iPhone and Mac) loads the JPEG off the main thread into an `NSCache`; if only iCloud's placeholder (`.<id>.jpg.icloud`) is there, it starts downloading that small file, shows the placeholder page, and shows the picture after the next `keepFresh` / `Library` refresh, the same trigger that brings in downloaded details files today. `ThumbnailStore` only ever touches `thumbnailURL(for:)`. Only cards that appear trigger a fetch. The PDF itself is never downloaded to list it (decision 2 in `docs/plans/2026-10-31-app.md`).
- Alternatives ruled out: the iPhone rendering from the PDF (needs the PDF downloaded: breaks the decision above); Quick Look thumbnails from iCloud (`QLThumbnailGenerator` downloads the file on iOS); storing the picture inside the details JSON (bigger details on every sync, conflicts merge worse); the iPhone writing thumbnails for its own scans (two writers, and the ID is only final after the sorter converts photos).
- Test sorter first (`scripts/export-sorter.sh test`); the prod sorter after the owner has seen thumbnails in Dom Test. Old apps ignore the new folder.

### Lists (Phase 3)
- Inbox: `InboxSentence` (DomCore, pure, takes counts and the hour): greeting and count sentence per `screens.md`. Cards per `system.md` with `Thumbnail`. Title = sender (today: "sender · type"); line 2 = type · date; chips: folder path (the other plan's wording and VoiceOver label, unchanged) and to-do (blue dot); "Nothing to do" as muted text. Full-screen `AllSortedView` replaces `InboxEmptyView`'s content (same words: "Nothing new. Scan a letter, or share a PDF or photo to Dom."; Mac: "Nothing new. Drop PDFs or photos here to add them."). Being read: placeholder page with a shimmer (static under Reduce Motion), today's words.
- Folders: grouped Surface rows (top folders with totals, Labels, Paper copies); a folder: path line, filter chips, subfolders, letter cards by year (no chips), own files with the `doc` placeholder; label screen: cards with the folder path line; Search: cards with the match line. Upcoming: Surface groups, Today / This week / Later / No date; Dom to-dos get the blue dot; calendar colours unchanged.

### Document (Phase 4)
Keeps the `Form`; read mode, top to bottom (iPhone, and Mac when narrow):
1. **Summary card**: one `Section`, clear row background, Surface fill, radius 28, padding 24, no glass. Status line ("Ready to file", "Needs a look", "Filed in Work › Norvik GmbH" from the other plan's path); needs-a-look reason (`InboxRow.reason`) and "Check the details and fix them with Edit."; sender (`.title` semibold, tight, header trait, no line limit; none: "Sender not found" muted); type · subject (muted); "Letter of 3 Dec 2026" (small, muted); large chips Amount and Due (`ViewThatFits`: side by side, else stacked); `.past` → `clock` "Was due 15 Nov 2026" in muted. Divider. To-do with `checklist` (heading) and switch rows "Reminder in Dom list" (wording through `Flavor.current.toDoName`) and "Show on calendar"; a switch shows whenever its item exists (to-do for reminder, due date for calendar), otherwise the hint stays ("Add a to-do with Edit to get a reminder." / add-a-due-date hint as today). `showsPastLine` → "This date has passed, so Dom made no reminder. You can still turn one on." No to-do: `checkmark.circle` "Nothing to do".
2. **Labels row** (the other plan's `LabelsSection`, restyled chips: up to 3, remove only; no adding by hand). Hidden in edit mode, and when there are no labels.
3. **Pages**: iPhone `PDFView` in single-page mode with horizontal paging (`usePageViewController`), full row width, height = width × 1.414 capped at 70 % of the screen height, "Page 1 of 2" under it; Mac narrow: continuous, up to 560 pt high. iCloud placeholder state as today ("Getting the letter from iCloud…"). Accessibility label stays "Letter, 2 pages".
4. **Details** (From = `senderFull` when set, else `sender`; Type; Subject; Date; Amount) as `LabeledContent` rows on Surface: the list the owner liked.
5. **Filing**: Folder control (other plan), Paper copy, File name.
6. **File button** (other plan's wordings), ink, ⌘↩, only in Inbox and not editing; stays at the end, not pinned (the tab bar is there).

Toolbar: **Open PDF** (`arrow.up.left.and.arrow.down.right` iPhone, `arrow.up.forward.app` Mac, ⌘O on Mac), **Edit** / **Cancel** · **Done** (⌘↩ for Done in edit mode). Open PDF is disabled while the PDF is a placeholder.

**Open PDF, read-only copy**: `ReadOnlyCopy.make(of: URL, id: DocumentID) throws -> URL` (DomCore): removes Dom's own old copy at `FileManager.temporaryDirectory/Dom Open/<short id>/<file name>` if one is there (it is 0444, so permissions are reset first), then copies the original there through a new public wrapper of `Coordinated.copy` (no reading into memory), then sets `posixPermissions = 0o444`. `ReadOnlyCopy.clear()` removes only `Dom Open`, at launch, on both platforms. Mac: `NSWorkspace.shared.open(copy)`; help text "Opens a copy, so the original stays as it is." iPhone: Quick Look on the copy through a small `QLPreviewController` wrapper whose delegate returns `.disabled` for editing, so there is no Markup; its share button stays (owner-initiated). The original URL is never handed to another app: the existing Quick Look in `FolderDetailView.swift:53` (own files) and `SearchView.swift:56` also go through `ReadOnlyCopy` in Phase 4. On failure (no space): inline error "Couldn't open the letter. Check that there's space on this iPhone." (Mac: "on this Mac").

**Edit mode**: the card and labels give way to today's edit fields (`DetailsSection` and `ToDoSection` edit branches); the pages stay visible above the fields (iPhone: 280 pt high; Mac wide: unchanged on the right), so a needs-a-look letter can be read while fixed. Filing stays with the live file-name preview. The swap animates with `.smooth`, a plain change under Reduce Motion. No `numericText` on the amount (drops the earlier idea).

### Mac (Phase 5)
`NavigationSplitView` stays. Sidebar: system sidebar with symbols and muted counts; Labels section (collapsed, hidden when none) if approved at the gate; reader footer restyled. List column: the Phase 3 cards; selection shows the blue leading bar plus the system's selected state. Detail: `ViewThatFits`/`GeometryReader` switch at 720 pt: wide = summary card, Details and Filing in a left column (max 420 pt, scrolls), pages on the right filling the height (continuous `PDFView`, own scrolling); narrow = the iPhone stack. Toolbar: Open PDF (⌘O), Edit, File (⌘↩), all through `MacCommands`. Drop target: blue outline and "Drop to add to Inbox" while dragging. Minimum window 900 × 600.

### Polish (Phase 6)
Motion: zoom from card to Document (exists, iPhone); cards leave with the list's own animation on filing; "All sorted." fades and scales 0.96 → 1 (fade only under Reduce Motion); summary card swap `.smooth`. Haptics: `.success` once per filing (check that File all and the toast don't double it), `.selection` on switches and tabs, `.impact(.light)` on removing a label; none on appear. Accessibility audits on the new states (summary card, needs a look, edit mode, All sorted, a folder with subfolders, label screen). Onboarding, Letter saved sheet, Show in Upcoming, Edit Folders, access prompts and the folder picker sheet in the new look.

## Files

### Phase 1 — Theme and parts
- `Apps/Dom/Theme/DomTheme.swift` — tokens from `system.md`, contrast comment, ink primary and new secondary button styles, neutral `Chip` with kinds and large size, scaled paddings.
- `Apps/Dom/Theme/LetterCard.swift` — new: thumbnail, sender, line, up to two chips; pressed, selected, being read, needs a look; accessibility-size layout.
- `Apps/Dom/Theme/Thumbnail.swift` — new: placeholder page (thumbnail paper, three lines) and `doc` variant; real image slot used in Phase 3.
- `Apps/Dom/Theme/SectionHeader.swift` — new: heading plus muted count, header trait.
- `Apps/Dom/Theme/AllSortedView.swift` — new: full-screen "All sorted." with one line.
- `Apps/Dom/Assets.xcassets/AccentColor.colorset` — new colorset: Dom blue light/dark (selection, focus).
- `scripts/run-app.sh`, `AGENTS.md` (Factory checks) — iPhone 17 Pro Max as the simulator.
- `Apps/Dom/DomApp.swift` — app-wide ink tint and Paper background.
- `Apps/Dom/Root/RootTabView.swift` — Scan button ink; tab pill and labels per `system.md`.
- `Apps/Dom/Inbox/InboxRow.swift`, `Apps/Dom/Upcoming/UpcomingRow.swift` — switch to the new `Chip` kinds only (layout in Phase 3).
- `Packages/DomCore/Sources/DomCore/DueState.swift` — new pure helper.
- `Packages/DomCore/Tests/DomCoreTests/DueStateTests.swift` — new: none, upcoming, today counts as upcoming, past, past with reminder, past line rules (no to-do, reminder ID, `reminderOff`).
- `docs/how-it-works/inbox-and-filing.md` — the Look bullet to the new values (Built, in this PR).

### Phase 2 — Thumbnails (Dom Sorter)
- `Packages/DomCore/Sources/DomCore/DomFolder.swift` — `thumbnailsFolder`, `thumbnailURL(for:)`, public `writeThumbnail(_:for:)` (via `Coordinated.replace`) and `removeThumbnail(for:)`.
- `Packages/DomCore/Sources/DomSorting/ThumbnailMaker.swift` — new: render page 1 as JPEG data; saved with `DomFolder.writeThumbnail`.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — thumbnail in the finish step.
- `Packages/DomCore/Sources/DomSorting/ThumbnailUpkeep.swift` — new: missing thumbnails for every item with details (Inbox and needs a look included), downloaded only, 50 per pass; removes thumbnails with no details file.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — `upkeepIfDue` also runs `ThumbnailUpkeep`. `PathUpkeep` unchanged.
- `Packages/DomCore/Tests/DomSortingTests/ThumbnailMakerTests.swift` — new: makes a JPEG 240 px wide from a made-up PDF; original's bytes and SHA-256 unchanged; locked PDF → no file; second run writes nothing.
- `Packages/DomCore/Tests/DomSortingTests/SorterTests.swift` — thumbnail after reading.
- `Packages/DomCore/Tests/DomSortingTests/ThumbnailUpkeepTests.swift` — new: fills missing in Inbox, needs a look and filed folders; skips placeholders; caps at 50; removes a thumbnail whose details file is gone and keeps the others; never touches originals.
- `Packages/DomCore/Tests/DomSortingTests/FixtureThumbnails.swift` — new, skipped unless `DOM_MAKE_FIXTURE_THUMBS=1`: writes `DomUITests/Fixture/Dom/.dom/thumbs/` with `ThumbnailMaker`.
- `Packages/DomCore/Tests/DomCoreTests/DomFolderTests.swift` — thumbnail path, write replaces, remove.
- `docs/how-it-works/dom-folder.md`, `docs/how-it-works/sorter.md` — Planned → Built for thumbnails.

### Phase 3 — Lists with thumbnails
- `Apps/Dom/Theme/ThumbnailStore.swift` — new: load, cache, start downloading a placeholder thumbnail.
- `Apps/Dom/Theme/Thumbnail.swift` — show the real picture.
- `Packages/DomCore/Sources/DomCore/InboxSentence.swift` — new pure helper; `Packages/DomCore/Tests/DomCoreTests/InboxSentenceTests.swift` — greetings by hour, singular/plural, being read only, needs a look.
- `Apps/Dom/Inbox/InboxView.swift`, `InboxRow.swift`, `InboxEmptyView.swift` — sentence, cards, All sorted.
- `Apps/Dom/Folders/FoldersView.swift`, `FolderDetailView.swift`, `LabelView.swift`, `PaperCopiesView.swift` — groups and cards.
- `Apps/Dom/Search/SearchView.swift` — result cards with match line.
- `Apps/Dom/Upcoming/UpcomingView.swift`, `UpcomingRow.swift` — groups, blue dot for Dom to-dos.
- `DomUITests/Fixture/Dom/.dom/thumbs/` — thumbnails for the fixture letters (Finanzamt, Lichtwerke, the Norvik letter), made with `FixtureThumbnails` (`ThumbnailMaker`), not by running Dom Sorter Test; the needs-a-look scan left without, for the placeholder. Redone when Phase 4 adds letters.
- `DomUITests/InboxFlowTests.swift` — sentence present; the letter without a thumbnail shows the placeholder (accessibility identifier); All sorted after filing everything.
- `docs/how-it-works/inbox-and-filing.md`, `folders-and-search.md`, `upcoming.md` — Built.

### Phase 4 — Document
- `Apps/Dom/Document/SummaryCard.swift` — new: every read state.
- `Apps/Dom/Document/DocumentView.swift` — order, toolbar (Open PDF, Edit), edit swap keeping pages, labels slot.
- `Apps/Dom/Document/PagesView.swift` — big paged pages, page count, compact size for edit mode.
- `Apps/Dom/Document/OpenPDF.swift` — new: Quick Look wrapper (iOS, editing disabled) and `NSWorkspace` open of the copy (macOS); inline error.
- `Apps/Dom/Document/ToDoSection.swift` — edit fields only; switches move to `SummaryCard`.
- `Apps/Dom/Document/DetailsSection.swift` — From shows `senderFull`.
- `Apps/Dom/Document/FilingSection.swift`, `LabelsSection.swift`, `FolderPicker.swift` — restyle only.
- `Packages/DomCore/Sources/DomCore/ReadOnlyCopy.swift` — new; `Packages/DomCore/Tests/DomCoreTests/ReadOnlyCopyTests.swift` — copy is 0444, original unchanged (bytes, SHA-256, modification date), opening the same letter twice works, `clear()` removes only `Dom Open`.
- `Apps/Dom/DomApp.swift` — `ReadOnlyCopy.clear()` at launch.
- `Apps/Dom/Folders/FolderDetailView.swift`, `Apps/Dom/Search/SearchView.swift` — their Quick Look opens a `ReadOnlyCopy`, not the original.
- `Packages/DomCore/Sources/DomCore/Coordinated.swift` — public copy wrapper used by `ReadOnlyCopy`.
- `DomUITests/Fixture/Dom` — one letter per state, from the real fixture: Lichtwerke (past due date 15 Nov 2026, a to-do, no reminder) for the past state; Finanzamt (ready, nothing to do); Norvik filed in `Work/Norvik GmbH` (the other plan's fixture); the "couldn't read" scan for needs a look; one new letter with a due date in 2030 and a to-do for the upcoming state. Fixture thumbnails redone with `FixtureThumbnails`.
- `DomUITests/InboxFlowTests.swift` — asserts the date part only ("15 Nov 2026", never "Due"/"Was due"); card header, Open PDF exists, Quick Look opens without a Markup button, edit keeps the pages element, edit and file still work.
- `DomUITests/AccessibilityAuditTests.swift` — audits at the top of a letter, a needs-a-look letter and edit mode.
- `docs/how-it-works/inbox-and-filing.md`, `mac-app.md` — Built.

### Phase 5 — Mac
- `Apps/Dom/Mac/MacRootView.swift` — sidebar (Labels if approved), list column, detail width switch.
- `Apps/Dom/Mac/MacCommands.swift` — ⌘O Open PDF, ⌘↩ File / Done.
- `Apps/Dom/Mac/InboxDropTarget.swift` — drag highlight and words.
- `Apps/Dom/Document/DocumentView.swift` — wide two-column layout.
- `docs/how-it-works/mac-app.md` — Built.

### Phase 6 — Polish
- `Apps/Dom/Onboarding/ChooseFolderView.swift`, `Apps/Dom/Scan/LetterSavedView.swift`, `Apps/Dom/Upcoming/ShowInUpcomingView.swift`, `Apps/Dom/Folders/EditFoldersView.swift`, `Apps/Dom/Permissions/AccessPrompt.swift`, `Apps/Dom/Root/RootTabView.swift` (toast) — new look.
- Motion and haptics in the views touched above; `DomUITests/AccessibilityAuditTests.swift` — All sorted, folder with subfolders, label screen.
- `docs/how-it-works/capture.md` — Letter saved sheet look; `CHANGELOG.md` per phase.

## Steps

### Phase 1 — Theme and parts (one PR)
- [x] 1. Tokens, button styles, `Chip` kinds, contrast comment in `DomTheme.swift`; new AccentColor colorset; app-wide tint and Paper; iPhone 17 Pro Max in `scripts/run-app.sh` and AGENTS.md's checks.
- [x] 2. `LetterCard`, `Thumbnail` (placeholder), `SectionHeader`, `AllSortedView` with SwiftUI previews of each state, light and dark.
- [x] 3. Scan button ink; rows use the new chips.
- [x] 4. `DueState` and tests.
- [ ] 5. Checks (fast, full); screenshots light, dark, largest text; inbox-and-filing Look bullet; changelog.

### Phase 2 — Thumbnails (one PR)
- [x] 1. `DomFolder` paths, `writeThumbnail`, `removeThumbnail`; `ThumbnailMaker` with tests.
- [x] 2. Sorter finish step; `ThumbnailUpkeep` from `Sorter.upkeepIfDue` (every item with details, cap 50, downloaded only, removes orphans) with tests.
- [x] 3. Fixture thumbnails with `FixtureThumbnails`.
- [ ] 4. Docs to Built; export the test sorter; run it on `~/Documents/Dom Test` with made-up letters and see `thumbs/` fill. Prod sorter waits for the owner.

### Phase 3 — Lists (one PR)
- [x] 1. `ThumbnailStore`; `Thumbnail` shows real pictures.
- [x] 2. `InboxSentence` with tests; Inbox cards, sentence, All sorted, being read.
- [x] 3. Folders, folder, label screen, To put away, Search, Upcoming.
- [ ] 4. Fixture thumbnails; UI tests; screenshots per state, light and dark, largest text.
- [x] 5. Docs, changelog.

### Phase 4 — Document (one PR)
- [x] 1. `ReadOnlyCopy` (removes the old copy, copies through the public `Coordinated` wrapper) with tests; clear at launch; Folders and Search Quick Look use it.
- [x] 2. `SummaryCard` (all states) using `DueState`; switches move from `ToDoSection`.
- [x] 3. `PagesView` big and compact; `OpenPDF` for both platforms; toolbar.
- [x] 4. `DocumentView` order and edit swap keeping pages; restyle filing, labels, picker.
- [ ] 5. Fixture letters per state; UI tests date-independent; accessibility audits; screenshots.
- [x] 6. Docs, changelog.

### Phase 5 — Mac (one PR)
- [x] 1. Sidebar (Labels per the gate answer), reader footer, list selection bar.
- [x] 2. Wide and narrow detail; toolbar and commands; drop highlight.
- [x] 3. Mac builds (both schemes); screenshots wide and narrow, light and dark; docs, changelog.

### Phase 6 — Polish (one PR)
- [x] 1. Motion and haptics per Approach; check no double haptics.
- [x] 2. Onboarding, Letter saved, access prompts, sheets in the new look.
- [ ] 3. Accessibility audits on new states; VoiceOver pass on the summary card; Reduce Motion and Reduce Transparency pass.
- [x] 4. Docs, changelog; handover.

## Decisions
1. **mine** (2026-11-29) — Direction A · Warm Studio, simpler, more space, first-page pictures on letter cards and bigger pages on the Document screen. Decision file `2026-11-29-design-direction.md`.
2. **mine** (2026-11-29, from the replaced plan) — Summary card on top of the Document screen; Open PDF opens the full letter.
3. **mine** (earlier notes) — Keep the iPhone Details list; the Mac layout gets more care; everything Apple-native.
4. **agent's, hard to undo** — Dom Sorter writes `Dom/.dom/thumbs/<id>.jpg` (page 1, 240 px wide JPEG) at read time and in upkeep (`ThumbnailUpkeep`: every item with details, downloaded PDFs only, 50 per pass; removes a thumbnail whose details file is gone); apps show it or a placeholder; the iPhone never downloads a PDF to list it. Old apps ignore the folder.
5. **agent's** — Blue no longer means "tap": buttons, switches and the Scan button are ink; blue is the to-do dot, selection and focus (AccentColor stays blue for system selection).
6. **agent's** — The summary card is flat Surface, not glass (the replaced plan said glass): Warm Studio has no glass on content, and the review found glass on content rows added little. Glass stays on the tab bar, toolbars and Scan.
7. **agent's** — Open PDF opens a read-only temporary copy (0444) on both platforms: Quick Look with editing disabled on the iPhone, the default PDF app on the Mac. The original is never handed to another app. Dom deletes only its own temporary copies.
8. **agent's** — Edit mode keeps the pages visible (smaller on the iPhone, unchanged on the Mac wide layout).
9. **agent's** — Due logic in `DueState` (DomCore, takes `today`): "Was due" grey chip only without a reminder; the past line only with a to-do, no reminder, reminder not turned off, due before today.
10. **agent's** — Switches always show when their item exists; the add-a-due-date and add-a-to-do hints stay.
11. **agent's** — Amount and due chips are neutral (no blue).
12. **agent's** — Inbox card: title = sender, line = type · date, at most two chips; "Nothing to do" as muted text. Changes today's "sender · type" title.
13. **agent's** — Stay on `List` and `Form`, restyled; no custom scroll views.
14. **agent's** — Muted `#716A63` / `#9A928A` replaces the darker grey of decision `2026-11-01-darker-secondary-text.md` (still ≥ 4.5:1 everywhere it is used).
15. **agent's** — Screen titles stay the system navigation titles (native collapse); semibold tight type is used inside content.
16. **agent's** — Pages on the iPhone swipe sideways one at a time, A4 shape, up to 70 % of the screen height.
17. **agent's** — Mac wide layout at a detail width of 720 pt or more.
18. **agent's, owner to confirm at the gate** — A Labels section in the Mac sidebar (collapsed, hidden when none). The subfolders plan reaches labels on the Mac only from chips and search.
19. **agent's** — Order: after the subfolders-and-labels plan is built; test sorter with thumbnails before the prod sorter.

## Verification
Per phase: the contract checks, fast then full (iPhone UI tests on iPhone 17 Pro Max). Then:
1. Phase 1: `DueStateTests`; previews of every part in light and dark; screenshots of Inbox, Document, Folders on the simulator at default and the largest accessibility text size.
2. Phase 2: `ThumbnailMakerTests`, `SorterTests`, `ThumbnailUpkeepTests`, `DomFolderTests` (original bytes and SHA-256 unchanged; orphan thumbnail removed); Dom Sorter Test on `~/Documents/Dom Test` with made-up letters writes `thumbs/`; nothing outside `.dom/thumbs/` changes (compare a listing before and after).
3. Phase 3: `InboxSentenceTests`; `scripts/run-app.sh`, then on the made-up letters: sentence, cards with thumbnails and one placeholder, being read, needs a look, File all → All sorted; Folders → Work → Norvik GmbH; a label screen; Search with a label match; light, dark, largest text. `ThumbnailStore` touches only `thumbnailURL(for:)` (read in review); the fixture's letter without a thumbnail shows the placeholder (UI test).
4. Phase 4: `ReadOnlyCopyTests`; UI tests (date part only, Lichtwerke's "15 Nov 2026"), Quick Look has no Markup; opening a letter twice works; edit keeps the pages; accessibility audits at the top of a letter, needs a look and edit mode. **Owner, on the MacBook (Dom Test, `~/Documents/Dom Test`):** Open PDF opens Preview showing "Locked"; try to annotate and close; the original's details still open in Dom.
5. Phase 5: Mac builds; screenshots at 1440 and 1000 wide, light and dark; ⌘O, ⌘↩, drag a PDF onto Inbox. **Owner:** look at the Mac window.
6. Phase 6: VoiceOver reads the summary card in order (status, sender heading, type, chips with "Amount" and "Due", to-do, switches); Reduce Motion has no slides or scale; Reduce Transparency gives solid bars; one haptic per filing. **Owner, on the real iPhone:** haptics and the feel of the motion.

## Rule gaps
- "Open a document only through `ReadOnlyCopy`; never hand an original's URL to another app" — code rule for a future app-UI rule file (end-state; apply when Phase 4 lands).
- "Thumbnails are written only by Dom Sorter, into `.dom/thumbs/<id>.jpg` through `DomFolder.writeThumbnail`; apps only read them; only a thumbnail without details is ever removed" — future `dom-folder` rule file (end-state).
- "Colours only from `DomTheme`; ink for anything you tap, blue only for the to-do dot and selection" — future app-UI rule file (end-state).
- "No glass on content; glass only on bars, toolbars and Scan" — same (end-state).

## Deviations
- Phase 1: the Inbox folder chip keeps its words "→ Work › Norvik GmbH" / "→ New · …" (owned by the subfolders plan) and adds no `folder` symbol; only a new folder shows `folder.badge.plus`.
- Phase 1: Surface rows come from a `domRows()` modifier on each section (iPhone only); the Mac keeps the system's rows so selection still shows, until Phase 5. Paper sits behind lists and forms through `domList()`. Sheets keep the system look until Phase 6.
- Phase 1: a folder's type filter chips show the selected one as ink with on-primary words (was the blue chip); unselected ones are Surface.
- Phase 2: `ThumbnailUpkeep` remembers, until Dom Sorter restarts, letters whose PDF gave no picture (locked, broken), so they don't use up the 50 per pass every 10 minutes. `DomFolder.thumbnailIDs()` lists the thumbnails for the orphan check. A thumbnail whose details file is only iCloud's placeholder is kept. The `dom-folder` rule gets the thumbnail bullet from Rule gaps now that the code exists.
- Phase 3: on the iPhone a letter card opens its screen through a button (`RouteCard`, `CardButtonStyle`) instead of a `NavigationLink`, so there is no chevron and the card itself shows the press (Line fill). The Mac keeps selectable rows (`.tag`).
- Phase 3: `Thumbnail` loads through `ThumbnailStore` and looks again after each folder refresh (`AppModel.refreshes`), which is when an iCloud download of the small picture shows up. The card tells UI tests whether it shows the picture through its identifier (`letter-card-picture` / `letter-card-placeholder`).
- Phase 3: a folder's grey path line shows only for subfolders; for a top folder it would repeat the title.
- Phase 3: search result cards keep today's match words ("In the letter: …", "In the file name: …", "Label: Payroll") and drop the folder line, so a card has one muted line.
- Phase 3: section headers read "Ready to file, 3" to VoiceOver; the blue dot in Upcoming marks reminders in Dom's list only (an event linked to a letter isn't a to-do).
- Phase 3: the fixture always has a letter being read, so the "All sorted." UI test empties its copy's Inbox and relaunches. Fixture thumbnails were already made in Phase 2 and still match.
- Phase 4: `ReadOnlyCopy` is a struct over the temporary folder (tests pass their own), with `make(of:id:)` for letters and `make(of:)` for your own files, kept apart by a short hash of their place. It lives in DomCore, so it calls the internal `Coordinated.copy` directly; no public wrapper was needed.
- Phase 4: your own files (a folder, Search) open through `OpenPDF` too: Quick Look without Markup on the iPhone, their default app on the Mac (was Quick Look on the original). A failure there is a notice; Open PDF's failure is an inline row at the top of the letter, announced by VoiceOver.
- Phase 4: the labels row drops its "Labels" heading (chips on Paper under the card, footer kept). The past due date shows inside the large Due chip ("Was due 15 Nov 2026", clock, muted). "Page 1 of 2" shows only for letters with more than one page. The folder picker sheet gets Paper and Surface rows; it has no bottom button because a row picks at once.
- Phase 4: the upcoming-state fixture letter (HKV, due 1 Jan 2030, a to-do) is filed in `Car`, so Inbox counts in the tests stay as they were. Inbox UI tests run in British English so dates read "15 Nov 2026". A rule file `opening-documents` holds the Open-through-`ReadOnlyCopy` rule from Rule gaps.
- For Phase 5: on the Mac, selecting a card still uses the system row highlight behind the card (no blue bar yet); subfolders and labels still replace the right column; the summary card and pages stack in the detail column at every width.
- Phase 5: on the Mac, a subfolder, a label or To put away opens in the middle column (its own navigation stack, with Back) and a letter or flight on the right (`Route.isList`, `AppModel.listPath`), so picking a letter in a subfolder no longer replaces the subfolder. The Labels sidebar section (decision 18, taken as the agent's default while the owner was away) is collapsed until opened and remembers that.
- Phase 5: the Mac hides the system row highlight with a Paper row fill under cards (`cardRow`) and a Surface fill with the 3 pt blue bar under other selectable rows (`SelectedRowBackground`); the selected trait stays. Surface rows (`domRows`) now apply on the Mac too.
- Phase 5: on the Mac the summary card has no fill of its own: the grouped form's box is the card (a second fill drew a box inside a box). The label chips there use the Chip fill.
- Phase 5: the wide left column is half the detail width, at most 420 pt. Open PDF (⌘O), Edit, "File in …" (⌘↩), Cancel and Done (⌘↩) live in a Letter menu fed by the open letter (`FocusedValues.letter`); the toolbar buttons carry no shortcuts on the Mac so the keys aren't claimed twice. The File button moved from the bottom of the form to the toolbar on the Mac; the iPhone keeps its ink button.
- Phase 5: screenshots came from a throwaway debug hook (not committed) on a copy of the fixture; the glass sidebar doesn't show in them, so the sidebar and its Labels section are unseen until the owner looks.
- Phase 6: `AccessPrompt.swift` holds no views; the access requests on screen are Upcoming's access rows, restyled there (ink lock, Allow / Open Settings as Secondary buttons). The Upcoming reminder tick was already ink; the blue on the Mac came from the "Open document" button and the lock, now ink.
- Phase 6: whole-screen empty, loading and error states sit on Paper through `domScreen()`; ContentUnavailableView overlays on lists already had Paper behind them. Sheets (Show in Upcoming, Edit Folders, Link a document) get Paper and Surface rows; the Letter saved tick is Success green, a failed save shows the Error circle; first open's folder symbol is ink, not blue.
- Phase 6: the selection haptic fires on the summary card's switches and the Show in Upcoming switches (a counter, so a change from Dom Sorter doesn't tap). One success haptic per filing was already true: File all counts once and the toast adds none.
- Phase 6: step 3 is half done: the new audits (All sorted, a folder with subfolders, a label screen) are written and compiled, not run; the VoiceOver, Reduce Motion and Reduce Transparency passes need a person.
