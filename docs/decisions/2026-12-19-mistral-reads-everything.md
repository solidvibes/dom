# Mistral reads every field, first for everyone; you correct fields under the scan; "Sort this folder"

**Date:** 2026-12-19
**Who decided:** mine (page "Dom reads bills right" v3, choices 1–5 as recommended; Mistral 5 Flash; the Inbox-only rename rule changed); agent's (the details marked so)
**Amends:** `2026-12-16-choose-your-ai.md` (Dom's own AI first on first open), `2026-12-05-iphone-reads-more.md` (early checks read amounts, dates and payment details without AI), `2026-11-28-backlog-through-inbox.md` (filed papers are never renamed or moved by Dom), the non-negotiable "The sorter renames only inside Inbox, at most once"

## Context
A two-page register fee bill, a digital PDF with clean text, came out wrong: Dom's own checks took the amount before VAT, found no pay-by date in "zahlbar innerhalb von 14 Tagen", kept one of the two numbers to quote, and had no recipient or BIC. With the same text and one prompt, Mistral returned every field right and said how it worked out each date. Much effort went into local rules; one good online call does the job better.

## Decision
1. **With Mistral chosen, one call reads every field**: sender, addressee, type, title, letter date, summary, amount (the total with VAT), pay by (a period like "within 14 days" counted from the letter's date), pay to (the Empfänger, else the sender whose account is printed), IBAN, BIC, reference (every number the letter says to quote, each with its label, at most 140 characters), direct debit, last day to object, appointment, short to-dos and the folder. No new local reading rules.
2. **Dom only double-checks** Mistral's answer against the letter: the IBAN's checksum, and that the amount, dates and numbers appear in the letter's text. A field that fails is left empty, never guessed. (agent's: the checks reuse `TextFindings.mentions`.)
3. **Mistral 5 Flash** reads. Exact model id and price checked on Mistral's site when building.
4. **Fields under the scan.** After a scan the letter shows what Dom read: From, Amount, Pay by, Pay to, IBAN, Reference, Object by, Appointment. A tap corrects one; a missing one says so and offers to add it. A changed date moves its reminder.
5. **Your corrections are kept apart and always win**: saved next to the letter as yours, never undone by Read again or a change of AI (like "you typed this" on cards).
6. **First open lists Mistral first, for everyone**: "best results, needs your key, the letter's text goes to Mistral". Dom's own AI, Apple's AI and Ollama stay one tap away. Nothing leaves until a key is added. Site and store words change from "never leaves your device" to "your choice".
7. **"Sort this folder"**: for a folder you pick, Mistral proposes a new name and place for each paper; you see the list, untick any, tap Apply. Moves and renames never replace a file and Undo takes them back.
8. **The rename rule changes**: in Inbox, Dom renames once when it reads a letter; outside Inbox it renames or moves only on your own tap (Edit, File, Move to…, Tidy up) or from a list you approved, never replacing a file, with Undo.

## Why
The test showed the AI is better at reading than rules are, and rules cost time for every new kind of letter. Checking the answer against the letter keeps Mistral honest without rebuilding the reading in code. Approval keeps "nothing moves without your tap" while letting Dom tidy what is already filed.

## Alternatives
Fixing Dom's own checks (works without a key, but every kind of letter needs another rule). Mistral 5 Nano (smaller and cheaper; one run on the same test letters, switch only if it scores the same). Mistral as the default only for the owner (keeps the "never leaves your device" promise for others). Mistral sorting filed papers on its own (wrong guesses land silently). "Sort this folder" by copying papers back into Inbox (keeps the old rule, but leaves duplicates).

## What it means
- Without a key, reading stays as it is today; the iPhone's early checks stay but get no new rules.
- Mistral keeps the letter's text under its own terms; it is not zero data retention yet. The key page says so.
- Original file names of filed papers can change, so a shortcut or link outside Dom to the old name breaks.
- Going back means choosing another AI in Settings › Reading; corrections and approved moves stay.
