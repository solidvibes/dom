---
status: implemented
---

# Sorting rules, a company folder, a faster folder list and Settings
**Date**: 2026-11-29
**Status**: Implemented 2026-11-29
**Touches**: docs/decisions/2026-11-29-sorting-rules.md, docs/decisions/2026-11-29-topic-folders.md (amended by it), docs/how-it-works/sorter.md, docs/how-it-works/inbox-and-filing.md, docs/how-it-works/folders-and-search.md, docs/how-it-works/dom-folder.md, docs/how-it-works/mac-app.md, docs/how-it-works/upcoming.md, docs/how-it-works/settings.md (new), docs/design/screens.md, .agents/skills/dom-folder/SKILL.md

Five phases, each its own pull request, built in order: (1) rules in `DomCore` and Dom Sorter; (2) the "Always…?" question, the rule mark and the faster folder list; (3a) Settings with rules, Dom Sorter, Upcoming and adding topics; (3b) renaming and removing topics; (4) Tidy up for letters a To rule would put elsewhere, which is how the Example Ventures letters already filed get offered. Phases 2 and 3a need only Phase 1; 3b needs 3a; 4 needs 1 and 3a. Nothing moves without the owner's tap in any phase.

## TL;DR
- Rules live in `.dom/rules.json` (schema 1): an ordered list of `{id, kind: from|to, name, folder}`; whole-file writes; conflict versions and `rules N.json` copies merged by rule id.
- From matches when the rule's words are whole words in the sender or full sender; To matches the same way in a new `addressee` the model reads. One way only; case and accents ignored.
- A rule whose top folder isn't on disk is skipped; the next rule or the model decides.
- Dom Sorter applies the first matching rule after the model's answer, in `Sorter.ask`, so a first read and Read again behave the same.
- A rule to an area (or an employer folder, or Work) keeps the model's pick when it is inside; for an area with topics, otherwise one small topic question (the existing `TopicGuessRequest`); no answer → the folder itself.
- Details get `addressee` and `suggestedByRule` (the rule's id). Schema stays 1.
- Ready Inbox letters get the new rule's suggestion on Dom Sorter's next pass after the rules change; re-read right before writing.
- After filing elsewhere: a toast "Always put letters from HKV in Car › Insurance?" (Always / Just this once). After Always, Dom checks that the rule really wins for that letter and says so if another rule comes first.
- Inbox chip "· your rule" only while that rule still exists; Filing names the rule.
- Folder picker: a search field, then Suggested, Recent (last 5 folders filed into, on this device), then all folders.
- Settings on iPhone (gear in the Inbox toolbar) and Mac (Dom › Settings…, ⌘,): Sorting rules, Topics, Dom Sorter, Upcoming.
- 3b: topics can be renamed (renames the made folders, with rollback) and removed (folder and letters stay). `topics.json` gets tombstones; rename = add the new name + tombstone the old.
- Heartbeat gets the model name.
- Tidy up gets To-rule cards: "Move 2 letters from Bank & Tax › Tax to Example Ventures › Tax. They're addressed to Example Ventures." Guesses in `tidy.json` under `ruleGuesses`; Dom Sorter writes nothing else for it.
- The Example Ventures folder, its six topics and the To rule are made by the owner in the app (owner confirmed 2026-11-29).

## Context
Decision `2026-11-29-sorting-rules.md` (mine): HKV letters and letters to the owner's company kept landing in the wrong place, and fixing one taught Dom nothing; changing a folder meant scrolling; there was no place to see how Dom sorts. Today the model only gets the top folders and listed topics as places (`TopicList.places(in:)`, `ReadingRequest`), so a folder like `Car/HKV` is never offered, and the model answer has no addressee. Approved mockups: `.solidvibes/visuals/sorting-rules.html`.

## Constraints
- Rules: `AGENTS.md` (always-on); `.agents/skills/dom-folder/SKILL.md` (every phase: rules and topics files, `FolderEditor`, `Filer`, `TidyGuesses`, `TidyUpkeep`, `TidyPlan`, `Tidier`, `SuggestionTag`); `.agents/skills/opening-documents/SKILL.md` does not apply.
- Packs: none listed in `docs/stack.md`.
- Craft skills: `sv:accessibility` and `sv:writing` (Phases 2, 3a, 3b, 4: toast, chips, picker, Settings, tidy cards, every word); `sv:security-basics` (Phases 1 and 4: model output from untrusted letters; Phases 3b and 4 move files).
- Non-negotiables that carry weight: documents never leave the devices (the only model is Ollama on localhost; rules, recents and Settings are local files or this device's settings); never delete or overwrite (moves through `Filer` or coordinated moves that never replace; removing a topic deletes no folder); Dom Sorter renames only in Inbox, at most once, and never moves or makes folders (rules only change `suggestedFolder`, `suggestedByRule`, `addressee` and the suggestion tag); nothing moves without the owner's tap; English everywhere; logs hold short IDs and counts, never rule names, senders, addressees, folders, topics, text or amounts.
- Contract risk areas: **moving people's data** (3b topic rename renames folders; 4 tidy moves filed letters). **Sending data to another service**: none added. Phases 3b and 4 each end with a `review` security-lens pass on their diff before the PR.
- `rules.json`, `topics.json`, `tidy.json`, `sorter.json` and the details are a contract between Dom Sorter, the iPhone app and the Mac app. Install order: the apps on the iPhone and the Mac first, then Dom Sorter. Older apps keep unknown keys (`removed`, `ruleGuesses`, new details fields) but don't understand them.
- Tests never touch the real Dom folder or the real Reminders and Calendar.

## Approach

### Rules (`DomCore/SortingRules.swift`)
- `SortingRule { id: String (UUID), kind: .from | .to, name: String, folder: FolderPath }`, `SortingRules { rules: [SortingRule] }` with `firstMatch(sender:senderFull:addressee:folders:) -> SortingRule?`.
- Matching: both sides normalised (case and accents folded, anything not a letter or digit becomes a space, runs of spaces one). From: the rule's words appear as a run of whole words in the sender or the full sender ("HKV" matches "HKV Versicherungen"; "HKV Versicherungen" does not match "HKV"). To: the same in the addressee. One way only. A name shorter than 2 letters or digits never matches.
- A rule whose top folder isn't on disk (renamed or removed in Finder, or a failed rename update) is skipped, so filing never meets `noSuchFolder`; the next rule or the model decides. Settings shows it as "Folder not found".
- Names cleaned like labels (control characters out, at most 60 characters); a rule's folder is a `FolderPath`, never Inbox.
- "That sender's From rule": a From rule whose normalised name equals the normalised sender.
- Ruled out: matching any word in the letter (owner's decision); matching in both directions (catches too much: "Finanzamt" vs "Finanzamt Köln"); regular expressions.

### `RuleStore` (`.dom/rules.json`)
- `{"schema":1,"rules":[{"id":"…","kind":"from","name":"HKV","folder":"Car/Insurance"}]}`. Written whole and atomically through `Coordinated.replace`, keeping keys Dom doesn't know. Missing file = no rules. Broken or newer schema = no rules, never rewritten, and conflicts are not resolved for it (no write during a read). An entry that doesn't read is skipped and dropped on the next save.
- Conflict versions and `rules 2.json` copies: merged by rule id, the newest version of each id (by modification date), in the order of the newest file, then ids only in older files at the end. Copies are read, never deleted. Removing leaves a dated tombstone and each rule carries its last change (decision 21), so a removed rule stays removed; known limit: a rule changed on another device after the removal, before iCloud synced, comes back.
- While only iCloud's placeholder is here, or a newer version is still coming, writes throw `waitingForICloud`, like `TopicStore`.
- Operations: `read()`, `add(_:)` (at the bottom), `update(_:)` (same id), `remove(id:)`, `move(fromOffsets:toOffset:)`, `renameFolder(from:to:)`.
- `fingerprint`: a short hash of the ordered rules.

### Dom Sorter
- `ReadingRequest`: new field `addressee` ("who the letter is addressed to, from the address block: a person or a company as written, or null"). `ModelAnswer` checks it like `senderFull` (text or null, cleaned, at most 80 characters).
- `ModelAnswer.refiled(_ result:, to folder:, folders:, employerArea:)`: sets `suggestedFolder`, drops labels that repeat a part of the new folder (sender stays first), re-applies the payroll rule. One place for these rules.
- `RuleSuggestion` (`DomSorting/RuleSuggestion.swift`): the first matching rule and the final folder:
  - rule folder with nothing under it on the list (a topic, an old folder, `Other`, an area without topics) → that folder, spelled as on disk;
  - the employer area (`Work`) or an employer folder → the model's suggestion when it is inside; otherwise, for an employer folder, the topic question with the work topics; for `Work`, `Work` itself;
  - an area with topics → the model's suggestion when it is a place inside it below the area; otherwise one `TopicGuessRequest` call with that area's topics (sender, type, subject, first 2,000 characters), one retry; a topic → area/topic; none, a bad answer, a timeout or Ollama gone → the area itself. Never fails the read.
- Rules apply after the model answers, not before it is asked: the model's sender and addressee are what a rule matches, and the rule always wins over its pick, so the outcome is what the decision says ("before the AI picks a place").
- `Sorter.ask` applies it after `ModelAnswer.validate`. `DocumentDetails.apply` writes `addressee` and `suggestedByRule` (removed when no rule matched).
- Inbox upkeep: when `RuleStore.fingerprint` differs from the one last applied (in memory; a restart counts as changed), each ready letter in Inbox is checked once. A matching rule whose result differs from `suggestedFolder` (an area target already holding the letter's topic counts as the same) → re-read the details right before writing; write only if still ready and still in Inbox; set the suggestion and `suggestedByRule`; move the folder tag only if the file is still in Inbox. A letter whose `suggestedByRule` names a rule that no longer exists or no longer matches loses `suggestedByRule` (suggestion kept). Never renames, never asks the full question again. Area targets use the topic question, only when no new scan waits.
- Heartbeat: `ReaderHeartbeat.model` (optional).

### Apps
- **The question** (Phase 2): `AppModel.file(_:in:)` on success, when the letter has a sender, the chosen folder isn't the suggestion (on-disk spelling, ignoring case), and the suggestion didn't come from a To rule: `ruleOffer = RuleOffer(details:, folder:, existing: that sender's From rule id or nil)`. Not for File all, Move, tidy. `RuleOfferToast` (iPhone and Mac): "Filed in Car › Insurance." / "Always put letters from HKV in Car › Insurance?" / **Always** (ink), **Just this once** (secondary). No timer; stays until answered, or until the next filing replaces it. When an Undo toast shows at the same time, the rule toast sits above it. Always → `update` of that sender's From rule, else `add` at the bottom; then `firstMatch` on that letter: when the saved rule wins, "Saved. Dom puts the next letter from HKV in Car › Insurance."; when another rule comes first, "Saved. Your rule “From HKV Group” comes first for this letter. Change the order in Settings." (Only a From rule can, since the question isn't asked after a To rule.) A failed write: "Couldn't save the rule" / "Try again from Settings." Just this once remembers nothing.
- **Rule mark**: the Inbox chip reads "Car › Insurance · your rule" only while `suggestedByRule` names a rule in the current rules; Filing shows "Suggested by your rule: From HKV". VoiceOver: "Suggested folder: Car, Insurance. From your rule."
- **Folder picker**: `.searchable` ("Search folders"). Not searching: Suggested, Recent (up to 5, not repeating the suggestion, only folders still on disk or on the list), Folders (tree), New folder…. Searching: one flat list of folders and unmade list topics whose path contains every typed word (case and accents ignored), as full paths, "Made when you file" kept; no match: "No folder called “xyz”" and New folder… prefilled. Recent lives in `UserDefaults` (`recentFolders`), pushed by `file` and `move`; a top-folder rename (and in 3b a topic rename) rewrites entries under it. Opened from the rule editor: no Suggested, no New folder….
- **Settings, 3a** (`Apps/Dom/Settings/`): iPhone sheet from a gear (`gearshape`, "Settings") in the Inbox toolbar; Mac `Settings` scene (Dom › Settings…, ⌘,), given the same `.environment(model)` and `.environment(upcoming)` as the window, since a scene doesn't inherit them.
  - Sorting rules: "From HKV" (title), "Car › Insurance" (muted); "Not made yet" when the folder isn't on disk or on the list; "Folder not found" when its top folder is gone (the rule is skipped). Tap → edit sheet (kind From/To, Name, Folder via `FolderPicker`). Add a rule…. iPhone Edit mode for delete and drag; swipe/context-menu Delete; Move up / Move down as accessibility actions and in the Mac context menu. Footer: "Dom checks these from the top. The first one that fits sets the suggestion." Empty: "No rules yet. When you file a letter somewhere else, Dom asks whether to remember it."
  - Topics: one row per top folder on disk with its count; Work shows "Topics for every employer". Inside: topics, "Made" or "Not made yet"; Add topic… (writes only the list, through a new `TopicStore.addTopic`; the folder is made on filing). In 3a nothing else.
  - Dom Sorter: "Running" / "Off since 08:02" / "Not seen yet", "Last letter 08:02", "AI model mistral" ("Not known yet" until a new Dom Sorter writes it), "Mac: MacBook Pro". Read-only; "Change the model in Dom Sorter on your Mac."
  - Upcoming: "Calendars and lists", "3 shown" → `ShowInUpcomingView`. The Upcoming toolbar button stays.

### Topics renamed and removed (3b)
- `topics.json` adds `removed` (area → names) and `removedWorkTopics`. Listed = topics minus removed (ignoring case). Removing writes the tombstone; adding (Settings, or a folder Dom makes) lifts it. Conflict versions and `topics N.json` copies: topics and tombstones by union.
- **Rename = add the new name + tombstone the old one**, so a union merge with an older copy can't bring the old name back. Tested with a sibling file and a conflict version.
- **A removed topic whose folder is made is not an old folder** (`isOldFolder` false for tombstoned names), so Tidy up never offers to move its letters out. It is not a place either: the model no longer gets it.
- `FolderEditor.renameTopic(_ name:, in parent:, to:)`:
  1. checks the list can be written now (not `waitingForICloud`, not a newer schema) and every made folder for the topic (each employer folder for a work topic) has the new name free; any failure → nothing moves;
  2. writes the list (add the new name + tombstone the old). From here neither folder can count as old: the old name is tombstoned (removed-but-made is not old) and the new name is listed, so Tidy up never offers anything mid-rename;
  3. moves each folder (coordinated, never replacing); if one move fails, moves back the ones already moved (never replacing), writes the list back (lift the old tombstone, tombstone the new name) and says "Couldn't rename Insurance. Nothing was moved." If even that list write fails, the old folder stays (tombstoned, so not old and not offered) and Settings shows the topic as removed; the owner adds it again;
  4. after every move: points details under them at the new path, Inbox suggestions and tags, rules' folders and Recent.
  - The reviewer suggested keeping the old entry until the moves finish; writing the list first instead closes the window where a moved folder would be an unlisted old folder.
- Known limits: re-adding a topic on one device while another removed it before iCloud synced keeps it removed; an old app or old Dom Sorter writing a conflict version keeps `removed` (unknown keys are kept) but doesn't apply it. Tested: an old-shape and a new-shape version merge without losing a tombstone.
- A top-folder rename (exists today): a failed topic or rules write is logged as a count only; the rule then points at a missing top folder and is skipped (shown as "Folder not found" in Settings, where the owner fixes it). No automatic retry.

### Tidy up for To rules (Phase 4)
- Only To rules, as the decision says. From rules never make tidy cards.
- `AddresseeRequest` (`DomSorting`): "Who is this letter addressed to? Answer with the name from the address block, or null." First 2,000 characters of the saved text; `{addressee: string|null}`; checked like the main answer.
- `TidyUpkeep` rule step before the old-folder guesses, same budget (20 model-asked letters per 10 minutes, stops for a new scan or pause), for each filed letter:
  1. addressee: the details' `addressee`, else the one in its rule guess, else, when a To rule's name appears (normalised whole words) in its saved text and there is no guess for this folder and fingerprint, `AddresseeRequest`.
  2. first matching To rule (top folder on disk) whose target doesn't already hold the letter → target, plus the topic question for an area or employer target.
  3. `tidy.json` `ruleGuesses[id] = {folder, rules: fingerprint, list: target topics hash, addressee, to: path or null}`. `to: null` is stored only when a question was asked. Pruned when the letter left that folder; asked again when the fingerprint or the target's topics change. Dom Sorter writes nothing but `tidy.json` here; the details are untouched.
- `TidyPlan`: rule cards from `ruleGuesses`, checked against the current rules (still first match, top folder on disk); a letter with a rule card gets no old-folder card; a letter already where any rule (From or To) puts it gets no old-folder card. `TidySuggestion.reason: .oldFolder(label:) | .toRule(name:)`; rule cards get no label.
- Card: "Move 2 letters from Bank & Tax › Tax to Example Ventures › Tax" / "They're addressed to Example Ventures. Bank & Tax › Tax stays." ("It's …" for one). Moving, Undo, "stayed", "changed meanwhile" as today.
- `Tidier.move` for a rule card re-checks at the tap (rule still first match, top folder on disk, guess unchanged, still filed in `from`, file there, target not `from`), writes no labels; Undo as today.
- Ruled out: deterministic text matching for old letters; a full Read again for every old letter.

## Files

### Phase 1 — rules and Dom Sorter
- `Packages/DomCore/Sources/DomCore/SortingRules.swift` — new: rule, matching, missing-top skip, name cleaning, fingerprint.
- `Packages/DomCore/Sources/DomCore/RuleStore.swift` — new: file, sibling and conflict merge by id, iCloud wait.
- `Packages/DomCore/Sources/DomCore/DomFolder.swift` — `rulesURL`.
- `Packages/DomCore/Sources/DomCore/DocumentDetails.swift` — `addressee`, `suggestedByRule`.
- `Packages/DomCore/Sources/DomCore/FolderEditor.swift` — top-folder rename also renames rule folders; failures logged as counts.
- `Packages/DomCore/Sources/DomCore/ReaderStatus.swift` — `ReaderHeartbeat.model`.
- `Packages/DomCore/Sources/DomSorting/SorterHeartbeat.swift` — write the model.
- `Packages/DomCore/Sources/DomSorting/ReadingRequest.swift` — `addressee`.
- `Packages/DomCore/Sources/DomSorting/ModelAnswer.swift` — `addressee`, `refiled(…)`.
- `Packages/DomCore/Sources/DomSorting/RuleSuggestion.swift` — new.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — rules in `ask`; `apply`; Inbox upkeep; heartbeat model.
- Tests: `SortingRulesTests.swift`, `RuleStoreTests.swift` (new); `FolderEditorTests.swift`, `DetailsStoreTests.swift`; `RuleSuggestionTests.swift` (new), `ModelAnswerTests.swift`, `ReadingRequestTests.swift`, `ReadAgainTests.swift`.
- Docs: `sorter.md`, `dom-folder.md` (this part to Built), `CHANGELOG.md`.

### Phase 2 — the question, the mark, the folder list
- `Apps/Dom/AppModel.swift` — `rules`, `ruleOffer`, `answerRuleOffer(_:)`, recents.
- `Apps/Dom/Theme/RuleOfferToast.swift` — new.
- `Apps/Dom/Root/RootTabView.swift`, `Apps/Dom/Mac/MacRootView.swift` — toast above `UndoToast`.
- `Apps/Dom/Inbox/InboxRow.swift` — "· your rule".
- `Apps/Dom/Document/FilingSection.swift` — rule line.
- `Apps/Dom/Document/FolderPicker.swift` — search, Recent, no-match, a mode without Suggested and New folder….
- `DomUITests/RuleOfferTests.swift` — new; fixture `.dom/rules.json` and one ready letter with `suggestedByRule` (made-up sender).
- Docs: `inbox-and-filing.md`, `docs/design/screens.md`, `CHANGELOG.md`.

### Phase 3a — Settings
- `Packages/DomCore/Sources/DomCore/TopicList.swift` — `TopicStore.addTopic(_:to:)` (list only).
- `Packages/DomCore/Tests/DomCoreTests/TopicListTests.swift` — add to an area with no topics; to work topics.
- `Apps/Dom/Settings/SettingsView.swift`, `RuleEditor.swift`, `TopicsView.swift` — new.
- `Apps/Dom/Inbox/InboxView.swift` — gear (iPhone).
- `Apps/Dom/DomApp.swift` — macOS `Settings` scene with both environments.
- `Apps/Dom/AppModel.swift` — rule edits, add topic, heartbeat model.
- `DomUITests/SettingsTests.swift` — new; `AccessibilityAuditTests.swift` — Settings.
- Docs: `settings.md` (3a to Built), `mac-app.md`, `upcoming.md`, `docs/design/screens.md`, `.agents/skills/dom-folder/SKILL.md` (topics also join from Settings), `CHANGELOG.md`.

### Phase 3b — rename and remove topics
- `Packages/DomCore/Sources/DomCore/TopicList.swift` — tombstones, listed = topics − removed, `removeTopic`, rename as add + tombstone, removed-but-made not old, `canWrite`.
- `Packages/DomCore/Sources/DomCore/FolderEditor.swift` — `renameTopic` with checks first and rollback.
- `Apps/Dom/Settings/TopicsView.swift` — Rename, Remove, their questions, "Couldn’t rename … Nothing was moved."
- `Apps/Dom/AppModel.swift` — rename/remove, Recent rewrite.
- Tests: `TopicListTests` (remove, re-add, sibling and conflict union, old/new shape conflict, removed-made not old), `FolderEditorTests` (rename with folders, name taken, work topics, failed move rolls back, list not writable moves nothing); `SettingsTests` additions.
- Docs: `settings.md`, `dom-folder.md` ("only grows" line goes), `folders-and-search.md`, `.agents/skills/dom-folder/SKILL.md`, `CHANGELOG.md`.

### Phase 4 — Tidy up for To rules
- `Packages/DomCore/Sources/DomSorting/AddresseeRequest.swift` — new.
- `Packages/DomCore/Sources/DomSorting/TidyUpkeep.swift` — rule step.
- `Packages/DomCore/Sources/DomCore/TidyGuesses.swift` — `ruleGuesses`.
- `Packages/DomCore/Sources/DomCore/TidyPlan.swift` — rule cards, precedence, `reason`.
- `Packages/DomCore/Sources/DomCore/Tidier.swift` — rule-card checks, no label.
- `Apps/Dom/Folders/TidyCard.swift` — wording.
- Tests: `TidyGuessesTests`, `TidyPlanTests`, `TidierTests`; DomSorting tests with a fake reader; `DomUITests/TidyUpTests.swift` + fixture (a filed letter to a made-up company in another folder, a To rule, a rule guess).
- Docs: `folders-and-search.md`, `sorter.md`, `dom-folder.md`, `docs/design/screens.md`, `.agents/skills/dom-folder/SKILL.md`, `CHANGELOG.md`.

## Steps

### Phase 1 (branch `feat/sorting-rules-core`)
- [x] 1. `SortingRules` + tests (one-way whole words, accents, first match, short names, missing top folder skipped).
- [x] 2. `RuleStore` + `rulesURL` + tests (missing, broken, newer not resolved or written, unknown keys kept, skipped entries, placeholder blocks writes, conflict and `rules 2.json` merged by id, fingerprint).
- [x] 3. Details fields; heartbeat `model`; top-folder rename updates rules.
- [x] 4. `ReadingRequest` + `ModelAnswer` addressee and `refiled`; tests.
- [x] 5. `RuleSuggestion` + `Sorter.ask` + `apply`; Inbox upkeep; tests with the fake reader (topic target, area with the model's topic inside, area needing the topic call, call fails → area, `Work` target keeps `Work/<employer>/Payroll`, Read again, ready Inbox letter re-suggested and re-tagged, letter filed meanwhile left alone, stale `suggestedByRule` cleared, nothing renamed).
- [x] 6. Docs; CHANGELOG; fast then full checks; Dom Sorter Test on made-up letters.

### Phase 2 (branch `feat/sorting-rules-filing`)
- [x] 1. `AppModel`: rules on refresh, `ruleOffer`, `answerRuleOffer` with the shadow check, recents.
- [x] 2. `RuleOfferToast` on iPhone and Mac, above `UndoToast`.
- [x] 3. Rule mark on the chip (only while the rule exists) and in Filing.
- [x] 4. Folder picker search, Recent, no-match, rule-editor mode.
- [x] 5. Fixture + UI tests; docs; CHANGELOG; full checks.

### Phase 3a (branch `feat/settings`)
- [x] 1. `TopicStore.addTopic` + tests.
- [x] 2. `SettingsView`, `RuleEditor`, `TopicsView` (list and add); gear on iPhone; Mac `Settings` scene with environments.
- [x] 3. UI tests + accessibility audit; manual ⌘, check that Calendars and lists opens; docs; CHANGELOG; full checks. (manual ⌘, check left to the owner)

### Phase 3b (branch `feat/topic-edits`)
- [x] 1. Tombstones, remove, rename as add + tombstone, removed-made not old + tests.
- [x] 2. `FolderEditor.renameTopic` with checks and rollback + tests.
- [x] 3. Rename and Remove in Settings; Recent rewrite.
- [x] 4. UI tests; docs (incl. rule file); CHANGELOG; security-lens review; full checks.

### Phase 4 (branch `feat/rule-tidy`)
- [x] 1. `AddresseeRequest` + tests.
- [x] 2. `ruleGuesses` + `TidyUpkeep` rule step + tests (prefilter, budget, stop, prune, fingerprint change, no details writes).
- [x] 3. `TidyPlan` rule cards and precedence; `Tidier` checks + tests.
- [x] 4. `TidyCard` words; fixture + UI test; docs; CHANGELOG; security-lens review; full checks.
- [ ] 5. Owner setup (only the owner, in the real app): Edit Folders › Add Folder "Example Ventures"; Settings › Topics › Example Ventures › add Tax, Bank, Invoices, Contracts, Insurance, Accounting; Settings › Sorting rules › Add: To "Example Ventures" → Example Ventures, moved to the top.

## Decisions
1. Two kinds of rule, From and To; top to bottom, first match wins; a rule only sets the suggestion; a rule to a top folder lets the AI pick the topic; Dom asks after a filing elsewhere (Always / Just this once); rules editable in Settings; rules in the Dom folder. — **mine** (decision 2026-11-29-sorting-rules)
2. Example Ventures is a top folder with Tax, Bank, Invoices, Contracts, Insurance, Accounting; letters already filed (to the company) are offered through Tidy up. — **mine**
3. Folder picker: search and recent folders under the suggestion. Settings on iPhone and Mac with rules, topics, Dom Sorter, Upcoming. — **mine**
4. Rules file `.dom/rules.json`, schema 1, ordered list, whole-file writes, conflicts and copies merged by rule id. — **agent's**, hard to undo (shared file format)
5. To rules match a new `addressee` the model reads from the address block. — **agent's**, follows decision 1
6. Matching is one way: the rule's words in the sender, full sender or addressee, as whole words, case and accents ignored. — **agent's** (review finding)
7. Rules apply right after the model answers (it supplies the sender and addressee), and always win over its pick; that is the decision's "before the AI picks a place" in effect. Read again uses them too; an area target uses the existing topic question; its failure never fails the read. — **agent's**
8. A rule whose top folder isn't on disk is skipped. — **agent's** (review finding)
9. New details fields `addressee` and `suggestedByRule`; schema stays 1. — **agent's**, hard to undo (details format)
10. Ready Inbox letters get a new rule's suggestion on the next pass after the rules change, re-read right before writing; filed letters only through Tidy up. — **agent's**
11. The question is not asked after File all, Move or Tidy up, or when a To rule made the suggestion; Just this once remembers nothing; Always updates that sender's From rule or adds one at the bottom, then says when another rule comes first. — **mine** (owner approved 2026-11-29)
12. The question toast has no timer; it sits above an Undo toast. — **agent's**
13. Recent folders are per device, last 5. — **agent's**
14. Settings opens from a gear in the Inbox toolbar on the iPhone and from Dom › Settings… on the Mac; Show in Upcoming stays on Upcoming too. — **mine** (owner approved 2026-11-29)
15. Topics can be renamed and removed (3b): tombstones, rename = add + tombstone, removed-but-made topics are not old folders, rename checks first and rolls back. — **agent's**, hard to undo (changes the topic list contract and moves folders)
16. Heartbeat carries the model name. — **agent's**
17. Tidy up offers only letters a To rule would move; old letters get one small addressee question only when a To rule's name is in their text; the answer stays in `tidy.json`. — **agent's**, following the decision (main thread)
18. A letter already where a rule puts it never gets an old-folder tidy card. — **agent's**
19. One plan file, five phases, five PRs (Phase 3 split in 3a and 3b). — **agent's**
20. Topic tombstones are dated: `removed` / `removedWorkTopics` become name → date, and listing a name again writes `restored` / `restoredWorkTopics` (name → date). A name is removed only while its latest removal is newer than its latest restore; merges keep the newest date per name; a plain list of names (the first shape) is the oldest time. — **agent's**, hard to undo (topic list contract), fixing a review finding
21. Rule tombstones are dated: `rules.json` gains `removed` (rule id → date, only when non-empty) and each rule an `updated` date set on add, edit, move and folder rename (missing: the oldest time). A rule is dropped while its tombstone is newer than its last change (a tie keeps it); merges keep the newest tombstone and the newest version per id; schema stays 1. — **agent's**, hard to undo (rules file format), fixing a review finding

## Deviations
- All phases are built on the one branch `feat/sorting-rules`, one commit per phase, instead of a branch per phase.
- Phase 1: `fingerprint` lives on `SortingRules` (`RuleStore.read().fingerprint`), and `ModelAnswer.refiled(_:to:employerArea:)` takes no `folders` (nothing in it needs them).
- Phase 1: `rules.json` that doesn't read is its own error (`RuleStoreError.broken`), like `newerSchema`: no rules, never rewritten.
- Phase 1: Inbox upkeep skips a letter already suggested by the same rule at that rule's folder or inside it, so an area target whose topic question gave none (suggestion = the area) isn't asked again on every restart. A letter it couldn't finish (Ollama away, a new scan waiting, iCloud wait) keeps the fingerprint unapplied, so the next pass tries again.
- Phase 2: the question is also skipped for a sender with fewer than 2 letters or digits, since no rule can fit it (it would save a rule that never works). After Always, Dom on the Mac nudges Dom Sorter (`sortSoon`) so the new rule reaches Inbox letters at once; the "Saved…" line replaces the question in the same card and goes after 8 seconds, like Undo.
- Phase 2: the fixture's rules are two made-up From rules (Lichtwerke Europe → Apartment, Finanzamt → Bank & Tax); the existing Finanzamt letter carries `suggestedByRule`, rather than a new letter, so other UI tests keep their counts. `RuleOfferTests` start each launch with an empty Recent (`-recentFolders ()`).
- Phase 2: step 5 compiled the UI tests (`build-for-testing`) and ran `swift test` and the app compiles; the UI test run, the full checks and the largest-text and VoiceOver look are left for the final verify.
- Phase 3a: `TopicStore.addTopic(_:to:)` takes the top folder's name (the employer area adds a work topic) and returns the cleaned name. Settings shows its own errors (a sheet on the iPhone, its own window on the Mac, where the main window's notice wouldn't be seen), so the rule and topic calls return a message instead of setting `notice`. A rule change on the Mac nudges Dom Sorter (`sortSoon`), like Always. `UpcomingModel.prepare(folder:)` loads the calendars when Settings opens before Upcoming has, so "3 shown" is right and Show in Upcoming can save. The rule editor refuses a name with fewer than 2 letters or digits (no rule could fit it). "Folder not found" carries an icon and ink words; "Not made yet" is muted. `DomFormat.time` is shared by the Mac reader footer and Settings.
- Phase 3a: step 3 wrote `SettingsTests` and the Settings audit and compiled them (`build-for-testing`); the UI test run, the full checks and the manual ⌘, check are left for the final verify, so step 3 stays unchecked.
- Phase 3b: the raw `topics` / `workTopics` keep removed names; `topics(in:)` and the new `listedWorkTopics` give the listed ones, and `RuleSuggestion` and the apps read those. `removed` and `removedWorkTopics` are written only when there is a removal, so an unchanged list reads as before. The list API is `TopicStore.removeTopic(_:from:)`, `renameTopic(_:to:in:)` and `checkWritable()`; the rollback renames the list back, which lifts the old tombstone and tombstones the new name.
- Phase 3b: `FolderEditor.renameTopic(_:in:to:)` takes the area's name and returns every changed path (`FolderRename`, made or not), so rules, Inbox suggestions and Recent also follow a topic whose folder isn't made yet. Two new errors: `renameUndone` (all moved back: "Nothing was moved.") and `renamePartlyUndone` (a folder couldn't go back: "Some of its folders kept the new name. You can rename them back in Files."). Details, rules and suggestion writes after the moves are counted and logged, never undo the rename. A change of capitals only does nothing (a case-insensitive disk sees the same folder). `AppModel.renameRecent` now takes `[FolderRename]` and serves the top-folder rename too.
- Phase 3b: removing a topic without a made folder needs no question; renaming one renames the list only. Remove is not a destructive swipe (nothing is deleted).
- Phase 3b: step 4's security-lens pass was done by the coder on the diff (moves only through `Coordinated.move`, which never replaces; every check before the list write; rollback never replaces; no delete; logs hold counts only), not by a fresh reviewer; UI tests compiled, not run. The UI test run, a fresh security review and the full checks are left for the final verify, so step 4 stays unchecked.
- After 3b (review fix, decision 20): undated tombstones let a conflict version or a `topics N.json` copy undo a lift: rename A to B and back, merged with a copy from in between, left both removed, so A's made folder dropped out of sorting and Tidy up. Tombstones now carry dates (`TopicTombstones`), the newest change per name wins, and `TopicStore` stamps them from an injectable clock. `TopicList.removed` / `removedWorkTopics` became `tombstones` / `workTombstones`. The first shape (plain arrays, written only by builds on this branch) still reads. `FolderEditor.renameTopic`'s rollback needs no change: renaming the list back is a newer restore of the old name and a newer removal of the new one (a tie counts as restored).
- Phase 4: "first matching To rule" is read as the first rule that fits at all (From and To, as `firstMatch` does for new letters), and only a To rule whose folder doesn't hold the letter makes a guess or a card; a From rule above it that fits wins. Its target comes from `RuleSuggestion.target` (the topic question for an area or employer folder; none → the folder itself). A rule card's checks live in one place, `TidyPlan.ruleTarget`, used by `TidyPlan` and, per letter at the tap, by `Tidier` (no up-front "changed" error for a rule card). The guessed `to` must sit inside the rule's folder and be that folder, on disk or on the list. `TidySuggestion.label` stays as a computed property of `reason`, and a rule card's id differs from an old-folder card's with the same folders. `FolderPath.contains` is new (at or inside, ignoring case); `RuleSuggestion.isAtOrInside` uses it.
- Phase 4: the 20-letter budget counts letters the model is asked about across both steps, rule letters first; deterministic rule guesses (addressee known, plain folder target) need no model and no budget. A letter with a rule guess that moves it isn't asked an old-folder topic, and a letter that failed is not asked twice in a run. A guess is written only when the addressee came from a question or there is a target; otherwise an old one is dropped (counted as pruned). The `TidyUpkeep` asking loop was folded into one helper shared by the three questions. Sorter logs add a "by rules" count.
- Phase 4: the UI test sets up its To rule (made-up company "Muster Atelier" → Other), the Heimschutz letter's addressee and the rule guess in its own fixture copy, not in `Fixture/Dom`, so `SettingsTests`, `RuleOfferTests` and the folder counts keep their rules and cards. `RuleSuggestionTests.aLetterFiledMeanwhileIsLeftAlone` now expects the tidy step's topic question for the letter filed meanwhile (a correct Phase 4 effect). `TopicStore`'s default clock became `{ Date() }` (a Sendable warning from the tombstone commit).
- Phase 4: step 4's security-lens pass was done by the coder on the diff (moves only through `Filer`, never replacing; every rule-card letter re-checked at the tap; nothing deleted; no details written by Dom Sorter; the model's addressee is cleaned, capped at 80 characters, used only to match rules and kept in `tidy.json`; a guessed `to` is a `FolderPath` inside the rule's folder; logs hold counts only), not by a fresh reviewer; the UI test compiled (`build-for-testing`), not run. The UI test run, a fresh security review, the full checks and the Dom Sorter Test run are left for the final verify, so step 4 stays unchecked.
- After Phase 4 (review fix, decision 21): every read merged `rules N.json` copies by id and copies are never deleted, so a rule a copy still held came back after Delete and Dom Sorter kept using it. Rules now carry `updated` and deletes leave dated tombstones, like topics (`RuleStore` stamps them from an injectable clock). `renameFolder` also stamps `updated`, since it changes the rule. Siblings and conflict versions are still never deleted.
- After Phase 4 (bug fix): renaming a made topic asked in two steps, the rename alert's Next then a confirmation dialog, and on the iPhone the dialog never appeared and the screen stopped taking taps (a delay and moving the dialog didn't help). Rename now asks once: the rename alert holds the name field and, when the folder is made, "The folder and its 4 letters move with it."; its buttons are **Rename** and Cancel. Every check in `renameTopic` is unchanged. — **agent's**
- Phase 1: step 6 ran the fast checks and the Dom Sorter compile; the full checks and the Dom Sorter Test run on made-up letters (needs Ollama) are left for the final verify.

## Verification
- Every phase: fast checks `solidvibes lint . && swift test --package-path Packages/DomCore`; before the PR the full checks from `AGENTS.md`.
- Phase 1: unit tests above. Dom Sorter Test (Ollama running) on made-up letters in `~/Documents/Dom Test/Inbox` with a From rule to a topic and a To rule to an area: suggestions follow the rules, details have `addressee` and `suggestedByRule`, tags match, nothing moved. Logs show no names.
- Phase 2: UI tests (toast only after filing elsewhere; Always writes the rule and says when another rule comes first; Just this once writes nothing; "car ins" finds Car › Insurance; Recent shows the last folder). `scripts/run-app.sh`: toast and picker at the largest text size and with VoiceOver.
- Phase 3a: UI tests and accessibility audit. Mac: ⌘, opens Settings and Calendars and lists opens without a crash (manual).
- Phase 3b: unit tests; rename a made topic in the fixture copy (folder renamed, letters open); a failed move puts the folders back; remove a topic (folder there, no tidy card for it). Security-lens review.
- Phase 4: Dom Sorter Test with a filed made-up letter to a made-up company in another folder and a To rule: `tidy.json` gets a rule guess, the app shows the card, Move moves it, Undo puts it back; no details file changed by the upkeep. Security-lens review.
- Only the owner: install the apps on iPhone and Mac, then the new Dom Sorter; the Example Ventures setup; check real company letters in Tidy up and "· your rule" on the next real HKV letter.

## Rule gaps
End-state gaps, applied when the code lands (not now):
- `.agents/skills/dom-folder/SKILL.md` (Phase 1): `rules.json` written only through `RuleStore`; rule folders are `FolderPath`s; for rules Dom Sorter changes only `suggestedFolder`, `suggestedByRule`, `addressee` and the suggestion tag, re-reading before it writes.
- Same file (3a): topics also join from Settings (`TopicStore.addTopic`), list only.
- Same file (3b): `topics.json` is no longer grow-only (tombstones, union; rename = add + tombstone); `FolderEditor.renameTopic` is the only way Dom renames a subfolder, checks first and rolls back.
- Same file (Phase 4): `tidy.json` `ruleGuesses`, written only by `TidyUpkeep`, which still writes nothing else; `Tidier` re-checks rule cards at the tap and writes no label.
- `docs/how-it-works/dom-folder.md`: "The list only grows" changes in 3b.
No gap is already true today, so nothing was applied at planning time.
