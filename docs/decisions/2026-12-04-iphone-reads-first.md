# Rules first, on the device that has the letter

**Date:** 2026-12-04
**Who decided:** mine (rules first, one clear handover); agent's (how: the filing request, a rule at the top only suggests, other numbers ignored on a request)
**Amends:** docs/decisions/2026-11-01-macbook-does-the-reading.md (the iPhone now reads a letter's text too); respects docs/decisions/2026-11-29-sorting-rules.md

## Context
Every letter waited for the MacBook, even when the answer was obvious: a letter with a policy number a card already knows can only go one place. With the MacBook closed, a scan sat in Inbox for hours.

## Decision
- **The device that has the letter reads it first.** Right after a scan or import, and at every app open, the iPhone reads the PDF's text on the device (the PDF's own text, else Apple's text recognition) and saves it next to the letter, only when no text is there yet. It writes nothing else.
- **A known number decides; a rule only suggests.** From the text alone, with no AI: a number the letter labels that a card knows gives the folder ("→ Apartment › Insurance"). Else a rule whose name is at the top of the letter suggests its folder ("→ Bank & Tax · your rule").
- **One tap files it.** The letter's card in Inbox shows **File in Insurance**. The tap writes a small filing request; Undo takes it back.
- **The Mac names it, then files it.** The Mac reads the same saved text, asks its local AI only for what needs understanding (sender, type, subject, dates, to-dos), names the letter once in Inbox, then files it where you tapped, never replacing a file, once. If the folder is gone or would be a new topic, the letter stays Ready to file with that folder as its suggestion.
- **One writer per file.** The iPhone writes the text and the request; the Mac writes the letter's details. So a letter is never renamed twice or written by both at once.
- **Your tap wins.** Other numbers on a letter you filed this way are ignored, so no question or Tidy up card second-guesses it. On the Mac, rules still match the sender and addressee, so nothing already in Inbox moves.

## Why
Such a system lives from rules, not exceptions. What a number or your tap already decided needs no AI and no waiting. The name and to-dos still need understanding, so they stay with the Mac, and the one-rename rule stays true because only the Mac renames, before it files.

## Alternatives
- The iPhone writes part of the details: two writers on one file, and a crossing write could undo the rename record and cause a second rename.
- The iPhone files at once and the letter keeps its scan name, or the Mac renames outside Inbox: the first loses the name, the second breaks a rule Dom never breaks.
- A rule name anywhere at the top decides on the Mac too: that is matching words in a letter, which the sorting-rules decision ruled out.
- Reading inside the Share extension: too little memory and time there; a shared letter is read at the next app open.

## What it means
Letters a number or a rule can sort show where they go seconds after the scan, and one tap files them once the Mac has named them. The iPhone and Mac apps go out together; an older Mac reader ignores requests and the letter becomes Ready to file as before. Going back means dropping the File button; the saved texts and requests are small files of Dom's own and stay.
