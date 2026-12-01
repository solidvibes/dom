# Upcoming gets List, Day, Week and Month

**Date:** 2026-11-29
**Who decided:** mine (the switch, tapping a day, remembering the view); agent's, owner to confirm (where it's remembered, past days, any month ahead)
**Plan:** docs/plans/2026-11-29-calendar.md

## Context

Upcoming showed things coming up as a list, but no calendar. The owner wants to see the calendar inside Dom, without opening Calendar (decision `2026-11-29-everything-happens-in-dom.md`).

## Decision

Upcoming gets a switch: List · Day · Week · Month. List stays the list of what's next. Day, Week and Month can browse past days and any month ahead. The chosen view is remembered on each device, in that device's own settings, not in the Dom folder.

## Why

- "Build both with a toggle. And then even a day view."
- The owner wants each device to keep its own view, so the setting must not sync through the Dom folder.
- Looking back ("when was the dentist?") and far ahead (a renewal in March) are the reasons to have a calendar at all. Reading a period costs nothing kept: it's read live and dropped.

## Alternatives

- A month grid only, or a list only: the owner asked for both.
- Saving the view in the Dom folder: it would be the same on iPhone and Mac.
- Only today and the weeks ahead: no way to look back, and the List already covers what's next.

## What it means

Nothing new is saved in the Dom folder or in Apple's apps; reads stay live (decision `2026-10-31-apple-apps-keep-their-data.md`) and follow "Show in Upcoming". Reversing it means removing the switch and its stored setting; no data to move.

Adding, editing and deleting events, left for later here, is decision `2026-11-29-calendar-editing.md`.
