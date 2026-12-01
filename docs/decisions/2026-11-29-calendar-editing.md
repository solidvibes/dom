# Dom adds, edits and deletes calendar events

**Date:** 2026-11-29
**Who decided:** mine (adding and editing events in the calendar); agent's, owner to confirm (how to create, edit and delete, what is read-only)
**Plan:** docs/plans/2026-11-29-calendar-editing.md

## Context

Upcoming showed the calendar but nothing could be added or changed; the calendar plan parked it (its decision 8). The owner: "add creating and editing events in the calendar". Everything should happen in Dom (decision `2026-11-29-everything-happens-in-dom.md`).

## Decision

Dom adds, edits and deletes events in the owner's Apple calendars, only on the owner's tap: "+", a long press on an iPhone day, a double-click on the Mac or ⌘N to add; tap an event, then Edit; Delete on the event, always confirmed, with "This Event Only" or "All Future Events" for a repeating one. Subscribed, holiday and birthday calendars, invitations (events with attendees) and the events Dom made for a letter are read-only. One Dom-styled editor on iPhone and Mac. Dom Test writes only to its "Dom Test" calendar.

## Why

- The owner asked for it, and opening Calendar for every change breaks "everything happens in Dom".
- Changing or deleting an invitation can send updates or cancellations to other people, and Dom never replies for the owner.
- A letter's event changes on the letter, so its due date and the calendar never disagree.
- A delete can't be undone in Dom, so it is always confirmed and never a swipe.
- Apple's own editor is iPhone only, can't take Dom's look, and lets you add invitees.

## Alternatives

- Hand off to Calendar for every change: what the owner wanted to stop.
- Apple's `EKEventEditViewController` on the iPhone and a separate Mac editor: two editors, one able to invite people.
- Editing invitations too: could message other people.

## What it means

Writes go through EventKit; Apple's Calendar keeps the data and Dom keeps no copy (decision `2026-10-31-apple-apps-keep-their-data.md`). A deleted event only comes back through iCloud.com's Restore Calendars. Reversing it means removing the "+", the editor and the writer; no data to move.
