# Rules follow your folders: every rule is a door on a folder

**Date:** 2026-12-07
**Who decided:** mine (the door model, the conditions and actions, file as-is, the walk); agent's (the file format, card doors derived from the cards, the tie-break)
**Supersedes in part:** docs/decisions/2026-11-29-sorting-rules.md (rules are no longer only From and To, and the hand-made order goes), docs/decisions/2026-12-04-numbers-decide.md ("a number the letter labels beats a rule" becomes "a card number is a door on its folder")
**Extends:** docs/decisions/2026-12-02-rule-ideas.md (ideas are suggested doors, plus sender and type)

## Context
Three systems each decided a folder: rules in an order you set by hand, card numbers that beat rules, and the AI. Nothing showed how they connect, a rule could only say From or To, and the order in Settings was one more thing to keep right.

## Decision
- **One kind of rule, a door on a folder.** Conditions that all must fit (words in the letter, a number, sender, addressee, type, amount over or under, payment) and actions (labels, mark paid, no reminder, file as-is). Stored in `.dom/rules.json`.
- **A letter walks down from the top.** Top-level doors are tried first, then the doors one level down. Doors are ways in, never locks (mine, 2026-12-08): a folder's own doors never keep out a card number inside it or the AI's pick. A folder with no door, or whose doors all say no, lets letters through to the doors inside it.
- **At one level:** more conditions first, then a card-number door, then a door on who the letter is addressed to, then the older door.
- **Where no door fits, the AI picks**, only inside the folder the walk reached. Still one question.
- **Card numbers are doors** on their card's folder, worked out from the cards and never stored twice. To rules are addressee doors. Rule ideas are suggested doors you accept.
- **File as-is**: Dom names the letter without the AI and it waits in Inbox with the door's folder; nothing moves without a tap. A pay-by or objection date printed on the letter still makes the to-do and reminder.
- **The order in Settings goes.** The folder tree is the order.

## Why
One place explains how a letter finds its folder, fewer letters go through the AI, and a narrower rule (a sender and a type, or a number) can sit next to a broad one. Example: "From Kestrel + type Invoice → Car" sits beside the home contents card number on Apartment › Insurance.

## Alternatives
A free canvas of blocks (doesn't follow the folders). Storing card numbers as doors in `rules.json` (two places for one number). A new schema 2 (older builds would stop applying all rules). New kinds inside today's `rules` list (older builds drop entries they can't read). A model question per level (too slow).

## What it means
- `rules.json` stays schema 1. Simple doors (one sender or addressee condition, no actions, no door above) stay in `rules`, where older builds read and apply them. Every other door goes in a new top-level `doors` list, which older builds keep and never read. A door leaves `rules` at most once, with a new id.
- Older builds skip new doors and never drop them. Known limits: an older build applies a simple door without a parent door added later; when an older build resolves an iCloud conflict, a door added on another device during that conflict can be lost.
- A card number no longer wins when a door with more conditions fits at its level.
- Going back means a build that ignores `doors` again; the simple doors keep working as From and To rules.
