# Native Swift for the sorter and the app

**Date:** 2026-10-31
**Who decided:** agent's

## Decision
The sorter and the Dom app are written in Swift (SwiftUI), sharing one core.

## Why
The scanner, PDF viewer, text recognition, Reminders, Calendar, Contacts, iCloud Drive and Siri are built in. In Flutter each would need a plugin.

## Alternatives
Flutter (my usual stack): plugins for everything above. Electron: Mac only, heavy.

## What it means
No Supabase, no server, no sign-in.
