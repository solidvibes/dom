# Design system

Built from `docs/design/direction.md` (Warm Studio, simpler, more space). It becomes `Apps/Shared/DomTheme.swift` in Phase 1 of `docs/plans/2026-11-29-app-redesign.md`.

**The rule that changed:** blue no longer means "you can tap this". Ink does: every button, switch and the + button is ink. Dom blue is only the to-do dot and what is selected (Mac list and sidebar selection, focus rings). Exception: in the calendar grids the chosen day is a Surface cell, not blue ("no colour in the grid"). The words on a chip or button always say what it is, so colour never carries meaning alone.

## Colours
| Job | Light | Dark |
|---|---|---|
| background (Paper) | #FBFAF8 | #161412 |
| surface | #F2EFEA | #24211E |
| text (Ink) | #1A1714 | #F2EEE8 |
| muted text | #716A63 | #9A928A |
| primary (Ink, buttons and switches) | #1A1714 | #F2EEE8 |
| on primary | #FBFAF8 | #161412 |
| accent (Dom blue: to-do dot, selection, focus) | #0066CC | #4DA3FF |
| on accent | #FFFFFF | #161412 |
| error | #B42318 | #FF8A7A |
| on error | #FFFFFF | #161412 |
| success | #276B43 | #6CC995 |
| line (hairlines, thumbnail edge, pressed card) | #E8E3DC | #322D29 |
| chip (a chip on a Surface card) | #FBFAF8 | #161412 |
| thumbnail paper (placeholder page) | #FFFFFF | #2E2A26 |
| thumbnail lines (placeholder text lines) | #D9D3CB | #45403A |
| test badge | #FF9500 (text #000000) | #FF9500 (text #000000) |

- A chip on Paper (not inside a card) uses Surface as its fill.
- Never muted text on Line: 4.17:1 light, 4.44:1 dark. A pressed card goes to Line with ink text only.
- Thumbnails show the real first page as it is (white paper) in both modes, with a 0.5 pt Line edge.

## Type
| Role | Font | Size | Weight | Line height |
|---|---|---|---|---|
| display | SF Pro (`.largeTitle`) | 34 | 600 | 1.1 |
| title | SF Pro (`.title`) | 28 | 600 | 1.15 |
| heading | SF Pro (`.headline`) | 17 | 600 | 1.3 |
| body | SF Pro (`.body`) | 17 | 400 | 1.35 |
| label | SF Pro (`.subheadline`) | 15 | 500 | 1.3 |
| small | SF Pro (`.footnote`) | 13 | 400 | 1.3 |

- Sizes are Dynamic Type's at the default size; every role grows with the system text size. Nothing uses a fixed size.
- Headings (display, title, heading) use tight tracking: −0.6 pt at display, −0.4 at title, −0.2 at heading (`.tracking`, scaled with `@ScaledMetric`).
- Amounts and dates use tabular digits (`.monospacedDigit()`).
- Screen titles stay the system navigation titles, so they collapse on scroll as Apple's do.
- `small` is for dates, counts and captions only, never for a sentence you must read.

## Spacing
Base: 4. Scale: 4, 8, 12, 16, 20, 24, 32, 48, 64.

- Page side margin: 20 (iPhone), 24 (Mac content columns).
- Wide iPhone screen (the iPhone Duo open): lists and the Upcoming switch keep a 680 pt column (side margins included), centred; the tabs and + stand as iOS's own column on the right edge.
- Inside a card: 20. Between cards: 12. Between sections: 32. Under a screen's sentence: 24.
- A card holds at most three lines of text and two chips.
- Paddings that sit next to text scale with Dynamic Type (`@ScaledMetric`).

## Corners
| Part | Radius |
|---|---|
| small | 10 |
| card | 24 |
| sheet | system (iOS and macOS sheets keep Apple's own) |

- Chips and buttons are capsules. A thumbnail has 4. The summary card has 28.
- Corners are continuous (`.rect(cornerRadius:style: .continuous)`).

## Icons
SF Symbols, outline by default, the filled variant only for a selected tab or sidebar item. Ink, or muted when secondary; sized with the text next to them. In use: `tray` Inbox, `calendar` Upcoming, `folder` Folders, `magnifyingglass` Search, `plus` Add, `doc.viewfinder` Scan, `folder.badge.plus` new folder, `tag` label, `checklist` to-do, `checkmark.circle` nothing to do, `clock` past date, `exclamationmark.circle` needs a look, `hourglass` being read, `moon.zzz` reader asleep, `arrow.up.forward.app` Open PDF (Mac), `arrow.up.left.and.arrow.down.right` Open PDF (iPhone), `doc` own file.

## Illustration
None. The only pictures are the letters' own first pages.

## Components
- **Letter card:** Surface card, padding 20. Thumbnail on the left (52 × 72 pt, scales with text up to 1.5×), then sender (heading, two lines max), one muted line (type · date), then up to two chips. States: normal; pressed (fill goes to Line); selected on Mac (Surface plus a 3 pt Dom blue bar on the leading edge and the selected trait); being read (placeholder page with a slow shimmer, muted "Reading on the Mac…" or "Waiting for the Mac"); needs a look (`exclamationmark.circle` and the reason in ink, no chips); no thumbnail yet (placeholder page). At accessibility text sizes the thumbnail moves above the text.
- **Thumbnail:** the first page from `Dom/.dom/thumbs/<id>.jpg`, aspect-fit, 4 pt corners, Line edge. States: shown; not here yet (placeholder: thumbnail paper with three grey lines); own file (placeholder with `doc`). Hidden from VoiceOver (decorative; the card's words say what it is).
- **Summary card:** the top of the Document screen. Surface, radius 28, padding 24, no glass. Status line (label, muted), needs-a-look reason when there is one, sender (title, header trait), type · subject (body, muted), letter date (small, muted), amount and due chips, divider, to-do (heading with `checklist`) and its switch rows. States: ready, needs a look, filed ("Filed in Work › Norvik GmbH"), nothing to do, past due date, editing (replaced by the fields).
- **Chip:** capsule, Chip fill, ink label text, optional leading symbol, padding 12 × 6 (scaled). Kinds: folder path (`folder` + "Work › Norvik GmbH", truncates in the middle; new: `folder.badge.plus` + "New · Work › Norvik GmbH"), to-do (an 8 pt Dom blue dot + "Pay €1,490.64 by 1 Jan 2027"), amount ("€1,490.64"), due ("Due 1 Jan 2027"), past (`clock` + "Was due 15 Nov 2026", muted text). Large size on the summary card: title-weight number over a small muted caption ("Amount", "Due"). Chips that you can tap (labels, folder) have a 44 pt hit area.
- **Label chip:** a chip with `tag` and the name; tap opens the label screen; a trailing ✕ (44 × 44 pt hit area) removes it, with a "Remove" VoiceOver action. Up to 3 per letter, all from Dom; no adding by hand. States: normal, pressed, removing (fades out); no labels: no row.
- **Ink primary button:** capsule, Ink fill, on-primary label (heading), min height 52, full width on iPhone. States: normal; pressed (scale 0.97 and 80 % opacity; just opacity under Reduce Motion); disabled (Surface fill, muted label); focused (system focus ring in Dom blue); busy (a small spinner replaces the label, width kept).
- **Secondary button:** capsule, Surface fill (Paper when on a card), ink label. Same states. For "Open PDF" and "Edit".
- **Switch row:** label on the left (body), system Toggle tinted Ink, a muted hint under it when needed. States: on, off, disabled (muted label, hint says why), changing (selection haptic once).
- **Section header:** heading in ink with a muted count on the right ("Ready to file  2"). 32 above, 12 below. Header trait. No box.
- **Empty / All sorted:** full screen on Paper, centred: "All sorted." (display), one muted line, no picture. Other empty screens: title (heading), one muted line saying what goes here and the one next step.
- **Error message:** inline under the thing it is about, `exclamationmark.circle` in Error colour + ink words ("That folder was renamed. Pick it again."), announced by VoiceOver.
- **Sidebar row (Mac):** system sidebar row: SF Symbol, name, muted count badge. Selected: system selection in Dom blue. A folder's subfolders are not in the sidebar; they open in the list.
- **Calendar grid (Upcoming Week and Month):** hairlines on Paper, no card and no cell fill; no calendar colours. A hairline is 1 pixel (`1 / displayScale`) in Line, between rows and columns and under the weekday row; the Mac Month and Week hour grid use rows and columns, the iPhone Month only lines between weeks. Today: a small ink circle behind the number (on-primary, semibold). Chosen day (Mac): Surface cell or header, no blue. Days of other months: muted number, no marks. Marks: Dom blue dot (to-do), Muted dot (event, other reminder), ink ring (birthday). Pressed (iPhone): Line fill with all text ink (never muted on Line).
- **All-day bar:** Surface fill, radius 4, title in ink (caption); a multi-day event's bar runs to the cell edge on the sides it continues and shows its title on its first day and each week row's first day.
- **Event block (Mac hour grid):** Surface fill, a 2 pt ink leading edge, radius 4, time muted and title in ink (caption), at least 20 pt tall, overlaps side by side. The "now" line is 1 pt ink with a 6 pt dot.
- **Tab bar (iPhone):** the existing floating Liquid Glass bar (Inbox, Upcoming, Folders, Search) with the round + button beside it (opens Add to Inbox: Scan or Browse), Ink with an on-primary symbol. Selected tab: ink icon and label on the bar's pill; others muted.
- **Toolbar buttons:** system toolbar (Liquid Glass), ink symbols: Open PDF, Edit, Done.

## Accessibility
Checked: basics 1 (contrast), 2 (text grows), 6 (touch size), 7 (colour never alone).

| Pair | Light | Dark |
|---|---|---|
| Ink on Paper | 17.11:1 | 15.90:1 |
| Ink on Surface | 15.56:1 | 13.86:1 |
| Muted on Paper | 5.10:1 | 6.00:1 |
| Muted on Surface | 4.64:1 | 5.23:1 |
| On primary on Ink (buttons) | 17.11:1 | 15.90:1 |
| Ink on Chip (Paper) inside a card | 17.11:1 | 15.90:1 |
| Ink on Line (pressed card) | 13.98:1 | 11.78:1 |
| Dom blue on Paper (dot, non-text, 3:1 needed) | 5.34:1 | 7.00:1 |
| Dom blue on Surface (dot, selection bar) | 4.85:1 | 6.10:1 |
| On accent on Dom blue | 5.57:1 | 7.00:1 |
| Error on Paper | 6.30:1 | 8.02:1 |
| Error on Surface | 5.73:1 | 6.99:1 |
| Success on Paper | 6.16:1 | 9.12:1 |
| Success on Surface | 5.60:1 | 7.95:1 |
| Black on test badge | 9.55:1 | 9.55:1 |

- Muted on Line fails (4.17:1, 4.44:1), so it is never used.
- Success light went from #2E7D4F (4.40:1 on Surface) to #276B43.
- Text grows: every role is a Dynamic Type style; cards and chips wrap and stack (`ViewThatFits`) up to the largest accessibility size; the thumbnail moves above the text there.
- Touch size: every tappable thing is at least 44 × 44 pt, including a label chip's ✕.
- Colour never alone: the to-do dot always sits next to the words; a selected row also has the selected trait; past dates have `clock` and "Was due"; needs a look has its icon and words.
