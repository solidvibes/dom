# Changelog

Written from the reader's side: what the thing does now, not what was refactored.
One plain sentence per entry.

## Unreleased

- Dom can read with its own AI, Apple's AI, or Mistral or Claude with your own key.
- An online AI never sees the names of the folders it may not read.
- If Gemma 4 can't read on your Mac, Qwen3 4B reads until Gemma 4 has worked once.
- On Macs with more than 8 GB of memory, the AI built into Dom is now Gemma 4, and it replaces Qwen3 4B once it has read a letter.
- On the Mac, the first window opens tall enough that the welcome screens fit without scrolling.
- Dom now suggests Gemma 4 12B as the model that reads, and reads with it when installed unless you chose another.
- Folders you made yourself, like a company's Steuer folder, are places Dom may pick, and a top folder without topics keeps letters in itself instead of inventing topics named after companies.
- A paper dated over a year ago gets no to-do, To pay mark or appointment unless it prints a deadline still ahead; the iPhone's early pay and object chips follow the same rule.
- A company's folder gets "Use company topics": one tap lists Tax, Accounting, Bank, Registry & Legal, Contracts and Invoices & Receipts as its topics, on the empty Topics screen and on the folder's page when a To rule points at it.
- A new topic reuses a near match ("Invoice" for "Invoices & Receipts") and is never your company's name, a known company or a top folder's name.
- On the Mac, Settings › Sorting shows your rules as a scheme that follows your folders: ＋ adds a rule that leads one level down, a click edits one, and Things to check names overlaps, gone folders, rules that never fire and rules a folder above shuts out.
- "Make this a rule…" replaces the "Always put letters…?" message: it shows when you pick another folder, also after Move to…, and opens the rule sheet prefilled from the letter; folder pages show What goes here, the rules that lead into them.
- One rule sheet makes and changes every rule: tick what a letter must have, pick the folder, add labels, paid, no reminder or file as-is, and see how many of your letters it fits; Settings lists the rules and your cards' numbers under their folders, with what to check.
- Rules follow your folders; the order in Settings is gone: when two rules fit, the one with more conditions wins, and a To rule wins a tie with a From rule.
- A rule can file a letter as-is: Dom names it without the AI, still reminds you of a pay-by date or objection period printed on it, and when a rule sends a letter to a folder the AI only picks inside that folder.
- The folder list opens folders in place, with one button for where the letter goes and a New folder row inside each folder; folder pages show full subfolder names and a New folder row.
- On the Mac, Dom appears in right-click › Open With for PDFs and photos and takes files and folders dropped on its Dock icon, and the first run shows how to switch on Share › Dom.

## 1.1.0 — 2026-12-07

- A letter with a day and a time window, like a chimney sweep visit, becomes a timed calendar event and a reminder at 19:00 the evening before.
- A letter for someone else at your address asks "Not for you?" and makes no reminders until you answer.
- Search remembers your last searches and suggests topics, folders, labels and senders as you type; picking a topic or sender finds all its letters, and typing ID or Ausweis suggests your ID papers from Me.
- A Me page, one tap from Inbox, shows your ID papers, where you've lived, your cars, homes and insurances, filled from your letters.
- If you turn it on and add your own Claude key, "Explain this letter" shows you the letter's text with your details taken out, and only after you tap Send does Claude explain it in plain English or Bulgarian.
- Right after a scan, the iPhone shows a bill's amount, pay-by date and payment details, and an official decision's last day to object; Dom also reads PDFs two ways to catch misread IBANs.
- A bill shows its IBAN, recipient, reference and amount with copy buttons, and a GiroCode your bank app can scan.
- An official decision with an objection period gets a to-do to check it, due that period after the day you scanned it.
- Objection to-dos remind you 7 days ahead and payments 3 days ahead, instead of the day before.
- "Innerhalb eines Monats" is now read as a deadline, and long letters keep their last part, where the objection notice usually is.
- An amount the letter doesn't print is no longer shown or put in a to-do.
- Tax numbers, tax IDs, pension numbers and reference numbers are read, and the Immigration Office, Citizens' Office, Vehicle Registration Office and City Treasury are known senders.
- A letter you tap to file waits in Inbox until its reminder is saved, so no to-do is lost; a request for a card that is gone no longer files.
- Moving a letter never takes the name of a file iCloud hasn't downloaded yet, your card edits are no longer lost to a sync at the wrong moment, and filing no longer freezes the screen.
- On the iPhone, letters a known number or one of your rules can sort show where they go right after you scan them, and one tap files them once Dom on your Mac has named them.
- Account numbers on letters now decide where they go: Dom asks once per new number and remembers it on the card.
- Filing a letter for your company offers a To rule.
- Each folder can have a short note saying what's in it; Dom reads it when it sorts.
- Inbox now says at the top what your Mac is doing with your letters, and why they wait when it is stuck, and Settings says whether the AI model answers.
- A letter is no longer named with a folder's name, like "Bank & Tax", as its type.
- A letter that says "pay within 30 days" now gets a due date 30 days after the letter's date, and Dom shows no due date the letter doesn't state.
- Every letter now has Move to… under Filing, so you can put it in any folder, or a new one, in one step.
- A rule you delete in Settings stays deleted and no longer comes straight back as a suggestion.
- On the iPhone Duo's big screen the tabs and + stand in a column on the right edge, like Mail, and Search is ready to type as soon as you open it.
- On the Mac, Dom is in the Share menu of Mail, Preview, Finder, Safari and other apps: a shared PDF or photo lands in Inbox, the original stays where it was.
- Dom spots senders whose letters always land in the same folder and offers to make them a rule, on a card in Inbox and under Suggested in Settings; No thanks means it never asks again.
- A first open now says what Dom is and what it is built on, makes its folder for you in any folder you choose, and asks for Reminders, Calendar and Contacts with the reason first.
- The Scan button is now +, which offers Scan or Browse, and an empty Inbox before the first letter says how to add one.
- Try with sample letters now shows filled cards for the made-up car, home, people and employer, and the store screenshots show them too, with the Mac's sidebar and letter page in view.
- Each car, home, person and employer now has one card you can read and edit, filled from your letters, replacing Replace and Keep both.
- The website shows an iPhone Duo that unfolds as you scroll and plays through the steps, the Mac window with its own playing steps (one shows how you pick the model that reads), small pictures on the feature cards, a GitHub icon, and says the Mac needs macOS 26.
- A letter's amount takes the currency printed on it, so a $45 bill no longer shows as €45.
- The App Store page gets a short video for iPhone and Mac, recorded from the app on the made-up letters.
- On the iPhone Duo's big screen, a letter shows its page beside the card and lists sit in a centred column instead of stretching edge to edge.
- Settings on the Mac has three tabs, Sorting, Reading and General, with one Model menu and one status line instead of repeats.
- Dom talks to Ollama only at 127.0.0.1 or ::1, never through the name localhost, which a changed hosts file could point elsewhere.

## 1.0.0 — 2026-12-02

- Dom for iPhone adds PDFs and photos from the Files app to Inbox, several at once, from the Inbox toolbar or by holding Scan.
- Allowing Calendar or Reminders on the iPhone works at once, instead of saying Dom can't reach them until the app is reopened.
- The iPhone tab bar sits as low as the system's on iOS 26, where it floated a home-indicator height too high.
- Settings › Reading on the Mac asks for Reminders and Calendar in two rows, each with its own Allow, and shows Allowed right after the yes.
- The folder list for a letter makes a new subfolder inside any folder: swipe right or long-press it, then New Subfolder.
- The website's hero labels take turns without end, and How it works shows scan, named, filed and reminded one after another.
- The sample letters and store pictures show a made-up American household, with dollars and US addresses.
- Dom on the Mac reads with Ollama when you have it, else with a free model it downloads and runs itself, so nobody has to install anything else.
- Try with Sample Letters shows Dom with made-up letters before you choose your own folder, on iPhone and Mac.
- Dom on the iPhone shows the folder your rules pick for a new letter right away, before the Mac reads it.
- Dom on the Mac can be built and run without an Apple team: Mac builds sign to run on your own Mac.
- Dom for iPhone, Mac and the Share extension declare that they collect no data and track nothing, and use no encryption of their own.
- Dom on the Mac reads letters itself: Settings › Reading turns it on, picks the model and shows how to get Ollama and a model when they are missing.
- A new Mac install starts with a welcome, choosing the Dom folder and setting up reading; an empty Dom folder gets its seven starter folders from either app.
- Dom on the Mac can read new letters itself from its menu bar icon, with its window closed, while only one Mac at a time reads your letters.
- Dom Sorter uses only AI models that run on your Mac: cloud models in Ollama are hidden and never sent a letter.
- Dom has a new icon: an opened letter whose flap is a roof, with Liquid Glass on iPhone and Mac and on the website.
- Dom Sorter, a menu bar app for the Mac, reads each new file in Dom › Inbox, names and tags it, and puts its to-do and due date into Reminders and Calendar.
- Dom Sorter Test sits next to Dom Sorter with its own folder, list, calendar and an orange "TEST" icon, so trying a change never touches real letters.
- Dom for iPhone shows Inbox, what's coming up, your folders and search, files a letter in one tap, and scans paper letters straight into Inbox.
- Dom on the Mac shows the same letters in one window, says whether Dom Sorter is running, and copies files you drag onto Inbox.
- Upcoming shows only the calendars, reminder lists and birthdays you switch on, the same on iPhone and Mac.
- Show in Upcoming can switch everything on or off at once, and the iPhone's tab bar matches iOS's own glass bar in size and feel.
- Dom on the Mac copies every PDF and photo inside a folder you drag onto Inbox, so old mail goes in all at once.
- Dom Sorter makes no reminder or calendar entry for a due date that has already passed.
- Dom notices when you switch Calendar or Reminders on in System Settings without a restart, and offers Allow before it has ever asked.
- Dom Sorter's menu bar icon is drawn as a plain image, and opening Dom Sorter again shows its Settings, which now also pause and quit it.
- Siri answers "What's new in Dom" and opens the scanner on "Scan mail in Dom".
- Dom Sorter suggests a subfolder, or a new one inside a folder, and adds up to 3 labels as Finder tags for finding letters across folders.
- Dom shows the full suggested folder path in Inbox, files into subfolders or a new one you name, and lists labels under Folders, on each letter and in Search.
- Read again asks Dom Sorter to read a letter once more, and a filed letter can then move to the folder it now suggests with one tap.
- New subfolder inside a folder makes a folder there, up to 3 levels deep.
- Dom has a warmer look: paper-coloured screens, ink buttons and Scan button, and blue kept for the to-do dot and what is selected.
- Dom Sorter saves a small picture of each letter's first page, so the apps can show it on letter cards.
- Inbox greets you with a sentence about what's waiting, letters show as cards with a picture of their first page, and an empty Inbox says "All sorted."
- Folders, labels, Search and To put away show letters as the same cards, and Upcoming marks Dom's to-dos with a blue dot.
- A letter opens on a summary card with its amount, due date and to-do, then big pages you swipe through, and the pages stay in view while you edit.
- Open PDF shows a read-only copy of the letter, so Quick Look or Preview can never change the original.
- First open, Letter saved, Show in Upcoming, Edit Folders and the requests for Calendar, Reminders and Contacts have the warm look too, "All sorted." fades in, and switches give a light tap.
- On the Mac, a wide window shows the letter's card and its pages side by side, subfolders and labels open in the middle column, the selected card gets a blue bar, labels have their own sidebar section, and a Letter menu opens, edits and files the letter.
- Upcoming has a List · Day switch, remembered on each device, and Day shows one day at a time with arrows to look back or ahead.
- Upcoming has Week and Month too: a week strip and a month grid with a dot for each thing, where tapping a day opens it.
- On the Mac, Upcoming's Week and Month fill the right side with each day's things, the chosen day shows in the middle, and the arrow keys, T and ⌘1–4 move around.
- Upcoming can add, edit and delete events in your calendars: "+" or a long press on a day adds one, tapping an event shows it with Edit and Delete, and calendars, invitations and letter events Dom mustn't change stay read-only.
- Week and Month look like Apple's calendar: a plain grid of thin lines without calendar colours, the Mac's Week as an hour grid, and on the Mac a double-click or ⌘N adds an event.
- A letter whose details Dom can't read now says so in Inbox instead of showing "Reading on the Mac…" forever, and one odd field no longer makes a whole letter unreadable.
- A letter waiting to be read again says whether it is in line and how many letters are ahead, being read now, or waiting for Dom Sorter to be opened, and a read again that fails says why with Try again.
- Read again on the Mac starts Dom Sorter at once instead of at its next minute.
- Dom waits to save changes to a letter while iCloud is still bringing in a newer version of it, and says "Waiting for iCloud to finish syncing this letter".
- Dom files letters into topic folders (Car › Insurance) from a list that grows when you make a new topic, and shows whether a topic is new, joins the list, or is a new employer under Work.
- Letters carry a To pay or Paid mark, shown in Inbox and on cards, and switched from the letter screen; To pay makes sure there is a reminder and Paid turns it off.
- File all as suggested also files into topics already on the list, making the folder.
- Dom Sorter guesses which topic folder each letter in an old sender folder belongs in and keeps its guesses to itself; it moves nothing.
- Folders › Tidy up suggests moving the letters of an old sender folder into their topic folder with one tap, labels them with the old folder's name, keeps the old folder, and can be undone.
- Each folder now has a home page with what you have, read from your letters, with Coming up deadlines, reminders before contract deadlines, and Read folder again.
- A letter asks "Replaces your 2025 Kestrel car insurance?" with Replace and Keep both, shows its facts, and Edit lets you fix them.
- Dom Sorter follows your sorting rules ("letters from HKV go to Car › Insurance", "letters to Example Ventures go to Example Ventures") before its own pick, also for letters already waiting in Inbox.
- After you file a letter somewhere else, Dom asks "Always put letters from HKV in Car › Insurance?", marks suggestions made by your rules, and the folder list has search and your recent folders.
- Settings, from the gear in Inbox on the iPhone and Dom › Settings… on the Mac, shows your sorting rules to add, change, reorder and delete, each folder's topics to add to, how Dom Sorter is doing and which calendars Upcoming shows.
- Settings › Topics can rename a topic, renaming its folder with the letters inside, and remove one so Dom stops suggesting it while its folder and letters stay.
- Tidy up offers to move letters already filed elsewhere that are addressed to a name in one of your To rules, such as your company, into that rule's folder.
- Upcoming on the Mac keeps the full list in the middle and a calendar on the right, Week or Month, where every item shows on its day, overdue reminders sit on today, and a letter opens as a sheet so the calendar stays.
- Read again stops waiting after 15 minutes when Dom Sorter can't find or download the file, and says so with Try again.
- Dom Sorter makes its Reminders list in an account that takes reminders, and its menu says so when no account does.
