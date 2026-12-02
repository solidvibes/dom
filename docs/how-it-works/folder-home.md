# Folder home

**Status:** Built.

> Open a folder and see what you have now: one card per car, home, person and employer, what they cost and the next deadline, filled from your letters.

## Intent
Know what you have without reading the letters again, and never miss the last day to cancel or a check that is due. Decision: `2026-11-29-folder-home-pages.md`. Plan: `docs/plans/2026-11-29-folder-home-pages.md`.

## How it works
One card per thing (decision `2026-12-01-folder-things.md`, which replaced facts on letters): the card files, sections and fill rules are in `dom-folder.md`, the reader that fills them and makes their reminders in `sorter.md`. Editing a card in Dom comes next; until then you edit the `.md` in any text editor.
- **Where:** every folder and subfolder. Mac: the right side while no letter or card is picked (a card picked fills the right side with its page; the middle list starts with the folder's cards). iPhone: the top of the folder, above subfolders and letters. Inbox is never included.
- **Cards:** a top folder's page shows its cards: Car one per car, Apartment one per home, Health, Bank & Tax and Other one per person ("Me" first, made without asking), Work one per employer. A header counts them ("2 cars · 1 current"). A subfolder shows the cards that sit in it or hold a value from one of its letters. A folder with no cards and no built-in name gets none.
- **A card on the page:** "VW Golf" over "K-AB 1234 · 2019", then one row per section with its key values ("Insurance · Kestrel · €624.00"), where they come from ("from Kestrel insurance policy, Nov 2026", "you typed this", "not known yet") and a Dom-blue dot line for a deadline the row doesn't show already ("Cancel by 30 Nov 2036"). A row opens the card at that section; a source opens its letter.
- **Card page:** every section and line as in the file, empty lines as "not known yet", lines you added by hand, each value's letter (tap to open it) or "you typed this", and the section's deadlines.
- **Earlier:** sold, moved-out or ended cards fold under Earlier; they get no reminders.
- **Starter sections:** car: Car details, Insurance, Car tax, TÜV, Service, Financing or leasing, Breakdown cover · home: Home, Lease, Electricity, Heating or gas, Internet, Phone, Home contents insurance, Broadcasting fee · person in Health: Person, Health insurance, Extra or dental insurance, Dentist check-up, Doctor check-up, Vaccination · in Bank & Tax: Person, Tax, Pension, Personal liability insurance, Legal insurance, Bank account · in Other: Person, Passport, ID card, Driving licence · employer: Job, Pension at work. One of each per card, except Bank account (one per IBAN) and Vaccination (one per vaccine).
- **Filling:** an empty line is filled; a newer letter updates the value and the old one goes to history; an older letter only adds history; the same letter read again replaces its own values. A value you typed is never written over. A newer letter from another insurer or provider moves the old contract's other values to history.
- **To check:** a letter about a car, home, person or employer no card has asks "New car: BMW 320d · B-CD 567?" ("From 3 letters" when several ask the same). **Add car** makes the card in the top folder and fills it from every one of those letters; **It's the VW Golf** (a menu "It's one of these" with more cards) fills that card. Answered at once on the iPhone or Mac, with a success haptic. The question shows on the folder page and on each asking letter. A question a card now matches (one you made by hand) leaves the page and the reader applies it on its next pass.
- **Coming up:** every deadline of the shown current cards, soonest first ("Book TÜV (VW Golf) · 1 Mar 2036"); a row opens the card at its section. Last day to cancel = the end (or minimum term) minus the notice period, rolled forward yearly but never more than 2 years past the end; a check's next due day and an expiry date don't move on.
- **Letter page:** "Filled VW Golf › Insurance ›" opens the card at that section (a letter whose values went to history still counts), or the letter's question while it waits. The old Facts group and the Replace question are gone; facts already on letters stay in their details files.
- **Read folder again:** when filed letters were never read for cards (filed before cards), the page says "Car now keeps one card per car. Read folder again to fill the cards from your 14 older letters.", whether or not the folder has cards yet. The button (also at the bottom of the page and, on the iPhone, in the ⋯ menu) asks once ("Read 14 letters again?"); the reader then reads every filed letter in the folder and below for cards, oldest first, 3 per pass after new scans. Letters in Inbox are never asked. The page says "Reading Car again: 9 letters left." until done. Names, folders, labels and to-dos stay as they are.
- **Reminders:** made by the reader from card sections (`sorter.md`). An old letter reminder is ticked done only once a card reminder takes its place; any other stays open, so a reminder never vanishes.
- **Empty:** "Nothing on cards yet" / "Dom fills a card for each car from the letters you file here." On the iPhone as a small card, only when the folder has letters.

## Do / Don't
- Never cancel, pay or reply: a deadline only reminds.
- Never move or delete a letter or a card; a card is made only by the reader or your tap.
- No money totals or balances (Prism Finance), no page across all folders.
- Logs hold only short IDs and section keys, never titles, names, values or amounts.
