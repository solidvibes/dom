---
name: opening-documents
description: Use when app code shows a document outside Dom's own pages view — Open PDF, Quick Look, previews of own files, NSWorkspace, share or export — ReadOnlyCopy, OpenPDF, OwnFileRow.
---

# Opening a document in another app or Quick Look

> What it does lives in `docs/how-it-works/inbox-and-filing.md` (Open PDF) and `docs/how-it-works/folders-and-search.md` (own files).
> This rule covers: `Packages/DomCore/Sources/DomCore/ReadOnlyCopy.swift`, `Apps/Dom/Document/OpenPDF.swift` and every caller.

- Never hand an original's URL to another app or to Quick Look (`quickLookPreview`, `QLPreviewController`, `NSWorkspace.open`, `ShareLink`). Go through `OpenPDF.open`, which makes a `ReadOnlyCopy` (mode 0444) first; a changed original changes its SHA-256 ID and orphans its details.
- Quick Look on the iPhone runs with editing disabled (`editingModeFor` → `.disabled`), so there is no Markup.
- Dom deletes only inside its own `<temp>/Dom Open` folder (`ReadOnlyCopy.clear()` at launch, and a letter's earlier copy before a new one); never anything in the Dom folder. The one other thing it deletes is its own copy of the sample letters (`Application Support/Sample Letters`, `SampleLetters.makeCopy`), replaced on each Try with Sample Letters.
- Make the copy off the main thread: the coordinated copy may wait for iCloud to download the original.
