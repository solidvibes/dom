# Account numbers decide where a letter goes; labels say what it is and which thing

**Date:** 2026-12-04
**Who decided:** mine
**Amends:** docs/decisions/2026-11-29-sorting-rules.md (rules no longer the main way to sort), docs/decisions/2026-11-29-subfolders-and-labels.md (labels from fixed lists, not free AI words)

## Context
One sender sends different things: one insurer can hold two personal insurances and the home contents insurance, while another holds the car insurance. Sender rules can't tell them apart, and two-step rules (To a company, then which subfolder) multiply. Letters are found by what they are and by the thing, more than by company.

## Decision
- **Numbers decide.** A policy, customer, member, contract or contribution number printed and labelled on a letter links it to one card and section (`2026-12-01-folder-things.md`), and so to its folder.
- **A new number asks once** on the letter, with Dom's best guess picked. The answer fills the card's number line; every later letter with that number is suggested there without a question. "None of these" means that number never asks again.
- **The memory is the card:** its number lines. An old number stays in the card's history so older letters still match. No separate rule file.
- **Labels:** what it is (the section), the thing (the card), the company's short name. From fixed lists, the same every year.
- **Personal insurances** sit on the Me card, filed in Bank & Tax › Insurance (health insurances stay on the person card in Health, as the card catalogue has them).
- **A company you run** (for example "Example Ventures UG") gets a company card with its own sections; the To rule picks the folder, its numbers pick the subfolder.
- **German companies built in:** a list of common insurers, health insurers, utilities and offices that cleans names in labels and hints what each sends. It never decides.
- **Letters without a number:** the AI and your rules, as before.
- **Tidy up** offers moving filed letters with a known number to where the number says; nothing moves without a tap, and Not now hides the card on that device.
- **Folder notes:** a sentence or two per folder that you type; Dom reads them when it sorts.
- **Legal forms don't matter in To rules:** anything named for "Example Ventures UG" is the same as "Example Ventures".
- **The "Always…?" offer can be a To rule** when the letter is addressed to someone other than you, such as your company.

## Why
A number names one contract; a sender names a company that may hold many. Asking once per number keeps the rule list short and needs no upkeep. Fixed labels make finding by what and by thing reliable.

## Alternatives
Rules you write (sender plus words → folder; grows big). Rules first, numbers fill gaps (two places to look). One Insurance top folder (car and home insurance would leave their cards). Company not as a label.

## What it means
The reader and the iPhone and Mac apps change together. Existing letters keep their labels until read again. Numbers never leave the devices and are never logged. Going back means ignoring the number lines; the cards and letters stay as they are.
