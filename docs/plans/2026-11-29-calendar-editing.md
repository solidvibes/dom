---
status: implemented
---

# Calendar: Apple-like grid, and adding and editing events
**Date**: 2026-11-29
**Status**: Implemented 2026-11-29 (on feat/calendar-editing, not merged)
**Touches**: docs/how-it-works/upcoming.md, docs/how-it-works/mac-app.md, docs/design/system.md, docs/design/screens.md, docs/decisions/2026-11-29-upcoming-calendar-views.md

Two streams, six phases, one commit each, in order. Each phase builds and passes the checks on its own. Stream 1 (the look) is Phases 1–3; Stream 2 (adding and editing) is Phases 4–6. Inner layer (DomCore) first inside each stream, UI after.

## TL;DR
- Week and Month become a plain grid: hairlines on Paper, no Surface card, no cell fills.
- No calendar colours anywhere in the calendar. Events are ink text with muted times; all-day events are a Surface bar.
- Mac Month: weekday names on top, day numbers top-right, as many lines as fit, then "+N more".
- Today: a small ink circle on the number. The Mac's chosen day: a Surface cell, no blue.
- Dom to-dos keep their blue dot; it is the one mark that means "you have to do this".
- Mac Week becomes Apple's hour grid: all-day strip on top, hours down the side, side-by-side overlaps, an ink "now" line.
- iPhone Month keeps Apple's iPhone look: centred numbers, up to 3 small marks, now grey instead of coloured.
- New: a "+" in the Upcoming toolbar; Mac double-click on a day, hour or all-day strip; iPhone long-press a day.
- Tap an event: a detail sheet, then Edit. One Dom-styled SwiftUI editor for iPhone and Mac.
- Fields: title, all-day, starts, ends, repeat, calendar (writable only), alert, location, notes.
- Delete from the detail sheet, always confirmed; repeating events ask "This Event Only" or "All Future Events".
- Read-only: subscribed, holiday and birthday calendars, invitations (events with attendees), and Dom's own letter events.
- Writes go through EventKit (`CalendarSource`, one store); Apple's Calendar keeps the data, Dom keeps no copy.
- Dom Test can only write to its own "Dom Test" calendar. UI tests use the in-memory fixture, never EventKit.
- Pure DomCore helpers (draft, validation, repeat, alert, spans, layout) with tests that take `today` and a `Calendar`.

## Context
The owner, looking at the Mac Month view: "add creating and editing events in the calendar. And also the calendar doesn't look good. We can get more from the Apple calendar, remove the color, make just a grid."

Today (plan `docs/plans/2026-11-29-calendar.md`, implemented): the Mac right column draws the big Month on a rounded Surface card with Surface cells, centred numbers with coloured dots (calendar colours), and a Dom blue circle for the chosen day. Week is seven Surface columns of lines after a coloured bar. The iPhone Week strip and Month grid sit on Surface cards with coloured dots. Nothing can be added or changed; the earlier plan parked that under "Later" (its decision 8).

Goal decision: `docs/decisions/2026-11-29-everything-happens-in-dom.md` ("everything can happen here"; Dom reads and writes through Apple's apps). Adding and editing events is the owner's call (**mine**, below). The look follows Warm Studio (`docs/decisions/2026-11-29-design-direction.md`), with the owner's "remove the color" narrowing what blue may do in the calendar.

## Constraints
- Always-on rules: `AGENTS.md`. Load-bearing here:
  - Apple's apps keep their data; Dom shows and writes, never keeps a copy.
  - Never pay, sign or **reply** for me. So Dom never edits or deletes an event with attendees (that can send updates or cancellations to other people), and never adds attendees.
  - Never log titles, notes, locations or amounts; only short IDs. Error notices never quote an event's words.
  - Factory `layers`: `DomCore` ← `Apps/Dom`. DomCore never imports the app.
  - Premium feel and the Warm Studio look; values in `docs/design/system.md`.
- Topic rules in `.agents/skills/`: none apply (`dom-folder` and `opening-documents` are about files in the Dom folder; nothing here touches it).
- Decisions that bind this plan:
  - `docs/decisions/2026-10-31-apple-apps-keep-their-data.md`
  - `docs/decisions/2026-11-01-choose-what-upcoming-shows.md` (the calendar follows "Show in Upcoming")
  - `docs/decisions/2026-11-29-everything-happens-in-dom.md`
  - `docs/decisions/2026-11-29-design-direction.md`
  - `docs/decisions/2026-11-29-upcoming-calendar-views.md`
  - `docs/decisions/2026-11-01-prod-and-test-sorter.md` (the test app uses only the "Dom Test" list and calendar)
- Craft skills the coder loads: `accessibility` and `writing` (new screens, sheets, buttons, errors and a confirmation), `security-basics` (deleting the owner's data; Step 1 below).
- Security-basics Step 1, what could go wrong for whom (only the owner):
  - An event deleted by mistake: confirmation dialog with a destructive button; no swipe-to-delete; repeating events ask which span. No undo in Dom; the only recovery is iCloud.com's "Restore Calendars", which rolls back whole calendars (said in the docs, not promised in the app).
  - An invitation changed or cancelled, which would message other people: events with attendees are read-only.
  - A subscribed, holiday or birthday calendar written to: not offered (`allowsContentModifications` and calendar type checked).
  - A letter's due date and its calendar event disagreeing: Dom's own letter events are read-only here and change on the Document screen.
  - The test app touching real calendars: Dom Test writes only to its "Dom Test" calendar; UI tests never reach EventKit.
  - Nothing leaves the devices except through the owner's own iCloud sync, as today.
- **Risk areas (contract `risk`)**: **deleting or moving people's data** (deleting and editing events in the owner's own Apple calendars, only on the owner's explicit tap, always confirmed for deletes). No sign-in, payments, secrets, or sending data to another service.
- Packs: `docs/stack.md` lists none. The `ios-native` pack covers Swift/XcodeGen in spirit, not binding.
- Swift: tools 6.2, language mode 5; iOS 26, macOS 15, as in the calendar plan. No new targets, entitlements or usage strings: full Calendar access (`NSCalendarsFullAccessUsageDescription`, `com.apple.security.personal-information.calendars`) already covers writing.
- Another agent works in a separate worktree. Rebase on `master` before each phase; this plan touches Upcoming files, `MacRootView.swift`, `MacCommands.swift`, `FlightView.swift`, `CalendarSource.swift` and the Upcoming UI tests.

## Approach

### Stream 1: the grid look

#### What changes, everywhere in Week and Month
- **No calendar colours.** `DayMark.color(UpcomingCalendar.Color?)` becomes `DayMark.other`. `CalendarEvent.color` and `ReminderItem.color` are deleted (only the marks used them). `UpcomingCalendar.color` stays: "Show in Upcoming" still shows each calendar's dot, so the owner can tell their calendars apart there.
- **Hairlines on Paper.** 1 pixel lines (`1 / displayScale`) in Line, between rows and columns and under the weekday row. No outer rounded border, no card, no cell fill.
- **Today:** a small ink circle behind the number, on-primary number, semibold.
- **Days outside the month:** muted number, no lines or marks (still tappable, full spoken label).
- **Past days** are no longer muted (Apple doesn't mute them); only other months' days are.
- **Pressed:** iPhone cells go to Line with every text in ink while pressed (the system's "never muted text on Line": outside-month numbers, times and "+N more" are muted). Mac grid cells and blocks get no pressed fill; the Surface chosen cell is the feedback, as in Apple's Calendar.

#### Mac Month (right column)
- Fills the column's height; rows share it equally.
- Weekday names ("Mon" … "Sun") on top, right-aligned over each column, muted, footnote.
- Each cell: the number top-right (callout, tabular digits); under it, lines in item order:
  - timed event: "10:30" muted (tabular) then the title in ink, one line, caption;
  - all-day event: a Surface bar (radius 4) with the title in ink. A multi-day event's bar runs to the cell's edge on the sides it continues; its title shows on its first day and on the first day of each week row (`CalendarLayout.segment`). No lanes: bars may sit at different heights on neighbouring days (Later).
  - Dom to-do: the 6 pt blue dot then the title; other reminders: the title with a 6 pt ink tick circle outline; birthday: the 6 pt ink ring then "Mia Example".
- As many lines as fit the cell's height (`GeometryReader` on the cell), then "+N more" in muted caption (`CalendarLayout.visible(count:fitting:)`: everything when it fits, else one fewer than fits plus "+N more").
- **The chosen day** (the focus day the middle column shows): the cell gets a Surface fill, the number semibold, and the selected trait. No Dom blue in the grid (owner's "remove the color"). Today and chosen together: Surface cell with the ink circle.
- Too narrow for lines (`ViewThatFits`, as today): the cells fall back to `DayCell` with monochrome marks, in the same hairline grid.
- Clicking an empty part of a cell chooses the day; clicking a line opens its detail sheet (Stream 2; until Phase 5 a line click chooses the day); "+N more" chooses the day.

#### Mac Week (right column): Apple's hour grid
- Header row: seven columns, "Mon" muted and the number (ink circle on today), the chosen day's header on a Surface fill.
- All-day strip under it: all-day events as Surface bars (same segment rule), then reminders and birthdays as lines (blue dot, tick circle, ring). Up to 3 rows a day, then "+N more". A hairline under the strip.
- Hour area: a scroll view of 24 rows, 48 pt an hour, hour labels ("09:00", muted, caption, tabular) in a gutter on the left, hairlines on each hour. Opens scrolled to 07:00.
- Timed events: blocks from start to end on their day (Surface fill, a 2 pt ink leading edge, "10:30" muted and the title in ink, caption; at least 20 pt tall). A timed event over midnight shows its first day's part here; the next days are in the all-day strip, matching `UpcomingDays.build` (later days count as all-day).
- Overlaps sit side by side: `CalendarLayout.lanes` gives each block a lane and the lane count of its cluster.
- Position by wall clock: `CalendarLayout.minutes(of: Date, on: Day, calendar:)` (hour × 60 + minute), so a DST day still lines up with its hour labels.
- Now: a 1 pt ink line with a 6 pt ink dot across today's column, moved every minute (`TimelineView(.everyMinute)`).
- Clicking an empty hour chooses the day; clicking a block opens its detail sheet (Stream 2).
- Keys unchanged: ← → a day, ↑ ↓ a week, T today.
- Why the hour grid and not the current columns: it is what Apple's Week looks like, and it gives "double-click an empty slot" a time to create at. The layout maths is small and pure (lanes, minutes), so it is tested in DomCore. It is its own phase (2) so it can be dropped without touching the rest.

#### iPhone Month and Week strip
- Month follows Apple's iPhone month, not the Mac's: weekday letters on top, a hairline across the full width between weeks (no vertical lines), number centred at the top of each cell (Apple does this on iPhone), up to 3 marks under it.
- Marks are monochrome: events and other reminders a 6 pt Muted dot, Dom to-dos the Dom blue dot, birthdays the ink ring. Why marks and not titles: a cell is about 55 pt wide on an iPhone 17, too narrow for readable titles at Dynamic Type sizes; Apple's iPhone month uses dots for the same reason; the words are one tap away in Day and always in VoiceOver.
- The grid runs edge to edge (no 20 pt margin, no card), as Apple's does; the period header keeps its margins.
- Week strip: no card; weekday names over the numbers, monochrome marks, a hairline under the strip; the agenda list below is unchanged.
- Tapping a day still pushes that Day.

#### What stays
- List, Day and their rows are unchanged (they already show no calendar colour: a muted `calendar` symbol and the calendar's name).
- "Show in Upcoming" keeps each calendar's colour dot.
- The Dom blue to-do dot stays: the design system makes blue the to-do mark, and the owner's "remove the color" was about calendar colours. It is one small mark, always next to words.

### Stream 2: adding and editing events

#### Data (DomCore, pure)
New file `Packages/DomCore/Sources/DomCore/Upcoming/EventDraft.swift`:
- `EventRepeat`: `.never, .daily, .weekly, .monthly, .yearly, .custom`. `.custom` means "a rule Dom can't show" (every 2 weeks, an end date, chosen weekdays); the editor shows "Custom" and keeps the rule unchanged unless the owner picks another.
  - `static func from(frequency:interval:hasEnd:hasDays:) -> EventRepeat`: only interval 1, no end, no day lists maps to a plain choice; anything else is `.custom`. Plain values, so it is tested without EventKit.
- `EventAlert`: `.none`, `.offset(TimeInterval)` for a listed choice, `.custom(TimeInterval)` for one Dom doesn't list (shown as "Custom", kept). The choices per kind:
  - timed: None, At time of event, 5 / 15 / 30 minutes before, 1 hour before, 1 day before;
  - all-day: None, On the day (09:00), 1 day before (09:00), 1 week before (09:00).
  - `offset` (seconds relative to the start, as `EKAlarm.relativeOffset`); `static func from(offsets: [TimeInterval], isAllDay:) -> (EventAlert, keepsOthers: Bool)`: the first alarm shown, the rest kept unless the alert is changed. An offset not in the list shows as "Custom" and is kept.
- `EventDraft`: `title`, `isAllDay`, `start: Date`, `end: Date`, `calendarID: String`, `location`, `notes`, `alert`, `repeatRule: EventRepeat`.
  - `static func new(on day: Day, hour: Int?, now: Date, calendar: Calendar, calendarID: String) -> EventDraft`: `hour` given (Mac week slot) → that hour, one hour long; no hour → on today the next full hour (from 23:00 on: 23:00–00:00, so it stays on that day), on any other day 09:00, one hour long. `allDay` variant for the Mac all-day strip.
  - `movingStart(to:)` keeps the length (Apple does this); `settingAllDay(_:calendar:)` keeps the days, timed defaults 09:00–10:00.
  - `problem: EventDraftProblem?`: `.noTitle` (blank after trimming), `.endsBeforeStart` (timed: end ≤ start; all-day: last day before first day). Add/Done stays disabled while there is one; `.endsBeforeStart` shows "Ends before it starts." under Ends.
  - All-day days: `firstDay` and `lastDay(calendar:)`. EventKit returns an all-day end as next midnight or 23:59:59; `lastDay` gives the same day for both (same rule as `UpcomingDays.build`: covered while `start(day) < end`). `ekDates(calendar:) -> (start: Date, end: Date)`: all-day → start of first day, start of last day (EventKit normalises), timed → as is.
- `EventSpanChoice`: `static func forDelete(isRepeating: Bool) -> [EventSpan]` → `[.thisEvent]` or `[.thisEvent, .futureEvents]`; `static func forSave(isRepeating: Bool, repeatChanged: Bool, calendarChanged: Bool) -> [EventSpan]` → none for a single event (saved with `.futureEvents`, which is the same as `.thisEvent` for a non-repeating event and keeps a newly added repeat), `[.futureEvents]` when the repeat or the calendar changed (EventKit can't move one occurrence to another calendar; Apple asks the same), else `[.thisEvent, .futureEvents]`. `EventSpan` is DomCore's own enum, mapped to `EKSpan` in `CalendarSource`. Labels: "Delete This Event Only", "Delete All Future Events", "Delete Event"; "Save for This Event Only", "Save for Future Events".

New in `Packages/DomCore/Sources/DomCore/Upcoming/CalendarLayout.swift` (Stream 1's helpers):
- `visible(count:fitting:) -> (shown: Int, more: Int)`.
- `segment(of event: CalendarEvent, on day: Day, rowStart: Day, calendar:) -> BarSegment { continuesBefore, continuesAfter, showsTitle }`, using `UpcomingDays.coveredDays(of:calendar:)`, pulled out of `build` (internal) so both use one overlap rule.
- `minutes(of: Date, on: Day, calendar:) -> Int` (0…1440, clamped to the day).
- `lanes(_ spans: [(start: Int, end: Int)]) -> [(lane: Int, count: Int)]`: sort by start then longer first; a cluster is a run of overlapping spans; each span takes the first free lane; `count` is the cluster's lanes.

`CalendarEvent` gains, filled by `CalendarSource`:
- `eventID: String` (`eventIdentifier`), `calendarID: String` (`calendarIdentifier`);
- `isRepeating: Bool` (`hasRecurrenceRules`);
- `readOnly: EventReadOnly?`: `.calendar` (subscribed, holiday, birthday, or `!allowsContentModifications`, or in Dom Test any calendar but "Dom Test"), `.invitation` (`hasAttendees`), `.letter` (`documentID != nil`: Dom made it for a letter). `nil` means editable. Defaults keep existing tests compiling.

#### Writing (DomCore, EventKit)
- Protocol `EventWriting` in `Packages/DomCore/Sources/DomCore/Upcoming/EventWriting.swift`:
  - `func writableCalendars() -> [WritableCalendar]` (`id`, `title`, `account`), sorted by account then title;
  - `func defaultCalendarID() -> String?`;
  - `func draft(for event: CalendarEvent) -> (EventDraft, keepsOtherAlerts: Bool)?` reads the occurrence fresh (alarms, recurrence);
  - `func save(_ draft: EventDraft, editing: CalendarEvent?, span: EventSpan) throws`;
  - `func delete(_ event: CalendarEvent, span: EventSpan) throws`.
- `CalendarSource` conforms, on its existing store, so its existing `EKEventStoreChanged` stream fires for Dom's own writes too. Its doc line ("the only thing it changes is ticking a reminder") is updated.
  - New init parameter `writesOnlyTo: String?`: Dom Test passes "Dom Test", prod passes `nil`. Writable = event calendars with `allowsContentModifications`, not subscription or birthday type, not the other flavor's calendar, and (when set) titled `writesOnlyTo`.
  - Finding the occurrence to edit or delete: events of that calendar in `start − 1 day … end + 1 day`, matching `eventIdentifier` and `startDate`. `store.event(withIdentifier:)` alone returns the series' first occurrence, which would edit or delete the wrong day.
  - Save sets title, all-day, dates (`ekDates`), calendar, location, notes; alarms only when the alert changed (else kept); recurrence only when the repeat changed and isn't `.custom` (else kept). It never touches `url`, attendees or the event's time zone. New events use the system time zone.
  - Re-checks `readOnly` on the fresh occurrence before writing or deleting and refuses (throws) a read-only event, so a stale screen can't write. `save` also refuses when `draft.calendarID` is not in `writableCalendars()` (a new event, or an edit that moves calendars), so Dom Test can never write outside "Dom Test" even if the editor offered it.
  - `defaultCalendarID`: `defaultCalendarForNewEvents` when writable, else the first writable one.
- `UpcomingSource` (app) adds `EventWriting`. `FixtureCalendar` implements it in memory.

#### State (app)
`UpcomingModel` adds:
- `writableCalendars`, `defaultCalendarID` (read in `load()` with the rest);
- `draft(for:)`, `save(_:editing:span:) async -> Bool`, `delete(_:span:) async -> Bool`. Like `complete`, each writes, then calls `load()` (the fixture's `changes()` never fires; on a real store `EKEventStoreChanged` also comes, which is a harmless second reload). Each returns `false` on a failed write; the view then sets `AppModel.notice` (as `UpcomingItemRow` does for a tick) to "Couldn't save this event" / "Couldn't delete this event", "Check that Calendar works, then try again." No event words in notices or logs.
- `isHidden(_ calendar: WritableCalendar)`: true when "Show in Upcoming" hides it, for the editor's note. Choices are keyed by kind, account and title (`UpcomingCalendar.id`), not `calendarIdentifier`, so it builds an `UpcomingCalendar(kind: .events, title:, account:)` and asks `choices.shows`.

#### Screens
- **"+" (New Event)** in the Upcoming toolbar, every view, iPhone and Mac, `plus` symbol, label "New Event". Starts on `focusDay` in Day, Week and Month, on today in List. Disabled with hint "Calendar access is off." when it is; disabled with "No calendar Dom can write to." when there are no writable calendars.
- **iPhone long-press a day** (Week strip and Month): a context menu with "New Event" (and the preview of nothing: menu only). Also an accessibility action "New event" on each day cell.
- **Mac double-click** (Phase 6): on an empty part of a Month cell (that day, default time), an empty hour in Week (that hour), the Week all-day strip (all-day). Single click chooses the day at once (no wait for a possible second click); the double-click then also opens the editor on that same day, as Apple's does (`simultaneousGesture`, not `onTapGesture(count: 2)` stacked over `count: 1`, which delays every single click). File menu: "New Event" ⌘N replaces "New Window" (`CommandGroup(replacing: .newItem)`), enabled only in Upcoming.
- **Tapping an event** (List, Day, Week agenda rows; Mac grid lines and blocks) opens the **event detail sheet**. Flights keep their own screen, which gets an Edit button in its toolbar when editable. Birthdays and reminders keep what they do today.
- **Event detail sheet** (`EventDetailView`; iPhone sheet with medium and large detents, Mac sheet about 440 pt wide):
  - title (title2, semibold, header trait), then "Tuesday 15 December · 10:30–11:30" or "Saturday 5 – Monday 7 December · All day", "Repeats every week" when repeating, the calendar name and account (muted), location, alert ("Alert: 15 minutes before"), notes (selectable text).
  - Toolbar: Done (closes) and **Edit** when editable.
  - **Delete Event** at the bottom (body, Error colour, `trash` symbol, 44 pt), only when editable. It opens a confirmation dialog: "Delete this event?" with "Delete Event" (destructive) and Cancel; for a repeating event "Delete This Event Only" and "Delete All Future Events" (both destructive) and Cancel. On success the sheet closes with a success haptic.
  - Read-only: no Edit or Delete; one muted line says why: "This calendar can't be changed." / "Invitations can be changed in Calendar." / "This comes from a letter. Change its due date on the letter." with an **Open Letter** button (existing route).
- **Event editor** (`EventEditorView`, one SwiftUI view for both platforms; a sheet over the detail sheet's place on iPhone, a sheet on Mac):
  - Paper background, `domRows` Surface groups, ink controls, title "New Event" or "Edit Event", toolbar Cancel and **Add** / **Done** (⌘↩ on the Mac), disabled while `problem != nil`.
  - Group 1: Title ("Title", focused on open for a new event), Location ("Location").
  - Group 2: All-day (switch, ink), Starts and Ends (`DatePicker`, date only when all-day), "Ends before it starts." in Error colour with `exclamationmark.circle` under Ends when it does (announced), Repeat (menu picker: Never, Every Day, Every Week, Every Month, Every Year; "Custom" only shown when the event already has one).
  - Group 3: Calendar (menu picker of writable calendars, "Home — iCloud"; no colour dots), and when the chosen one is hidden in Upcoming a muted note "Home is hidden in Upcoming, so this event won't show here."; Alert (menu picker, the list for timed or all-day).
  - Group 4: Notes (multi-line text field).
  - Saving a repeating event asks with a confirmation dialog: "Save for This Event Only" / "Save for Future Events" (or only the second when the repeat changed). Cancel with changes asks "Discard changes?" (Discard destructive / Keep Editing), as Apple's sheets do; the sheet can't be swiped away while changed (`interactiveDismissDisabled`).
  - Why not `EKEventEditViewController`: iOS only (macOS has none), it can't take Dom's look, and it lets you add invitees, which would message other people. One SwiftUI editor costs about the same as wrapping it on iPhone and building the Mac one anyway.

#### Fixture (Dom Test UI tests, `-DomCalendarFixture YES`)
- Events gain `eventID`, `calendarID`, `isRepeating`, `readOnly`. Adds, relative to today T, checked against the existing UI test assertions first (Month's today label says "2 things"; nothing new on T, T−2, T−5, T+1):
  - "Open day", all-day T+2, in a "Family" calendar shared with the owner view-only (read-only `.calendar`). Not a holiday or subscribed calendar: those start hidden in "Show in Upcoming" (`UpcomingCalendar.startsHidden`), so the event would never show in the test;
  - "Yoga" 18:00–19:00 on T+4 and T+11, one series (`isRepeating`).
- Writable calendars: Home and Work; default Home. `save` and `delete` change the in-memory lists (a delete with `.futureEvents` removes that occurrence and later ones of the series).

## Files

### Phase 1: Mac Month grid and monochrome marks (Stream 1)
- `Packages/DomCore/Sources/DomCore/Upcoming/CalendarLayout.swift` (new): `visible(count:fitting:)`, `segment(of:on:rowStart:calendar:)`.
- `Packages/DomCore/Sources/DomCore/Upcoming/UpcomingDays.swift`: `DayMark.other` replaces `.color`; `coveredDays(of:calendar:)` pulled out of `build`.
- `Packages/DomCore/Sources/DomCore/Upcoming/CalendarSource.swift`: delete `CalendarEvent.color`, `ReminderItem.color` and where they are filled.
- `Packages/DomCore/Tests/DomCoreTests/CalendarLayoutTests.swift` (new).
- `Packages/DomCore/Tests/DomCoreTests/UpcomingDaysTests.swift`: marks without colour; `coveredDays`.
- `Apps/Dom/Upcoming/MacCalendarView.swift`: hairline Month grid on Paper, weekday names, numbers top-right, lines that fit, "+N more", Surface chosen cell, ink today; colour bars removed.
- `Apps/Dom/Upcoming/DayCell.swift`: monochrome `DayMarks`; past days not muted; the `Color(UpcomingCalendar.Color)` extension deleted (nothing else uses it; "Show in Upcoming" builds its own colour).
- `Apps/Dom/Upcoming/FixtureCalendar.swift`: drop `color:` on events and reminders.
- `docs/how-it-works/upcoming.md` (Calendar views: monochrome marks, past days no longer grey) and `docs/how-it-works/mac-app.md` (the Month grid, the chosen day without a blue circle).

### Phase 2: Mac Week hour grid (Stream 1)
- `Packages/DomCore/Sources/DomCore/Upcoming/CalendarLayout.swift`: `minutes(of:on:calendar:)`, `lanes(_:)`.
- `Packages/DomCore/Tests/DomCoreTests/CalendarLayoutTests.swift`: lanes and minutes.
- `Apps/Dom/Upcoming/MacWeekGrid.swift` (new, `#if os(macOS)`): header, all-day strip, hour gutter, blocks, now line.
- `Apps/Dom/Upcoming/MacCalendarView.swift`: Week uses `MacWeekGrid`; `WeekColumn` deleted.
- `docs/how-it-works/mac-app.md`: Week as the hour grid.

### Phase 3: iPhone Month and Week strip, design docs (Stream 1)
- `Apps/Dom/Upcoming/MonthView.swift`: no card, edge-to-edge grid with hairlines between weeks.
- `Apps/Dom/Upcoming/WeekView.swift`: no card, hairline under the strip.
- `Apps/Dom/Upcoming/DayCell.swift`: iPhone cell layout (centred number at top) if Phase 1 left anything.
- `docs/design/system.md`: Calendar grid component; the selection rule's calendar exception; hairline; all-day bar; event block; new contrast rows if any.
- `docs/design/screens.md`: Upcoming Week/Month and the Mac window's Upcoming rewritten; the List row's "calendar colour dot" line corrected (the code shows none).
- `docs/how-it-works/upcoming.md`: iPhone Week strip and Month without cards.
- `DomUITests/UpcomingCalendarTests.swift` and `DomUITests/AccessibilityAuditTests.swift`: only if an identifier or label changed (none planned).

### Phase 4: DomCore drafts and the writer (Stream 2)
- `Packages/DomCore/Sources/DomCore/Upcoming/EventDraft.swift` (new): `EventDraft`, `EventDraftProblem`, `EventRepeat`, `EventAlert`, `EventSpan`, `EventSpanChoice`.
- `Packages/DomCore/Sources/DomCore/Upcoming/EventWriting.swift` (new): `EventWriting`, `WritableCalendar`.
- `Packages/DomCore/Sources/DomCore/Upcoming/CalendarSource.swift`: `eventID`, `calendarID`, `isRepeating`, `readOnly` on `CalendarEvent`; `writesOnlyTo`; `EventWriting` conformance.
- `Packages/DomCore/Tests/DomCoreTests/EventDraftTests.swift` (new).
- `Packages/DomCore/Tests/DomCoreTests/EventWriteRulesTests.swift` (new, review): the writer's refusals.
- `Apps/Dom/Upcoming/UpcomingModel.swift`: `CalendarSource(…, writesOnlyTo: Flavor.current.isTest ? Flavor.current.toDoName : nil)` in `makeSources()`.

### Phase 5: detail sheet, editor, delete, iPhone entry points (Stream 2)
- `Apps/Dom/Upcoming/UpcomingSource.swift`: `UpcomingSource` adds `EventWriting`.
- `Apps/Dom/Upcoming/FixtureCalendar.swift`: in-memory writer; "Family" calendar, "Open day", "Yoga"; new event fields.
- `Apps/Dom/Upcoming/UpcomingModel.swift`: writable calendars, default, `draft(for:)`, `save`, `delete`, `isHidden(_:)`.
- `Apps/Dom/Upcoming/EventDetailView.swift` (new): detail sheet, read-only reasons, Delete with its dialog.
- `Apps/Dom/Upcoming/EventEditorView.swift` (new): the editor, its validation, the save-span and discard dialogs.
- `Apps/Dom/Upcoming/UpcomingItemRow.swift`: an event row opens the detail sheet.
- `Apps/Dom/Upcoming/UpcomingView.swift`: the "+" toolbar button and the editor sheet for a new event.
- `Apps/Dom/Upcoming/MonthView.swift`, `Apps/Dom/Upcoming/WeekView.swift`, `Apps/Dom/Upcoming/DayCell.swift`: long-press context menu and the "New event" accessibility action.
- `Apps/Dom/Upcoming/MacCalendarView.swift`, `Apps/Dom/Upcoming/MacWeekGrid.swift`: clicking a line or block opens the detail sheet.
- `Apps/Dom/Upcoming/FlightView.swift`: Edit in the toolbar when editable.
- `DomUITests/EventEditingTests.swift` (new).
- `DomUITests/AccessibilityAuditTests.swift`: audit the detail sheet and the editor.
- `docs/how-it-works/upcoming.md`: new "Adding and editing events" section (Built for "+", tapping an event, edit, delete, read-only, iPhone long-press; Mac double-click and ⌘N still Planned).
- `CHANGELOG.md`: one sentence under `## Unreleased`.

### Phase 6: Mac double-click and ⌘N, docs (Stream 2)
- `Apps/Dom/Upcoming/MacCalendarView.swift`, `Apps/Dom/Upcoming/MacWeekGrid.swift`: double-click to create.
- `Apps/Dom/Mac/MacCommands.swift`: "New Event" ⌘N replacing New Window; `UpcomingCommands` gains `newEvent`.
- `Apps/Dom/Upcoming/UpcomingView.swift`: publishes `newEvent` in `UpcomingCommands`.
- `docs/how-it-works/upcoming.md`: "Adding and editing events" fully Built (double-click, ⌘N).
- `docs/how-it-works/mac-app.md`: event detail sheet, double-click, ⌘N.
- `docs/decisions/2026-11-29-calendar-editing.md` (new): adding, editing and deleting events in Dom.
- `docs/decisions/2026-11-29-upcoming-calendar-views.md`: one line under "What it means" pointing to the new decision (decision 8 of the calendar plan is answered).
- `CHANGELOG.md`: one sentence under `## Unreleased` (the grid look; Phase 5 added the editing one).

## Steps

### Phase 1: Mac Month grid and monochrome marks (one commit)
- [x] 1. `CalendarLayout.visible` and `segment`, `UpcomingDays.coveredDays` (used by `build`), `DayMark.other`; delete the colour fields. Tests with a Gregorian calendar, Europe/Berlin, `firstWeekday` 2:
  - `visible`: 0, exactly fitting, one over, fitting 1 and 0;
  - `segment`: a one-day all-day event; a 3-day event inside one week (title on day 1 only, continues on the right sides); one crossing the week row (title again on the row's first day); all-day ends at next midnight and at 23:59:59;
  - marks keep their order and cap with `.other`.
- [x] 2. `MacCalendarView` Month: hairline grid, weekday names, number top-right, line kinds, height-fitted lines and "+N more", Surface chosen cell, ink today, past days in ink, outside days muted; dots fallback in the same grid.
- [x] 3. `DayCell`/`DayMarks` monochrome; fixture without colours; `upcoming.md` and `mac-app.md` lines for marks and the Month grid.
- [x] Check: full checks.

### Phase 2: Mac Week hour grid (one commit)
- [x] 1. `CalendarLayout.minutes` and `lanes`, plus tests: no overlap (1 lane each); two overlapping (2 lanes); a chain A–B, B–C where A and C don't overlap (one cluster, 2 lanes, C reuses lane 0); same start (longer first); minutes on the last Sunday of October 2026 in Europe/Berlin (03:00 wall clock is 180); an event starting the day before clamps to 0, one ending after midnight clamps to 1440.
- [x] 2. `MacWeekGrid`: header, all-day strip with "+N more", hour gutter and lines, blocks with lanes, minimum height, now line, opens at 07:00; single click on an empty hour chooses the day.
- [x] 3. `MacCalendarView` uses it; `WeekColumn` deleted; `mac-app.md` Week line.
- [x] Check: full checks (Mac builds). The look is the owner's check.

### Phase 3: iPhone Month and Week strip, design docs (one commit)
- [x] 1. `MonthView`: edge-to-edge grid, hairlines between weeks, centred numbers, monochrome marks, no card. Swipe and ‹ › unchanged.
- [x] 2. `WeekView`: strip without card, hairline under it.
- [x] 3. `system.md`, `screens.md` and `upcoming.md` as listed.
- [x] 4. Run the existing Upcoming UI tests and audits on "iPhone 17 Pro Max" (Month at the largest text size included); fix what breaks.
- [x] Check: full checks.

### Phase 4: DomCore drafts and the writer (one commit)
- [x] 1. `EventDraft.swift` plus `EventDraftTests`, all with a fixed `now`/`today` and a Gregorian Europe/Berlin calendar:
  - `new`: today at 14:20 → 15:00–16:00; today at 23:30 → 23:00–00:00 (stays on the chosen day); another day → 09:00–10:00; `hour: 18` → 18:00–19:00; all-day → that day only.
  - `movingStart` keeps a 90-minute length, and an all-day 3-day span;
  - `settingAllDay` on and off keeps the days;
  - `problem`: blank and spaces-only title → `.noTitle`; end equal to start and before start (timed) → `.endsBeforeStart`; all-day one day (first == last) is fine; last before first → `.endsBeforeStart`;
  - `lastDay` for an all-day end at next midnight and at 23:59:59 of the last day; `ekDates` for both kinds;
  - `EventRepeat.from`: weekly interval 1 → `.weekly`; weekly interval 2 → `.custom`; daily with an end → `.custom`; weekly with chosen weekdays → `.custom`;
  - `EventAlert.from`: `[]` → none; `[-900]` timed → 15 minutes; `[-900, -3600]` → 15 minutes, keeps others; `[-123]` → custom; all-day `[32400]` → on the day 09:00, `[-54000]` → 1 day before 09:00;
  - `EventSpanChoice.forDelete` and `forSave` for single, repeating, repeating with a changed repeat, and repeating with a changed calendar.
- [x] 2. `EventWriting`, `WritableCalendar`; `CalendarEvent` new fields with defaults; `CalendarSource` fills them and conforms (occurrence lookup by `eventIdentifier` + `startDate`; keeps alarms, recurrence, `url`, attendees unless changed; refuses read-only events and a target calendar that isn't writable). No unit test for the EventKit part; the pure parts carry the logic.
- [x] 3. `makeSources()` passes `writesOnlyTo` for Dom Test.
- [x] Check: fast checks, then full checks.

### Phase 5: detail sheet, editor, delete, iPhone entry points (one commit)
- [x] 1. `UpcomingSource` adds `EventWriting`; fixture writer and its new events (check existing assertions first).
- [x] 2. `UpcomingModel` writes, reloads, notices.
- [x] 3. `EventDetailView` with read-only reasons, Open Letter, Delete and its dialogs.
- [x] 4. `EventEditorView` with validation, save-span dialog, discard dialog, Mac ⌘↩.
- [x] 5. Entry points: "+" toolbar; event rows and Mac lines/blocks open the detail; iPhone long-press menu and accessibility action; Flight Edit.
- [x] 6. UI tests in `EventEditingTests` (fixture, `en_GB`, each test taps the view it needs and ends on List):
  - "+" in Day on today, type "Haircut", Add → Day shows "Haircut";
  - "+" with an empty title: Add is disabled;
  - tap "Dentist" → detail shows "Home" → Edit → title "Dentist check-up" → Done → the row shows it;
  - Day at T−5, tap "Book club" → Delete Event → "Delete Event" → "Nothing on this day.";
  - Day at T+4, tap "Yoga" → Delete Event → the dialog has both "Delete This Event Only" and "Delete All Future Events" → This Event Only → T+4 empty, T+11 still shows "Yoga";
  - Day at T+2, tap "Open day" → no Edit, no Delete Event, "This calendar can't be changed." shown;
  - Month, long-press today → "New Event" → the editor opens with today in Starts.
- [x] 7. Audits on the detail sheet (editable and read-only) and the editor.
- [x] 8. `upcoming.md` "Adding and editing events" (Built, Mac double-click and ⌘N Planned); `CHANGELOG.md`.
- [x] Check: full checks, plus `EventEditingTests`, `UpcomingCalendarTests` and `AccessibilityAuditTests` on "iPhone 17 Pro Max".

### Phase 6: Mac double-click and ⌘N, docs (one commit)
- [x] 1. Double-click on a Month cell, a Week hour and the all-day strip opens the editor with that day/hour/all-day.
- [x] 2. File › New Event ⌘N (replaces New Window), only in Upcoming.
- [x] 3. Docs: `upcoming.md` (section fully Built), `mac-app.md`, the new decision, the pointer in the calendar-views decision, `CHANGELOG.md`.
- [x] Check: full checks. Mac double-click and ⌘N are the owner's check (DomUITests is iOS only).

## Decisions
1. Add creating and editing events in the calendar. — **mine**
2. The calendar looks like Apple's: a plain grid, no calendar colours. — **mine** ("remove the color, make just a grid")
3. Create: "+" in the Upcoming toolbar; Mac double-click on an empty day or slot; iPhone "+" or long-press a day. — **agent's, owner to confirm**
4. Edit: tap an event → detail sheet → Edit. — **agent's, owner to confirm**
5. Fields: title, all-day, starts, ends, calendar (writable only, system default first), location, notes, one alert, repeat (never, daily, weekly, monthly, yearly). Existing extra alerts and custom repeats are kept unless changed. — **agent's, owner to confirm**
6. Delete from the detail sheet, always confirmed; repeating events ask "This Event Only" or "All Future Events". No undo in Dom. — **agent's, owner to confirm** (risk: deleting people's data; hard to undo for the event itself)
7. Writes go through EventKit; Apple's Calendar keeps the data, Dom keeps no copy; views refresh after each write and on Calendar changes. — **agent's, owner to confirm**
8. Read-only: subscribed, holiday and birthday calendars. — **agent's, owner to confirm**
9. Also read-only: invitations (events with attendees), because changing or deleting them can message other people ("never reply for me"); and Dom's letter events, changed on the letter so the due date and the calendar never disagree. — **agent's** (owner should see it)
10. One Dom-styled SwiftUI editor on iPhone and Mac; not `EKEventEditViewController`. — **agent's**
11. Reminders editing is out of scope (Later). — **agent's, owner to confirm**
12. Saving a change to a repeating event asks "This Event Only" or "Future Events" (only "Future Events" when the repeat changed). — **agent's**
13. Today is a small ink circle on the number. — **agent's**
14. The Mac's chosen day is a Surface cell, not Dom blue: no colour in the grid. The rest of the app keeps blue for selection. — **agent's, owner to confirm**
15. The Dom blue to-do dot stays in the calendar. — **agent's, owner to confirm**
16. Mac Week becomes Apple's hour grid (all-day strip, hours, overlaps side by side, ink now line). — **agent's**
17. iPhone Month follows Apple's iPhone month: centred numbers, up to 3 monochrome marks, hairlines between weeks, edge to edge. — **agent's**
18. Past days are no longer muted in Week and Month; only other months' days are. — **agent's**
19. Calendar colours are removed from Week and Month only; "Show in Upcoming" keeps them so calendars can be told apart. List and Day rows already show none. — **agent's**
20. Event detail and editor are sheets on the Mac too (no popover). — **agent's** (easy to change)
21. ⌘N is New Event and replaces New Window on the Mac. — **agent's** (easy to change)
22. Dom Test writes only to its own "Dom Test" calendar; UI tests use the in-memory fixture. — **agent's**
23. A new event starts on the chosen day: the next full hour today, else 09:00, one hour; a Mac week slot uses its hour. — **agent's**

## Deviations
- Phase 1: `UpcomingDays.coveredDays(of:calendar:)` returns a `ClosedRange<Day>` (first...last covered day) instead of an array; `build` and `CalendarLayout.segment` share it. Added `Apps/Dom/Upcoming/Hairline.swift` (one-pixel rule) for all grids. A Dom reminder from another list shows a 1 pt ink ring, a birthday a 1.5 pt one (both are rings in the plan).
- Phase 3, step 4: the existing UI tests and audits were not run in this pass (the final verify runs them); no identifier or label changed.
- Phase 4: calendar-dependent draft helpers take the `Calendar`: `problem(calendar:)` (not a property) and `movingStart(to:calendar:)` (an all-day draft moves by days). An all-day draft keeps EventKit's form (end at the midnight after the last day); added `settingLastDay(_:calendar:)` for the editor's Ends picker, `EventAlert.choices(isAllDay:)` and `seconds`, `EventRepeat.Frequency`, and `EventWriteError`. `EventReadOnly` lives in `EventWriting.swift`. `draft(for:)` returns `nil` for a read-only occurrence too. When several reasons apply, `readOnly` says `.letter`, then `.calendar`, then `.invitation`. `WhatsNewIntent` also passes `writesOnlyTo` (it only reads). The span and alert labels are left to the Phase 5 views. Check: fast checks and DomTest/Dom compiles for iOS Simulator and macOS ran; the DomSorter builds and UI tests were left to the final verify. Review: the writer's refusal rules moved into pure `CalendarTraits.isWritable(hiding:writesOnlyTo:)` and `EventReadOnly.reason(isLetter:calendarWritable:hasAttendees:)`, tested in `EventWriteRulesTests`; a letter event is also known by its `url` link; `save` refuses (`EventWriteError.spanNotAllowed`) a span `EventSpanChoice.saveAllows` doesn't (This Event Only on a repeating event whose repeat or calendar changed).
- Phase 5: the sheet's state is `UpcomingModel.eventSheet` (`EventSheet`: show, edit, add), presented once from `UpcomingContent`; Edit swaps the editor into the same sheet and Done closes it. A failed write shows its notice as an alert on the sheet and keeps the sheet open, so unsaved edits stay (review fix; first built as closing the sheet and setting `AppModel.notice`); "Couldn't open this event" when the occurrence is gone at Edit. After a flight's Edit is saved its screen closes (it showed the old event). `settingAllDay` also moves the alert to the nearest choice of the other kind (`EventAlert.remapped`, tested). The editor says "Its other alerts will be removed." when the event has several and the alert changes. The fixture's repeats are only its listed occurrences. Mac Month cells stay one VoiceOver button with an action per event; the Mac Week all-day strip stays hidden from VoiceOver as before. `UpcomingCalendarTests`' relaunch test now looks for "Team lunch" in List instead of "Insurance renewal", which the new fixture rows push below the fold; the audit treats "Add" in the bar like Done. Check: fast checks, DomTest and Dom compiles for iOS Simulator and macOS, and `build-for-testing`; the UI suites were not run (final verify).
- Verify: the delete, discard and save-span dialogs hang from the button that opens them (Delete Event, Cancel, Done) instead of the whole sheet, so on iPhone they point at that button. `AccessibilityAuditTests.testEventSheets` pulls the detail sheet to full height before auditing: at half height the dimmed Upcoming behind it, which VoiceOver rightly can't reach, was flagged "potentially inaccessible".
- Phase 6: a double-click's single click still chooses the day at once (`simultaneousGesture`); a double-click whose first click opened an event adds nothing. `UpcomingCommands.newEvent` is `nil` while "+" is off, which disables ⌘N. Check: fast checks and DomTest/Dom compiles for iOS Simulator and macOS; double-click and ⌘N are the owner's check.

## Later
- Adding and editing reminders from Dom.
- Lanes for multi-day bars in the Mac Month, so a trip's bar stays at one height across days.
- Dragging events to move or resize them.
- Invitees, travel time, a repeat end date and custom repeats in the editor.
- Undo after a delete.

## Verification
1. Fast: `solidvibes lint . && swift test --package-path Packages/DomCore` (layout, days, drafts, repeat, alert, spans).
2. Full check from the Factory contract after every phase (DomSorter, Dom and DomTest builds on iOS and macOS, the DomTest UI tests).
3. UI tests on "iPhone 17 Pro Max": `xcodebuild test -project Dom.xcodeproj -scheme DomTest -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' -only-testing:DomUITests/EventEditingTests -only-testing:DomUITests/UpcomingCalendarTests -only-testing:DomUITests/AccessibilityAuditTests -collect-test-diagnostics never`.
4. Run: `scripts/run-app.sh "iPhone 17 Pro Max" -DomCalendarFixture YES`. Look at Week and Month (light and dark, largest text), add, edit, delete a single and a repeating event, open the read-only "Open day".
5. Grep: no `\.color` left on `CalendarEvent`/`ReminderItem`; no `Logger`/`print` with a title, notes or location in the new files.
6. **Owner only** (Dom Test on the Mac, real calendars; it can write only to "Dom Test"):
   - Month and Week look in light and dark, wide and narrow window; the chosen day without blue.
   - Double-click a day, an hour and the all-day strip; ⌘N; edit and delete an event in "Dom Test"; watch Calendar.app follow.
   - Open an event in another calendar: it is read-only in Dom Test.
   - On the iPhone (Dom Test): long-press a day, add an event, see it on the Mac.
   - After going live in prod: one real add, edit and delete in a personal calendar.

## Rule gaps
- Events with attendees are never changed or deleted by Dom, and Dom never adds attendees ("never reply for me" applied to calendars). A crosscutting invariant: belongs in `AGENTS.md` non-negotiables next to "Never pay, sign or reply for me". Needs the owner's yes (core change); apply when Phase 4 lands.
- EventKit gotchas: edit or delete a repeating event's occurrence by `eventIdentifier` + `startDate`, never `event(withIdentifier:)` alone; keep alarms, recurrence, `url` and attendees untouched unless the owner changed them; all-day ends come back as next midnight or 23:59:59. A code rule for a new `.agents/skills/upcoming/SKILL.md` (the calendar plan already proposed it). Needs the owner's yes (new rule file); otherwise it lives in this plan and the code.
- Test-only launch arguments (`-DomCalendarFixture`) are read only by Dom Test: still unwritten, carried from the calendar plan.

## Docs to add when this plan lands
The behaviour section is written in Phase 5 (double-click and ⌘N marked Planned until Phase 6); the decision in Phase 6 (this plan writes only itself). Text to use:

> **Adding and editing events (Planned).** A "+" in Upcoming adds an event on the chosen day (Mac: double-click a day, an hour or the all-day strip, or ⌘N; iPhone: long-press a day). Tap an event to see it, then Edit: title, all-day, starts, ends, repeat, calendar, alert, location, notes. Delete is on the event, always confirmed; a repeating event asks "This Event Only" or "All Future Events". Only calendars you can change are offered; holidays, subscriptions, birthdays, invitations and the events Dom made for a letter are read-only (change a letter's due date on the letter). Everything is saved in Apple's Calendar; Dom keeps no copy. A deleted event can only come back through iCloud.com's Restore Calendars, which rolls back whole calendars.
