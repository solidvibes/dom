# Scan and share

**Status:** Built.

> Get paper and files into Dom in seconds, without the photo gallery.

## Intent
The backlog of old mail needs to go fast; nothing should end up in Photos. Plan: `docs/plans/2026-10-31-app.md` (Phase 4).

## How it works
- **+** (round ink button beside the tab bar, iPhone): opens a small sheet, "Add to Inbox", with **Scan** and **Browse** side by side (stacked at large text sizes) and "Or share a PDF to Dom from any app." The choice opens once the sheet is gone. VoiceOver also offers Scan and Browse Files as actions on +.
- **Scan**: Apple's document scanner finds each page; a letter's pages become one PDF in Inbox, named "Scan 2026-10-31 at 21.14.08.pdf". Then "Letter 4 saved · 2 pages" on Paper with a green tick, **Next letter** (ink, scanner opens again) and **Done**, for batches. A light tap confirms each saved letter. Camera access is asked the first time; a no sends the owner to Settings.
- **Add from Files** (iPhone): + › Browse, or the folder-with-plus button in the Inbox toolbar. The Files picker takes several PDFs and photos at once; each is copied into Inbox as it is, through the same `InboxWriter` path as Share → Dom and the Mac's drop, and the originals stay where they were. Anything else, or over 100 MB, is left out with "1 file wasn't added". Dom switches to Inbox, where the new files wait under Being read.
- **Share → Dom** from any app (Dom Test shows as "Dom Test"). Kept only if the test on the iPhone shows it can write into Inbox; otherwise it is removed and the owner uses Save to Files › Dom › Inbox. PDFs are copied into Inbox as they are; one photo is copied as it is (the sorter turns it into a PDF); several photos shared together become one PDF, "Photos <date> at <time>.pdf". Anything else, or a file over 100 MB, is left out and the success screen says how many. The extension finds the Dom folder through the bookmark the app saved in its App Group.
- Emails: share an attachment, or Print › Share › Dom for the email itself. Dom doesn't read Mail.
- The sorter on the MacBook reads whatever lands in Inbox, as soon as the MacBook is open.

## Do / Don't
- Never save to Photos.
- Write only into Inbox, and never replace a file there: a taken name gets " (2)". All writes go through `InboxWriter` in DomCore.
- Never create Inbox from the iPhone; if it is missing, saving fails and says so.
