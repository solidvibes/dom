# Direction

**Approved:** 2026-11-29, by the owner. Decision: `docs/decisions/2026-11-29-design-direction.md`.

**A · Warm Studio**, simpler and with more space. Built on Rather's Warm Studio (`rather.monorepo/vault/app/design-language.md`), with Dom's own blue instead of Rather's area colours and SF Pro instead of Geist.

## Palette

| Name | Light | Dark | Job |
|---|---|---|---|
| Paper | `#FBFAF8` | `#161412` | The page behind everything |
| Surface | `#F2EFEA` | `#24211E` | Cards and groups. No border, no shadow |
| Line | `#E8E3DC` | `#322D29` | Hairlines, a thumbnail's edge, a pressed card |
| Ink | `#1A1714` | `#F2EEE8` | Text, every button, switches, the Scan button |
| Muted | `#716A63` | `#9A928A` | Hints, dates, counts (5.1:1 on paper light, 6.0:1 dark) |
| Dom blue | `#0066CC` | `#4DA3FF` | Only a dot that means "to do", and what is selected |

## Type pair

- **Headings:** SF Pro, semibold, tight letter spacing. "2 letters are ready to file."
- **Body:** SF Pro, regular. "HKV wants €1,490.64 by 1 January."
- System fonts only, all sizes from Dynamic Type.

## Mood

Warm · Quiet · Human.

## What it looks like

- Speaks in sentences: "Good evening. 2 letters are ready to file."
- Flat cards on warm paper. No borders, no shadows, no glass on content. Liquid Glass only on the controls Apple puts it on: the tab bar, toolbars, the Scan button.
- Ink buttons. Colour never asks you to tap.
- Every letter card shows a small picture of its first page.
- A full-screen "All sorted." when Inbox is empty.
- Mac: three columns; with room, the letter's card and its first page sit side by side.

## Liked

- A, Warm Studio (recommended and picked): calm, premium, same family as Rather.
- The owner's changes on top: "warm studio, but simpler and more spacing. put some visuals on cards with PDFs as well":
  - Simpler: at most two chips per card, fewer lines, fewer decorations.
  - More space: bigger gaps between cards, more padding inside them.
  - A first-page thumbnail on every letter card (Inbox, folder lists, search results, the label screen), and bigger pages on the Document screen.
- Kept from before: the iPhone Details list, the summary card, Open PDF, everything Apple-native (Liquid Glass tab bar, system fonts, native motion, haptics). The Mac window needed more care.

## Rejected

- **B · Ledger:** white, black rules, big numbers in columns. Not picked.
- **C · Night:** black, condensed type, a ring of counts. Not picked.
