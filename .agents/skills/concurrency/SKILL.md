---
name: concurrency
description: Use when Swift code in Packages/DomCore crosses actors or tasks — Sendable, actors, async let, Task.detached, nonisolated(unsafe), Mutex, the seam protocols (TextReading, DocumentReading, ToDoWriting, ToDoSyncing, CalendarReading, BirthdayReading, LetterExplaining), EventKit or Contacts stores, static Regex constants, test fakes and test state.
---

# Concurrency in the package

> This rule covers: `Packages/DomCore` (DomCore, DomSorting and both test targets).

- The package builds in Swift 6 language mode (`swiftLanguageModes: [.v6]`) with zero warnings and no upcoming-feature flags. Never turn on `NonisolatedNonsendingByDefault`: the reader and writer calls run off the Sorter actor today, and it would run text recognition and model calls on it.
- The seam protocols (`TextReading`, `DocumentReading`, `ToDoWriting`, `ToDoSyncing`, `CalendarReading`, `BirthdayReading`, `LetterExplaining`) refine `Sendable`. A conformer is a value type, an actor, or a `final class …: Sendable` with only `let`s; mutable state goes in a `Mutex` (`CalendarSource.choices`).
- `nonisolated(unsafe)` only on a single immutable value Apple doesn't mark `Sendable` (an `EKEventStore` or `CNContactStore`, an observer token, a hand-off of EventKit objects) or a static `Regex`, each with a one-line why. Never `@unchecked Sendable` on a whole type (the one existing exception: `DownloadDelegate` in `ModelFiles.swift`, locked with an `NSLock`), and never `@preconcurrency import` (it turns errors into warnings, which break zero warnings).
- Keep the static `Regex` constants as `static let`; rebuilding one per call is far slower in row bodies.
- Test fakes and test state keep their mutable fields in one `Mutex`, changed with `withLock`; tests read and write them through computed properties. A stored closure is `@Sendable` and is called after the lock is released, so a closure that touches the fake can't deadlock. Never `@unchecked Sendable` in tests: a fake with a race would hide one in the Sorter.
- The online readers (`MistralReader`, `ClaudeReader`) take the key as a `@Sendable () -> KeyLookup` closure, read on each call, never a stored string; the Keychain stays in the app.
