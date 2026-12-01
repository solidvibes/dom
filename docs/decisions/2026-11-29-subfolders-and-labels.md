# Subfolders for sorting, labels for finding

**Date:** 2026-11-29
**Who decided:** mine
**Plan:** docs/plans/2026-11-29-subfolders-and-labels.md
**Supersedes:** docs/decisions/2026-10-31-folders-are-life-areas.md

## Context
I want mail filed one level deeper (`Work › Norvik GmbH › Payroll`) and a way to find things across folders, such as everything from Norvik GmbH whether it sits in Work or in Bank & Tax. Until now folders were one level and the AI chose from the seven.

## Decision
Folders are for sorting: each letter lives in one place. Labels are for finding it across folders.
- The seven top folders stay. Below them, subfolders, up to 3 levels in all.
- The AI picks an existing folder and may suggest one new subfolder below it. A new folder is made only when I file a letter into it. "File all as suggested" never makes a folder.
- The AI adds up to 3 labels per letter (a company, a person, a topic), reusing labels already in use and never repeating the folder's names. I can remove a label with a tap; adding by hand can come later.
- On the Mac, labels also show as Finder tags. Dom never removes a tag it didn't add.

This amends `2026-11-28-backlog-through-inbox.md`: folders no longer stay the seven; old mail can be filed into subfolders too.

## Why
One place per letter keeps Finder and Files tidy. Labels cover the cross-folder questions a folder tree can't. Letting the AI pick from existing folders, with at most one new name, keeps a small model from inventing near-duplicate folders.

## Alternatives
Free folder paths from the AI (near-duplicates). Labels as Finder tags only (the iPhone can't write tags). Making new folders during "File all" (a batch could scatter odd folders). Year or sender folders (more wrong guesses).

## What it means
Details store a folder as a path (`Work/Norvik GmbH`) in the same fields; the schema stays 1. The sorter, the iPhone app and the Mac app must be updated together. Files deeper than 3 levels aren't shown in Dom. Going back to one level means moving letters up in Finder; Dom follows.
