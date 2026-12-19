# Scan and share

**Status:** Built.

> Get paper and files into Dom in seconds, without the photo gallery.

## Intent
The backlog of old mail needs to go fast; nothing should end up in Photos. Plan: `docs/plans/2026-10-31-app.md` (Phase 4).

## How it works
- **+** (round ink button beside the tab bar, iPhone): opens a small sheet, "Add to Inbox", with **Scan** and **Browse** side by side (stacked at large text sizes) and "Or share a PDF to Dom from any app." The choice opens once the sheet is gone. VoiceOver also offers Scan and Browse Files as actions on +.
- **Scan**: Apple's document scanner finds each page; a letter's pages become one PDF in Inbox, named "Scan 2026-10-31 at 21.14.08.pdf". Then "Letter 4 saved · 2 pages" on Paper with a green tick, **Next letter** (ink, scanner opens again) and **Done**, for batches. A light tap confirms each saved letter. Camera access is asked the first time; a no sends the owner to Settings.
- **Add from Files** (iPhone): + › Browse, or the folder-with-plus button in the Inbox toolbar. The Files picker takes several PDFs and photos at once; each is copied into Inbox as it is, through the same `InboxWriter` path as Share → Dom and the Mac's drop, and the originals stay where they were. Anything else, or over 100 MB, is left out with "1 file wasn't added". Dom switches to Inbox, where the new files wait under Being read.
- **Share → Dom** on the iPhone, from any app that shares a PDF or photo (Dom Test shows as "Dom Test"): a Mail, Messages or Calendar attachment, Safari showing a PDF, Files and Downloads, Photos. PDFs are copied into Inbox as they are; one photo is copied as it is (the sorter turns it into a PDF); several photos shared together become one PDF, "Photos <date> at <time>.pdf". Anything else, or a file over 100 MB, is left out and the success screen says how many. The extension finds the Dom folder through the bookmark the app saved in its App Group.
- **Share → Dom on the Mac**, from the Share menu of Mail, Preview, Finder, Safari showing a PDF, Photos and others; same rules and the same screen as on the iPhone. The extension can't open the Dom folder itself (only Dom holds its bookmark), so it leaves each file in Dom's App Group ("Shared to Dom") and Dom copies it into Inbox through `InboxWriter`, then removes its own copy. Dom is usually running in the menu bar; if not, the extension starts it hidden. While the sample letters are open, or before a folder is chosen, shared files wait. Dom can't tick itself in Share › Edit Extensions and can't read whether it is ticked, so it only shows the way (below), with no on/off status. The Mac's App Group is the team-prefixed one (`<team>.<bundle prefix>`), which needs no provisioning; the iPhone's is `group.…`.
- **Open With and the Dock icon on the Mac**, with no setup: Dom appears in right-click › Open With for PDFs and photos in Finder, Mail and others, and takes files or folders dropped on its Dock icon. It never becomes the app that opens them (Alternate rank, Viewer role: Preview stays the default). The files go into Inbox the way a drop on the window does (up to 100 MB each, a folder brings every PDF and photo inside it, originals untouched, anything else left out with "1 file wasn't added"), and Dom shows Inbox with them under Being read. While the sample letters are open or no folder is chosen, the files wait in the App Group, as Share → Dom does, with "2 files are waiting" saying until when. The menu bar icon is not a drop target (SwiftUI's menu bar item takes no drops).
- **Send files to Dom** (Mac): on a first run, after the folder, one screen with the two ways: "Right-click › Open With › Dom" (or drop on Dom in the Dock; works now) and "Share › Dom" (tick Dom once in System Settings and drag it to the top). **Open Share Settings** opens System Settings › Extensions › Sharing (the Extensions pane, then System Settings, if that doesn't open); **Later** skips. Shown once. Settings › General has "Getting files in": "Share menu" with **Open…**, and "Open With and the Dock", "Always on".
- **A web page** has no Dom in Share: Dom never downloads anything. Print › Share › Dom (iPhone) or File › Export as PDF, then share (Mac).
- Emails: share an attachment, or Print › Share › Dom on the iPhone for the email itself. Dom doesn't read Mail.
- **Drag and drop** onto the Mac window copies files into Inbox, also from inside folders; unchanged.
- The sorter on the MacBook reads whatever lands in Inbox, as soon as the MacBook is open.

### Read on the iPhone
**Status:** Built (decision of 2026-12-04, "iPhone reads first"). The Mac reads this text instead of reading the PDF again.
- Right after a scan or an import, and at every app open, the iPhone reads the whole PDF's text (first 30 pages, read the same way as on the Mac: see "Two readings" in `sorter.md`), one letter at a time, while the app is open; a letter started just before the app goes away gets time to finish. Photos are left to the Mac. A letter shared through Share → Dom is read at the next app open, not inside the extension. When the household chose an online AI or Apple's AI and this iPhone can read with it, a scan or a Files import is claimed for this iPhone before it lands in Inbox and read here right away, named once in Inbox (`choosing-the-ai.md`); a letter shared through Share → Dom isn't claimed (the extension doesn't read), so the Mac reads it, or the iPhone when no Mac reads.
- It saves the text in `.dom/text/<id>.txt`, and only when no text is there yet (or on its way from iCloud). Besides the second reading below, the iPhone writes nothing else about the letter.
- Only letters the Mac hasn't started on are read (no details yet, not the one the Mac is reading now). A PDF that can't be read (broken, locked) is tried again at the next launch. An empty text is saved too, so a letter is read once.
- Dom on the Mac never reads a PDF for this: it shows the guess from a saved text only.

### The iPhone reads more
**Status:** Built (decision of 2026-12-05, "iPhone reads more").
- Right after the text, the iPhone saves the same read's second reading in `.dom/text/<id>.second.json` (only when it made the text, only when none is there). Cut off between the two, the letter has no second reading; checks then use the text alone.
- From the saved texts it works out, with no model, a bill's labelled total and pay-by day, its payment details, and an official decision's last day to object (counted from the scan's creation day, only within 14 days). Worked out on each device (Dom on the Mac too, from saved texts), never stored. Shown on the Being read card: see `inbox-and-filing.md`.

### What Dom read, right after the scan
**Status:** Planned (decision `2026-12-19-mistral-reads-everything.md`, plan `docs/plans/2026-12-19-mistral-reads-everything.md`, P3).
- When this iPhone reads the letter itself (Mistral, Claude or Apple's AI chosen), "Letter saved · 2 pages" shows "Reading with Mistral…" and then the same block of fields as the letter page (`inbox-and-filing.md`), to check and correct before Next letter or Done. Otherwise it says "Your Mac reads it."

## Do / Don't
- Never save to Photos.
- Write only into Inbox, and never replace a file there: a taken name gets " (2)". All writes go through `InboxWriter` in DomCore.
- Never create Inbox from the iPhone; if it is missing, saving fails and says so.
