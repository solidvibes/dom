# No reminder or event for a date that has passed

**Date:** 2026-11-28
**Who decided:** mine

## Context
Sorting old mail would turn every old due date into an overdue reminder and a past calendar entry.

## Decision
When a letter's due date is already past when it is read, Dom Sorter makes no reminder and no calendar event. The date stays in the letter's details. A date still ahead is handled as today. This applies to every letter, old or new.

## Why
Hundreds of overdue reminders would bury the ones that matter. A deadline that is still coming, even in an old letter, still gets a reminder.

## Alternatives
Always make them (a pile to clear by hand). Never for old mail (a running deadline could be missed, and Dom would need to tell old from new).

## What it means
A letter scanned after its due date gets no reminder; I see the date in Dom. In the app, I can still turn a reminder on by hand for that letter.
