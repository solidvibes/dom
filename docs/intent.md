# Intent

Why this project exists. The `interview` skill writes it; after that it changes only through a decision in `decisions/`.

## The problem

Physical mail arrives and doesn't get sorted. I lose track of it, then I forget things I had to do. Some emails get forgotten the same way. Years of old mail sit unsorted, and photos of documents end up lost in the photo gallery. It's just too many things.

## Who it is for

Me first: one person running a household on Apple (iPhone, MacBook, later a Mac mini). Anyone can run their own copy; there are no accounts and no server of mine.

## Purpose

I don't want one more third-party tool that half works, and I don't want to build a whole new app from scratch. What matters is that my data gets sorted and brings me value: I see what a document is, where it is, and what I have to do. Everything happens in Dom: I don't want to open Calendar, Reminders, Files or Finder for it (2026-11-29).

## Values

- Everything stays in my own iCloud. It's already safe and secure.
- Apple's apps keep their data (Reminders, Calendar, Contacts). Dom shows it and writes into it; it doesn't keep a copy.
- Clean and simple to use.
- Feels premium, like an Apple Design Award app: smooth animations, Liquid Glass, haptics, care in every detail.
- Capture in seconds now, sort later.
- Grows step by step; more can be added later.

## Constraints

- **Devices:** iPhone and my MacBook. The MacBook does the reading when it is open; scans wait in Inbox while it sleeps. A Mac mini can take over later.
- **When:** working tomorrow, so I can start scanning new mail and the backlog of old mail.
- **Who helps:** just me, building with Claude Code.
- **Budget:** what I already pay for (iCloud). No new subscriptions.

## Business model

None. Free, with no accounts and no tracking.

## Never

- Never send a photo or PDF to an outside service. Only my own devices and my own iCloud. Only a letter's text may leave, two ways: "Explain this letter" sends one letter's cleaned text to Claude, only on my tap, after I see it (decision 2026-12-05); reading with Mistral or Claude sends each letter's text, only with my own key, only for folders I allow (decisions 2026-12-08, 2026-12-19).
- Never delete or overwrite an original scan or document.
- Never pay, sign or reply for me. It only reminds me.

## Success

- Tomorrow it works and I start scanning the extra mail I have.
- I digitise and sort the old mail too, from a few photos per letter to a named, filed PDF, without it sitting in my photo gallery.
- Nothing I have to do from a letter or email gets forgotten.

## Out of scope

- Smart home control, recipes and money for now. Money already lives in Prism Finance.
- Accounts, sign-in, a server outside my home.
- Anything that sends a photo or PDF to a service outside the user's own devices and iCloud, or a letter's text without the person's own key.
