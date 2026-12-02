# Folder home

**Status:** Built.

> Open a folder and see what you have now: your car, your flat, your insurances, what they cost and the next deadline, read from your letters.

## Intent
Know what you have without reading the letters again, and never miss the last day to cancel or a check that is due. Decision: `2026-11-29-folder-home-pages.md`. Plan: `docs/plans/2026-11-29-folder-home-pages.md`.

## How it works
- **Where:** every folder and subfolder. Mac: the right side while no letter is picked in that folder (instead of "No letter selected"). iPhone: the top of the folder, above subfolders and letters. A top folder shows everything below it; a subfolder only its own letters and those below it. Inbox is never included.
- **From letters:** each letter can carry facts in its own details (`dom-folder.md`): a kind, the thing it is about, the kind's fields, up to 3 extra facts. The page is worked out from the letters each time; nothing is stored per folder. Moving a letter moves its facts.
- **Kinds:**

| Kind | Fields | Deadline |
|---|---|---|
| Insurance | insurer, covers, policy number, cost per year, start, end, notice period | last day to cancel |
| Contract | provider, what, customer number, cost per month, start, minimum term until, notice period | last day to cancel |
| Lease | landlord, address, size m², rooms, rent, extra costs, deposit, start, notice period | none |
| Vehicle | make and model, plate, VIN, first registration | none |
| Check due | what, last done, next due | next due |
| Expires | what, expires on | expires on |

  Any kind can be in any folder. Payslips, bills and statements get none.
- **Grouped by thing:** a car by its plate ("VW Golf · K-AB 1234"), a home by its address. Facts about no specific thing come first, under the folder's name. A group spans topic subfolders (the VW Golf group gathers Car › Insurance and Car › Repairs & Service). A group that sits only in a subfolder that isn't a topic (an employer, an old sender folder) says where ("Work › Norvik GmbH").
- **Tiles:** the kind and provider, up to 3 key facts, the deadline, extra facts in small text, and the letter it came from ("From Kestrel · Insurance policy, Nov 2026 · replaces 2025"). Tap a tile to open the letter. All fields show on the letter's own page.
- **Only current letters:** a letter that another letter replaces is left out, once that newer letter is out of Inbox (until you file it, the old tile stays).
- **Replacing:** when a letter has the same kind, thing and provider as an older letter, the new letter asks "Replaces your 2025 Kestrel car insurance?" with **Replace** and **Keep both**, in Inbox and after filing. The folder home lists every open question under **To check**. Replace: the new letter records which one it replaces; the old one says "Replaced by … ›" and leaves the page; it is never moved or deleted. Keep both: the question doesn't come back. Either shows Undo for 8 seconds; later, the Replaces row in Edit can be removed.
- **Deadlines:** last day to cancel = the end (or minimum term) minus the notice period (31 Dec 2027, 1 month → 30 Nov 2027). Insurances and contracts renew themselves: once that day has passed, the next one is a year later, until a newer letter replaces it, but never more than 2 years past the end written on the letter (so a long-ended contract stops reminding). A check's next due day and an expiry date don't move on.
- **Coming up:** the next deadline of each current letter, soonest first ("Book TÜV · 1 Mar 2027", "Last day to cancel Kestrel car insurance · 30 Nov 2027").
- **Reminders** (as built before cards; the reader now keeps letter reminders frozen and only ticks them done once their folder was read for cards, see `sorter.md`): Dom Sorter puts one reminder per deadline in the Dom list ("Dom Test" for the test app), due 4 weeks before (or today when that is already closer), with an alert at 09:00. None for a deadline already past, none for the older letter of an unanswered replacement question, and no new ones in a folder while it is being read again. Made once, even after a restart or after you remove it in Reminders. A changed fact moves it. A confirmed Replace (once the new letter is filed), or a deadline removed in Edit, ticks the open reminder done once: never deleted, and if you untick it, it stays unticked. They show in Upcoming as Dom to-dos with Open letter.
- **Fixing:** Edit on a letter has a Facts group: kind, thing, the fields, extra facts. Read folder again leaves facts you fixed alone.
- **Read folder again** (button on the folder home; iPhone also in the ⋯ menu): asks once ("Read 14 letters again?"), then Dom Sorter on the MacBook reads every letter in the folder and below again, oldest first, only for facts. Names, folders, labels, to-dos and existing reminders and events stay as they are; deadlines it finds get reminders as above. Dom Sorter reads 3 of these letters per pass, after new scans and single Read again requests, so new mail never waits. The page says "Reading Car again: 9 letters left." until done; open replacement questions then show under To check. Letter cards don't show this as "Read again".
- **Empty:** "Nothing to keep track of yet" / "Insurance cards, contracts and check-ups you file here show up on this page." On the iPhone as a small card above the letters, only when the folder has letters.
- **Reading:** the reader no longer asks for facts; it fills cards instead (see Planned below, `sorter.md`). Facts already on letters stay and still show here until this page shows cards. Nothing leaves the MacBook.

## Planned: one card per thing
Decision `2026-12-01-folder-things.md` (replaces facts on letters). Built so far: the card files, their sections and the fill rules in DomCore (files: see `dom-folder.md`), and the reader that fills cards from filed letters and makes their deadline reminders (`sorter.md`). The page comes next; until then its Read folder again button still asks for facts, which the reader no longer reads.
- **Cards:** a folder home shows its top folder's cards: Car one per car, Apartment one per home, Health, Bank & Tax and Other one per person ("Me" first, made without asking), Work one per employer. A folder with no cards and no built-in name gets none.
- **Starter sections:** car: Car details, Insurance, Car tax, TÜV, Service, Financing or leasing, Breakdown cover · home: Home, Lease, Electricity, Heating or gas, Internet, Phone, Home contents insurance, Broadcasting fee · person in Health: Person, Health insurance, Extra or dental insurance, Dentist check-up, Doctor check-up, Vaccination · in Bank & Tax: Person, Tax, Pension, Personal liability insurance, Legal insurance, Bank account · in Other: Person, Passport, ID card, Driving licence · employer: Job, Pension at work. One of each per card, except Bank account (one per IBAN) and Vaccination (one per vaccine). Sections are added or removed per card.
- **Filling:** an empty line is filled; a newer letter updates the value and the old one goes to history; an older letter only adds history; the same letter read again replaces its own values; letters on one day are ordered by when Dom brought them in. A value you typed is never written over; a newer letter that says otherwise shows "Letter says …" with Use it. A newer letter from another insurer or provider moves the old contract's other values to history. "Use an earlier value" brings a history entry back.
- **Which card:** plates, VINs, addresses, names and employers are compared as letters and digits, ignoring case and spaces, so "K-AB 1234" and "k ab1234" are one car. A match never asks. A new one asks once: "New car: BMW 320d · B-CD 567?" (Add / It's the VW Golf); a waiting question is applied by itself once a card matches it. A letter with no identity goes to the folder's only current card, else nowhere.
- **Deadlines:** from sections on current cards: "Last day to cancel Kestrel insurance (VW Golf)" (the end minus the notice period, rolled forward yearly, as today), "Book TÜV (VW Golf)", "Passport expires" (a "Me" card adds no name). Only Dom's own sections and labels make deadlines; ones you add by hand are plain text.
- **Migration:** letters filed before the update fill cards only after Read folder again, oldest first; their facts stay in their details files.

## Do / Don't
- Never cancel, pay or reply: a deadline only reminds.
- Never replace without your tap; never move or delete the old letter.
- No money totals or balances (Prism Finance), no page across all folders, no facts without a letter.
- Logs hold only short IDs, never facts, things, names or amounts.
