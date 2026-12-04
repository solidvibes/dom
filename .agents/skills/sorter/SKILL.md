---
name: sorter
description: Use when code changes the Sorter actor's pass or a step it runs — Sorter, CardReader, RuleUpkeep, NumberReader, ReadAgainWait, ReadAgainUpdate, DeadlineReminders, TidyUpkeep, PathUpkeep, ThumbnailUpkeep, SorterStatus, SorterBlocked, the follow-up wait.
---

# The Sorter and its steps

> What it does lives in `docs/how-it-works/sorter.md`.
> This rule covers: `Packages/DomCore/Sources/DomSorting/{Sorter,CardReader,NumberReader,RuleUpkeep,ReadAgainWait,SorterStatus,Seams}.swift` and the step structs the Sorter calls.

- A pass step is a struct given `folder`, `store` and the reader that does one job and returns an outcome. It writes through `store` and returns every `DocumentDetails` it wrote; the actor merges them into `known`. A step never calls the actor's `save(_:)`.
- Only the actor pauses, throws or catches `SorterBlocked`, waits for iCloud (`waitForICloud`), writes the heartbeat and logs. A step holds no `Logger`: it returns failures (`id` and error) and counts, and the actor logs them with `id.short`, counts and enum values only.
- Closures that read pass state are `@Sendable` and `async` (`isPaused`, `mayAskTopic`, `model`), so a step reads it at the moment it needs it; plain functions of details (`recordedURL`) are `@Sendable` only.
- Time comes from the injected `now` and `sleep`, never `Date()` or `Task.sleep` inside the actor. A test fake for `sleep` suspends until the test wakes it and ends on cancel; one that returns at once makes follow-up passes loop.
- `NumberReader` is a pass step: it runs after `ask` on a first read and on Read again, and `linkWaiting` runs every pass before `ruleUpkeep`. Account numbers are personal data like the letter's text: never logged, never in `sorter.json` or `tidy.json`; the log says only the outcome (`known`, `asking`, `none`) with `id.short`.
- The model gives no labels. `ReadResult.labels` is the company's label until `NumberReader` or `CardReader` writes the fixed ones (`NumberPlacement.labels`).
- `sorter.json` holds states, counts and IDs only. Every new field goes through `SorterHeartbeat.beat`, so it is written only on change; a beat outside a pass (pause, paused launch) only when `ReaderRole.verdict` is `.thisMac`.
