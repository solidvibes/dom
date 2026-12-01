# A home page for every folder, read from its letters

**Date:** 2026-11-29
**Who decided:** mine
**Plan:** docs/plans/2026-11-29-folder-home-pages.md

## Context
I want to open Car or Apartment and see what I have right now: plate, insurance, rent, size, what it costs and the next deadline, without reading the letters again. Brainstorm page: `.solidvibes/visuals/folder-home-pages.html` (v2, accepted).

## Decision
- **Where:** every folder (top folders and subfolders) gets a home page of current facts. Mac: it fills the right side while no letter is picked in that folder (instead of "No letter selected"). iPhone: at the top of the folder, above subfolders and letters. A top folder shows the facts of everything below it; a subfolder only its own.
- **Where the facts live:** on each letter's own details file (`.dom/<id>.json`), never in a per-folder file. The home page is worked out from the letters. Moving a letter moves its facts. A fact without a letter can't be added.
- **Kinds** (fixed fields, more can be added later): Insurance (insurer, covers, policy number, cost per year, start, end, notice period); Contract (provider, what, customer number, cost per month, start, minimum term until, notice period); Lease (landlord, address, size m², rooms, rent, extra costs, deposit, start, notice period); Vehicle (make and model, plate, VIN, first registration); Check due (what, last done, next due); Expires (what, expires on). Any kind in any folder. Up to 3 extra facts per letter (label and value), shown small. Payslips, bills and statements get no kind. Money is cents and a currency, like the amount today.
- **The thing:** each letter's facts name what they are about: a car by its plate ("VW Golf · K-AB 1234"), a home by its address. The home page groups by thing; facts about no specific thing sit under the folder's name. I can fix the kind, the thing and the fields in the letter's Edit, like the sender.
- **Replacing:** Dom may suggest that a new letter replaces an older one (same kind, thing and provider). I answer on the new letter (also while it is in Inbox): **Replace** or **Keep both**. The old letter then shows "Replaced by … ›" and drops off the home page. It is never deleted or moved.
- **Deadline reminders** in the Dom list ("Dom Test" for the test app), 4 weeks before the deadline, due that day. Deadlines: last day to cancel (end or minimum term minus the notice period), a check's next due date, an expiry date. None for a deadline already past. A contract or insurance that renews itself rolls its last day to cancel forward a year until a newer letter comes (agent's default for me to check: at most 2 years past the end on the letter, so long-ended contracts stop reminding). When I confirm a replacement, the old letter's open deadline reminder is ticked done, never deleted. The home page's Coming up list shows these deadlines.
- **Read folder again:** a button on a folder's home page. Dom Sorter re-reads every letter in that folder and below, oldest first, only for facts. Names, folders, to-dos and existing reminders and events stay as they are; deadlines it finds get reminders. Replacements found among old letters come as one list to confirm.
- **Reading** stays in Dom Sorter on the MacBook with the local AI. The extra question is asked only when a letter looks like a policy, contract, lease, vehicle paper, check-up or expiry, so ordinary letters stay as fast as today. Nothing leaves my devices.
- **Empty:** "Nothing to keep track of yet" / "Insurance cards, contracts and check-ups you file here show up on this page."
- **Out of scope:** money and balances (Prism Finance), an overview across folders, facts without a letter.

## Why
The letter stays the proof: tap a fact, see the paper. One details file per letter keeps the iPhone and the Mac from fighting over a shared file (`2026-10-31-details-next-to-the-pdf.md`). A fixed list of fields lets a small local model fill them reliably. A newer letter taking over only after my yes keeps a wrong guess from hiding the real policy.

## Alternatives
One summary sheet per folder that the AI keeps and I can type into (two sources of truth that can disagree; one shared file both devices edit). Free-form facts (a small model invents a different shape each time). Only new letters fill the pages (Car stays half empty for a year). A deadline reminder 2 weeks before, or set per kind (later, if 4 weeks is wrong).

## What it means
Details get optional fields for facts, replacements and the deadline reminder; the schema stays 1. Dom Sorter, the iPhone app and the Mac app change together. Going back means removing the home pages and the extra question; letters keep their fields, and Dom's deadline reminders stay in the Dom list until ticked or removed.
