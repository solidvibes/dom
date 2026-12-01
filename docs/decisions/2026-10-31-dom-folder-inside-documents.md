# Dom lives in Documents/Dom; its notes in one hidden folder

**Date:** 2026-10-31
**Who decided:** mine (folder place, old files); agent's (hidden notes folder)
**Supersedes:** docs/decisions/2026-10-31-one-inbox-in-icloud-drive.md (the location only), docs/decisions/2026-10-31-details-next-to-the-pdf.md

## Context
My documents live in my iCloud Documents folder, not a separate Dom folder in iCloud Drive.

## Decision
Dom works in `Documents/Dom/` (Inbox, Car, Apartment, Health, Bank & Tax, Work, Other). I move my existing documents in myself. Dom never moves or renames a file it didn't bring in until I ask it to sort a folder; then it suggests and I confirm. Dom's details on each document live in one hidden `Documents/Dom/.dom/` folder, one small file per document, not next to each PDF.

## Why
Everything stays where my other documents are. A hidden notes folder keeps the folders clean, and one file per document still means iPhone and Mac never fight over a shared database.

## What it means
Each device picks the Dom folder once and keeps access. Moving a PDF in Finder keeps its notes, because they are found by the document's own ID, not its path.
