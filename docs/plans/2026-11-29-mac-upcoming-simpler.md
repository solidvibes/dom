---
status: implemented
---

# Mac Upcoming: the list in the middle, the calendar on the right
**Date**: 2026-11-29
**Status**: Implemented 2026-11-29 (owner checked the Mac in Dom Test)
**Touches**: docs/how-it-works/upcoming.md, docs/how-it-works/mac-app.md, docs/design/screens.md, docs/decisions/2026-11-29-mac-upcoming-list-and-calendar.md

One plan, one phase, one coder. Mac only: every change sits behind `#if os(macOS)` or in Mac-only files; the iPhone keeps List · Day · Week · Month exactly as it is.

## TL;DR
- Middle column is always the full List on the Mac; no Day view there.
- Right column is always the calendar in Upcoming, with a Week · Month switch in its own header.
- Old remembered `list`/`day` on the Mac reads as Month; nothing is migrated.
- View menu: Week ⌘1, Month ⌘2, Today ⌘T.
- Month: each week row grows to fit every item; the month scrolls; no "+N more", no dots fallback.
- Days of the months around show their things, muted (they are already in the read window).
- Overdue reminders sit on today's cell (Month) and today's all-day strip (Week), marked "Overdue", not on their old day.
- Week: the day row and the all-day strip become pinned headers inside the scroll view; the strip shows every item.
- ↑ ↓ scroll the calendar; ← → move a day, ‹ Today › a week or month, T today.
- The List follows the chosen day: scrolls to the first thing on or after it.
- Letters and flights opened in Upcoming open as a sheet; the calendar stays. "Back to Week/Month" goes.
- New DomCore helpers, tested: `UpcomingDays.calendarItems(on:today:)` and `UpcomingFeed.anchor(for:in:today:)`.
- `CalendarLayout.visible` and its test go (no "+N more" left anywhere).

## Context
The owner found the Mac Upcoming messy: in Week or Month the middle became one day, the month showed only dots in a normal window, busy days hid things behind "+N more", overdue reminders stayed on their old day, and scrolling got stuck ("I can't scroll; I found later I have to go to the top first"). Decision `docs/decisions/2026-11-29-mac-upcoming-list-and-calendar.md` (accepted) settles the shape; this plan builds it.

Today (code):
- `MacRootView` holds `@AppStorage("upcomingView")`; `detail` shows `MacCalendarView(mode:)` only in Week/Month and only while `model.selection == nil`; a selected letter or flight replaces it with a "Back to Week/Month" bar.
- `UpcomingContent` switches List/Day; on macOS Week/Month show `DayView` in the middle. `ViewSwitch` sits in the Mac toolbar (`.principal`).
- `MacCalendarView`: Month = `ViewThatFits` between `MonthDay` cells (lines that fit, "+N more", `GeometryReader` per cell) at `minWidth: 7 * 96` and `DayCell` dots; outside days hide their lines (`if !isOutside`). Keys: ← → day, ↑ ↓ week, T.
- `MacWeekGrid`: header + all-day strip (capped at 3 rows, "+N more") sit above a `ScrollView` of hours, so the wheel over them does nothing.
- `UpcomingDays.build` puts reminders due before today in `overdue` (used only by `DayView`) and also on their own day when in range.
- `AppModel.show/open` on the Mac put a document or flight in `selection` (the right column).

## Constraints
- Rules: `AGENTS.md` (always-on). No `.agents/skills/` rule covers Upcoming or the Mac app (`dom-folder` and `opening-documents` are not touched; `DocumentView`'s Open PDF is unchanged).
- Packs: none (`docs/stack.md` has no `## Packs`).
- Skills to load: `accessibility` (VoiceOver labels for the cells and the switch, keyboard reach, Reduce Motion for the list scroll, contrast of muted text on Paper and Surface) and `writing` (the words "Overdue", "Week", "Month", "Done").
- Load-bearing invariants from `AGENTS.md`:
  - Apple's apps keep their data; nothing new is saved. Reads stay live (the shown period and one either side).
  - Warm Studio: no calendar colours; Dom blue only as the to-do dot and selection (the chosen day stays a Surface cell, no blue).
  - Never log titles or any event or reminder words; only short IDs.
  - iPhone unchanged. Dom Test keeps using the fixture and its own "Dom Test" calendar.
- Risk areas (contract): none touched. Event delete and writes are unchanged.
- Layers: `DomCore` ← `Apps/Dom`. New pure logic goes in `DomCore` with tests; the app only draws.

## Approach

### 1. Layout and the remembered view
- `MacRootView.detail`: when `model.sidebar == .upcoming`, always `MacCalendarView()`; otherwise as today (selection, folder home, "No letter selected"). Delete `showsCalendar`, the "Back to …" `safeAreaInset`, `@FocusedValue(\.letter)` and `@AppStorage("upcomingView")` from `MacRootView`.
- `UpcomingContent` on macOS shows `list` only (no `DayView`, no `ViewSwitch` in the toolbar, no `leaveCalendar()`; the `onChange(of: mode)` stays iOS-only). "+" adds on `upcoming.focusDay` on the Mac (`newEvent()` keeps the List → today rule on iOS).
- The Mac's view: same `@AppStorage("upcomingView")` key (UserDefaults are per device already). Add `UpcomingViewMode.onMac` (`.week` stays `.week`, everything else `.month`) and read it through a `Binding` that maps on get and writes the chosen value on set. An old `list` or `day` shows as Month; it is overwritten the first time the owner switches. No migration code.
- The Week · Month switch: a two-segment `Picker("View", …)` (`.segmented`, labels hidden, `.fixedSize()`) in the calendar's `PeriodHeader` row, between the title and ‹ Today ›. `PeriodHeader` gets an optional trailing `accessory` view (default `EmptyView`), so the iPhone call sites don't change. At narrow widths `PeriodHeader`'s `ViewThatFits` stacks it under the title, as it does today.
- `MacCommands`: the View menu loops over `[.week, .month]` (not `UpcomingViewMode.allCases`) with ⌘1 and ⌘2, then Today ⌘T, enabled whenever `upcoming != nil` (drop the `!= .list` guard). File › New Event ⌘N unchanged. Doc comments updated.

### 2. Month
- One vertical `ScrollView` per month: `LazyVStack(pinnedViews: [.sectionHeaders])` with the weekday names + hairline as the pinned header (Paper background) and the week rows as the section. Pinned inside the scroll view, so the wheel works over the header too.
- A week row is an `HStack(spacing: 0)` with `.fixedSize(horizontal: false, vertical: true)`; each cell is a `VStack` of the number and every line, `.frame(maxHeight: .infinity, alignment: .topLeading)`, so the row is as tall as its busiest day. Minimum row height = (viewport height − pinned header height) ÷ number of weeks (viewport from `onScrollGeometryChange` `containerSize.height`, the header's height measured with `onGeometryChange` into `@State`), so a quiet month fills the window as now and a busy one grows and scrolls.
- Delete the per-cell `GeometryReader`, the line-fitting maths, "+N more", `ViewThatFits` with `minWidth: 7 * 96` and the `DayCell` fallback. Lines keep `lineLimit(1)` and truncate at the tail; the time stays in front of a timed event.
- Outside days: show their lines. `CalendarLine` and `AllDayBar` get `isMuted` (title in `DomTheme.muted` instead of ink; marks unchanged); the number stays muted as today. Their event lines open the details and their VoiceOver actions exist like any other day. The data is there: a month's read window is the previous month's grid start to the next month's grid end, which covers the current grid's leading and trailing days.
- A new month opens scrolled to the top (the `.id(period)` already gives a fresh scroll view).

### 3. Overdue on today
- `UpcomingDays.calendarItems(on day: Day, today: Day) -> [UpcomingItem]` (DomCore, pure):
  - `day == today`: `overdue + items(on: today)`.
  - `day < today`: `items(on: day)` without reminders (every open reminder on a past day is overdue, and it now lives on today).
  - later days: `items(on: day)`.
- `UpcomingDays.build` is unchanged, so the iPhone's Day (Overdue group first) and its Week/Month marks stay as they are.
- Mac Month cells, the Week strip, the Week header's VoiceOver label and `MonthDay`'s VoiceOver label use `calendarItems`. The strip stays hidden from VoiceOver, so the day's spoken label (header and Month cell) puts overdue items first and says so: "Today, Tuesday 15 December. 2 overdue: Pay Lichtwerke, Renew passport. 3 things: …" (a `spokenLabel` variant with an `overdue` count, in DomCore, tested). An overdue item (its `day < today`) on today shows "Overdue" in muted text where a time would be ("• Overdue Pay Lichtwerke"); `CalendarLine` takes `isOverdue`. It stays until ticked off in the List or Reminders (it is an open reminder; the next live read drops it).

### 4. Week
- Header (weekday + number) and all-day strip move into one `ScrollView` as a pinned section header (`LazyVStack(pinnedViews: [.sectionHeaders])`, Paper background, hairline under it); the hours are the section. The wheel works anywhere over the week.
- The strip shows every item (delete `stripRows` and "+N more"); the header grows with the busiest day. Accepted cost: a day with many to-dos makes the pinned header tall and leaves less room for hours.
- Opens at 07:00 through the shared `ScrollPosition` (section 5); drop the `ScrollViewReader`. The content is header (height H) then the hours, and the pinned header covers the top H of the view, so `position.scrollTo(y: 7 * hourHeight)` puts the 07:00 line right under the pinned header whatever H is. Decided: 07:00 is the first hour visible below the header.

### 5. Keys and scrolling
- `MacCalendarView` keeps ← → (a day), T (today) and ‹ Today › (a week or a month). ↑ ↓ no longer move a week: they scroll the calendar by 48 pt (one hour row), clamped to the content. Both Month and Week.
- Ownership: `MacCalendarView` owns one `@State var position = ScrollPosition()` and `@State var offset: CGFloat` (from `onScrollGeometryChange` of `contentOffset.y`); it passes `$position` and `$offset` to the Month scroll view and to `MacWeekGrid`. On a period or mode change (`onChange(of: period)`) it resets: Month → `position.scrollTo(edge: .top)`, Week → the 07:00 target (section 4), and `offset = 0` until the new geometry arrives, so an old offset never carries into the next period.
- Each column scrolls where the pointer is: the List is its own `List`; the calendar's headers are inside its scroll view (above). `periodSwipe` stays (a click-drag sideways; a trackpad scroll is not a drag). If the run shows it still swallows vertical scrolling over the month, drop `periodSwipe` from the Mac calendar only and say so in the PR.
- Delete the `#if os(macOS)` key handling and `focusable` from `DayView` (it no longer shows on the Mac).

### 6. The List follows the chosen day
- `UpcomingFeed.anchor(for day: Day, in groups: [UpcomingGroup], today: Day) -> UpcomingAnchor` (DomCore, pure), `enum UpcomingAnchor { case top, item(String) }`:
  - `day <= today` → `.top`.
  - otherwise the first dated item (in list order) whose `day >= day` → `.item(id)`.
  - none (past the last thing, or beyond the 90 days) → the last dated item → `.item(id)`; no dated items → `.top`.
- On the Mac, `UpcomingContent.list` sits in a `ScrollViewReader`; a clear top marker row id (`"upcoming-top"`, empty, zero height, `.domRows()` not needed) or the first row is the `.top` target. Rows get `.id(item.id)`. It scrolls with `anchor: .top` on `onChange(of: upcoming.focusDay)` (animated, `.snappy`, none under Reduce Motion), and also, without animation, on appear and on `onChange(of: upcoming.groups)` (the first load and later reloads), so coming back to Upcoming on a later day shows the List at that day. So clicking a day, ← →, ‹ Today ›, T and ⌘T all move the List; a click on the day already chosen does nothing.

### 7. Letters and flights as a sheet
- `AppModel` (macOS): `var upcomingSheet: Route?`. `show(_:)` and `open(_:)`: a list route as today; a document or flight while `sidebar == .upcoming` → `upcomingSheet`; otherwise `selection`. `closeDocument()` also sets `upcomingSheet = nil` (a Dom to-do's letter can still be in Inbox and be filed from the sheet; a flight's saved Edit calls it too).
- While `upcomingSheet != nil`, every `show(_:)` (a label chip, a flight's document, a folder) appends to `var upcomingSheetPath: [Route]`, the sheet's `NavigationStack(path:)`, so it pushes inside the sheet and the hidden Upcoming List never changes. Opening or closing the sheet clears the path. `MacRootView`'s `onChange(of: model.sidebar)` clears it too.
- `extension Route: Identifiable { var id: Self { self } }`.
- `UpcomingContent` (macOS) presents it: `.sheet(item: $model.upcomingSheet) { NavigationStack(path: $model.upcomingSheetPath) { RouteView(route:).routeDestinations() }.toolbar { Done (.cancellationAction, so Esc closes) }`. The sheet's Done is hidden while the letter is being edited (`@FocusedValue(\.letter)?.isEditing`, as the old Back bar did), so DocumentView's own Cancel / Done own Esc and the buttons then. Sheet size: `.frame(minWidth: 760, idealWidth: 900, minHeight: 560, idealHeight: 700)`. A flight's documents push inside the sheet's stack.
- Nested sheets: a flight's Edit sets `upcoming.eventSheet`. While `upcomingSheet != nil` the outer event-sheet binding reads `nil`, and the route sheet's content carries its own `.sheet(item: eventSheet)`, so the editor opens over the flight. The event details' "Open Letter" closes the event sheet and calls `model.open(id)`; if macOS drops the second presentation in the same update, present the route from the event sheet's `onDismiss` instead (check in the run).
- The List rows don't change: `RouteList` on the Mac calls `model.show`, which now opens the sheet; `model.selection` stays `nil` in Upcoming, so no row shows a selected bar. Accepted: moving with ↓ in the List onto a flight row opens its sheet, as it opened the right column before.

### Ruled out
- A separate Mac storage key for the view: per-device UserDefaults already keep the iPhone and the Mac apart; a mapping is enough.
- Moving overdue in `UpcomingDays.build`: it would change the iPhone's Day and marks.
- Scrolling the List to a day by section header: the groups are Today / This week / Later, not days.
- Capping the Week strip with its own inner scroll: a nested scroll is what got stuck.
- One shared sheet slot for events and routes: it would rework `EventSheet` on the iPhone too.

## Files
- `Packages/DomCore/Sources/DomCore/Upcoming/UpcomingDays.swift` — add `calendarItems(on:today:)`; `spokenLabel` takes an overdue count and speaks those first.
- `Packages/DomCore/Sources/DomCore/Upcoming/UpcomingFeed.swift` — add `UpcomingAnchor` and `anchor(for:in:today:)`.
- `Packages/DomCore/Sources/DomCore/Upcoming/CalendarLayout.swift` — delete `visible(count:fitting:)`.
- `Packages/DomCore/Tests/DomCoreTests/UpcomingDaysTests.swift` — tests for `calendarItems`.
- `Packages/DomCore/Tests/DomCoreTests/UpcomingFeedTests.swift` — tests for `anchor`.
- `Packages/DomCore/Tests/DomCoreTests/CalendarLayoutTests.swift` — delete `visibleLines`.
- `Apps/Dom/AppModel.swift` — `upcomingSheet`, `upcomingSheetPath`, `show`/`open`/`closeDocument` on the Mac; `Route.day` comment stays iPhone.
- `Apps/Dom/Root/Routes.swift` — `Route: Identifiable`.
- `Apps/Dom/Mac/MacRootView.swift` — Upcoming detail is always the calendar; delete Back bar, `showsCalendar`, the two unused properties; clear `upcomingSheet` on sidebar change.
- `Apps/Dom/Mac/MacCommands.swift` — Week ⌘1, Month ⌘2, Today ⌘T; comments.
- `Apps/Dom/Upcoming/UpcomingView.swift` — Mac: list only, no toolbar switch, "+" on the chosen day, list follows `focusDay`, route sheet; `UpcomingViewMode.onMac`; `ViewSwitch` iOS-only.
- `Apps/Dom/Upcoming/PeriodHeader.swift` — optional trailing `accessory`.
- `Apps/Dom/Upcoming/MacCalendarView.swift` — reads the mode itself; Week · Month switch; scrolling Month with growing rows; muted outside days; overdue on today; ↑ ↓ scroll; `CalendarLine`/`AllDayBar` `isMuted`, `CalendarLine` `isOverdue`.
- `Apps/Dom/Upcoming/MacWeekGrid.swift` — one scroll view with pinned header and strip; no cap; overdue on today; scroll position for ↑ ↓.
- `Apps/Dom/Upcoming/DayView.swift` — delete the macOS key handling.
- `Apps/Dom/Upcoming/DayCell.swift` — delete `isSelected` if no caller passes it any more (only the Mac fallback did).
- `docs/how-it-works/upcoming.md`, `docs/how-it-works/mac-app.md`, `docs/design/screens.md` — Planned → Built when it lands (`go`).
- `CHANGELOG.md` — one sentence under `## Unreleased`.

## Steps
- [x] 1. DomCore: `calendarItems(on:today:)`, `spokenLabel` with overdue first, `UpcomingAnchor` + `anchor(for:in:today:)`, delete `CalendarLayout.visible`; tests (overdue moves to today and leaves its old day; past day keeps events and birthdays; anchor for past, today, a day with things, a gap day, past the last thing, empty feed). `swift test --package-path Packages/DomCore`.
- [x] 2. Routes and `AppModel`: `Route: Identifiable`, `upcomingSheet`, `show`/`open`/`closeDocument`.
- [x] 3. `UpcomingContent` (Mac): list only, the route sheet (with the nested event sheet), "+" on `focusDay`, the List follows `focusDay`; `UpcomingViewMode.onMac`; `ViewSwitch` iOS-only. `MacRootView` detail and clean-up. `MacCommands`.
- [x] 4. `MacCalendarView` Month: switch in `PeriodHeader`'s accessory, scrolling month with pinned weekday names, growing rows, muted outside days, overdue on today, ↑ ↓ scroll, ← → T kept; delete the fallback and "+N more". `DayCell` and `DayView` clean-up.
- [x] 5. `MacWeekGrid`: pinned header and strip inside the scroll view, every item in the strip, overdue on today, ↑ ↓ scroll, 07:00 on open.
- [x] 6. Docs: move the Planned sections in `upcoming.md`, `mac-app.md` and `screens.md` to Built and drop the replaced Built text, including `upcoming.md`'s "in the Mac toolbar" (Calendar views, first bullet) and its Mac bullet, `mac-app.md`'s whole Upcoming bullet (toolbar switch, ↑ ↓ a week, "in Day, ← → and T work in the middle", Back to Week/Month, ⌘1–4) and `screens.md`'s Mac Upcoming line; decision file unchanged; `CHANGELOG.md`.
- [ ] 7. Full checks, then the Mac run below.

## Decisions
1. **mine** — On the Mac, the middle column is always the full List; the right column is always the calendar. No List or Day view on the Mac.
2. **mine** — The calendar offers Week · Month, switched on the calendar itself (its header), not in the toolbar.
3. **mine** — Month: each week row grows so every item on a day shows; no "+N more"; the month scrolls when taller than the window.
4. **mine** — Clicking a day marks it (Surface cell) and scrolls the List to it.
5. **mine** — An overdue reminder shows on today in Month and Week, marked overdue, until it is done.
6. **agent's** — The month always shows words, cut short at the end when tight; never only dots. The time stays in front of timed events. (Decision file default.)
7. **agent's** — Days of the months before and after show their things, muted, and open like any other. (Decision file default.)
8. **agent's** — Overdue reminders show only on today in the Mac calendar, not also on their old day; the iPhone is unchanged (its Day keeps the Overdue group, its marks stay on the old day).
9. **agent's** — "Overdue" is a muted word where the time would be; no colour.
10. **agent's** — Week: the day row and the all-day strip are pinned at the top of the week's one scroll view; the strip shows every item. Cost: a very busy day makes the top taller.
11. **agent's** — ↑ ↓ scroll the calendar by one hour row; ← → still move a day; ‹ Today › a week or a month; T today. (Decision file default.)
12. **agent's** — View menu: Week ⌘1, Month ⌘2, Today ⌘T (was List ⌘1 … Month ⌘4).
13. **agent's** — The Mac remembers Week or Month under the same device setting; an old List or Day shows as Month. No migration.
14. **agent's** — The List follows the chosen day whenever it changes (click, ← →, ‹ Today ›, T): to the top for today or a past day; to the first thing on or after a later day; to the last thing when nothing is that late (including beyond the List's 90 days).
15. **agent's** — Letters and flights opened in Upcoming (rows, "Open document", "Open Letter", a `dom://` link while Upcoming is open) open as a sheet with Done (Esc). A flight's Edit opens the editor over that sheet. (Decision file default.)
16. **agent's** — "+" and ⌘N add on the chosen day on the Mac (never "today because List").
17. **agent's** — `CalendarLayout.visible`, the Mac dots fallback, the middle Day view on the Mac and the "Back to Week/Month" bar are deleted. iPhone `DayView`, `WeekView`, `MonthView` and `DayCell` stay.
18. **agent's** — While a letter or flight sheet is open, anything it opens (a label, a document) pushes inside the sheet.
19. **agent's** — The sheet's Done hides while a letter is being edited; the letter's Cancel / Done take Esc and ⌘↩.
20. **agent's** — Today's spoken label says the overdue reminders first ("2 overdue: …").

## Deviations
- `CalendarLayout.visible` and its test were deleted in the app commit, not in the DomCore commit, so every commit builds.
- One `ScrollMetrics` (offset, content height, container height) replaces the single `offset`, so ↑ ↓ can clamp to the content. The month's viewport height comes from `onGeometryChange` on its scroll view.
- `spokenLabel` keeps its signature: it finds the overdue items itself (`UpcomingItem.isOverdue(today:)`, new in DomCore).
- Month's hairlines are overlays on each cell, so they add no height to a row.

## Verification
Contract `checks` (full): `solidvibes lint . && swift test --package-path Packages/DomCore`, then `xcodegen generate`, the DomSorter and DomSorterTest macOS builds, Dom and DomTest for iOS Simulator and macOS, and `xcodebuild test … -scheme DomTest … iPhone 17 Pro Max` (iOS UI tests must pass unchanged: proof the iPhone Upcoming didn't move).

Unit (DomCore): the new tests in `UpcomingDaysTests` and `UpcomingFeedTests` pass; `CalendarLayoutTests` passes without `visibleLines`.

Mac run (Dom Test for macOS on the fixture, never prod, never the real folder; the existing UI tests are iOS only, so this is by hand or driven by the verifier). For each, a screenshot:
- Upcoming opens with the List in the middle and Month on the right (fresh install) or the last Week/Month. With `defaults write app.dom.test upcomingView list` (and `day`) before launch it opens on Month.
- Week · Month switch in the calendar header; ⌘1 / ⌘2 switch; no switch in the toolbar.
- Month at the 900 × 600 minimum window: words in every cell, nothing "+N more", no dots; a busy fixture day grows its row; the month scrolls with the wheel over the weekday names and over the cells.
- Outside days show their things in muted text.
- An overdue fixture reminder sits on today with "Overdue", not on its old day; ticking it in the List removes it from today.
- Week: wheel scrolls over the day row, the strip and the hours; opens at 07:00 visible; the strip shows every item.
- ↑ ↓ scroll Month and Week; ← → move a day; T and ⌘T go to today; ‹ › move a week or month.
- Clicking a later day scrolls the List to its first thing; today or a past day to the top; a day after the last thing to the last thing.
- Open a Dom to-do's letter and a flight from the List: a sheet over Upcoming, calendar still behind; Done and Esc close it; a flight's Edit opens the editor over it; the event details' Open Letter opens the letter sheet.
- In a letter sheet: Edit, then Esc cancels the edit (the sheet stays, one Done visible); Esc again closes the sheet. ⌘O, Edit and File ⌘↩ from the Letter menu work on the letter in the sheet (if `focusedSceneValue` does not reach the menu from a sheet, switch `DocumentView` to `focusedValue` there and say so in the PR).
- File a Dom to-do's Inbox letter from the sheet: it files and the sheet closes.
- Tap a label chip in the letter sheet: the label list pushes inside the sheet; Upcoming's List is unchanged behind it.
- Pick a later day, go to Inbox and back to Upcoming: the List is at that day.
- New Event via "+", ⌘N and double-click lands on the chosen day.
- VoiceOver on today's Month cell and today's Week header reads "N overdue" with their titles first; keyboard reaches the switch.
- Only the owner can do: try it on their own Mac with real calendars (Dom Test) and say whether scrolling now feels free everywhere.

## Rule gaps
End-state gotchas the implementing run should write once the code lands (no rule file covers Upcoming or the Mac app today, so this needs a new rule file, e.g. `.agents/skills/mac-upcoming/SKILL.md`; the owner's call):
- On the Mac, headers that sit over a scrolling grid go inside the `ScrollView` as pinned section headers, never above it, or the wheel stops working over them.
- On the Mac, a letter or flight opened from Upcoming goes to `AppModel.upcomingSheet`, never `selection`; a sheet presented from inside it carries its own `.sheet` and the outer one reads `nil` meanwhile.
- The Mac calendar reads `UpcomingDays.calendarItems(on:today:)`, never `items(on:)`, so overdue reminders sit on today.
