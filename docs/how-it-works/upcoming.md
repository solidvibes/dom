# Upcoming

**Status:** Built.

> What's coming up from the calendars, reminder lists and birthdays you choose, in one list.

## Intent
Nothing you have to do gets forgotten. Apple's apps keep the data (decision `2026-10-31-apple-apps-keep-their-data.md`); you choose what shows (decision `2026-11-01-choose-what-upcoming-shows.md`). Plan: `docs/plans/2026-10-31-app.md` (Phases 2 and 5).

## How it works
- Next 90 days, grouped Today (overdue included), This week, Later; undated Dom to-dos under No date.
- Events from the calendars shown; open reminders with a due date from the lists shown; birthdays from Contacts with photo or initials and "turns 34" when the year is known. Tapping a birthday opens the contact.
- "Show in Upcoming" (the toolbar button on Upcoming, iPhone and Mac) lists every calendar and reminder list by account, each with its colour and a switch, plus a Birthdays switch, with "Show all" and "Hide all" at the top.
  - Never chosen before: shown, except holiday calendars, subscribed calendars and the Birthdays calendar, which start hidden.
  - The Dom list and calendar always show (in Dom Test: the Dom Test ones); the other app's are never listed or shown.
  - Birthdays off: no birthdays and no row asking for Contacts.
  - Saved in the Dom folder (`.dom/upcoming.json`), so the iPhone and the Mac show the same. A calendar is known by its account and name; renaming it brings back its default.
  - "What's new" in Siri reads the same choice; its next to-do comes from the Dom list, which always shows.
- Tick a reminder here or in Reminders; it's the same reminder.
- Each group (Today, This week, Later, No date) has a heading on paper and its rows on a Surface group. Reminders in the Dom list carry a blue dot next to their title; the tick circle is ink. Dom to-dos have a button that opens their letter. A Dom to-do with a due date shows once, not again as its all-day calendar event. A letter's appointment shows both: its reminder on the evening before and its timed event on the day (`sorter.md`).
- A source that is off (Calendar, Reminders, Contacts) shows a row. Never asked: an "Allow" button that asks. Said no: the System Settings place to switch it on, with "Open Settings".
- A yes to the system question counts at once: iOS keeps reporting "not asked" until the app next comes to the front, so Dom remembers the yes for the rest of the run (`EventKitAccess`).
- Dom checks access again every time it comes to the front, so switching Calendar or Reminders on in System Settings needs no restart.
- If Contacts access is limited, only the shared contacts' birthdays show, and the screen says so.
- Flights (an event with "Flight"/"Flug" or an airport pair like MUC–SOF) get a plane and their own screen: route and times when found, linked documents, "Link a document…", "Open in Calendar".

- Deadline reminders (`folder-home.md`, `sorter.md`): the reader's reminders for a last day to cancel, a check or an expiry sit in the Dom list and show as Dom to-dos; they don't hide a letter's own due-date event. One from a card carries `dom://card/<card>/<section>` and gets an **Open card** button that opens the card at that section (also from the link in Reminders). An old letter's deadline reminder (`dom://deadline/…`) has no button.

## Calendar views

**Status:** Built (plan `docs/plans/2026-11-29-calendar.md`, decision `2026-11-29-upcoming-calendar-views.md`).

- The switch sits under the title (a "View" menu at the largest text sizes; iPhone only, the Mac's calendar has its own Week · Month switch) and is remembered on each device, not in the Dom folder. Day has the date as its title, ‹ Today › to move a day at a time into the past or future, the same rows and taps as the List, overdue reminders first on today, and "Nothing on this day." when empty. A multi-day event shows on each of its days. It reads the day and one either side, live, and refreshes on Calendar changes.
- Week is a strip of the seven days (from the region's first weekday) above the week's things grouped by day ("Nothing this week." when empty). Month is Apple's iPhone month: a grid edge to edge with a thin line between weeks and the days before and after greyed. Neither sits on a card. Week and Month use no calendar colours. Each day has up to three marks: the Dom blue dot for a Dom to-do first, then a grey dot for events and other reminders, then a ring for a birthday. Today is an ink circle; only the days of other months are grey (past days are not). Tap a day to open it (iPhone: pushed, with Back to the Week or Month on the day you ended on). ‹ Today › or a sideways swipe on the strip or grid moves a week or a month. VoiceOver reads each day with its things ("Today, Tuesday 15 December. 2 things: …"); day numbers stop growing at the largest non-accessibility size and show in the Large Content Viewer.
- Everything follows "Show in Upcoming" and is read live: the shown period and one either side, refreshed on Calendar changes. Nothing is kept.

## Mac: the list and the calendar

**Status:** Built (plan `docs/plans/2026-11-29-mac-upcoming-simpler.md`, decision `2026-11-29-mac-upcoming-list-and-calendar.md`). The iPhone is unchanged.

- The middle column is always the List; the right column is always the calendar. No List or Day view on the Mac.
- The calendar's header has a Week · Month switch, next to ‹ Today ›. View menu: Week ⌘1, Month ⌘2, Today ⌘T. The Mac remembers Week or Month on the device; an older List or Day choice shows as Month.
- Month: each week row grows so every item on every day shows (no "+N more", never only dots); titles are cut short when tight. The month scrolls when it is taller than the window. Days of the months before and after show their things in muted text.
- Overdue reminders show on today (Month cell, Week all-day strip) with a muted "Overdue" where the time would be, until ticked off; not on their old day. The iPhone keeps its Overdue group on today's Day.
- Week: the day row and the all-day strip stay on top of the week and scroll with it under the pointer; the strip shows every item.
- The List and the calendar each scroll wherever the pointer is. ↑ ↓ scroll the calendar; ← → move a day; ‹ Today › a week or a month; T today.
- The List follows the chosen day (also when you come back to Upcoming): today or a past day goes to the top; a later day to its first thing, or the next thing after it; after the last thing (or past 90 days) to the last thing.
- A letter or a flight opened in Upcoming opens as a sheet over it (Done or Esc closes it; while a letter is being edited, its own Cancel and Done), so the calendar stays. Anything opened from the sheet (a label, a flight's document) opens inside it. A flight's Edit opens the editor over that sheet.
- VoiceOver reads today's overdue reminders first: "2 overdue: …".
- "+" and ⌘N add an event on the chosen day.

## Adding and editing events

**Status:** Built (plan `docs/plans/2026-11-29-calendar-editing.md`, decision `2026-11-29-calendar-editing.md`).

- "+" (New Event) in the Upcoming toolbar adds an event on the chosen day in Day, Week and Month, on today in List: the next full hour today, 09:00 on other days, one hour long, in Calendar's default calendar. On the iPhone, long-press a day in Week or Month for New Event (also a VoiceOver action). On the Mac, double-click an empty part of a day in Month, an hour in Week (that hour) or the Week's all-day strip (all-day), or File › New Event (⌘N). "+" and ⌘N are off when Calendar access is off or no calendar can be written to.
- Tap an event (List, Day, the Week agenda; the Mac's Month lines and Week blocks) for its details: when, repeat, calendar, place, alert, notes. Edit opens the editor in the same sheet. A flight keeps its own screen, with Edit in its toolbar.
- The editor: title, location, all-day, starts, ends, repeat (Never, Every Day/Week/Month/Year; "Custom" only for a rule Dom can't show, kept unless changed), calendar (only ones Dom may write to; a note when it's hidden in Upcoming), one alert, notes. Add or Done stays off without a title or when it ends before it starts ("Ends before it starts."). Turning all-day on or off moves the alert to the nearest choice of that kind. Changing the alert of an event with several alerts removes the others, and the editor says so. Cancel with changes asks "Discard changes?".
- Saving a change to a repeating event asks "Save for This Event Only" or "Save for Future Events"; only the second when the repeat or the calendar changed.
- Delete Event is on the details, always confirmed ("Delete this event?"); a repeating event asks "Delete This Event Only" or "Delete All Future Events". Dom has no undo: a deleted event only comes back through iCloud.com's Restore Calendars, which rolls back whole calendars.
- Read-only, with no Edit or Delete and a line saying why: subscribed, holiday and birthday calendars and any calendar that can't be changed ("This calendar can't be changed."), invitations, since changing one could message other people ("Invitations can be changed in Calendar."), and the events Dom made for a letter ("Change its due date on the letter.", with Open Letter). The writer checks again on the event as Calendar has it now, so a stale screen can't change one.
- Everything is saved in Apple's Calendar; Dom keeps no copy, and the views refresh after each change. Dom Test writes only to its "Dom Test" calendar. A failed save or delete says "Couldn't save this event" or "Couldn't delete this event" on the sheet and keeps it open, so unsaved edits stay; no event's words are in notices or logs.

- Settings also has "Calendars and lists" with how many are shown ("3 shown"), which opens the same Show in Upcoming (plan `docs/plans/2026-11-29-sorting-rules.md`). The toolbar button stays.

## Do / Don't
- Dom keeps no copy; it reads live. It saves only which calendars to show.
- Never guess flight details that aren't in the event.
