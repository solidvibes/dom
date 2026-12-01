# A real sorter and a test sorter, side by side

**Date:** 2026-11-01
**Who decided:** mine

## Context
The sorter now runs on the same MacBook I build and try it on. Trying a change must never touch my real letters, reminders or calendar.

## Decision
Two apps from the same code, both installable at once:

| | Dom Sorter | Dom Sorter Test |
|---|---|---|
| Folder | `~/Documents/Dom` | `~/Documents/Dom Test` |
| Reminders list, calendar | "Dom" | "Dom Test" |
| Icon | white tile, black tray, blue arrow | the same, with an orange "TEST" band |
| Menu bar | tray symbol | tray symbol and the word "TEST" |
| Zip | `build/DomSorter.zip` | `build/DomSorterTest.zip` |

Each has its own settings and its own Documents, Reminders and Calendar permissions. Local runs always use the test app. The `dom://document/<id>` link is the same in both.

## Why
I can try every change on made-up letters without any risk to the real ones, and still keep the real sorter running.

## Alternatives
One app with a switch in Settings: one wrong click sorts the real folder with test code. Pointing the one app at a temp folder by hand: easy to forget, and its reminders still land in the real "Dom" list.

## What it means
The test app never starts on the real folder or the real list. The Dom app gets the same prod and test pair when it is built.
In the Dom app each flavor hides the other one's list and calendar in Upcoming, and Dom Test ticks only reminders in its own "Dom Test" list (2026-11-01).
