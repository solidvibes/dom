# Dom is open source under Apache 2.0, as a clean copy

**Date:** 2026-12-01
**Who decided:** mine

## Context

The owner wants to publish Dom under Solid Vibes, as Vesel was: to show what was built and how. The private repo has history with the owner's Apple team ID, a committed simulator log with home-folder paths, bundle IDs with the owner's name, and real company names (employer, insurers, own company, city) in made-up test letters and docs.

## Decision

- A new repo, `solidvibes/dom`: a cleaned copy in one fresh commit, no history. Private first; public on the owner's go.
- Apache License 2.0 (`LICENSE`); `NOTICE` holds the copyright of Stojanov Ventures UG (haftungsbeschränkt), published under its Solid Vibes brand. Contributions need the CLA (`CLA.md`), as for Vesel.
- Real names in test letters, tests and docs are swapped for made-up ones (Norvik GmbH, Kestrel, HKV, Lichtwerke, Heimschutz, Example Ventures, Köln). Test letters stay made up.
- Bundle IDs come from `DOM_BUNDLE_PREFIX` (default `app.dom`); each builder sets their own in `Config/Local.xcconfig`, next to their team ID.
- Kept: intent, decisions, how-it-works, design, plans. Dropped: the work log, parked ideas, the simulator log.

## Why

A clean copy is the only way to be sure nothing private ships: history can't be scrubbed reliably. Apache 2.0 matches Vesel: a patent grant and a clear way to carry notices.

## Alternatives

MIT (no patent grant, no `NOTICE`); AGPL-3.0 (no server, so its main rule rarely applies, and it puts people off). Publishing this repo with its history: the team ID is in it.

## What it means

Dom is built first for the owner and no longer "not a product" (2026-12-01, owner): `intent.md` no longer rules out the App Store or other people. Each builder runs their own copy with their own Apple team, iCloud and Ollama; no document leaves their devices.
