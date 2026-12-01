---
status: implemented
---

# Subfolders and labels
**Date**: 2026-11-29
**Status**: Implemented 2026-11-29 (on feat/overnight, not merged)
**Touches**: docs/decisions/2026-10-31-folders-are-life-areas.md (superseded), docs/decisions/2026-11-28-backlog-through-inbox.md (amended), docs/how-it-works/dom-folder.md, docs/how-it-works/sorter.md, docs/how-it-works/inbox-and-filing.md, docs/how-it-works/folders-and-search.md, docs/how-it-works/mac-app.md

Three phases, each its own pull request: data in `DomCore`, then the sorter in `DomSorting`, then the screens in `Apps/Dom`. Builds before `2026-11-29-app-redesign.md`: both change the Document screen, this one first.

## TL;DR
- New decision supersedes "folders are life areas": seven top folders stay, subfolders below them, up to 3 levels.
- Principle (owner): folders are for sorting (one place); labels are for finding across folders.
- `folder` / `suggestedFolder` in details become paths (`Work/Norvik GmbH`); schema stays 1.
- Model picks an existing folder (enum) and may add one new subfolder name below it.
- New folders are created only by `Filer`, on the owner's tap; the sorter still only renames in Inbox.
- "File all as suggested" files only into folders that exist; new-folder letters are filed one by one.
- Up to 3 labels per letter from the model, reusing labels in use; never repeating a folder name.
- Labels live in details (`labels`); the Mac mirrors them as Finder tags and records what it wrote (`labelTags`).
- Folder suggestion tag stays; for a subfolder its name is the path (`Work › Norvik GmbH`).
- Library lists files in every folder down to 3 levels; Inbox stays flat.
- Inbox row chip shows the full suggested path, with a "New" marker when the folder doesn't exist yet.
- Document screen gets a folder picker (with "New folder…") and label chips (remove, open).
- Folders: top folders with totals; a folder shows its subfolders first; a Labels section opens a cross-folder label screen.
- Search matches labels ("Label: Payroll").
- Order: test sorter after Phase 2; prod sorter only after the Phase 3 apps are installed.

## Context
The owner wants mail filed one level deeper (`Work › Norvik GmbH › Payroll`) and a way to find things across folders (everything from Norvik GmbH, whether in Work or Bank & Tax). Today folders are one level (decision 2026-10-31) and the model chooses from the seven. Owner answers 2026-11-29: "AI suggests, I confirm" for subfolders; "AI adds a few" labels; "folders are for sorting, labels are for better cross-folder searching"; "also show the folder path in the inbox list". The Document screen's layout is redesigned in `docs/plans/2026-11-29-app-redesign.md`; this plan owns the controls' behaviour and states.

## Constraints
- Rules: `AGENTS.md` (always-on). No `.agents/skills/` rule files yet. No stack packs listed in `docs/stack.md`.
- Craft skills: `sv:accessibility` and `sv:writing` (Phase 3: chips, picker, label screen, every word), `sv:security-basics` (model output from untrusted letters; file moves).
- Non-negotiables: documents never leave the devices (Ollama on the same Mac only); never delete or overwrite an original; moves fail rather than replace (" (2)"); the sorter renames only inside Inbox, at most once, and never moves a file out of Inbox or creates a folder after setup; filing is the owner's tap; English everywhere; logs hold only short IDs and states, never folder names, labels, text or amounts.
- Contract risk areas touched: **moving people's data** (filing into subfolders, creating folders, folder rename now rewrites paths below it, Finder tag writes). **Sending data to another service**: none added; the only call stays Ollama on localhost.
- Details schema and Finder tags are a shared contract between the sorter, the iPhone app and the Mac app; all three update together (see Verification).

**Security Step 1 — who could be hurt, and how:**
1. A letter's text steers the model into a path (`../..`, `.hidden`, `/Users/...`) → folder comes from an enum of existing paths; the one new name is a single cleaned component (no `/ : \ ·`, no leading dot, 1–40 characters); depth ≤ 3; the first component must exist. Labels cleaned the same way, 1–30 characters, at most 3 words.
2. A wrong suggestion moves mail somewhere odd → nothing moves without a tap; "File all" never creates folders; Undo still works (a created folder stays, empty).
3. Dom removes a Finder tag the owner set → Dom removes only tag names it wrote itself (`labelTags`, the suggestion tag).
4. Logs: counts and short IDs only.

## Approach

**Folder paths (`DomCore/FolderPath.swift`).** A value type: 1–3 components, each `FileNamer.clean`ed with `›` and `/` also stripped, non-empty, ≤ 40 characters; the first is not Inbox. `path` = components joined by `/` (stored), `display` = joined by ` › ` (shown, and the suggestion tag's name). Matching against existing folders is case-insensitive and takes the disk's spelling, so "norvik gmbh" never makes a second folder.

**DomFolder / Library.** `DomFolder.folderPaths()` walks visible subfolders to depth 3, skipping hidden ones, packages (`isPackageKey`) and Inbox. `folderNames()` keeps meaning the top folders. `Library` lists files in the top level of every folder path, so items carry `folder = "Work/Norvik GmbH"`; adds `folderPaths`, `items(under:)` (a folder and everything below, for counts), `subfolders(of:)`, and `labelsInUse` (label → count, most used first). Files deeper than 3 levels are not shown (limit written in docs). Matching by name in any folder now covers subfolders, so `PathUpkeep` keeps moves in Finder true without changes to its path logic.

**Details (schema 1, additive).** `folder` and `suggestedFolder` may hold a path. New `labels: [String]?` (at most 3, all from the model; the owner can remove them) and `labelTags: [String]?` (label names the Mac has written as Finder tags; written by the Mac only). "New folder" is not stored: a suggestion whose path isn't in `folderPaths` is new, so it stops being new the moment the folder exists.

**Filing.** `Filer.file(_:in: FolderPath)`: an existing path → move as today. A new path → `FolderPath` rules are checked again in `Filer`, its first component must exist, then the missing folders are created through `Coordinated` (a new `createFolder`), then the move. Undo moves the letter back and leaves the folder. `undo` compares `details.folder` with the target's path relative to the Dom root (today it compares only the last path component, which would make Undo into a subfolder do nothing). Known limit: if two devices create the same new folder before iCloud syncs, iCloud may keep both ("Norvik GmbH 2"); written in `dom-folder.md`. `fileAllAsSuggested` skips suggestions that don't exist. `FolderEditor.rename` of a top folder also rewrites details whose `folder` or `suggestedFolder` starts with `old/`, and on the Mac swaps their suggestion tag by display name (`Car › Leasing` → `Vehicle › Leasing`). The rename sheet's count uses `items(under:)`. Filing into a folder renamed meanwhile fails with `noSuchFolder`, shown as "That folder was renamed. Pick it again." Adding and renaming subfolders inside Dom is out of scope (Files and Finder do it; upkeep follows).

**Labels.** `DetailsEditor.setLabels(_:for:)` cleans with the same label rules, dedupes case-insensitively, caps at 3, saves immediately (not in Edit mode). On macOS it mirrors at once; on the iPhone the sorter mirrors within 10 minutes. `LabelTags.mirror(details:at:)` (macOS): reads the file's tags; adds each label not already there and records only those in `labelTags` (a tag the owner already had stays the owner's); removes `labelTags − labels` (only names Dom added); returns the new `labelTags`. Called by the sorter's finish step, by `PathUpkeep` for every downloaded item whose labels differ from its actual tags or whose `labelTags` holds a removed label, and by the Mac app after an edit. Details are written only when `labelTags` really changes, so a second pass writes nothing (no iCloud churn). Placeholders wait until downloaded. Finder tags the owner adds by hand are not read into labels.

**Tag coexistence.** Finder tags on a Dom file: the suggestion tag (until filed; name = `FolderPath.display`, so one-level stays "Work"), the labels (stay after filing — that's the point), and the owner's own tags (never touched). A label may never equal a top folder name or any folder's display name in use (`Work › Norvik GmbH`), so it can't be mistaken for or removed as a suggestion tag. Labels have `›` and `/` stripped.

**Model.** Still one call, simple prompt for a 7B model. `ReadingRequest(folders: [String] /* paths */, labels: [String] /* in use, top 40 */, today:)`. Fields change: `suggestedFolder` (enum of existing paths, written `Work/Norvik GmbH`, capped at 100 paths), new `newSubfolder` (string or null: "a name for a new folder inside suggestedFolder, only when no listed folder fits; usually the company or a topic"), new `labels` (array of strings, `maxItems: 3`). Prompt lines: "newSubfolder is null unless no listed folder fits." "Folders are for sorting: pick where it lives. Labels are for finding it across folders: a company, a person, or a topic such as Payroll. Don't repeat the folder's names as labels. Reuse a label from this list when one fits: …". Validation (`ModelAnswer`): wrong types → retry as today; a bad `suggestedFolder` → Other (as today) and `newSubfolder` dropped; `newSubfolder` with `/` or `›`, empty after cleaning (`..`, `.x`), Inbox, or under a depth-3 folder → dropped; equal to an existing child → that child; when an existing child of the chosen folder matches the sender (case-insensitive), that child is used and `newSubfolder` dropped. Each label cleaned; dropped if empty, > 30 characters, > 3 words, equal to Inbox, a top folder name, or any component of the final folder path; dedupe; existing spelling; first 3. `ReadResult.suggestedFolder` holds the final path; `ReadResult.labels` the list.

**App controls (behaviour; layout belongs to `2026-11-29-app-redesign.md`).**
- Inbox row: folder chip `→ Work › Norvik GmbH › Payroll`; new → `→ New · Work › Norvik GmbH` with `folder.badge.plus`. One line, truncates in the middle on iPhone so the last folder stays visible; full path in the VoiceOver label ("Suggested folder: Work, Norvik GmbH, Payroll. New folder.").
- Document, in Inbox: **Folder** control shows the chosen path (starts at the suggestion; "New" marker if new). Tap → **folder picker** sheet: the suggestion on top ("Suggested"), then every folder as an indented tree (top folders, subfolders under them), and "New folder…" → name field + "Inside" picker (top folders and their subfolders down to level 2), prefilled with the model's new name when there is one. Primary button: "File in Norvik GmbH" for an existing folder, "File in new folder “Norvik GmbH”" for a new one (creates it, then files). Filed: folder shown read-only as the path.
- Document, any state: **Labels** row of chips (`tag` icon + name). Tap a chip → the label screen. Remove: an ✕ on each chip (44 pt target) and a VoiceOver action "Remove"; light haptic; no confirmation. No labels: no row.
- `2026-11-29-app-redesign.md` must make room for: the folder control with the "New" marker, the primary file button with its two wordings, and the labels chip row with remove.
- Folders tab: top folders with totals including subfolders; then **Labels** (each with its count, most used first; hidden when none); To put away as today. A folder screen: its subfolders first (folder icon, count, chevron), then its own letters by year, then your own files; the type filter stays. Title = last component. Empty folder with subfolders: no empty message.
- **Label screen** (`Route.label`): every letter with that label across folders, by year, each row showing its folder path. Empty (last one removed): "No letters with this label".
- Search: a label match reads "Label: Payroll". The label screen is reached from Folders › Labels, a chip on the Document screen, and a search result.
- Mac sidebar: top folders as today; subfolders open from the folder's list.

Alternatives ruled out: free-text folder paths from the model (a 7B model invents near-duplicates; an enum plus one new name is safer); labels as Finder tags only (iOS can't write tags); auto-creating folders in "File all" (a backlog batch could scatter near-duplicate folders); storing a "new" flag (goes stale when the folder appears); re-reading old letters for labels (out of scope; a "read again" can come later).

## Files

### Phase 1 — Data (`DomCore`)
- `docs/decisions/2026-11-29-subfolders-and-labels.md` — new decision, supersedes the folders decision, amends the backlog one.
- `Packages/DomCore/Sources/DomCore/FolderPath.swift` — new: path rules, `path`, `display`, case-insensitive match.
- `Packages/DomCore/Sources/DomCore/Label.swift` — new: label cleaning and rules shared by sorter and editor.
- `Packages/DomCore/Sources/DomCore/DomFolder.swift` — `folderPaths()` to depth 3.
- `Packages/DomCore/Sources/DomCore/DocumentDetails.swift` — `labels`, `labelTags`.
- `Packages/DomCore/Sources/DomCore/Library.swift` — list subfolders, `folderPaths`, `items(under:)`, `subfolders(of:)`, `labelsInUse`.
- `Packages/DomCore/Sources/DomCore/Filer.swift` — file into a `FolderPath`, create missing folders, skip new in file-all, undo by root-relative path.
- `Packages/DomCore/Sources/DomCore/Coordinated.swift` — `createFolder`.
- `Packages/DomCore/Sources/DomCore/FolderEditor.swift` — rename rewrites paths below.
- `Packages/DomCore/Sources/DomCore/SuggestionTag.swift` — tag name from the path.
- `Packages/DomCore/Sources/DomCore/LabelTags.swift` — new: macOS mirror.
- `Packages/DomCore/Sources/DomCore/DetailsEditor.swift` — `setLabels`.
- `Packages/DomCore/Sources/DomCore/SearchIndex.swift` — `.label` detail field.
- Tests: `FolderPathTests.swift`, `LabelTests.swift` (new), `DomFolderTests.swift`, `LibraryTests.swift`, `FilerTests.swift`, `FolderEditorTests.swift`, `DetailsEditorTests.swift`, `DetailsStoreTests.swift`, `SearchIndexTests.swift`, `LabelTagsTests.swift` (new, macOS).
- `docs/how-it-works/dom-folder.md` — Planned lines.

### Phase 2 — Sorter (`DomSorting`)
- `Packages/DomCore/Sources/DomSorting/ReadingRequest.swift` — paths, labels in use, new fields, prompt lines.
- `Packages/DomCore/Sources/DomSorting/ModelAnswer.swift` — `newSubfolder`, `labels` validation; final path.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — pass paths and labels in use; save labels; mirror in finish.
- `Packages/DomCore/Sources/DomSorting/PathUpkeep.swift` — mirror labels; suggestion tag by path name; type doc says it now writes `labelTags` and Finder tags.
- `docs/how-it-works/sorter.md` — upkeep also writes `labelTags` and label tags.
- Tests: `ReadingRequestTests.swift`, `ModelAnswerTests.swift`, `SorterTests.swift`, `PathUpkeepTests.swift`, `OllamaLiveTests.swift` (made-up letter with a known company).

### Phase 3 — Screens (`Apps/Dom`)
- `Apps/Dom/Inbox/InboxRow.swift` — path chip, "New" marker.
- `Apps/Dom/Inbox/InboxView.swift` — file-all count only existing folders; the suggestion guard (line 98) checks `folderPaths`.
- `Apps/Dom/Document/FolderPicker.swift` — modify: tree sheet, suggestion, "New folder…".
- `Apps/Dom/Document/FilingSection.swift` — chosen path, two button wordings.
- `Apps/Dom/Document/LabelsSection.swift` — new: chips and remove.
- `Apps/Dom/Document/DocumentView.swift` — adds `LabelsSection`.
- `Apps/Dom/Folders/FoldersView.swift` — totals, Labels section.
- `Apps/Dom/Folders/EditFoldersView.swift` — rename count via `items(under:)`; "That folder was renamed. Pick it again."
- `Apps/Dom/Folders/FolderDetailView.swift` — subfolders first, path title.
- `Apps/Dom/Folders/LabelView.swift` — new: letters with one label across folders.
- `Apps/Dom/Search/SearchView.swift` — "Label:" match text.
- `Apps/Dom/AppModel.swift` — `Route.label`, `file(_:in: FolderPath)`, `setLabels`, file-all filter.
- `Apps/Dom/Root/Routes.swift` — label route.
- `Apps/Dom/Mac/MacRootView.swift` — top folders; folder/label routes in detail.
- `DomUITests/Fixture/Dom` — a `Work/Norvik GmbH` subfolder with one filed letter; labels on fixture details; one ready letter suggesting a new subfolder.
- `DomUITests/InboxFlowTests.swift` — path chip, file into a new folder, remove a label.
- `docs/how-it-works/*.md`, `CHANGELOG.md` — Built.

## Steps

### Phase 1 — Data
- [x] 1. Write `docs/decisions/2026-11-29-subfolders-and-labels.md` (template in `docs/decisions/README.md`; who decided: mine; Supersedes the folders decision; says it amends the backlog decision's "folders stay the seven"; holds the principle "folders are for sorting, labels for finding across folders").
- [x] 2. `FolderPath` and `Label` rules. Tests `FolderPathTests` (traversal `..`, leading dot, `/` and `›` in a part, depth 4, Inbox first, case match) and `LabelTests` (control characters, `›` and `/`, length, word count, top folder name, equal to a folder display name in use, dedupe, existing spelling).
- [x] 3. `DomFolder.folderPaths()`, `Library` subfolder listing, `items(under:)`, `subfolders(of:)`, `labelsInUse`; `labels`/`labelTags` in details. Tests in `DomFolderTests` (packages skipped), `LibraryTests` (depth 4 ignored, Inbox subfolder ignored, packages ignored, name match across subfolders), `DetailsStoreTests` (old files decode; old details with a path but no labels decode; unknown keys kept; conflict merge of `labels` and `labelTags`).
- [x] 4. `Filer` into paths (rules re-checked, create missing through `Coordinated`, first part must exist, never replace, undo by root-relative path and leaves folder), file-all skips new; `FolderEditor.rename` rewrites prefixes; `SuggestionTag` path name. Tests in `FilerTests` (file all into a subfolder, then Undo puts every letter back), `FolderEditorTests` (rename with nested `folder` and `suggestedFolder`; Mac tag swapped by display name).
- [x] 5. `LabelTags.mirror`, `DetailsEditor.setLabels`, `SearchIndex` label field. Tests `LabelTagsTests` (owner's own tag untouched; owner tag "Payroll" plus label "Payroll", then remove the label → the tag stays and `labelTags` never held it), `DetailsEditorTests`, `SearchIndexTests`.
- [x] 6. Docs: `dom-folder.md` (Planned lines updated to the end state, incl. the iCloud duplicate-folder limit).

### Phase 2 — Sorter
- [x] 1. `ReadingRequest`: paths (cap 100), labels in use (top 40), schema with `newSubfolder` and `labels` (`maxItems: 3`), prompt lines with the folders/labels principle. Tests `ReadingRequestTests`.
- [x] 2. `ModelAnswer`: rules in Approach. Tests `ModelAnswerTests` (each drop case incl. `newSubfolder` `..`, `.x`, `a›b`; case match to existing child; existing child matching the sender; depth-3 parent; labels repeating the folder dropped, label as array of non-strings → retry).
- [x] 3. `Sorter` passes paths and `library.labelsInUse`, saves `labels`, mirrors label tags in finish (same `done.tagged` step); `PathUpkeep` mirrors labels and removes the suggestion tag by path name. Tests `SorterTests`, `PathUpkeepTests` (a Finder move between subfolders is followed; a second pass writes no details; a removed label's tag goes).
- [x] 4. `OllamaLiveTests` on a made-up payslip: folder is an existing path or one new name under Work; with `Work/Norvik GmbH` existing, a Norvik letter goes there with no new name; labels never repeat a folder part. Docs `sorter.md`, `PathUpkeep` type doc.
- [ ] 5. Re-export only the test sorter (`scripts/export-sorter.sh test`). The prod sorter waits: today's apps check `folderNames.contains(path)` (`AppModel.fileableAsSuggested`, `InboxView`, `FilingSection`), so a path suggestion would hide File and File all.

### Phase 3 — Screens
- [x] 1. `AppModel` (`Route.label`, filing by path, `setLabels`, file-all filter), `Routes`, Mac sidebar.
- [x] 2. Inbox row path chip with "New" marker and middle truncation; file-all count.
- [x] 3. Document controls: `FolderPicker` sheet, `FilingSection` wording, `LabelsSection` (chips and remove). Controls only; no layout changes beyond adding the section.
- [x] 4. Folders: totals, Labels section, folder screen with subfolders, `LabelView`; `EditFoldersView` count and renamed-folder message; Search "Label:" match.
- [ ] 5. Fixture and `InboxFlowTests`; check each state by eye in the simulator, light and dark, largest text size.
- [x] 6. Docs to Built: `inbox-and-filing.md`, `folders-and-search.md`, `mac-app.md`, `dom-folder.md`, `sorter.md`; `CHANGELOG.md`. `inbox-and-filing.md` notes the known limit: a subfolder renamed in Finder makes ready letters suggesting the old name show "New", and filing one recreates the old name.
- [ ] 7. Owner installs the Phase 3 apps on the iPhone and Mac first, then the prod sorter (`scripts/export-sorter.sh prod`).

## Decisions
1. **mine** — Subfolders: AI suggests, owner confirms; a new folder is created only when the owner files.
2. **mine** — Up to 3 labels from the AI, reusing labels in use; filterable; Finder/Files tags; removed with a tap.
3. **mine** — Folders are for sorting (one place); labels are for finding across folders; labels don't repeat the folder path.
4. **mine** — Inbox list shows the full suggested path, with a "New" marker.
5. **mine** — The Document screen redesign is a separate plan, built after this one.
6. **agent's (hard to undo)** — Paths stored as `/`-joined strings in the existing `folder` and `suggestedFolder` keys; schema stays 1. All three apps must be updated together.
7. **agent's (hard to undo)** — Depth limit: 3 levels (top folder + 2). Files deeper aren't shown.
8. **agent's** — Model picks an existing folder from an enum and may add one new subfolder name below it; it can't invent a new top folder.
9. **agent's** — "File all as suggested" never creates folders; new-folder letters are filed one by one.
10. **agent's (hard to undo)** — Labels live in details (`labels`); the Mac mirrors them as Finder tags and tracks what it wrote (`labelTags`), so it never removes the owner's own tags.
11. **agent's** — Suggestion tag keeps working; for a subfolder its name is `Work › Norvik GmbH`. Labels may not equal a top folder name.
12. **agent's (default taken overnight, owner asleep)** — No adding labels by hand for now: AI adds up to 3, the owner removes with a tap. Adding by hand can come later.
13. **agent's** — Labels removed or added save at once, not in Edit mode.
14. **agent's** — Undo of a filing into a new folder leaves the empty folder (Dom never deletes).
15. **agent's** — Already-read letters keep their one-level suggestion and get no labels; no re-reading. Replaced by `docs/decisions/2026-11-29-read-again-and-new-subfolders.md`.
16. **agent's** — No subfolder add/rename inside Dom; done in Files or Finder, Dom follows. Replaced by `docs/decisions/2026-11-29-read-again-and-new-subfolders.md`.
17. **agent's** — Finder tags the owner adds by hand aren't imported as labels; a tag the owner already had is never claimed or removed by Dom.
18. **agent's** — Install order: test sorter after Phase 2; prod sorter only after the new apps are on the iPhone and Mac.
19. **agent's** — Left out for now: label chips in Search's empty state, a search field in the folder picker.

## Deviations
- Phase 1: the label rules type is `LabelRules` (file `LabelRules.swift`), not `Label`: `Label` would clash with SwiftUI's `Label` in the apps.
- Phase 1: `DetailsEditor.removeLabel(_:from:)` instead of `setLabels`: decision 12 makes labels remove-only, so the editor can't add one.
- Phase 1: the "never a folder's display name" label rule is met by removing `›` from labels; a label still can't equal Inbox or a top folder.
- Phase 1: `Filing` carries the folder path it filed into (`folder`); `undo` compares that with the details instead of working out a path from the URL.
- Phase 1: a folder part is refused (not cleaned) when it starts with a dot, so `.x` from the model is dropped as Phase 2 expects.
- Phase 1: `.agents/skills/dom-folder/SKILL.md` written with the Rule gaps' two Dom folder rules, now that the code is in.
- Phase 2: labels in use for the prompt come from the sorter's details (`Library.labelUses(in:)`), not a separate `Library` refresh per letter.
- Phase 2: an existing child of the chosen folder named like the sender (exact name, any case) is used even when the model gives no new name.
- Phase 2: upkeep mirrors labels only for letters already tagged by the sorter (or filed); a label tag the owner removes by hand comes back while the label stays.
- Phase 3: labels are remove-only (decision 12), so the app has `removeLabel`, not `setLabels`.
- Phase 3: Search reaches the label screen through label rows on top of the results ("Label: Payroll"); a letter matched by its label still opens the letter.
- Phase 3: on the Mac, subfolders and labels open in the right column (RouteLink), as the plan's "folder/label routes in detail"; choosing a letter there replaces that column.
- Phase 3: the fixture's new-folder letter suggests `Work/Norvik GmbH/Payroll`; its labels are "Salary", since a label never repeats a folder part.
- Phase 3, step 5: fixture and `InboxFlowTests` are written and compile; running them and the by-eye check in the simulator wait for the end-of-series run.
- Phase 1: to keep the apps compiling, `AppModel.file(_:in:)` turns its folder name into a `FolderPath`, and Search names a label match "Label". The rest of the app changes stay in Phase 3.

## Verification
Per phase, the contract `checks` pass (fast, then full). Then:
1. Phase 1: `swift test --package-path Packages/DomCore` covers path rules, listing to depth 3, filing into new folders (never replacing, undo), rename rewriting paths, label rules, mirror leaving the owner's tags.
2. Phase 2: unit tests above; `OllamaLiveTests` with Ollama running on this Mac (mistral 7B); run Dom Sorter Test on `~/Documents/Dom Test` with a few made-up letters: renamed in Inbox only, no folder created, labels in details and as Finder tags.
3. Phase 3: `InboxFlowTests` in the iPhone 17 simulator on the fixture: chip shows `→ Work › Norvik GmbH`, a "New" chip, file into a new folder (folder appears in Folders), remove a label; screenshots of Inbox, picker, labels, Folders, folder with subfolders, label screen, Search with a label match; light, dark, largest text.
4. **Owner only**: install the Dom app on the iPhone and Mac first, then the re-exported prod Dom Sorter; scan a payslip; see the path and labels; file it; in Finder the letter sits in the subfolder with its label tags; remove a label on the iPhone and see the Finder tag go within 10 minutes.

## Rule gaps
- "All moves and folder creation go through `Filer` (coordinated, never replace, folders created only on the owner's tap)" — code rule for a future `.agents/skills/dom-folder/SKILL.md` (end-state; applied when the code lands).
- "Dom removes only Finder tags it wrote (`labelTags`, suggestion tag)" — same future rule file (end-state).
- "Model output that names a place is chosen from an enum; free text is one cleaned component" — candidate rule for the sorter (end-state).
