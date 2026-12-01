# Each document's details live next to it in iCloud Drive

**Date:** 2026-10-31
**Who decided:** agent's (from the values: everything in my own iCloud)

## Context
iPhone and Mac both read and file documents, so they need the same view.

## Decision
Each PDF gets a small details file beside it (sender, type, date, amount, due date, suggested folder, paper copy location). Each device builds its own quick index from those files.

## Why
One file per document means the iPhone and Mac never fight over a shared database. The files stay readable without Dom.

## Alternatives
One database file in iCloud Drive (breaks when two devices write at once); Apple's database sync (works, but the data then lives only inside Dom).

## What it means
Moving a document moves its details file with it.
