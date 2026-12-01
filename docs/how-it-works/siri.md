# Siri

**Status:** Built.

> "Scan mail in Dom" and "What's new in Dom".

## Intent
Capture and check without opening the app. Plan: `docs/plans/2026-10-31-app.md` (Phase 7).

## How it works
- "Scan mail in Dom" (or "Scan a letter in Dom") opens Dom on Apple's scanner, on the iPhone only. It asks for the camera the first time, like the Scan button. Before a folder is chosen nothing opens.
- "What's new in Dom" answers without opening the app: how many letters in Inbox are ready to file, and the Dom reminder due first, read live from Reminders (undated ones last), e.g. "3 letters ready to file. Next: Pay Lichtwerke €84.20 by 15 November." Without Reminders access the "Next" part is left out. A locked iPhone asks to be unlocked first, since the to-do can name a bill. On the iPhone and the Mac.
- The phrases use the app's own name, so the test app answers to "Scan mail in Dom Test" and "What's new in Dom Test" and never takes Dom's.
- Both show in the Shortcuts app. Code: `Apps/Dom/Intents/`.
- Asking questions about documents comes later.
