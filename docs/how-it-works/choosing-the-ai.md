# Choosing the AI that reads

**Status:** Built (decision `2026-12-16-choose-your-ai.md`, plan `docs/plans/2026-12-16-choose-your-ai.md`): the Mac reads with the household's choice (every reader, the folder check, claims, keys, the fallback when a key is removed), the iPhone reads right after a scan or an import (claims, the Inbox words, "Read on…"), Settings › Reading on the Mac and the iPhone (every AI, the key page, the folder list), and the first-open question on the Mac and the iPhone. The choice is changed in Settings › Reading; Explain's key is Claude's key.

> You pick how Dom reads your letters: Dom's own AI on your Mac, Apple's AI, or Mistral or Claude with your own key. One choice for the whole household; the iPhone reads on its own when the AI can run there.

## Intent
Reading needed Ollama, which most people don't have, and the iPhone didn't read at all. A choice on first open makes Dom read from day one; an online AI or Apple's AI lets the iPhone read a letter right after it is scanned, with no Mac.

## How it works

### The readers
| Reader | Where it runs | Needs | What leaves |
|---|---|---|---|
| Dom's own AI | The Mac | A one-time download into Dom's own container: Gemma 4 12B, 4-bit (`mlx-community/gemma-4-12B-it-4bit`, one fixed revision, 6.8 GB). A Mac with 8 GB of memory or less gets Qwen3 4B (2.3 GB) instead | Nothing |
| Apple's AI | Mac and iPhone | Apple Intelligence on (newer iPhones and Apple-chip Macs); no download | Nothing |
| Ollama | The Mac | Ollama running on this Mac with a local model; listed in first open only when found | Nothing |
| Mistral | Mac and iPhone | The person's own Mistral key | The letter's text |
| Claude | Mac and iPhone | The person's own Claude key, the same one Explain uses | The letter's text |

- **Dom's own AI** downloads only after Continue (first open) or Download (Settings), with progress and Cancel; files finished before a cancel stay. Each file's size is checked, the big ones by SHA-256. Dom runs it with MLX, held to the reading's JSON shape, and lets go of it 10 minutes after its last answer. A Qwen3 4B already downloaded keeps reading until Gemma 4 is complete, and stays behind it until Gemma 4 has given one valid answer: if Gemma 4 fails to load or answer, that letter is read with Qwen3 4B, and Qwen3 4B reads until Dom opens again (or Gemma 4 is fetched again). Settings › Reading and the menu say so: "Gemma 4 couldn't read on this Mac, so Qwen3 4B reads. Dom tries Gemma 4 again next time it opens." Once Gemma 4 has given one valid answer, Dom removes the Qwen3 files (its own download, never a document).
- **Apple's AI reads while Dom's own AI downloads**, so nothing waits; Dom switches over by itself when the download finishes. Its readings are simpler: it gets a shorter part of the letter and fewer folder choices, to fit its smaller window.
- **Online readers** get only the letter's saved text, names kept so Dom can tell who a letter is for. Never the scan, the PDF or the second reading. Keys live only in the iCloud Keychain (readable while the device is unlocked; a locked device waits), never in a file, the Dom folder or a log. One person's key reads the letters of everyone who uses the Dom folder; the key page says so. Removing the key switches online reading off: the choice falls back to Apple's AI on that device when it has it, else Dom's own AI. A device without the key never reads online; a Mac without it reads locally.
- **Online AIs only read new letters and Read again**, each after the folder check below. Everything else that uses a model (the number step, cards, Tidy up guesses, topic suggestions) uses only a reader on the device or the Mac, and skips when there is none.

### One choice for the household
- The choice is a file in the Dom folder, `.dom/reading.json` (`dom-folder.md`): the reader, the Mac's own reader (Dom's own AI or Ollama, for when the choice is "your Mac"), the Ollama model, and the top folders online AIs may not read, and whether Me papers may go online. It syncs with the folder, so every device and every person on it sees the same choice. Keys are never in it.
- No file yet: the named Mac writes it with the reader it used before (Ollama when it read, else Dom's own AI), never over a file that is there.

### Who reads a letter
| The choice | A letter scanned or added on the iPhone | A letter added on the Mac or elsewhere |
|---|---|---|
| Mistral or Claude | The iPhone reads it right away, if it has the key | The named Mac reads it |
| Apple's AI | The iPhone reads it right away, if Apple's AI is on there | The named Mac reads it |
| Dom's own AI or Ollama | The named Mac reads it; the iPhone shows its first guess, as today | The named Mac reads it |

- A letter shared through Share → Dom on the iPhone isn't claimed (the extension doesn't read): the named Mac reads it, or the iPhone when no Mac reads.
- **Read once.** The device that starts a letter first writes a claim, `.dom/claims/<id>.json` (that device's install ID, iPhone or Mac, when), created only when none is there. The iPhone writes it before the scan lands in Inbox, and while the choice is online or Apple's AI the Mac waits 2 minutes on a new unclaimed letter, so a claim still syncing arrives first. If iCloud ever ends up with two claims, the earliest wins. The other device skips a letter with a fresh claim. An iPhone that can't read a letter after all (Apple's AI declined it) marks its claim released and leaves it for the Mac. A claim older than 30 minutes on a letter still unread lets the named Mac read it; the iPhone resumes only its own claims younger than 30 minutes on letters not yet read. If a letter is ever read twice, nothing is overwritten: it is renamed once and its details merge.
- Claim files stay, one small file per letter.
- **No Mac reading** (no reader seen in 30 minutes): the iPhone also claims unread Inbox letters it didn't add.
- **Dom Sorter still reading**: the iPhone reads nothing; Dom Sorter doesn't know about claims.
- **On the iPhone** the reading is the Mac's (with Apple's AI declining a letter or the phone not ready: the letter is left or waits, never counted as a failed try): the same steps, checks, one rename in Inbox, details, reminders and events, payment details and number step. It never writes `sorter.json`, never tags files (the Mac adds tags when it next sees the letter), and leaves card reading of filed letters, Read folder again, Tidy up guesses and rule upkeep to the Mac.
- The letter page says where it was read: "Read on this iPhone with Mistral.", "Read on your Mac with Gemma 4."

### Folders online AIs may read
- Every folder except **Health** and **Me papers** at first. The person changes the list in Settings › Reading: top folders, plus Me papers as its own switch.
- Before any text goes online, Dom decides without a model, in this order: the folder the letter is already in (Read again), the folder the rules and card numbers lead to, then word stems found anywhere in the text, compounds included: for health (arzt, klinik, krankenhaus, befund, diagnos, therap, rezept, apothek, pflege, reha, impf, labor, praxis, patient, krankenkasse…) and for identity papers (reisepass, personalausweis, aufenthalt, niederlassungserlaubnis, ausländerbehörde, visum, meldebescheinigung, geburtsurkunde, führerschein, einbürgerung…). The lists are wide on purpose: a payslip that mentions the Krankenkasse is read locally too. A letter that lands in a folder on the list, or matches a list, is read on the device (Apple's AI) or the Mac instead. With nothing local to read it, it waits for the Mac; on a Mac with nothing local it waits there ("1 letter stays off the online AI and waits for an AI on this Mac.") while the other letters are still read.
- A letter with no rule, no known folder and none of the words goes online. The key page says which folders online AIs read.
- The places an online AI may pick from leave out every folder on the list and everything inside it, so their names never go online either, not even in the prompt's fixed examples (the gate already keeps letters bound for them local).
- The health words still apply when the Health folder was renamed or removed; a folder on the list that is missing shows as missing.
- Renaming a top folder in Dom keeps it on the list.

### First open (Mac)
- "How should Dom read your letters?" after the Dom folder: **Online with Mistral** (selected, "Recommended"), **On this Mac** (Dom's own AI), **Start now, no download** (Apple's AI, "Instant"), and **Ollama** only when Dom finds it running ("Found"). Continue names this Mac the reader.
- Dom's own AI: "Getting Dom's AI", "2.7 of 6.8 GB. You can close this window; it carries on.", "Meanwhile Apple's AI reads new letters, so nothing waits. When the download finishes, Dom switches over by itself." (without Apple's AI: "New letters wait in Inbox until it's done."; after Mistral's key: "Meanwhile Mistral reads new letters. Health and Me papers wait in Inbox until it's done.") Cancel Download and Continue.
- Online: the key page from Settings › Reading ("Add your Mistral key", what leaves, the household line, the folders), with Use Claude Instead and Back; Save Key makes it the choice, then the Health and Me papers page (below).
- Continue doesn't take the reader role from another Mac or Dom Sorter (and then starts no download); that stays Read Here Instead in Settings. Not Now changes nothing.
- An install from before this change sees the same question once on each Mac, with its current reader selected.

### Settings › Reading
- **Mac**: "Which AI reads your letters" lists every AI, always, each with its state: Dom's own AI (Ready · Remove…, Download, Downloading 40 %), Apple's AI (Ready, Turn on Apple Intelligence, Not on this Mac), Ollama (Running with its model menu, Not running · Open Ollama, Not on this Mac), Mistral and Claude (Add key…, Key added). Dom blue marks the one chosen. An online AI chosen without a key on this device says "Mistral is chosen · no key on this Mac" and "Letters here are read with Gemma 4." (whichever local AI reads), with Add Key…. Under it, while an online AI is chosen: "Online AIs may read", "All folders, except:" the list, + Folder. Then the switch, the wait for an answer, and Reminders and Calendar, as before.
- **iPhone**: "Reading": Mistral, Claude, Apple's AI ("On this iPhone") and Your Mac (its reader and name, "Dom's own AI on MacBook Air"), each with its state; "The same choice on your Mac. Change it here or there." The folder list as on the Mac.
- Picking Mistral or Claude opens its key page first, also when the key is already here, so what leaves, who it reads for and which folders go online are seen before any text does. Details: `settings.md`.
- A key added in Reading or in Explain is the same key.

### Online reading reads every field
**Status:** Built (decision `2026-12-19-mistral-reads-everything.md`, plan `docs/plans/2026-12-19-mistral-reads-everything.md`, P1).
- With Mistral or Claude reading, one call per letter returns every field: sender, addressee, type, subject, letter date, a short summary, the amount to pay with VAT, pay by, pay to, IBAN, BIC, every number the letter says to quote (each with its label, at most 140 characters), direct debit, last day to object, an appointment, one short to-do (at most 6 words) and the folder. The same saved text goes out as before; only the question grows. Local readers get the same question as before.
- Dom checks the answer against the letter (`sorter.md`); a field that fails stays empty.
- Mistral reads with Mistral 5 Flash (`mistral-5-0-flash`, `docs/stack.md`). Claude reads every field too.

### Mistral first
**Status:** Built (decision `2026-12-19-mistral-reads-everything.md`, plan `docs/plans/2026-12-19-mistral-reads-everything.md`, P4a).
- **First open**, on the Mac and now also on the iPhone (after the folder), lists **Online with Mistral** first and selected: "Best results. Needs your Mistral key. Each letter's text goes to Mistral." Dom's own AI, Apple's AI and Ollama (Mac) or Apple's AI and Your Mac (iPhone) are one tap away. A device whose household already chose shows that reader selected. Continue opens the key page; nothing is chosen and nothing leaves until a key is saved. The iPhone's Apple's AI and Your Mac write the household's choice at once.
- After Save Key, one page says who reads Health and Me papers, which never go online. Mac (only when this Mac reads): "Health and Me papers stay on your Mac" / "Health and Me papers are read by Apple's AI on this Mac." (or whichever local AI is ready here), Continue; with none, "Dom's own AI reads them. One download, 6.8 GB." with Download (then "Getting Dom's AI") and Later. With Later those letters wait in Inbox ("1 letter stays off the online AI and waits for an AI on this Mac.") and Settings › Reading offers the download. iPhone: "Health and Me papers stay on your devices" / "Health and Me papers are read by Apple's AI on this iPhone." or "Health and Me papers wait for your Mac.", Continue.
- The key page adds: "Mistral keeps the text under its own terms. It isn't zero data retention yet."

## Do / Don't
- Never send the scan, the PDF or the second reading; only the saved text, only for allowed folders, only with the person's own key.
- Never read one letter on two devices.
- Never log the text, names, the key or the answer; logs say the short ID, the reader kind and the outcome.
- The iPhone never moves a letter out of Inbox on its own; it renames inside Inbox once, as the Mac does.

## Open questions
- Card reading of filed letters, Read again, Read folder again, Tidy up and number questions on a household with no Mac (later round).
- Pruning old claim files.
