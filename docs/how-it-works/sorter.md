# Reading on the Mac

**Status:** Built (Dom on the Mac reads; Dom Sorter is kept until it is retired).

> One Mac reads every new file in Dom › Inbox, names it, and puts what you have to do into Reminders and Calendar. Dom on the Mac does it from its menu bar icon, with its window closed.

## Intent
Mail gets scanned in seconds and sorted without you. Nothing leaves your devices: the reading uses a model that runs on this Mac. Dom Sorter's plan: `docs/plans/2026-10-31-sorter.md`.

## Reading in Dom on the Mac
- **Same reading as Dom Sorter**, described below: the same steps, answers, checks, details files, reminders and events. This section says what is different in Dom. Dom's sandbox gives it only the Dom folder you picked (its bookmark) and the network only for Ollama on this Mac at 127.0.0.1 and for the built-in model's download from Hugging Face. Which model reads (Ollama or one Dom downloads): `mac-app.md`.
- **Off until you turn it on.** Settings › Reading (or "Read New Letters on This Mac" in the menu bar menu) names this Mac as the reader. Then Dom reads new letters while it runs, also with the window closed. The menu bar icon shows whenever Dom runs (state, Needs a look, model, Pause Reading, Stop Reading on This Mac, Open Dom, Settings…, Quit Dom). Closing the window keeps Dom running; opening Dom again shows it.
- **One named reader.** Each Dom install on a Mac has a random ID. `sorter.json` holds the ID and name of the reader (`readerID`, `readerName`). Another Mac, or a second copy, reads nothing and says "Your <Mac name> reads your letters. Only one Mac reads at a time." with **Read here instead**. Only that tap moves the role; the Mac that lost it stops at its next pass and says "<Mac name> reads your letters now." Nothing takes over by time. Stop Reading keeps the Mac named.
- **Dom Sorter in the way.** While Dom Sorter runs on this Mac, or its sign of life (with no reader named) is under 30 minutes old, Dom reads nothing and says "Dom Sorter is still reading. Quit it and remove it; Dom reads now."
- **Settings › Reading** (Mac): the switch with the state in words under it, one Model menu (each Ollama model that runs on this Mac and the built-in one, once downloaded), Get model, how long to wait for an answer (1, 2, 5, 10, 30 minutes or 1 hour), and a row each for Reminders and Calendar, each with its own Allow; Open at login is under Settings › General (`settings.md`). On the iPhone the section reads "Reading on your Mac" and says where to change it.
- **Open at login** is off until you turn it on; macOS may ask you to approve it in System Settings › General › Login Items. A login launch opens no window and only the menu bar icon.
- **No model, no crash.** Everything else in Dom works. With nothing to read with, Settings › Reading and the Mac's first-run setup offer Get Qwen3 4B (`mac-app.md`) and this guide to Ollama, which also shows while Ollama reads:
  | State | Dom says | Button |
  |---|---|---|
  | Looking | "Looking for Ollama…" | none |
  | Not installed | "Already use Ollama, a free app that runs AI on this Mac? Dom can read with it instead. Open Ollama and Dom finds it on its own." | Get Ollama (opens ollama.com) |
  | Installed, not running | "Ollama isn't running." | Open Ollama |
  | Running, models installed | "Choose a model." | the model picker |
  | Running, no model | "Get Mistral (4.1 GB). Ollama downloads it and keeps it on this Mac." | Get Mistral…, then a question that names the size; after a failed download "ollama pull mistral" with Copy and Try Again |
  | Ready | "Reading new letters on this Mac." (while reading is off: "Ready to read with <model>.") | the model picker |
- **Local models only.** A name ending `:cloud` or `-cloud`, or a model Ollama reports as remote, is hidden, never chosen and never sent a letter, even when it was set before.
- **First run on the Mac:** welcome, built on what you have, the Dom folder, Sort on this Mac (skippable), then Reminders and Calendar, and Contacts (`inbox-and-filing.md`, "First open"). It shows only on a fresh install.
- **Starter folders:** choosing an empty Dom folder in either app makes the seven folders (Inbox, Car, Apartment, Health, Bank & Tax, Work, Other); a folder that already has folders of its own gets only Inbox (and `.dom`) when they are missing.
- **Read again** and the Mac's "reading now" states work as below, in process; no system-wide note is needed.

## Dom Sorter (the menu bar app; kept until it is retired)
Dom Sorter is the earlier, separate way to read. It stays while Dom's reading is proven on real letters, then it goes. Where it says "Dom Sorter" below, Dom's reading does the same. Both can be installed; the one-named-reader rule keeps them from reading together.

### How it works
- Watches `~/Documents/Dom/Inbox` (iCloud Drive › Documents › Dom › Inbox on the iPhone): when Inbox changes, every 60 seconds, when the Mac wakes, and at once when Dom on this Mac asks for a read again (a system-wide note, `app.dom.sortSoon`). Each pass also picks up read-again requests that came from the iPhone by iCloud.
- Runs on macOS 15 or later, Apple chip.
- Reads PDFs and photos (jpg, png, heic, tiff). A photo becomes a PDF; the photo is kept in `Dom/.dom/originals/`.
- Waits until a file has finished downloading from iCloud and stopped changing (two checks 5 seconds apart).
- Reads the text (the PDF's own text, else Apple's text recognition in German and English; first 30 pages) and asks the local model on this Mac (Ollama) who sent it, what it is, the date, amount, due date, what to do and which folder fits. An answer that doesn't check out is asked once more.
- A due date comes only from the letter itself: a date it prints (kept only when that day and month are in its text), or a time to act it states ("within 30 days", "innerhalb von 14 Tagen"), which Dom counts from the letter's date (else the file's date) instead of letting the model do the sum. A letter that states neither gets no due date. A to-do holds no date of its own ("by December 1st" is cut off), so the date shown is always the checked one. Letters read before this change keep their date until Read again.
- The amount's currency comes from the letter, not the model: a symbol or ISO code printed by the amount ($45.00, 45,00 €, EUR 12,50, CHF) wins; with none, the one currency the letter uses; else the model's; else this Mac's region. When the letter overrules the model, a "Pay …" to-do is written again with the right currency. A card's amounts (Per year, Rent, …) take their currency the same way. "kr" and "Fr." are left to the model, since several countries use them. Amounts show in your own number format ("$45.00", "45,00 $").
- Suggests a place from the topic list (decision `2026-11-29-topic-folders.md`; up to 100 places, every top folder kept): a top folder, one of its topics (`Car › Insurance`, whoever sent it), or in Work an employer folder and one of the work topics (`Work › Norvik GmbH › Payroll`). Places come from `.dom/topics.json` (read for each letter, so a topic confirmed on the iPhone counts for the next one) plus the folders on disk; old sender folders aren't offered. The model may only pick the most specific places: a place with places under it (a bare area like `Apartment`, an employer folder like `Work › Norvik GmbH`) is left out of its choices, while `Other` and areas without topics stay. A place need not exist yet. Each area with topics also offers "+ new topic" (`Car/+ new topic`), and Work offers "+ new employer"; the model picks one only when no listed topic or employer fits, and then names the new folder. A new topic is one cleaned name in that area: never Inbox, the area's own name, the sender or the full sender (either containing the other, ignoring case); a leading area path ("Car/Parking") is dropped; a name already listed or on disk takes its spelling. A new employer is the company's name; an employer folder named like the sender is used. A "+ new" choice without a usable name files to its area. A new name next to a listed topic is ignored. The "+ new" choices never become a folder, a label or a value in the details. A new folder is made only when you file into it; Dom Sorter never makes one.
- Adds up to 3 labels for finding the letter across folders. The sender comes first (when it is at most 30 characters and 3 words), even when it is part of the folder; then the model's labels (a person or a topic), reusing a label already in use when one fits. Those never repeat a part of the folder; no label is Inbox or a top folder name.
- Sets the payment mark: To pay only when the letter asks you to pay now; Paid when an amount was already paid or received (confirmation, receipt, payout, refund); none for payslips, offers, notices, terms changes and direct debits. Checked in code: a letter in `Work › <employer> › Payroll` is always none; a to-do starting with "Pay " makes it To pay; a to-do that says there is nothing to do ("No action", "None", "Nothing to do") is dropped. To pay without a to-do gets "Pay <sender> <amount>", so it gets a reminder like any to-do.
- Renames the file in Inbox to `YYYY-MM-DD · Sender · Type · Subject.pdf` and tags it with the suggested folder (a subfolder reads `Work › Norvik GmbH`) and its labels (the tags show in Finder and in Files on the iPhone). It does not move it out of Inbox; you file it.
- Writes the details to `Dom/.dom/<id>.json` and the text to `Dom/.dom/text/<id>.txt` (see `dom-folder.md`).
- Something to do → a reminder in the "Dom" list (due that day, alert at 09:00 the day before). A due date → an all-day event in the "Dom" calendar. A due date that has already passed makes neither; it stays in the details, and you can turn either on in the app (decision `2026-11-28-no-to-dos-for-past-dates.md`). Each is made once, even after a restart. With access off, they are made once you turn it on. The list and calendar are found by name; when missing, each is made in iCloud if iCloud already holds reminder lists (or calendars), else in the account of the default list (or calendar), else in the first account that holds them. If no account takes reminders (or events), which Dom Sorter judges by an account already holding a list (or calendar), the menu says so and Dom Sorter tries again with the next letter.
- Shows under "Needs a look", keeps its name, and the next file goes on:
  - a file type it can't read, a PDF that won't open or is password-locked;
  - a file that fails twice (the model's answer doesn't check out, it takes too long, or the text can't be read);
  - a copy of a document that is already somewhere in the Dom folder (not read again; you decide).
- Each file is renamed once. If you rename it in Inbox, before or after, your name stays.
- A file in Inbox whose details exist but can't be read (a newer schema, a broken file, a required field or the steps already done that Dom doesn't understand) is left alone. Its log line names the field, never its value ("details can't be read (bad addedAt)"), and its Inbox name goes into `sorter.json`, so the apps show "Dom couldn't read this letter's details" instead of "Reading on the Mac…". An optional field Dom can't read (a date, an amount, a label list) counts as not set and stays in the file as it was, so one odd field never makes a letter unreadable. An iCloud conflict version that isn't on this Mac yet, or doesn't read as JSON, is left unresolved; the current version is read as it is. While one not on this Mac yet is newer than the current version, nothing is written to those details: Dom Sorter asks iCloud for it, leaves the letter alone (log: short ID and "waiting for iCloud"), lists its ID under `syncing` in `sorter.json` so the apps show "Waiting for iCloud to finish syncing this letter", and tries again on its next pass. Once the version is here, it is merged as usual.
- **Read again** (decision `2026-11-29-read-again-and-new-subfolders.md`): when you tap Read again on a letter in the app, its details get a request (`readAgain`). On its next pass Dom Sorter reads that letter again, wherever it is (Inbox, a folder, needs a look). Only a downloaded file is read; a placeholder starts downloading and waits, and a file missing from where its details say waits for path upkeep. After 15 minutes of either wait while Dom Sorter runs (counted again after a restart, a new request, or more than 5 minutes asleep or paused), the request is cleared with the reason (`notFound` or `notDownloaded`), each wait logged with its short ID. It uses the text already in `.dom/text/<id>.txt`, else reads the PDF again, asks the model, writes the new sender, type, subject, dates, amount, to-do, suggested folder, labels and payment mark (a mark you set yourself stays, with its to-do), notes when (`rereadAt`) and clears the request. A letter in Inbox that needed a look and was never renamed gets its first real read: it is renamed once and gets its reminder and event like any new letter (none when the due date has passed). Any other letter is never renamed or moved and gets no reminder or event added, changed or removed; you switch those on. In Inbox its folder tag follows the new suggestion; label tags follow the new labels. A picture is made only if the letter has none. No answer: the request is cleared, the details stay as they were, and the reason is kept (`readAgainFailed`: `noText` when the text can't be read, `tooSlow` when the model timed out, `noAnswer` when it answered wrongly twice) so the apps can say why and offer Try again. A new request or a read that works clears it.
- Creates the seven folders (Inbox, Car, Apartment, Health, Bank & Tax, Work, Other) only the first time; later only Inbox if it is missing. A folder you rename or remove later is not brought back.
- Runs while the MacBook is open. Letters scanned while it is closed or asleep wait in Inbox and are read when it wakes.
- Planned with the app (Phase 1), on its first pass and every 10 minutes after:
  - Keeps every document's folder and name true after you move or rename it in Finder or Files: same name in another folder first; else it compares content, only for downloaded PDFs of exactly the missing document's size. It changes only the folder, the name and "filed" in the details; it never moves, renames or deletes a file.
  - A document you moved out of Inbox before filing it in Dom counts as filed and loses its folder tag; one filed on the iPhone (which can't change tags) loses it too.
  - Keeps each read letter's label tags in line with its labels: a label removed on the iPhone loses its tag here. It removes only tags Dom added (recorded in `labelTags`); a tag you had already stays yours. Details are written only when `labelTags` changes.
  - Writes `Dom/.dom/sorter.json` (this Mac's name, when it was last seen, when it last read a letter, the letter it is reading now, the letters waiting in order — new ones in Inbox, then read-again requests, oldest first — the Inbox letters whose details it couldn't read, and the letters waiting for iCloud) at the start of each pass, when it starts and finishes a letter, whenever any of that changes, and every 10 minutes as a sign of life; never when nothing changed. The apps show "Reader: off" when it is older than 30 minutes. While paused it writes nothing.
- **Tidy-up guesses** (plan `2026-11-29-topic-folders.md`): after a pass, only when nothing waits (Inbox, read-again requests), Ollama answers and the sorter isn't paused, Dom Sorter guesses a topic for each filed letter that sits in an old folder (`Car/Kestrel`, `Work/Norvik GmbH/Misc`) whose area has topics (not Other or an area you made). One small model call per letter, with the saved text's first 2,000 characters and the sender, type and subject; the model picks one topic of that area (work topics inside an employer folder) or none, one retry on a bad answer, then no guess until the next restart. At most 20 letters per 10 minutes on its own timer; between letters it stops as soon as a new scan is asked for or it is paused. The guesses go to `.dom/tidy.json` (see `dom-folder.md`). It never moves, renames or tags a letter for this; the apps offer the move. Guesses are dropped once their letter left that folder, and a "none" is asked again when the area's topics change.
- Only one Mac sorts the real folder: this MacBook (a Mac mini can take over later). On any other Mac, don't open Dom Sorter at login.

- **Cards and deadline reminders** (decision `2026-12-01-folder-things.md`, plan `2026-12-01-folder-things.md`; cards: `dom-folder.md`, `folder-home.md`). It replaces the facts on letters: the main question no longer asks what a letter keeps track of, and Dom Sorter writes no `facts`, `factsPending` or letter deadline reminders any more. Facts already on letters stay in their details files.
  - **When:** a letter is read for cards once it is **filed** (out of Inbox, its top folder known), using its saved text; never in Inbox. On its first run the reader writes `cardsSince` into `sorter.json`: the oldest letter still in Inbox, else now. Letters brought in from then on are read once filed (oldest first, after Inbox and full Read again requests); older ones only through **Read folder again** (`readCardsAgain`, 3 per pass, oldest letter first, after the new ones). Older Dom Sorters ignore both keys.
  - **Question 1** (one short call, fixed lists): which card in the top folder (`"1 VW Golf · M-AB 1234"`, `"2 Opel Corsa · M-XY 99 (sold 2023)"`, `"new"`, `"none"`) and which section, from the headings on those cards as written (each repeatable one's instances, plus "Bank account (another)"; a folder without cards: its starter sections). `none` ends it, so a bill or a statement costs one call. A folder with no cards and no built-in name isn't asked at all.
  - **Question 2:** that section's lines as written on the card (Dom's own with their format, ones you added as text) plus the kind's identity (car: make and model, plate, VIN; home: address; person: name; employer: employer). Each value is checked by `FactRules`; one that doesn't check out is dropped. A letter whose facts you fixed in Edit isn't asked this: its facts are used where the section has the same field. An answer that doesn't check out is asked once more; a timeout or a second bad answer counts as nothing found.
  - **Filling:** the card's identity is compared as letters and digits; a match never asks. The card is read again right before each write and filled by the fill rules (`folder-home.md`); a value you typed is never written over. A person folder's first card, "Me", is made without asking. A new plate, address, person or employer saves a question on the letter (`cardQuestion`, "New car: BMW 320d · B-CD 567?") for the apps; on every pass a waiting question whose identity a card now matches (made by an answer or by hand) is filled into that card and cleared.
  - `cardsRead` marks a letter done, also when nothing was found. A full **Read again** of a filed letter reads it for cards again at once (its own earlier values are replaced); if that can't finish (Ollama away), its `readCardsAgain` keeps it for a later pass. Ollama away leaves a letter unread for cards; a letter not on this Mac yet waits, and so does every letter of a top folder while one of its cards is still only an iCloud placeholder (it starts downloading); a card waiting for iCloud is left for a later pass. A card whose companion is from a newer Dom is never written: the letter counts as read (Read folder again fills it once Dom is updated).
  - **Deadline reminders**, at the end of every pass: one per deadline field of each section of a current card (last day to cancel, next due, expires on), in the Dom list, due 4 weeks before (or today), alert at 09:00. Made once (recorded in the card's companion), moved when the deadline moves, a new one when a renewing deadline rolls a year on; ticked done (never deleted) when the deadline goes away, its section leaves the card or the card is past. Found by its recorded ID, else by `dom://card/<card id>/<section id>` in its notes. Nothing is made, moved or ticked in a top folder while its cards are still being filled: a letter there waits for Read folder again, a filed letter brought in since `cardsSince` isn't read for cards yet, or an old letter reminder is open from a letter not read for cards yet.
  - **Old letter reminders** (`dom://deadline/<letter id>`) are never made or moved any more. One is ticked done once (recorded `completed` on the letter, never deleted) only when a card reminder takes its place: its letter was read for cards and its values sit (now or in history) in a section of a current card that makes a deadline, or a card in its top folder has a deadline on the same day. It is ticked right before the cards there make theirs, and a failed tick holds them back, so two open reminders for one deadline never exist. Any other stays open and holds nothing back, so a reminder never vanishes.
  - Logs hold the letter's and card's short IDs and section keys only, never titles, labels or values.
#### Two apps: real and test
Same code, installed side by side, each with its own settings and its own Documents, Reminders and Calendar permissions. Decision: `docs/decisions/2026-11-01-prod-and-test-sorter.md`.

| | Dom Sorter | Dom Sorter Test |
|---|---|---|
| For | Your real letters | Trying a change on made-up letters |
| Dom folder (default) | `~/Documents/Dom` | `~/Documents/Dom Test` |
| Reminders list, calendar | "Dom" | "Dom Test" |
| Icon | White tile, black tray, blue arrow | The same with an orange "TEST" band |
| Menu bar | Tray symbol | Tray symbol and the word "TEST" |
| Menu and Settings | — | Start with "TEST: Dom Sorter Test" |
| Zip | `build/DomSorter.zip` | `build/DomSorterTest.zip` |

#### The menu
The menu bar icon (drawn as a plain image) is a tray (filled while reading, a warning triangle when it is stuck). The first line always says the state in words:

| Menu shows | Means |
|---|---|
| All sorted | Inbox is done |
| Reading 2 of 5… | Working |
| Waiting for Ollama. Open Ollama to continue. | Ollama isn't running; files wait untouched, it tries again on its own |
| Choose a model in Settings. | No model picked yet |
| The model … isn't installed on this Mac. | Install it in Ollama |
| This model runs on ollama.com, not on this Mac. Choose a model that runs here. | The chosen model is a cloud model; nothing is sent to it and letters wait |
| Paused | You paused it |
| Can't open the Dom folder. | The folder is missing or Dom Sorter has no access |

Then: "Needs a look (n)" (each file with its reason; choosing it shows the file in Finder), a line when Reminders or Calendar access is off with a button to open Privacy Settings, a line when no account on this Mac takes reminders or events ("No account on this Mac takes reminders, so the Dom list can't be made." and "Turn on Reminders for iCloud in System Settings."), "Open Inbox in Finder", "Pause sorting" / "Resume sorting", "Settings…", "Quit Dom Sorter".

#### Settings
| Setting | Default |
|---|---|
| Model | None: pick one of the models installed in Ollama (Refresh updates the list). Only models that run on this Mac are listed: a name ending `:cloud` or `-cloud`, or one Ollama reports as remote (`remote_host` / `remote_model` in `/api/tags`), is left out and never used, even when set before |
| Wait for an answer | 300 seconds (30 to 3600) |
| Dom folder | `~/Documents/Dom` (test app: `~/Documents/Dom Test`); Choose… to change |
| Open at login | Off |
| Access | Reminders and Calendar, on or off, each with "Open Privacy Settings…" |

Settings also shows the state line, "Pause sorting" / "Resume sorting" and "Quit Dom Sorter". Opening Dom Sorter again from Applications or Spotlight opens Settings, so it is reachable when macOS hides the menu bar icon.

Dom Sorter asks for Reminders and Calendar access when it opens, and macOS asks for Documents access the first time it reads the folder.
- After reading a letter it writes a small picture of its first page to `Dom/.dom/thumbs/<id>.jpg`; the 10-minute upkeep makes the missing ones for every letter with details already downloaded on this Mac (Inbox and needs a look included), up to 50 per pass, and removes a picture whose details file is gone (none while no details files are there at all). It only reads the PDF. A PDF that is locked or won't open gets no picture and isn't tried again until Dom Sorter restarts.

#### Sorting rules

**Status:** Built (plan `docs/plans/2026-11-29-sorting-rules.md`, Phases 1 and 4; decision `2026-11-29-sorting-rules.md`).

- The main question also asks `addressee`: who the letter is addressed to, from the address block, or none.
- Right after the answer, Dom Sorter checks your rules in `.dom/rules.json` from the top; the first that fits sets the suggestion, whatever the model picked. "From HKV" fits when "HKV" is in the sender or the full sender as whole words ("HKV Versicherungen" fits; a rule "HKV Versicherungen" doesn't fit a sender "HKV"); "To Example Ventures" fits the same way in the addressee. Case and accents don't matter. A rule whose top folder is gone is skipped.
- A rule to a topic or any folder without topics under it: that folder. A rule to an area with topics or an employer folder: the model's pick when it is inside, else one small question picks a topic there; no answer: the folder itself. A rule to Work keeps the model's pick inside Work (`Work › Norvik GmbH › Payroll`), else Work. This never makes a read fail.
- The same happens on Read again. The suggestion records which rule made it (`suggestedByRule`); labels that repeat the new folder are dropped.
- When your rules change (and once after Dom Sorter starts), Dom Sorter gives ready letters in Inbox the new suggestion and folder tag on its next pass, after reading their details again (a letter filed meanwhile is left alone), and drops `suggestedByRule` when no rule fits it any more. It never renames or moves for this, never asks the full question again, and asks a topic question only while no new scan waits. A letter already suggested by the same rule, at its folder or inside it, isn't asked again.
- `sorter.json` also says which AI model Dom Sorter uses, for Settings.
- Tidy up for To rules: while idle, before the topic guesses, Dom Sorter looks for filed letters a To rule would put elsewhere and writes the guess to `.dom/tidy.json` (`ruleGuesses`). The addressee comes from the details, else from an earlier guess; a filed letter without one gets one small question ("Who is this letter addressed to?", the start of its saved text) only when a To rule's name is in that text, and the answer stays in `tidy.json`. The first rule that fits decides; only a To rule whose folder doesn't hold the letter makes a guess, with the topic question for an area or employer folder. Asked again only when the rules or the target's topics change; dropped when the letter leaves that folder or no rule moves it any more. Same limits as the topic guesses (the model asked about 20 letters per 10 minutes in all, rule letters first; stops for a new scan or a pause). It moves nothing and writes no details.
- Logs hold short IDs and counts only, never rule names, senders or addressees.

### Do / Don't
- Never sends a document anywhere. The only connection is to Ollama on the same Mac.
- Never deletes, never overwrites. Only renames inside Inbox; reading a letter again never renames or moves it.
- Never touches reminders or events outside its own list and calendar ("Dom"; "Dom Test" for the test app).
- Logs hold only short IDs and states, never names, text or amounts; the tidy-up guesses log counts only.

### Set up Dom Sorter on this MacBook
1. System Settings › Apple Account › iCloud › iCloud Drive: Desktop & Documents Folders on. Recommended: Optimize Mac Storage off, so documents stay on the MacBook.
2. Install Ollama from ollama.com, open it, and set it to open at login. In Terminal: `ollama pull <model>` for the model you chose.
3. Once, on the MacBook, store notarisation credentials: `xcrun notarytool store-credentials dom-notary` (your Apple ID and an app-specific password). Then `scripts/export-sorter.sh` builds `build/DomSorter.zip`, signed and notarised (`scripts/export-sorter.sh test` builds `build/DomSorterTest.zip`).
4. Open `build/DomSorter.zip`, drag Dom Sorter into Applications, open it.
5. Allow access to Documents, Reminders and Calendar when asked.
6. In Dom Sorter › Settings: pick the model, turn on "Open at login". Time one letter; if it is slow, pick a smaller model or raise "Wait for an answer up to".
7. Letters are read whenever the MacBook is open; nothing to keep awake. Scans made while it sleeps wait in Inbox.

Without step 3: the zip is signed but not notarised; the first open needs System Settings › Privacy & Security › Open Anyway.
