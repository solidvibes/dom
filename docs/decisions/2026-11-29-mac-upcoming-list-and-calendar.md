# Mac Upcoming: the list on the left, the calendar on the right

**Date:** 2026-11-29
**Who decided:** mine (layout, Week · Month, days grow, clicking a day, overdue on today); agent's, owner to confirm (scrolling everywhere, words never dots, letters and flights as a sheet, things on the greyed days)
**Refines:** `2026-11-29-upcoming-calendar-views.md` (on the Mac only)
**Visual:** https://claude.ai/artifact/1joMAYQW7AdmpbJdq9JdnJ

## Context

The owner found the Mac Upcoming messy: in Week or Month the middle column became one day, the month showed only dots on a normal size window, busy days hid things behind "+N more", overdue reminders stayed on their old day, and scrolling got stuck. They want it as simple as possible.

## Decision

On the Mac, Upcoming always shows the full list in the middle column and the calendar on the right. The calendar offers Week · Month, switched on the calendar itself; there is no List or Day view on the Mac. In Month, each week row grows so every item shows on its day, and the month scrolls when it is taller than the window. Clicking a day marks it and scrolls the list to it. An overdue reminder shows on today, marked overdue, until it is done.

Agent's defaults: the month always shows words, cut short when tight, never only dots; the days from the months before and after show their things, muted; the list and calendar each scroll wherever the pointer is, and ↑ ↓ scroll instead of moving a week (← → and ‹ Today › still move); a letter or flight opened from Upcoming opens as a sheet, so the calendar stays.

## Why

- "The full Upcoming list should always sit on the left, with the calendar on the right."
- "In Month view they just want to see the items on the days."
- The list already shows day by day, so a Day view would repeat it.

## Alternatives

- Day · Week · Month on the right: a third view that repeats the list.
- The sidebar folding away in Upcoming: more room, but a jump each time.
- Fixed month boxes with "+N more", like Apple's Calendar: busy days hide things.

## What it means

The iPhone keeps its List · Day · Week · Month switch. Nothing new is saved and reads stay live (decision `2026-10-31-apple-apps-keep-their-data.md`); the Mac's remembered view becomes Week or Month. Reversing it means bringing back the middle Day view and the four-way switch.
