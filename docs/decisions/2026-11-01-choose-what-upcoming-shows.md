# You choose what Upcoming shows

**Date:** 2026-11-01
**Who decided:** mine
**Refines:** `2026-10-31-apple-apps-keep-their-data.md` (Upcoming showed all calendars and all reminder lists)

## Context
Upcoming was too full: every calendar, holidays, subscribed calendars and every reminder list.

## Decision
A "Show in Upcoming" screen lists every calendar and reminder list, grouped by account, each with a switch and its colour, plus a Birthdays switch. A calendar or list never chosen before shows, except holiday calendars, subscribed calendars and the Birthdays calendar (birthdays come from Contacts already). The Dom list and calendar always show. The choice is saved in the Dom folder, so the iPhone and the Mac show the same.

## Why
Only what matters to me in one list, without losing anything new I add later.

## Alternatives
- Show everything (as before): too full.
- Hide everything new until switched on: a new calendar would be easy to miss.
- Save the choice on each device: the iPhone and the Mac would differ.

## What it means
The choice lives in `.dom/upcoming.json` (see `docs/how-it-works/dom-folder.md`). Calendars are recognised by account and name, because Apple's calendar ID differs between devices; renaming a calendar brings back its default.
