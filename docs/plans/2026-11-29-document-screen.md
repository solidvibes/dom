---
status: deferred
---

# Document screen: summary card
**Date**: 2026-11-29
**Status**: Superseded by `docs/plans/2026-11-29-app-redesign.md` (2026-11-29)
**Touches**: docs/how-it-works/inbox-and-filing.md, docs/how-it-works/mac-app.md

## TL;DR
- The Document screen opens on one glass summary card, like a Wallet pass or a receipt (owner's choice).
- Card: status line, big sender, type · subject, amount and due date as large chips, the to-do and its two switches.
- Below: the letter's pages with **Open PDF**, then Details, then Filing, then **File in <Folder>**.
- Open PDF: Mac opens the file in the default PDF app (Preview); iPhone opens Quick Look full screen.
- A past due date shows as "Was due 1 Jan 2025" (clock icon, grey chip) with a plain line why there's no reminder.
- "Needs a look" shows the reason at the top of the card; a filed letter shows "Filed in <Folder>" and no File button.
- Editing swaps the card for today's text fields; the file name preview stays live.
- Reserves two slots from the subfolders-and-labels plan: labels row under the card, folder-path control in Filing.
- Same layout on iPhone and in the Mac detail pane; chips stack at large text sizes.
- Stays a `Form`: keeps keyboard handling, Mac grouped style, ⌘↩, UI tests and the accessibility audit.
- New file `SummaryCard.swift`; `Chip` gains a large size; `PagesView` gains Open PDF.
- No data, sorter or `DomCore` change. One phase, one pull request.

## Context
The owner: "here I would like better UI. this is minimal and boring." Today the screen is a plain label/value form: pages, Details (From, Type, Subject, Date, Amount), To do (text, Due, two switches), Filing (Folder, Paper copy, File name), File button. The owner chose (2026-11-29) a summary card on top. The owner also asked (2026-11-29) to open the full PDF in the PDF app.

Builds after `docs/plans/2026-11-29-subfolders-and-labels.md`, which adds a folder-path control (`Work › Norvik GmbH`, with a "new folder" suggestion) and up to 3 removable label chips. Their behavior is that plan's; this plan only places them.

## Constraints
- Always-on: `AGENTS.md` (look: black and white, accent #0066CC / #4DA3FF dark, Liquid Glass, haptics, native animation; never log file names, document text or amounts).
- Rules: no `.agents/skills/` rule files exist yet. No stack packs in `docs/stack.md`.
- Skills for the coder: `sv:accessibility`, `sv:writing` (the screen's words), `sv:visual` for any page.
- Layers: all changes in `Apps/Dom`; `DomCore` untouched.
- Keep: Edit / Cancel / Done, paper copy picker, reminder and calendar switches and their "off is remembered" behavior, Reduce Motion and Reduce Transparency fallbacks (`domGlass`), Dynamic Type, dark mode, Mac ⌘↩ on the File button, the pages' "Letter, 2 pages" label, the iCloud placeholder state.
- Risk areas: none. Open PDF hands the file to Preview or Quick Look on the same device; nothing leaves it. Quick Look's share button already exists in Folders and Search.

## Approach
Keep the `Form` and change what its sections show in read mode. A `ScrollView` of custom cards was ruled out: it loses the Form's keyboard avoidance, the Mac grouped look and the edit fields' native rows, and doubles the code for editing.

Read mode, top to bottom:
1. **Summary card** (one `Section`, row background clear, padding 20, `domGlass(.regular, in: .rect(cornerRadius: 28))`):
   - Status line, footnote semibold, secondary: "Ready to file", "Needs a look", "Filed in Car" (folder path once the other plan lands).
   - Needs a look only: a row with `exclamationmark.circle` and `InboxRow.reason(...)`, then "Check the details and fix them with Edit."
   - Sender: `.title.bold()`, no line limit, header trait. No sender: "Sender not found" in secondary.
   - Type · subject: `.body`, secondary. Letter date: footnote, secondary ("Letter of 3 Dec 2026").
   - Chips row (`ViewThatFits`: row, else column): amount chip ("€1,490.64"), due chip ("Due 1 Jan 2027", `calendar` icon). A due date before today: grey chip "Was due 1 Jan 2025" with `clock` icon. Either chip is left out when there's no value.
   - Divider, then the to-do: `checklist` icon + to-do text in `.headline`. Below it the switches "Reminder in Dom list" (only when there's a to-do) and "Show on calendar" (only when there's a due date).
   - Past due date with no reminder: line "This date has passed, so Dom made no reminder. You can still turn one on."
   - No to-do: `checkmark.circle` + "Nothing to do", hint "Add a to-do with Edit to get a reminder." (hint wording as today; due-date-only letters keep the calendar switch).
2. **Labels row** slot directly under the card (from the other plan).
3. **Pages**: today's `PagesView` at 360 pt high, then a row: bordered button **Open PDF** (`arrow.up.forward.app` on Mac, `arrow.up.left.and.arrow.down.right` on iPhone) and the page count trailing. Disabled with "Getting the letter from iCloud…" while the file is a placeholder.
4. **Details**: From (`senderFull` when set, else `sender`), Type, Subject, Date, Amount, as today's `LabeledContent` rows.
5. **Filing**: Folder (today's picker, or the other plan's folder-path control), Paper copy, File name.
6. **File in <Folder>**: unchanged, black capsule, ⌘↩; only while in Inbox and not editing.

Open PDF:
- Mac: `NSWorkspace.shared.open(item.url)`. The app already has access to the Dom folder (security-scoped bookmark), so Preview gets the file. Opens in whatever app the owner set for PDFs.
- iPhone: `.quickLookPreview($preview)` with `preview = item.url`, as Folders and Search already do. Full screen, pinch to zoom, Markup, and its share button offers "Open in…" for other apps. `UIDocumentInteractionController` was ruled out: an extra sheet before the PDF shows.

Edit mode: the summary card, labels row and pages are replaced by today's edit fields (`DetailsSection` edit branch, then `ToDoSection` edit branch: To do, Due date). Filing stays with the live file-name preview. Swap animates with `.smooth`; under Reduce Motion it just changes.

Motion and haptics: switches give `.sensoryFeedback(.selection)`; filing keeps its `.success`. The card's chips use `contentTransition(.numericText())` when an edit changes the amount (opacity under Reduce Motion).

Glass: Apple keeps Liquid Glass mostly for controls; the owner asked for a glass card, so the card uses `domGlass`, which turns into a solid card with a hairline under Reduce Transparency. Secondary text on the card: #5C5C61 on near-white ≥ 6.0:1, #98989F on #1C1C1E 5.9:1.

## Files
- `Apps/Dom/Document/SummaryCard.swift` (new): status line, needs-a-look reason, sender, type · subject, date, chips, to-do, switches, past-due line, nothing-to-do state.
- `Apps/Dom/Document/DocumentView.swift`: new section order; read vs edit swap; labels-row slot.
- `Apps/Dom/Document/ToDoSection.swift`: keeps only the edit fields; switches and their `change` helper move into `SummaryCard`.
- `Apps/Dom/Document/DetailsSection.swift`: From shows `senderFull` when set; header unchanged.
- `Apps/Dom/Document/PagesView.swift`: 360 pt; Open PDF row; Quick Look on iPhone, `NSWorkspace` on Mac.
- `Apps/Dom/Document/FilingSection.swift`: only if the other plan's folder-path control needs moving into the first Filing row; otherwise untouched.
- `Apps/Dom/Theme/DomTheme.swift`: `Chip` gets `size: .regular | .large` and an optional icon; new `pastChipFill` (light #EDEDF0, dark #2C2C2E, text primary) with its contrast in the header comment.
- `DomUITests/InboxFlowTests.swift`: assert the card ("Lichtwerke" header, "Due 15 Nov 2026" or the fixture's date), "Open PDF" exists; keep the edit-and-file flow.
- `DomUITests/AccessibilityAuditTests.swift`: no change expected; the Document audit must still pass (it reaches "File in Apartment" by swiping).
- `docs/how-it-works/inbox-and-filing.md`, `docs/how-it-works/mac-app.md`: Document screen bullets (Planned now, Built by `go`).
- `CHANGELOG.md`: one sentence under Unreleased (at `go`).

## Steps
1. Rebase on the built subfolders-and-labels change. Note where its folder-path control and labels row live.
2. `DomTheme.swift`: large `Chip` with icon, `pastChipFill`; contrast comment.
3. `SummaryCard.swift` with every read state; move the switches from `ToDoSection`.
4. `PagesView.swift`: height, Open PDF row, Quick Look (iOS) and `NSWorkspace` (macOS).
5. `DocumentView.swift`: section order, edit swap with animation and Reduce Motion, labels-row slot; `DetailsSection` From tweak.
6. UI tests; run the full checks; screenshots on iPhone 17 in light, dark and the largest accessibility text size, and the Mac window.
7. Docs and changelog.

## Decisions
1. Summary card on top: big sender and type, amount and due date as large chips, the to-do with its switches in one glass card, then the details; same on iPhone and Mac. **mine** (2026-11-29)
2. Open the full PDF in the PDF app from the Document screen. **mine** (2026-11-29)
3. iPhone opens it in Quick Look full screen (its share button reaches other apps); Mac opens it in the default PDF app. **agent's**
4. The pages move below the card, at 360 pt instead of 440. **agent's**
5. Switches that can't do anything are hidden instead of greyed (reminder needs a to-do, calendar needs a due date). **agent's**
6. A past due date: grey chip with a clock icon and "Was due …", plus one line why there's no reminder; the reminder switch stays usable. **agent's**
7. A status line on top of the card ("Ready to file", "Needs a look", "Filed in Car"). **agent's**
8. The File button stays at the end of the screen, not pinned to the bottom (the tab bar is there on iPhone). **agent's**
9. Stays a `Form`; editing swaps the card for today's fields. **agent's**
10. Labels row under the card, folder-path control as the first Filing row; their behavior is the other plan's. **agent's**

## Verification
- Contract checks, fast then full (including `xcodebuild test` on DomTest, iPhone 17).
- `scripts/run-app.sh`, then on the made-up letters: Lichtwerke (amount, due date, to-do), the "couldn't read" scan (needs a look), a Norvik-style letter with nothing to do; edit the subject and see the file name change; file it; open a filed letter from Folders (no File button).
- Open PDF on iPhone shows Quick Look; on the Mac (Dom Test, `~/Documents/Dom Test`) it opens Preview. Mac check needs the owner's MacBook session: **owner**.
- Accessibility: audit test passes; VoiceOver reads the card in order (status, sender heading, type, chips with "Amount" and "Due" in their labels, to-do, switches); largest accessibility text size has nothing cut off; Reduce Transparency shows a solid card; Reduce Motion has no slide.
- Light and dark screenshots compared to the mockups.

## Rule gaps
- "Glass only on the summary card; the rest of the screen stays system grouped rows" — a code rule once built; no rule file exists yet. Applies when this lands.
- "Open a document in the system's viewer: Quick Look on iPhone, `NSWorkspace` on Mac" — fits a future app-UI rule file.
