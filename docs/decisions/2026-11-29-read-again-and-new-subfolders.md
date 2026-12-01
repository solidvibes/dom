# Read a letter again, and make subfolders in Dom

**Date:** 2026-11-29
**Who decided:** mine
**Plan:** docs/plans/2026-11-29-subfolders-and-labels.md (replaces its decisions 15 and 16)

## Context
A bank statement was filed in Work by mistake, and there was no way to have Dom look at it again. And inside Work and the other folders I couldn't make a subfolder; I had to go to Files or Finder. Two agent defaults said exactly that: "no re-reading" and "no subfolder add/rename inside Dom".

## Decision
- **Read again:** any letter (in Inbox, filed, or needing a look) has "Read again". The app leaves a request; Dom Sorter on the Mac reads the letter again and updates who sent it, what it is, the dates, amount, to-do, suggested folder and labels. It never renames or moves a letter that was already renamed or filed, and never touches its reminders or calendar events. A letter in Inbox that needed a look was never named, so its read again is its first read: named once and reminded as usual. For a filed letter whose new suggestion is another folder, Dom shows "Move to …"; nothing moves until I tap it.
- **New subfolder:** inside a folder, "New subfolder" makes one there, up to 3 levels in all. Names follow the usual folder rules. Nothing is ever deleted; renaming and top folders stay as they are.

## Why
The AI sometimes gets it wrong, and a second read is the quickest fix. Making a subfolder where I am is simpler than leaving Dom for Files.

## Alternatives
Fix the details by hand with Edit (works, but slow and doesn't fix the folder). Make subfolders only in Files or Finder (what we had).

## What it means
Details get two optional fields: the waiting request and when the last read-again finished. The schema stays 1. Going back means removing the button and the sorter's read-again step; letters keep their fields.
