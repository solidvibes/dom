# Settings

**Status:** Built (plan `docs/plans/2026-11-29-sorting-rules.md`, Phases 3a and 3b; decision `2026-11-29-sorting-rules.md`).

> One place on the iPhone and the Mac to see and change how Dom sorts.

## Intent
Rules, topics and the Mac sorter were invisible. Settings shows them and lets you change them, without Finder or Files.

## How it works
- iPhone: the gear in the Inbox toolbar opens Settings as a sheet. Mac: Dom › Settings… (⌘,), its own window with three tabs, the way Apple's Mac apps do it (owner, 2026-12-02): Sorting (rules and topics), Reading (below) and General (Open at login, Upcoming).
- **Suggested** (above Sorting rules, only while there are rule ideas): each idea Dom spotted in your folders ("From Kestrel", "Car · 4 letters", most letters first) with **Add** (puts it at the bottom of your rules) and **No thanks** (never shown again, on any device). Under it: "Dom spotted these in your folders. Add puts one at the bottom of your rules." How ideas are found: `inbox-and-filing.md`.
- **Sorting rules**: your rules in order, "From HKV" over "Car › Insurance", with "Not made yet" when that folder isn't made and isn't a topic, and "Folder not found" when its top folder is gone (Dom skips that rule until you change it). Tap a rule to change its kind (From or To), name or folder; the folder list has search and Recent, but no Suggested and no New folder…. **Add a rule…** asks the same. A name needs at least 2 letters or numbers. Delete with a swipe or the right-click / long-press menu; reorder by dragging (iPhone: Edit), with Move Up / Move Down in that menu, or with the VoiceOver actions Move up / Move down. Under the list: "Dom checks these from the top. The first one that fits sets the suggestion." None yet: "No rules yet. When you file a letter somewhere else, Dom asks whether to remember it." A change on the Mac nudges the reader on that Mac to apply it to Inbox at once; a change that can't be saved says why ("iCloud is still bringing your rules from another device. Try again in a minute.").
- **Topics**: each top folder with its number of topics ("5 topics", "No topics"); Work's are "Topics for every employer". Inside: each topic, "Made" or "Not made yet" (for Work: made in at least one employer folder). **Add topic…** adds it to the list; the folder is made when you file into it. A name already there, in any case, is refused.
- **Rename** and **Remove** on each topic (long-press or right-click menu, a swipe on the iPhone, VoiceOver actions). **Rename** changes the list and, when the folder is made, the folder too (for a Work topic, its folder in every employer folder), in one alert: "Rename Insurance" with the name field, "The folder and its 12 letters move with it." when the folder is made (nothing when it isn't), and **Rename** / Cancel. Letters inside, Inbox suggestions, your rules and Recent folders follow. A name already used by another topic, or by anything in a folder that would move, is refused and nothing moves. If a folder can't be moved, the ones already moved go back: "Couldn't rename Insurance" / "Nothing was moved. …". A change of capitals only does nothing. **Remove** stops Dom suggesting it, after one question when its folder is made: "Stop suggesting Fines?" / "The folder Car › Fines stays with its 3 letters." Nothing is deleted, and Tidy up never offers to empty that folder. Adding the name again lists it again.
- **Reading on this Mac** (Mac) / **Reading on your Mac** (iPhone): on the Mac, the Reading tab: the switch with the state in words under it, one Model menu (local Ollama models and the built-in one), how long to wait for an answer, then "Dom can use" with a row each for Reminders and Calendar ("To-dos and dates go into the Dom list and calendar."): Allow while not asked, Allowed after a yes, and "Not allowed" with Open System Settings after a no, with the Ollama guide when nothing can read (`sorter.md`). Open at login is on the General tab. On the iPhone: status "Running", "Off since 08:02" (no sign of life for 30 minutes) or "Not seen yet", Last letter, AI model and Mac, read only, with "Turn reading on and choose the model there, in Settings › Reading."
- **Upcoming**: "Calendars and lists", "3 shown", opens Show in Upcoming (`upcoming.md`).
- Rules live in `.dom/rules.json` and topics in `.dom/topics.json` (`dom-folder.md`), so the iPhone, the Mac and Dom Sorter see the same.

### To rule names and the To offer
**Status:** Built (decision of 2026-12-04, "numbers decide"; offer: `inbox-and-filing.md`).
- A To rule's name may carry a legal form (UG, UG (haftungsbeschränkt), GmbH, AG, e.K., GbR): "Example Ventures UG" fits letters addressed to "Example Ventures". From rules stay exact, so "Example AG" never fits "Example Bank". The change makes Dom Sorter look at ready Inbox letters once more.
- The "Always put letters to … in …?" offer adds its rule at the top of the list, since who a letter is for outranks who sent it.
- Under Sorting rules, a line says: "Letters with a number Dom knows go where the number says; your rules sort the rest."

## Do / Don't
- Nothing in Settings deletes a folder or a letter.
- The iPhone never changes the Mac's reading settings (model, wait, login); they stay on the Mac.
