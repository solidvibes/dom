# Sorting quality: Gemma suggested, your own folders, no to-dos on old papers, fewer new topics, company topics

**Date:** 2026-12-08
**Who decided:** mine (Gemma as the suggested model, company topics, your own folders as places, no to-dos on old papers, new topics reused); agent's (the details of each rule below)
**Extends:** docs/decisions/2026-11-28-no-to-dos-for-past-dates.md (a deadline still ahead keeps its reminder), docs/decisions/2026-11-29-topic-folders.md (hand-made folders, near-match, company topics), docs/decisions/2026-12-07-rules-follow-folders.md

## Context
A dry run on 109 papers from one company (101 belonging in one company folder, all old) showed the model Dom suggested put none of them in that folder, made 32 to-dos on papers where none were right, and invented 20 different new topics for 41 letters, most named after companies.

## Decision
- **Gemma 4 12B is the suggested model.** Get model downloads it. With no model chosen, Ollama reads with Gemma when installed, else its first model. A saved choice always wins.
- **Folders you made yourself are places the AI may pick**: a folder directly inside a top folder, except inside Car, Apartment, Health, Bank & Tax, Work and Other, where Dom's old sender folders live. They are never old folders.
- **"+ new topic" and leaf choices follow listed topics only.** A top folder without listed topics is a place of its own next to the folders you made in it; the prompt says so.
- **A door to a folder without topics keeps the AI's pick inside it**, else asks among the folders you made in it.
- **No to-do on a paper older than a year**, decided in code: no to-do, To pay mark or appointment, and no objection to-do counted from the scan day, unless the paper prints a deadline still ahead. The due date and Paid stay. The date counts as printed only as a whole date with its year, else the first whole date, else the file's date. The iPhone's early chips use the same rule.
- **A new topic reuses a near match** (case, accents, a plural s, "and" for "&", one name's words inside the other's) and is never the addressee, a name with a legal form, a known company or exactly a top folder's name.
- **Company topics** (Tax, Accounting, Bank, Registry & Legal, Contracts, Invoices & Receipts): one tap on "Use company topics" adds the six to a top folder's list. They are written to the list only; a folder is made when a letter is filed into it. Shown on the empty Topics screen and on the page of a top folder an addressee rule points at; never for Work, Other or a folder that had topics.

## Why
The old suggested model could not tell a company's letters from others, and the AI was reaching for "+ new topic" because a folder without topics gave it nothing else. Deciding "old" in code removes stale reminders for good, whatever the model says.

## Alternatives
Letting the prompt say "older than a year" (it did not hold). Offering topics still waiting in Inbox as places (they do not survive a door's limits and add a second source of places). Adding company topics on their own when an addressee rule is made (a surprise on the owner's folders).

## What it means
- A saved model stays: someone whose earlier Get Mistral saved mistral keeps it until they pick Gemma in Settings › Reading.
- Built-in Qwen3 4B is still the fallback when there is no Ollama.
- A starter area renamed in Dom (Car → Auto) is no longer recognised by name, so its own subfolders become places too.
- A new letter whose first printed whole date is an old reference counts as old; a printed deadline ahead still keeps its to-do, so only an undated to-do is lost.
- Cloud models stay refused; nothing leaves the Mac.
