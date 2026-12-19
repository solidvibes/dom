# Rules: a folder map with sentence rules, and rules from a letter

**Date:** 2026-12-16
**Who decided:** mine (page "Choose your AI and folder rules", item 8, plus the owner's notes); agent's (marked)
**Extends:** `2026-12-07-rules-follow-folders.md`, `2026-11-29-sorting-rules.md`, `2026-12-02-rule-ideas.md`

## Decision
- **The map**: Inbox on the left, lines to the top folders, lines on to every subfolder. Every folder and subfolder can take rules. On the Mac, "+ Add rule" shows on hover (and on focus, for the keyboard and VoiceOver); on the iPhone it is a row on the folder page. Light, not heavy.
- **Sentence rules**: a rule reads as a sentence, "Letters from Finanzamt", "Letters that mention Grundsteuer", "Letters for Stojanov Ventures". The builder offers only **From**, **For** (the name on the address) and **Mentions** (words or a number in the letter). Type, Has number, Amount and Payment leave the builder (owner: confusing, not needed). Rules already saved with them keep working and still read as sentences; they can be removed, not added (agent's).
- **Rules from a letter**: on a letter, **Suggest rules** shows sentences Dom takes from it (who it's from, who it's for, a few telling words or its number) for the folder it is in or going to; the person ticks and approves. Nothing is saved without approval.
- Labels, Mark as paid and No reminder stay, under "And then".

## Why
The old sheet had seven boxes and no clear start; the owner did not know how to make a rule. Three plain conditions cover what he uses.

## Alternatives
A free drag canvas like n8n (Mac only in practice, hard with VoiceOver, can contradict the folder tree). Folder pages only (loses the overview).
