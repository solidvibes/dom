# Screens

The screens, moving from Warm Studio to the new look (`direction.md`, `system.md`) round by round: every screen has the new colours; layouts and type move one screen at a time, in the order of `direction.md`, Next rounds. Mockups: the "Dom Screens" page made with the plan `docs/plans/2026-11-29-app-redesign.md`. All letters shown are made up.

Folder paths, labels and filing behave as `docs/plans/2026-11-29-subfolders-and-labels.md` says; this file only says where they sit and how they look.

## The map

```mermaid
flowchart LR
  First["First open: Welcome, Built on, Your folder, (Mac: Send files to Dom, How should Dom read), Due dates, Birthdays"] --> Inbox
  subgraph Tabs["iPhone tab bar · Mac sidebar"]
    Inbox
    Upcoming
    Folders
    Search
  end
  Add(("+")) --> AddSheet["Add to Inbox: Scan · Browse"]
  AddSheet --> Camera["Apple's scanner"] --> Saved["Letter saved"] --> Inbox
  AddSheet --> Files["Files picker"] --> Inbox
  Inbox --> Doc["Document"]
  Upcoming --> Doc
  Upcoming --> Flight["Flight"]
  Upcoming --> ADay["A day (from Week or Month)"]
  Upcoming --> ShowIn["Show in Upcoming"]
  Folders --> Folder["A folder"] --> Folder
  Folder --> Home["Folder home (top on iPhone, right side on Mac)"] --> Doc
  Folder --> Doc
  Folders --> Label["A label"] --> Doc
  Folders --> PutAway["To put away"] --> Doc
  Folders --> EditF["Edit Folders"]
  Search --> Doc
  Search --> Label
  Doc --> PDF["Open PDF (a read-only copy)"]
  Doc --> Picker["Folder picker"]
  Doc --> Label
```

Four places in the main navigation (Inbox, Upcoming, Folders, Search) plus +. Back always works (system back, swipe, ⌘[ on the Mac).

## Everywhere

- Paper behind every screen; content in flat Surface cards or Surface groups; 20 pt side margin on iPhone.
- Screen titles are the system navigation titles. One sentence under the title on Inbox only.
- Letter cards carry a first-page thumbnail. The iPhone never downloads a PDF to show it: the thumbnail is a small picture Dom Sorter writes (see `docs/how-it-works/dom-folder.md`).
- Light and dark follow the system. The TEST badge stays on Dom Test's main screens.

## Inbox

**Purpose:** see what came in and file it.

- **Where things sit (iPhone):** title "Inbox"; a rule idea card on top while Dom has one (Surface card, headline question, muted reason, Always ink and No thanks secondary side by side; several: "Dom has 3 rule ideas" with Review and Later); the sentence ("Good evening. 2 letters are ready to file, 1 needs a look."); under it the reader line while the Mac reads or letters wait for it (symbol and one line of words, muted while reading, ink when stuck, no buttons, no animation under Reduce Motion; words in `how-it-works/inbox-and-filing.md`); sections Ready to file, Needs a look, Being read, each a header with its count and letter cards; **File all as suggested** (ink button) under the Ready section, within thumb reach once scrolled; tab bar and Scan at the bottom.
- **Card (ready):** thumbnail · sender · "Car insurance · 3 Dec" · folder chip `→ Car` (or `→ Work › Norvik GmbH`, or `New · …` for a new topic or employer; `→ Car › Insurance · your rule` while one of your rules made the suggestion, read out "Suggested folder: Car, Insurance. From your rule."), payment chip (`creditcard` "To pay", or `checkmark.circle` "Paid" in muted words; none, no chip) and to-do chip (blue dot + "Pay €1,490.64 by 1 Jan 2027"); "Nothing to do" is plain muted text, not a chip.
- **States:**
  - Full: as above.
  - Empty: full screen "All sorted." with "Nothing new. Tap + to scan a letter or add PDFs and photos." (Mac: "Nothing new. Drop PDFs or photos here to add them.") No sentence, no sections. Before the first letter: "Ready for your first letter." with "Tap + to scan paper or browse Files, or share a PDF to Dom from any app." (Mac: "Drag PDFs or photos here, even a whole folder of them.").
  - Being read only: sentence "Nothing to file yet. 1 letter is being read."; card with placeholder page and "Reading on the Mac…" (or "Waiting for the Mac" with `moon.zzz`).
  - Being read with a first guess: the folder chip under the status ("→ Apartment › Insurance", or "→ Bank & Tax · your rule"); on the iPhone, under the card's words, a secondary capsule **File in Insurance** (44 pt; none for a new folder); after the tap, a muted line "Filing in Apartment › Insurance once your Mac names it" in its place, the chip staying.
  - Being read with a bill or a deadline: after the folder chip a plain chip "€84.20 · pay by 17 Dec", or "Object by 4 Jan" with the to-do dot; on the iPhone a secondary capsule **Payment details** next to File, opening a medium sheet "Payment details" (Done; the Payment rows with copy buttons, the GiroCode on white when the letter labels a recipient, a muted line under them).
  - Needs a look: card with `exclamationmark.circle` and the reason ("Dom couldn't read this one").
  - Loading (first open): system progress in the middle, no skeleton.
  - Error: "Can't open your folder" / "Check that iCloud Drive is on, then pull down to try again." with **Choose Folder Again**.
- **Sentence rules:** greeting by local time (Good morning 5–12, Good afternoon 12–18, Good evening otherwise), then counts: "2 letters are ready to file." / "1 letter is ready to file." / "…, 1 needs a look." / "Nothing to file yet. 1 letter is being read." Empty Inbox shows "All sorted." instead.
- **After File all:** cards leave with the system list animation, success haptic, the Undo toast for 8 seconds; if Inbox is now empty, "All sorted." fades in.
- **Make this a rule…** (Filing, under the Folder row, when the picked folder isn't Dom's pick): muted subheadline "Dom suggested Car › Insurance." (Inbox) or "Moved here from Work." (filed or moved by hand this session), then an ink row `plus.circle` "Make this a rule…" (44 pt, identifier `rule-hint`) opening the rule sheet prefilled from the letter. None when a rule already leads there. A file-as-is letter shows muted "Named by your rule, not read by the AI." under the Folder row.

## Document

**Purpose:** see what a letter is and what to do, fix what Dom got wrong, file it.

- **iPhone, top to bottom:** toolbar (Back, **Open PDF**, **Edit**); summary card; labels row; the pages (big: full width, A4 shape, swipe between pages, "Page 1 of 2" under them); Details list (From, Type, Subject, Date, Amount: the grouped list the owner liked, now on Surface); Filing (Folder control, a muted "Suggested by your rule: From HKV" line while a rule made the suggestion, Paper copy, File name); **File in Car** (ink, full width) while in Inbox.
- **Number question** (Inbox, while open; identifier `number-question`): a Surface row group right under the summary card, in the same column on a wide screen. Headline "New policy 40-112-993" (customer, member, contract or contribution number by kind), muted "What is it?", then up to 3 radio rows, each at least 44 pt: a circle (Dom blue `largecircle.fill.circle` when selected, muted `circle` otherwise; blue only for selection), the section's heading in ink over the card's name, muted; the guess comes first and selected. Then "Something else…" with a chevron (sheet "Which is it?": sections grouped by top folder, then **None of these** with the footer "Dom won't ask about this number again."), and a muted footnote "Dom remembers your answer for every letter with this number." A tap saves at once with a selection haptic and the Undo toast. VoiceOver reads each row as "Home contents insurance, Flat Lindenstraße" with value Selected. The Inbox row carries a neutral chip "New number".
- **Explain this letter** (only while Settings › Explain letters is on; identifier `explain-letter`): a Surface row group right under the summary card with one ink button `sparkles` "Explain this letter" ("Show explanation" after an answer this session) and a muted line under it: "Add your Claude key in Settings to use this.", "Dom hasn't read this letter's text yet." (button off), "Getting the text from iCloud…" (button off) or "Explained earlier today. Open it again." The sheet ("Explain this letter", Paper, buttons pinned at the bottom, full width): no key: "Add your Claude key" and three numbered steps, Open Settings (ink) and Not now; preview: "Send to Claude (Anthropic)?", sender · type muted, "1 page of text · 9 details hidden", the cleaned text on a Surface card with each hidden detail as an ink chip `[IBAN 1]`, muted "Not sent: the scan, and the 9 details above (2 names, 1 address, 1 IBAN).", Send and explain (ink) and Cancel; sending: a spinner and "Claude is reading…", Cancel; answer: "What this letter says", the answer as plain selectable text (nothing tappable), muted "Explained by Claude from the cleaned text, 5 Dec 2026.", Done (ink) with a success haptic; too long or an error: `exclamationmark.circle` in Error and the words in ink, with Try Again, Open Settings or Close.
- **Known number** (Filing, first row, identifier `known-number`): "Policy 40-112-993" over muted "Home contents insurance · Flat Lindenstraße", chevron; opens the card at that section.
- **Summary card:** status ("Ready to file", "Needs a look", "Filed in Work › Norvik GmbH"); sender big; "Car insurance · Renewal" muted; "Letter of 3 Dec 2026"; large chips Amount €1,490.64 and Due 1 Jan 2027; divider; to-do "Pay the car insurance" with switch rows "Reminder in Dom list" and "Show on calendar".
- **States:**
  - Ready (HKV): as above; File button "File in Car".
  - Nothing to do (Norvik, in Inbox): `checkmark.circle` "Nothing to do", hint "Add a to-do with Edit to get a reminder."; no switches unless there is a due date.
  - Filed (Norvik): status "Filed in Work › Norvik GmbH", folder read-only, no File button.
  - Past due date: grey chip `clock` "Was due 15 Nov 2026"; with a to-do and no reminder (and the reminder not turned off): "This date has passed, so Dom made no reminder. You can still turn one on." The switch stays usable.
  - Needs a look: reason at the top of the card and "Check the details and fix them with Edit."
  - New topic suggested: the Folder control shows `New · Car › Parking`; button "File in new topic “Parking”", and under the Folder control a muted line "“Parking” joins the topics for Car, so Dom can use it next time." A new employer: button "File in new employer “Acme GmbH”". A listed topic not made yet (Work › Norvik GmbH › Payroll): plain `Work › Norvik GmbH › Payroll`, button "File in Payroll".
  - Payment: under the Amount and Due chips, a Payment menu button (`creditcard` / `checkmark.circle` in a Paper capsule, 44 pt high) showing To pay, Paid or No payment; the menu lists the three with a check on the current one.
  - Editing: the card and labels row give way to the fields (From, Type, Subject, Date, Amount, To do, Due date); the pages stay visible above the fields (smaller), so you can read while you fix; Filing stays with the live file name; toolbar Cancel / Done (⌘↩ on the Mac).
  - Getting from iCloud: pages area shows "Getting the letter from iCloud…"; Open PDF is disabled until it is here.
  - Card line (`docs/how-it-works/folder-home.md`): a Surface row after Details, "Filled VW Golf › Insurance" with a chevron, opening the card at that section. A letter that asks a question shows it there instead (see Folder home, To check). A letter that filled no card: nothing.
- **Open PDF:** opens a read-only copy, never the original: Quick Look full screen on the iPhone (no Markup), the Mac's PDF app on the Mac (Preview shows it as locked). Mac help text: "Opens a copy, so the original stays as it is."

## Upcoming

**Purpose:** what's coming up from the calendars, lists and birthdays you chose, as a list or a calendar.

- **Where things sit:** title "Upcoming", toolbar button **Show in Upcoming**; under the title the switch **List · Day · Week · Month** (segmented; "View: Month" menu at accessibility text sizes; remembered on each device).
- **List:** sections Today, This week, Later, No date, each a Surface group of rows. A row: time or day, title, a muted `calendar` symbol and the calendar's name (no colour). Dom to-dos have a blue dot and "Open letter".
- **Period header** (Day, Week, Month): title on the left ("Tuesday 15 December", "23–29 November", "December 2026"; the year when it isn't this one), ‹ **Today** › on the right (secondary capsule, 44 pt arrows); under the title at large text sizes.
- **Day:** the day's rows in one Surface group, without the weekday; on today an **Overdue** group first.
- **Week:** the seven days in a strip on Paper ("Mon" over the number, marks under it, a hairline under the strip, no card), then the week's things grouped by day ("Tuesday 15 December  2"), days without anything left out.
- **Month:** Apple's iPhone month: weekday letters, then the grid edge to edge with a hairline between weeks (no card, no vertical lines); days of the months around it muted, without marks.
- **Day cell:** number in tabular digits (stops growing at xxxLarge; Large Content Viewer), up to three 6 pt marks: Dom blue dot (Dom to-do), Muted dot (events and other reminders; no calendar colours), ink ring (birthday). Today: ink circle, on-primary number. Selected (Mac): Surface cell, semibold number, no blue. Only other months' days have a muted number. Pressed: Line fill with every text in ink.
- **Moving:** ‹ › or a sideways swipe on the Week strip or Month grid (not on Day's list); the new period pushes in from its side, a crossfade under Reduce Motion; a light selection tap; VoiceOver hears the new title.
- **Tapping a day** (iPhone) pushes that Day with Back; Back returns to Week or Month on the day you ended on.
- **States:** full; empty (List: "Nothing coming up in the next 90 days."; Day: "Nothing on this day."; Week: "Nothing this week."; Month: days without marks); access off (a row asking for Calendar, Reminders or Contacts, ink button, above every view); loading (system progress).

## Folders

**Purpose:** find any filed letter by where it lives or by label.

- **Where things sit:** title "Folders", Edit in the toolbar; a Surface group of the top folders (`folder`, name, muted total including subfolders, chevron); **Tidy up** group (header "Tidy up" with the number of cards; hidden when there are none) with one tidy-up card each; **Labels** group (`tag`, name, count, most used first; hidden when there are none); **Paper copies** group with To put away.
- **Tidy-up card:** Surface card, radius 24, padding 20. `folder.badge.gearshape` + "Move 4 letters from Car › Kestrel to Car › Insurance" (heading); muted "They get the label “Kestrel”. Car › Kestrel stays." ("It gets" for one letter; no label sentence when the name can't be a label); a To-rule card instead says muted "They're addressed to Example Ventures. Bank & Tax › Tax stays." ("It's" for one letter) and shows in the Tidy up group and on the folder the letters leave; a number card (first in the group) has the heading "Move 3 letters to Apartment › Insurance", muted "They belong to your home contents insurance on Flat Lindenstraße. They're in Bank & Tax › Insurance now." ("It belongs" / "It's" for one letter; no "on …" for the Me card) and, beside the Move button (stacked when there is no room), a secondary **Not now** (hint "Hides this on this device until its letters change.", identifier `tidy-not-now`) that hides the card on this device; muted "Car › Insurance is made when you move." when the topic folder isn't made yet; ink full-width button "Move 4 letters". States: ready; moving (spinner in the button, every tidy-up card's button disabled); done (the card leaves, toast "Moved 4 letters to Car › Insurance" with Undo, success haptic); some stayed (`exclamationmark.circle` + ink line "Moved 3 of 4 letters. 1 stayed in Car › Kestrel because a file with the same name is already in Car › Insurance.", announced); changed meanwhile (notice "Nothing was moved"); none (hidden). Identifiers: `tidy-card`, `tidy-move`, `tidy-stayed`, `tidy-up-list`, `sidebar-tidy-up` (Mac).
- **States:** full; first time (folders with 0); no labels (Labels hidden); nothing to tidy (Tidy up hidden); error as Inbox.

## A folder

**Purpose:** the letters in one folder, newest first.

- **Where things sit:** title = last part ("Norvik GmbH"); a muted path line under it ("Work › Norvik GmbH"); an old folder's tidy-up cards; on the iPhone the folder home next (see Folder home); **What goes here** (iPhone and Mac; SectionHeader, one Surface group: each rule leading into this folder as a `DoorRow`, Dom's suggested rules for it with Add (ink) beside No thanks, "No rules. Letters land here when the AI picks it or you file them." when there are none, then ink `plus` "Add a condition" opening the rule sheet with this folder); type filter chips (from the letters inside); a top folder an addressee rule points at, with no topics ever: one row under the subfolders (ink `plus` "Use company topics", muted list of the six topics under it, 44 pt, VoiceOver "Use company topics" with the six as its value); subfolders first (one Surface group: `folder`, the full name wrapping with its rules muted under it ("From Kestrel or Has 40112993"), a muted count and a chevron per row, ending in a **New folder** row that becomes a name field and makes the folder at once; a folder 3 levels deep has none; no toolbar button); then letter cards with thumbnails grouped by year; then "Your own files" (placeholder page with `doc`, file name).
- **Card:** thumbnail · "Norvik GmbH · Payroll statement" · "30 Nov 2026" (and the amount when there is one). No chips.
- **States:** full; empty with no subfolders ("Nothing in Norvik GmbH yet" / "Letters you file here show up in this list."); empty with subfolders (no message).

## Folder home

**Purpose:** the top folder's cards: one per car, home, person or employer (`docs/how-it-works/folder-home.md`). Mockups: `.solidvibes/visuals/folder-things-plan.html`.

- **Where it sits:** Mac: the right side while no letter or card is picked, title = folder name (title role), the count muted under it ("2 cars · 1 current"). iPhone: the first section of the folder screen, under the path line, the count muted, above subfolders.
- **What's in here:** a flat Surface card, card radius, first in the folder home (iPhone: the first row; Mac: under the title), only for a folder that can have a note: "What's in here" (subheadline semibold, ink), the note in muted body text, then **Edit** (ink, semibold, 44 pt); no note: a muted **Add a note**. A Work topic adds "For Payroll in every employer" (muted footnote). One sheet edits it: a text field, "Dom reads this when it sorts letters into Car › Insurance." muted under it, "30 left" (muted, tabular digits) from 120 characters, Cancel and Save.
- **Order:** the What's in here card, the Read folder again banner (when old letters wait), To check (when any), the current cards, Coming up, Earlier (folded), **Read folder again** (secondary button; iPhone also in the toolbar ⋯ menu).
- **Card:** a flat Surface card, card radius: the short title ("VW Golf", headline ink) over the rest muted ("K-AB 1234 · 2019"; a past card adds "sold 2023"), the title a button to the card page. Then per section, after a hairline: the heading (subheadline semibold) left, its key values right ("Kestrel · €624.00", tabular digits); a Dom-blue 8 pt dot with "Cancel by 30 Nov 2036" in ink when the section has a deadline its values don't show; then the source in footnote muted: "from Kestrel insurance policy, Nov 2026" (underlined, opens the letter), "you typed this" or "not known yet". A section row opens the card page at that section. Mac: two columns, one at accessibility text sizes; iPhone: one column. Blue only for the deadline dot.
- **Read folder again banner:** a Surface card, "Car now keeps one card per car. Read folder again to fill the cards from your 14 older letters." in ink, **Read folder again** (ink) under it.
- **To check:** a Surface group, heading "To check" with its count; each question "New car: BMW 320d · B-CD 567?" (headline) over "From 3 letters" muted when several letters ask it, then **Add car** (ink, a spinner while it works) and **It's the VW Golf** (secondary; with several current cards a menu "It's one of these"; a person card "It's Me"). Success haptic when it filled a card.
- **Coming up:** a Surface group, heading "Coming up" with its count; rows: title left ("Book TÜV (VW Golf)", "Last day to cancel Kestrel insurance (VW Golf)"), date right muted with tabular digits; tap opens the card at its section.
- **Earlier:** a disclosure "Earlier" with its count, folded; past cards as above.
- **States:**
  - Full: as above.
  - Empty (no cards, nothing to check): "Nothing on cards yet" / "Dom fills a card for each car from the letters you file here." Mac: centred in the right side (`rectangle.stack`), with Read folder again under it. iPhone: a compact Surface card above the letters, only when the folder has letters. A folder whose letters fill no cards (not a built-in folder and no cards): "Letters in this folder don't fill cards." on the Mac, nothing on the iPhone.
  - Reading again: a line under the title with a small spinner, "Reading Car again: 9 letters left." (or that the reader hasn't been seen); the banner and Read folder again are off meanwhile.
  - Read folder again confirmation: "Read 14 letters again?" / "Dom on your Mac reads each letter in Car again and fills its cards, oldest first. Names, folders and to-dos stay as they are." / **Read 14 Letters Again**, Cancel.

## Card page

**Purpose:** the whole card, and changing it. Pushed on the iPhone; the right side on the Mac.

- **Where things sit:** the short title (title role) over the rest muted; then one Surface group per section in the file's order, heading = the section as written: each `Label: value` line as a row (label left, value right in ink, "not known yet" muted when empty), under it "from Kestrel insurance policy, Nov 2026 ›" (footnote muted, opens the letter) or "you typed this"; lines you wrote by hand as plain rows; the section's deadlines with the Dom-blue dot ("Last day to cancel Kestrel insurance (VW Golf): 30 Nov 2036"). Opened from a section row, it scrolls to that section (no motion under Reduce Motion). Each section header has **Edit** (ink, read out "Edit Insurance") on the right; a section with history or a letter's value ends with a **History ›** row; a value you typed that a newer letter disagrees with shows "Letter says €1,250.00 ›" (footnote, ink) opening History. Toolbar: ⋯ (Rename, Mark as sold / moved out / left / ended or Mark as current, Add section ▸ removed sections "(removed)", starter sections, More sections ▸, Remove section ▸ each section). Success haptic after each change.
- **Edit (sheet):** title = the section; one row per line (label left, field right with an example prompt "2027-12-31", "1212.00 EUR", "1 month"); a value that doesn't read shows "Write an amount like 1212.00 EUR." (text over 60 characters: "Keep it to 60 characters.") under it and Done waits; footer "What you type stays as you wrote it: letters never change it. Dom keeps the old value in History."; Cancel (asks "Discard your changes?" when something changed) / Done (⌘↩).
- **History (sheet "VW Golf · Insurance"):** "Letter says" group (value, "Kestrel insurance policy, Jan 2027 · you typed €1,212.00", **Use it**); "Now" group (each value with "from …" or "you typed this"); then each earlier entry newest first, headed by its letter ("Kestrel insurance policy, Nov 2025") or "You typed", with an ink-label capsule button **Use this value** (**Use these values** when the entry holds several; one button brings them all back). Done closes it. Use it / Use this value close it and show the Undo toast ("Used the earlier value").
- **Remove section:** confirmation "Remove Insurance from this card?" / "Its values stay with Dom. Add the section again to bring them back." / **Remove Insurance** (destructive), Cancel; then the Undo toast "Removed Insurance".
- **Rename:** alert "Rename card" with the name, **Rename**, Cancel; "The card's file gets the new name too." **Mark as sold:** a sheet with the day (today, none later) and Cancel / Done.
- **States:** card not found ("Card not found" / "It isn't in your Dom folder any more, or iCloud hasn't brought it to this device yet."); loading.

## A label

**Purpose:** every letter with one label, across folders.

- **Where things sit:** title "Payroll" with `tag`; letter cards by year, each with its folder path as a muted line ("Work › Norvik GmbH").
- **States:** full; empty ("No letters with this label").

## Search

**Purpose:** find anything by name, detail or the letter's words.

- **Where things sit:** the system search field ("Names, senders, words in a letter"), ready to type as soon as the Search tab opens; results as letter cards with thumbnails and one muted match line ("Found in the text: …", "Label: Payroll"). While typing, a "Suggestions" section sits above the results: rows with a muted icon (`square.stack` topic, `folder`, `tag` label, `building.2` sender, `person.crop.circle` Me, first), the name and a muted line ("Topic · Car, Apartment · 3 letters"); a topic or sender becomes a token in the field. With a token and no words the cards say folder and date ("Car › Insurance · 12 Nov 2026"). A Me suggestion ("ID papers", muted "Me · 1") becomes a token; its results start with the matching Me entries (title, muted fields, "Earlier" when past; a row opens the card), then the letters behind them.
- **States:** before typing with searches remembered: a "Recent" section (`clock` rows, "Topic: Insurance" for a token, **Clear** in the header, swipe to remove); before typing with none ("Search file names, details such as sender or type, and the words in each letter."); suggestions and results; a token with its results; no results (the system's "No Results for “Babel”" with its spelling hint); index still loading (system progress).

## Scan

**Purpose:** a letter into Inbox in seconds.

- **Entry:** the round ink + button beside the tab bar (iPhone) opens "Add to Inbox", a small sheet sized to its content: two Surface tiles side by side, **Scan** (`doc.viewfinder`, "Paper letters") and **Browse** (`folder`, "PDFs and photos"), radius 24, Line while pressed, stacked at large text sizes; under them "Or share a PDF to Dom from any app." (muted). Scan zooms from + into Apple's scanner; Browse opens the Files picker. Siri "Scan mail in Dom". Add from Files is also in the Inbox toolbar, beside Settings.
- **Tab bar (iPhone):** its bottom sits 21 pt above the screen's bottom edge on every iOS version, like the system bar; it is placed from the measured safe area, not by ignoring it.
- **Wide screen (iPhone Duo open or half open):** iOS's own tab bar instead of Dom's: a column of icons on the right edge, under the screen's own buttons, as Mail does there. + is its last item, always at the bottom, on every screen including a letter; it opens the same "Add to Inbox" sheet and the tab stays as it was.
- **Letter saved sheet:** Paper sheet; "Letter 1 saved", "2 pages · in Inbox" muted; **Next letter** (ink) and **Done** (secondary).
- **States:** saving ("Saving letter…" with progress); saved; failed ("This letter wasn't saved" / "Scan it again. If it keeps failing, check that iCloud Drive has space.", **Scan again**).

## First open

**Purpose:** say what Dom is, give it a folder, and allow what it needs, once.

- **Every screen:** Paper, a centred column up to 520 wide: TEST badge (Dom Test), an ink tile (72 pt, radius 26 %) with an on-primary symbol, the title (display, centred), then up to three rows (symbol, heading, one muted sentence) or one muted sentence; the buttons at the bottom within thumb reach: ink main, secondary under it. Screens slide sideways with a selection tap; a fade under Reduce Motion.
- **Welcome to Dom** (`tray.full`): Any document, one Inbox · Sorted by local intelligence (`sparkles`) · Nothing forgotten. **Continue**.
- **Built on what you already have** (`lock`): Your own iCloud · Apple's own apps · Open source and free; "Built with Solid Vibes" (link, underlined). **Continue**.
- **Where your documents live** (`folder`): one sentence, a Surface card "iCloud Drive › Documents › Dom" with the seven starter folders muted under it. **Choose Folder**, **Try with Sample Letters**. States: first time; refused (`exclamationmark.circle` in Error and the reason in ink, announced); lost ("Dom lost access to your folder. Choose it again.").
- **Send files to Dom** (Mac, `square.and.arrow.down`): one muted sentence ("From Finder, Mail, Preview or a browser."), two Surface cards, each a headline and a muted callout: "Right-click › Open With › Dom" / "Or drop files and folders on Dom in the Dock. Works now." and "Share › Dom" / "Tick Dom once in System Settings. Drag it to the top while you're there." **Open Share Settings** (ink), **Later**. Shown once.
- **How should Dom read your letters?** (Mac; new look, a grouped list on Paper): TEST badge, `SheetHeader` "DOM" over the question, a muted sentence; one `DomSection` of `OptionRow`s with plain chips ("Recommended", "Instant", "Your key"; Ollama's "Found" is `.good`; Apple's state chip when it isn't ready, dimmed when not on this Mac); a section with the Open at login switch (another Mac's or Dom Sorter's words as its footer). a secondary **Not Now** (Escape) at the end; **Continue** on the `.domActionBar`. Next, for Dom's own AI: `SheetHeader` "Getting Dom's AI", an ink progress bar with "2.7 of 6.8 GB. You can close this window; it carries on.", the muted meanwhile line, a secondary **Cancel Download**, **Continue** on the bar. For online: the key page (Settings bits) with secondary **Use Claude Instead**, **Back** and **Not Now** under its lines. The same pages as a 560 × 680 sheet over the Mac window, once per Mac, for installs from before.
- **Never miss a due date** (`calendar.badge.clock`): one sentence. **Allow Reminders and Calendar**, **Not Now**.
- **Birthdays in Upcoming** (`gift`): one sentence. **Allow Contacts**, **Not Now**.

## Mac window

**Purpose:** sorting and finding at the desk.

- **Sidebar (system, Liquid Glass):** Inbox (count), Upcoming, Search; Folders (top folders with counts, To put away, Tidy up with its count when there is something to tidy); Labels (collapsed by default; hidden when none) — owner's call at the gate; reader status at the bottom ("Reader: on · last read 21:16" with a green dot, or "Reader: off since 08:02" and "Letters wait in Inbox until Dom Sorter runs on your MacBook.").
- **List (middle):** the same screens as the iPhone, in letter cards with thumbnails; the selected card has the blue bar. Inbox shows the sentence under its title.
- **Detail, wide (detail column ≥ 720 pt, also the iPhone Duo open):** summary card on the left (up to 420 pt), the pages on the right filling the height, scrolling on their own. Details and Filing under the card. Toolbar: Open PDF (⌘O), Edit, File in Car (⌘↩).
- **Detail, narrow:** stacked as on the iPhone: card, pages (up to 560 pt high), Details, Filing.
- **Upcoming:** the middle column is always the List; the right column is always the calendar on Paper. Its period header: title left, then a segmented **Week · Month** switch, then ‹ **Today** ›; stacked under the title when narrow. Month: weekday names pinned on top, each week row as tall as its busiest day, every line shown (time muted, title ink, cut short at the end), the month scrolls; the days of the months around show their lines with muted titles; today's cell lists overdue reminders first with a muted "Overdue" in place of the time. Week: the day row and all-day strip pinned on top inside the week's scroll, the strip with every item (all-day bars, then today's overdue reminders, then the rest). The chosen day: Surface, no blue. Clicking a day scrolls the List to it. A letter or flight opens as a sheet over Upcoming with **Done** (Esc); no Back bar. States: full; quiet month (rows fill the window); busy month (scrolls); access off (rows in the List, calendar empty); loading (system progress).
- **States:** no letter selected ("No letter selected" / "Choose a letter from the list."), except in a folder, where the right side shows the folder home; all sorted (the list shows "All sorted." and the detail stays empty); dragging files over Inbox (Inbox row and list highlighted with a Dom blue outline, "Drop to add to Inbox"); editing (pages stay on the right, fields replace the card).

## Settings bits

- **Settings** (iPhone: sheet from the `gearshape` button in the Inbox toolbar, Done to close; Mac: Dom › Settings… window with Sorting · Reading · General tabs at the top, Reading and General 520 wide, Sorting 880 × 620; switches, not checkboxes): Paper, rows on Surface. iPhone: "Settings" as a large bold title that collapses on scroll, Done in the glass toolbar, Apple's inset grouped list. Mac General tab: Apple's grouped form. Topics, Upcoming, General, Getting files in and Explain letters use `DomSection` (quiet muted header in label style, weight 600, sentence case; small muted footer) and `DomRow`; Suggested and Sorting rules keep their old section headers until the rules-map plan redraws them. **Suggested** (iPhone, only while there are rule ideas): each a row with "From Kestrel" in ink, "Car · 4 letters" muted, and Add (ink) beside No thanks. **Sorting rules** (iPhone): a muted semibold folder heading ("Car › Insurance") over that folder's rules; each rule a row (`DoorRow`): what it fits in ink ("From HKV"), muted "Your rule · fits 12 letters" or "From your Lindenstr. 12 card · fits 2 letters", a line per flag (ink, `exclamationmark.circle`), a chevron; "Add a rule…" (ink semibold, `plus`); the footer lines, or the empty line. **Topics**: top folders (`folder`) with a muted count, pushing a folder's topics: first a "What's in here" row (ink, the note or "Add a note" muted under it, opening the note sheet), then, for a folder that never had topics, "No topics yet." with the same "Use company topics" row as the folder page; then the topics ("Made" / "Not made yet", the topic's note muted under its name, "Add topic…" asking for a name in an alert; Edit note…, Rename… and Remove in each topic's menu, swipe and VoiceOver actions; Rename… is one alert with the name field, **Rename** and Cancel, naming the letters that move when its folder is made; Remove asks first, naming the letters that stay, when its folder is made). **Reading** (`DomSection`s): "Which AI reads your letters" (Mac) / "Reading" (iPhone), one `OptionRow` per AI with its state `Chip` (`.good` "Ready", "Running", "Key added"; `.attention` "Needs your key", "Not running", "Turn on Apple Intelligence"; `.busy` "Downloading 40 %"; plain "Not on this Mac"), the chosen one's round mark in Dom blue, the AI that can't run here dimmed; on the Mac a plain row under Dom's own AI and Ollama with its one button (Download…, Remove…, Open Ollama, the Ollama model menu). "Mistral is chosen · no key on this iPhone" with `exclamationmark.circle` in Error and Add Key… (secondary). "Your keys": "Mistral key" with a muted "Saved" and a red Remove…. "Online AIs may read": muted "All folders, except:", folder rows (`folder`, a muted "Not in your Dom folder" under a missing one) each with Remove, the Me papers switch with a muted line under it, "Add a Folder" (ink semibold, `plus`) opening a menu of top folders. iPhone then "Your Mac": Status, Last letter, AI model, AI model answers, Mac as `DomRow`s. **Key page** (a sheet from Reading): `SheetHeader` "ONLINE READING" over "Add your Mistral key" (or "Read with Claude" when the key is here), a secure field on Surface (radius 12), an underlined "Get a key", five ink lines each with a symbol (`doc.text` what goes, `person.2` the household, `folder` the folders, `creditcard` the cost, `key` the Keychain), Cancel in the toolbar, **Save Key** (or **Read with Claude**) on the `.domActionBar`. **Getting files in** (Mac, General tab): a row "Share menu" with muted "Tick Dom under Sharing" and an **Open…** button; a row "Open With and the Dock" with muted help and "Always on" in muted. **Upcoming**: "Calendars and lists" with "3 shown" and a chevron, opening Show in Upcoming as a sheet. **Explain letters** (last; Mac: General tab): "Explain with Claude" switch; when on, a secure field "Paste your key" with Save and "Get a key", or "Claude key" with muted "Saved in Keychain" and a red "Remove key" (asks first); "Explain in" menu (English, Български); muted footer with an underlined link to Anthropic's privacy page.
- **Scheme** (Mac Settings › Sorting, under a segmented Scheme | Topics; Topics is the list above): **Things to check · 3** (headline, header trait) over a Surface box of rows (ink `exclamationmark.circle` + the flag, an overlap with a muted "Show the 3 letters" disclosure; the chosen row has a 3 pt Dom blue bar on the leading edge; at most 168 tall, scrolls), then the scheme in a scroll view both ways. Columns: **Letter** (Paper box with Line edge, "every letter" muted, a round ＋ under it), rules (Surface boxes 200 wide, radius 10: summary callout semibold ink, muted source line, an ink-outlined capsule "1 to check"; selected: 2 pt Dom blue edge; suggested: dashed muted edge with small Add / No thanks buttons), folders (Paper boxes 150 wide with Line edge, as tall as their rules and what is inside, name in ink, ＋ bottom right when it has folders inside; gone: dashed, muted name and "gone"), and so on to the third level. Muted 1.2 pt lines with arrowheads join Letter or a folder to each rule and each rule to its folder; a folder with no rule gets a plain line marked "no rule". Each level ends with a dashed "No rule fits: the AI picks" box and a dashed "4 more folders" box (opens to the folded folders and "Fold them"). Empty: Letter → "No rule fits: the AI picks" → "7 more folders", then "No rules yet" (headline) and "Click ＋ to add one, or use Make this a rule… on a letter." (muted). Flags always carry words; colour is only the selection.
- **Rule sheet** (sheet "New Rule" / "Edit Rule"; Mac 440 × 560 at least): Paper, rows on Surface. **Letters that match all ticked**: each row a tick (a square, Dom blue `checkmark.square.fill` when ticked, muted `square` when not; reads as a switch) with the row's name in ink, then its value at the trailing edge: a field (From "Sender", To "Name on the address", Type, Has "Number", Words "Words in the letter"), a found number's kind muted ("contract number", "register number"), Amount with an Over / Under menu and a field, Payment with a menu. A short text shows `exclamationmark.circle` "Use at least 2 letters or numbers." under the section. **Go to**: the Folder row; the footer line. From the scheme's ＋ the folder list shows one flat section, "Top folders" or "Folders in Car" ("No folders here yet." when empty). **Also**: Labels field ("None"), Mark as paid and No reminder switches, File as-is (only with Words or Has ticked) and its Type and Sender fields; muted footer. Then the count in ink ("Fits this letter and 4 you already have.") and each flag (overlap, folder gone, never used, never fits) (ink, `exclamationmark.circle`); an overlap opens to its letters ("Show the 3 letters", muted). Delete Rule (red) last when the rule exists. Cancel and Save (off until a condition and a folder).

- **Show in Upcoming** (sheet): Show all / Hide all, then calendars and lists by account, each with its colour dot and an ink switch; Birthdays switch. Unchanged behaviour, new look.
- **Edit Folders** (sheet): folders as rows, Rename, **Add Folder**; the rename confirmation keeps its words.
- **Folder picker** sheet (iPhone and Mac): Paper sheet, rows on Surface, a "Search folders" field, then Suggested, Recent (the last 5 folders filed into on this device, without the suggestion) and Folders. Folder rows: ▸ (44 pt, opens the folder in place, the suggestion's folders start open), `folder`, the full name (wraps), a muted letter count or "Made when you file", and a Dom blue tick when picked. A tap on a row selects it; one ink button at the bottom (iPhone; the toolbar on the Mac) takes the pick and is off until a different folder is picked: **Choose** (Folder row, rule), **File here** (Move to… from Inbox), **Move here** (filed letter). The last row of an open folder (on disk, under level 3) is `plus` "New folder in Car"; tapping it makes it a name field with the muted footer line (joins the topics / is an employer / too long) and Return picks the new path. Typing shows one flat list of full paths ("Car › Insurance"); nothing found: muted "No folder called “Garden”", no New folder. Opened for a rule (title "Go to"): no Suggested, no New folder rows. VoiceOver reads a row as its path ("Car, Insurance", then its count and Made when you file); the ▸ is "Open Car" / "Close Car".
- **Reader status** on the Mac sidebar footer (see Mac window).
