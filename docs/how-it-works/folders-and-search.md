# Folders and search

**Status:** Built.

> Your life areas with their documents, and one search over everything.

## Intent
Find any document in seconds. Plan: `docs/plans/2026-10-31-app.md` (Phase 5).

## How it works
- Folders: each with its number of documents; Paper copies › To put away; Edit to add or rename a folder (renaming asks once).
- A folder: a subfolder shows its path in grey under the title ("Work › Norvik GmbH"); type filters (from the documents in it); letters as cards with a picture of the first page, grouped by year with a count, "Sender · Type" over the date and amount. Your own files show by name on a card with a drawn page.
- Renaming asks once and says how many documents move with the folder. Your own files open as a read-only copy (Quick Look without Markup on the iPhone, their app on the Mac), never the original.
- Search: file names, details and the documents' text (read by Dom Sorter on the MacBook), all on the device. Every word you type must be in the document; each result says where it was found. Case and accents don't matter. On the iPhone, opening the Search tab puts the cursor in the search field.
- Subfolders and labels (plan `2026-11-29-subfolders-and-labels.md`): top folders show counts that include their subfolders. A folder shows its subfolders first (with counts), then its own letters; its title is its own name. A folder with only subfolders shows no empty message.
- **Labels** (under the folders, most used first, hidden when none): each opens every letter with that label across folders, by year, each card saying its folder and date ("Work › Norvik GmbH · 30 Nov"). With none left: "No letters with this label".
- **Suggestions while typing**: up to 8 rows above the results, matched on the last word you typed (start of a word in the name): topics, folders, labels, senders, at most 3 each. A topic shows only when it has letters, with its areas and count ("Topic · Car, Apartment · 3 letters"); topics also match a few English and German words (Versicherung finds Insurance). A folder or a label opens its screen. Letter types are not suggested; they still match as words.
- **Topic and sender tokens**: picking a topic or a sender puts it in the search field as a token. A topic token finds that topic in every area (`Car/Insurance`, `Apartment/Insurance`, `Work/<employer>/Payroll`, subfolders included, never `Car/Kestrel/Insurance`); a sender token finds that sender. With no words, every letter of the token shows, newest first, each saying its folder and date ("Car › Insurance · 12 Nov 2026"); words typed after it narrow inside it. One token at a time.
- **Me in search**: what Dom knows about you (the Me page) is found by its kind words, English and German: "ID" or "Ausweis" suggests "ID papers", "Auto" Cars, "Meldebescheinigung" Where you live. Me suggestions come first, match the whole query (not just the last word), and say "Me · 2" (how many entries match). Picking one puts a Me token in the field: the matching entries show first (title, fields, "Earlier" for a past address, car or home; a row opens the card at its section), then the letters behind them, newest first. Words typed after the token narrow both. Only the group is remembered under Recent, never an entry's values.
- **Recent searches**: the last 8, on this device only (the app's own storage, never the Dom folder, never logged). Saved when you pick a token, press Search, or open a letter from the results; never per keystroke. They show under "Recent" while the field is empty; Clear empties the list, a swipe (Mac: right-click) removes one; a token that no longer matches any letter drops out. Full-text search stays word for word (synonyms only feed suggestions).
- Results are letter cards with the first page and one grey line saying where the match was.
- Subfolders show in one list with their full names (long names wrap), each with its letter count. The last row, **New folder** (the folder's toolbar button is gone), becomes a name field; Return makes the folder at once (decision `2026-11-29-read-again-and-new-subfolders.md`). Up to 3 levels: a folder 3 levels deep has no New folder row. Names are cleaned like file names, without slashes or leading dots, and can be up to 40 characters. A name already used there, in any case, says "There's already a folder called …" under the field; a longer name says "Folder names can be up to 40 characters." Top folders are still added in Edit.
- Subfolders are renamed in Files or Finder; Dom follows. A topic's folder can also be renamed in Settings › Topics (`settings.md`). Edit renames top folders; its count includes the subfolders.
- Letter cards in a folder or under a label end their muted line with the payment mark when there is one ("30 Nov 2026 · €84.20 · To pay").
- **New folder** in a folder at topic level (`Car`, `Work/Norvik GmbH`) adds the new folder to that area's topics; in Work it makes an employer.
- **Folder home** (`folder-home.md`): on the iPhone a folder opens with its home on top (its cards, To check, Coming up, Earlier, Read folder again), then subfolders and letters. A folder with letters but no cards shows a small "Nothing on cards yet" card. Card files (`.md` with `dom-card` at the top) aren't letters: they never show in the letter lists and aren't searched.
- To put away: letter cards with their folder and date.
- **Tidy up** (under the top folders, hidden when there is nothing to tidy): one card per old folder and topic Dom Sorter guessed, "Move 4 letters from Car › Kestrel to Car › Insurance", with "They get the label “Kestrel”. Car › Kestrel stays." and, when the topic folder isn't made yet, "Car › Insurance is made when you move." The old folder's own screen shows its cards at the top. **Move 4 letters** moves them (a spinner in the button meanwhile), then "Moved 4 letters to Car › Insurance" with Undo for 8 seconds. Letters that stayed (a file with the same name is already there, or the move failed) are named on the card: "Moved 3 of 4 letters. 1 stayed in Car › Kestrel because a file with the same name is already in Car › Insurance." Nothing moves without your tap, and an old-folder card has no "not this one" yet: a card you don't want stays. A topic removed in Settings is never offered as an old folder.

### Tidy up for To rules

**Status:** Built (plan `docs/plans/2026-11-29-sorting-rules.md`, Phase 4).

- Tidy up also shows filed letters a To rule would put elsewhere: "Move 2 letters from Bank & Tax › Tax to Example Ventures › Tax" with "They're addressed to Example Ventures. Bank & Tax › Tax stays." ("It's …" for one letter). No label is added. Move, Undo and "stayed" work as for the other cards; the folder the letters leave shows the card too. From rules make no cards, and a card shows only while its To rule is still the first rule that fits the letter (a From rule above it that fits wins), its top folder is there and the letter isn't already in that folder.
- At the tap, Dom checks each letter again (still filed there, file there, rule still first, guess unchanged) and moves only those, never replacing a file.
- A folder you made yourself directly inside a top folder (not Car, Apartment, Health, Bank & Tax, Work or Other) is a place Dom may pick, never an old folder, so it gets no Tidy up card.
- A letter with a rule card gets no other card, and a letter sitting where any rule puts it is never offered a move out of an old folder.

### Tidy up for numbers

**Status:** Built (decision of 2026-12-04, "numbers decide", Phase 4).

- Tidy up shows filed letters whose account number belongs to a card section placed elsewhere, first in the list: "Move 3 letters to Apartment › Insurance" with "They belong to your home contents insurance on Flat Lindenstraße. They're in Bank & Tax › Insurance now." ("It belongs …" and "It's …" for one letter; no "on …" for the Me card). One card per folder the letters are in, target and section. No label is added. **Move 3 letters** works as for the other cards (Undo, "stayed"); the folder the letters leave shows the card too.
- **Not now** hides the card on this device until its letters or target change; other devices still show it.
- A number counts as the reader counts it: labelled on the letter, or the letter's company is that section's insurer or provider. A bank statement that lists a policy number gets no card; neither does a letter whose number you said None of these to.
- At the tap, Dom checks each letter again (still filed there, file there, guess unchanged, the cards still know the same numbers, the section still puts it in that folder) and moves only those, never replacing a file.
- A letter with a number link gets no rule or old-folder card: a number outranks rules.

### Sort this folder
**Status:** Planned (decision `2026-12-19-mistral-reads-everything.md`, plan `docs/plans/2026-12-19-mistral-reads-everything.md`, P5a and P5b).
- A folder's ⋯ menu has **Sort this folder…** (iPhone and Mac). It reads on the device you tap it on: with an online AI and its key there, or a local reader there (Apple's AI; on the Mac its own AI or Ollama). When this device can't read, a Mac reader seen in the last 30 minutes reads them as Read again. Otherwise it is off: "Add your Mistral key on this iPhone, or open Dom on your Mac, to sort here."
- It asks first: "Sort Car?" / "Dom reads 24 letters again and suggests a name and a place for each. 20 go to Mistral; 4 stay on your devices. Nothing moves until you tap Apply." (**Read 24 Letters**, Cancel). Letters read again in the last 24 hours aren't read again. Subfolders count; your own files Dom didn't bring in stay as they are.
- "Reading 7 of 24 on this iPhone" (or "on this Mac", "on your Mac"), Cancel. Health, Me papers and the other folders kept off the online AI are read by this device's local reader, else not read. It stops after 2 minutes with no letter done or 15 minutes in all; letters not read again by then stay as they are ("4 letters weren't read again and stay as they are.").
- Then one list of the letters whose name or place would change: old name muted, new name, "Car › Kestrel → Car › Insurance" ("New" for a folder not made yet), each ticked. "18 letters already fit. 3 of your own files stay as they are." **Apply 6**.
- Apply, on the same device, checks each letter again, renames and moves it, never replacing a file: a letter whose new name is taken stays, and the message says so. "Sorted 6 letters" with Undo for 8 seconds puts them back.

## Do / Don't
- No deleting folders from Dom.
- Nothing searched leaves the device.
