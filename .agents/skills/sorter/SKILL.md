---
name: sorter
description: Use when code changes the Sorter actor's pass or a step it runs — Sorter, CardReader, RuleUpkeep, NumberReader, RequestFiling, ReadAgainWait, ReadAgainUpdate, DeadlineReminders, TidyUpkeep, PathUpkeep, ThumbnailUpkeep, SorterStatus, SorterBlocked, the follow-up wait.
---

# The Sorter and its steps

> What it does lives in `docs/how-it-works/sorter.md`.
> This rule covers: `Packages/DomCore/Sources/DomSorting/{Sorter,CardReader,NumberReader,RequestFiling,RuleUpkeep,ReadAgainWait,SorterStatus,Seams}.swift` and the step structs the Sorter calls.

- A pass step is a struct given `folder`, `store` and the reader that does one job and returns an outcome. It writes through `store` and returns every `DocumentDetails` it wrote; the actor merges them into `known`. A step never calls the actor's `save(_:)`.
- Only the actor pauses, throws or catches `SorterBlocked`, waits for iCloud (`waitForICloud`), writes the heartbeat and logs. A step holds no `Logger`: it returns failures (`id` and error) and counts, and the actor logs them with `id.short`, counts and enum values only.
- Closures that read pass state are `@Sendable` and `async` (`isPaused`, `mayAskTopic`, `model`), so a step reads it at the moment it needs it; plain functions of details (`recordedURL`) are `@Sendable` only.
- Time comes from the injected `now` and `sleep`, never `Date()` or `Task.sleep` inside the actor. A test fake for `sleep` suspends until the test wakes it and ends on cancel; one that returns at once makes follow-up passes loop.
- `NumberReader` is a pass step: it runs after `ask` on a first read and on Read again, and `linkWaiting` runs every pass before `ruleUpkeep`. Account numbers are personal data like the letter's text: never logged, never in `sorter.json` or `tidy.json`; the log says only the outcome (`known`, `asking`, `none`) with `id.short`.
- The model gives no labels. `ReadResult.labels` is the company's label until `NumberReader` or `CardReader` writes the fixed ones (`NumberPlacement.labels`).
- The reader uses saved text on a first read (`DetailsStore.savedText`; `.downloading` leaves the letter for the next pass with `filesWaiting`; none or empty → read the PDF and `addText`; page count and OCR from `TextReading.layout`). Only a first-step number link (`FirstSort.number`) is kept, passed to `NumberReader.read(firstStep:)`; `.rule` is ignored and rules match the sender and addressee. A filing request is carried out in `finish` after the rename (`RequestFiling`, every pass for ready Inbox letters, never from Read again: `finish(fileRequest: false)`) and recorded in `fileRequestDone`; the first step and the request log only their outcome enum.
- `sorter.json` holds states, counts and IDs only. Every new field goes through `SorterHeartbeat.beat`, so it is written only on change; a beat outside a pass (pause, paused launch) only when `ReaderRole.verdict` is `.thisMac`.
- Every deterministic check on a letter's text goes through `TextFindings` (DomCore): the own text wins, Vision lines only fill gaps, runner-ups only fix a checksum-failing IBAN; `mentions` never reads runner-ups; only two valid differing IBANs set `readingsDiffer`. The scan day is `TextFindings.scanDay`. The model gets only `<id>.txt`. The reader writes `<id>.second.json` (`addSecondText`) only right after its own `addText` wrote, from the same read; a saved text never gets one.
- `scripts/guards.sh` (CI job `guards`) fails on a file move or delete outside its allowlist, a file name, text, amount or number in a log call, and `Date()` or `.now` in DomSorting outside an injected default; fix the code, or add a file to the allowlist with a reason. `GoldenLetterTests` runs the eval letters with recorded model answers (`GoldenAnswers/`); change an answer or an expectation there when the answer check changes on purpose.
