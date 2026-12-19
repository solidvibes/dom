---
status: draft
---

# Choose your AI: Dom's own AI, Apple's AI, Mistral and Claude, on the Mac and the iPhone
**Date**: 2026-12-16
**Status**: Draft
**Touches**: `docs/how-it-works/choosing-the-ai.md` (new, Planned), `docs/how-it-works/mac-app.md` ("Which model reads"), `docs/how-it-works/sorter.md` (Reading in Dom on the Mac, local models only), `docs/how-it-works/settings.md` (Reading), `docs/how-it-works/inbox-and-filing.md` (File from the iPhone, First open), `docs/how-it-works/capture.md`, `docs/how-it-works/explain.md` (no longer the only exception), `docs/how-it-works/dom-folder.md` (`reading.json`, `claims/`), `docs/stack.md` (AI, Signing, Reading rows), `AGENTS.md` (the "only ClaudeClient sends" line, Factory `layers`), `scripts/guards.sh` (guard 4), `.agents/skills/sorter/SKILL.md`, `.agents/skills/dom-folder/SKILL.md`, `.agents/skills/concurrency/SKILL.md`, `.agents/skills/ui-tests/SKILL.md`

## TL;DR
- Binding: decision `2026-12-16-choose-your-ai` (mine), with `2026-12-08-cloud-reading` and `2026-12-16-new-look`.
- One household choice in `.dom/reading.json`: Dom's own AI, Apple's AI, Ollama, Mistral or Claude.
- Dom's own AI: Gemma 4 12B 4-bit via MLX (`mlx-community/gemma-4-12B-it-4bit` @ `73bcf090…`, 6.8 GB); ≤ 8 GiB Macs keep Qwen3 4B.
- Apple's AI (FoundationModels) reads on Mac and iPhone; fills in while Gemma downloads.
- Mistral and Claude readers in `DomSorting`: text only, person's key from iCloud Keychain, Claude reuses Explain's key.
- Online readers serve only the first read and Read again, each gated; every other model call is local-only by construction.
- Gate in code, no model: known folder → certain walk → health and ID word stems.
- Read once: claim written before the PDF lands; Mac grace period; earliest claim wins; nothing overwritten.
- `DomSorting` links on iOS; the `Sorter` gets a "claimed letters only" scope for the iPhone.
- Settings › Reading (Mac and iPhone) lists every AI with its state; folder list for online AIs.
- Mac first open: "How should Dom read your letters?"; existing installs see it once per device.
- 10 phases: P1 ∥ P4 ∥ (P2 → P3) → P5a → P5b → (P6a → P6b) ∥ P7 → P8.
- UI uses new-look Phase 1 parts: `OptionRow`, `Chip` states `.good`/`.attention`/`.busy`, `SheetHeader`, `domActionBar`.
- Risk areas: sends data (P1, P2, P5a, P5b, P6a, P6b, P7, P8), secrets (P2, P5b, P6b, P7, P8), moving people's data (P6a, P6b).
- Out of scope: learning rules from answers, hiding personal details before sending, explain while reading.

## Context
Reading needs Ollama running on a Mac; the Model menu shows only what can read now; the iPhone doesn't read. The owner wants to stop using Ollama and choose the AI in Settings, and Dom must work on the phone alone (decision `2026-12-08-cloud-reading`). Approved mockups: `choose-your-ai.html` sections `#first-open`, `#settings`, `#iphone`, `#leaves` (private repo visuals).

What the code has today:
- `DomSorting/ModelRouter.swift`: `ReadingSource` (ollama, builtIn), `ReadingEngine` (Ollama first, then built-in), `ModelRouter` (built-in by id, else Ollama). `LocalModel` refuses cloud Ollama models.
- Model calls: `Sorter.ask` (first read and Read again), `NumberReader` → `CardReader.ask` (number step, cards of filed letters), `TidyUpkeep.ask` (Tidy up guesses), `RuleSuggestion.askTopic` (rule upkeep). All go through the one `DocumentReading` the Sorter gets.
- `DomSorting/BuiltInModel.swift`: Qwen3 4B, fixed revision, file list with sizes and SHA-256; `ModelFiles` downloads it; `Apps/Dom/Mac/Reading/BuiltInReader.swift` runs it with MLX guided generation.
- `Apps/Dom/Mac/Reading/ReaderModel.swift`: the Mac reader (named reader role, `Sorter`, preferences in `UserDefaults` via `ReaderPreferences`).
- `Apps/Dom/Explain/ClaudeKey.swift` + `ClaudeClient.swift`: the Claude key in the synced Keychain (service `<bundle id>.claude`), the only outside network call (guard 4, AGENTS.md code principle).
- `Apps/Dom/AppModel.swift` (iOS): reads a new letter's text on the iPhone and shows `FirstSort` + `TextFindings`; the Mac does the rest.
- `InboxWriter.write` makes a file in a temp folder, then moves it into Inbox (`FileMover.move`, never replacing). `Coordinated.create` writes a new file and fails if the name exists.
- `project.yml`: `DomSorting` and MLX link into Dom on macOS only.
- `ReadingRequest`: prompt with up to 100 places, text cut at 12,000 characters; schema uses `anyOf` and `["string","null"]`.
- `DomUITests` run on the iOS simulator only; Mac screens are checked by builds, a run and screenshots.

## Constraints
- Rules (load them): `AGENTS.md` (non-negotiables; code principles: never log file names, text, amounts, keys; only short IDs), `.agents/skills/sorter/SKILL.md`, `.agents/skills/concurrency/SKILL.md`, `.agents/skills/dom-folder/SKILL.md`, `.agents/skills/app-models/SKILL.md`, `.agents/skills/ui-tests/SKILL.md`.
- Craft skills the coder loads: `sv:security-basics` (keys, what leaves), `sv:accessibility` and `sv:writing` (P6b, P7, P8: screens and words people read).
- Packs: none listed in `docs/stack.md` (blank profile). Swift 6, SwiftUI, XcodeGen per stack rows.
- Layers: `DomCore` ← `DomSorting` ← apps. After P6a, Dom links `DomSorting` on iOS too; `AGENTS.md` Factory `layers` changes in P6a ("plus `DomSorting` on macOS only" → "plus `DomSorting`"). `Apps/Shared` stays `DomCore` only.
- Non-negotiables that bind: the sorter renames only inside Inbox, at most once; never deletes or overwrites a document; moves fail rather than replace. Claims and `reading.json` are Dom's own files: a claim is created only when absent; only its own device ever changes it (to mark it released). Never pay, sign or reply. Everything in English.
- **security-basics Step 1 (what could go wrong, for whom):**
  - Letter text reaches Mistral or Anthropic and may be kept there under their normal terms → only the saved text, only for allowed folders, only with the person's own key, shown before the key is added; never the scan, PDF or second reading.
  - A health or identity letter goes online by mistake → online readers are reachable only from the first read and Read again, each gated in code before any request; every other model call goes through a local-only router; defaults exclude Health and Me papers; word stems are wide; tests prove the fake online reader never sees an excluded letter on any path.
  - The key leaks → Keychain only (synced, `WhenUnlocked`), never in defaults, files, `reading.json`, logs or error messages; the provider's error text is never shown or logged; admin keys refused.
  - One person's key reads the household's letters → accepted by the decision (one household choice); the key page says so; a device without the key never reads online.
  - A letter read twice → claim before the PDF lands, Mac grace period, earliest claim wins, Dom Sorter running blocks iPhone reading; if it still happens, nothing is overwritten (one rename, details merged as today).
- Code in a risk area is written and reviewed on the strongest model (`.solidvibes/agents.md`).
- Shared with the other plans tonight:
  - `Apps/Dom/Settings/SettingsView.swift`: new-look Phase 2 restyles the shell; rules-map owns the Sorting tab and the iPhone rules sections. P7 changes only the two `reading` bodies (Mac tab content, iPhone section) to one call each to `ReadingSettings`. Rebase on whichever lands first.
  - `Apps/Dom/Explain/ExplainSettings.swift`: new-look Phase 2 wraps it in `DomSection`; P2 changes the key type name, P7 the remove-key line.
  - `Apps/Dom/Theme/*` parts and `Apps/Shared/DomTheme.swift` (`Chip` states): owned by new-look; this plan only uses them, adds no tokens.
  - `Apps/Dom/Onboarding/FirstRunView.swift`: this plan (P8) only.
  - Also shared, small edits in different sections: `DomUITests/SettingsTests.swift` (rules-map rewrites rule tests; P7 only the reading tests), `docs/how-it-works/settings.md` (rules-map: rules; P7: Reading only), `docs/stack.md` (P5b: AI and Signing rows), `docs/design/screens.md` (P7, P8: Reading and First open only), `CHANGELOG.md` (one line per phase). The letter page line in P6b goes in the summary area, not `Apps/Dom/Document/FilingSection.swift` (rules-map's).

## Approach

### Why this shape
- **One file in the Dom folder for the choice** (`.dom/reading.json`), like `rules.json` and `topics.json`: it syncs wherever the folder lives (storage stays a connector) and the household sees one choice. Rejected: `NSUbiquitousKeyValueStore` (per Apple ID, iCloud-only, new entitlement).
- **Claims as their own small files** (`.dom/claims/<id>.json`): a new letter has no details yet, and a half-read state in details would send the Mac down `continueKnown`. Rejected: a field in `sorter.json` (only the Mac writes it), details (above).
- **The iPhone runs the same `Sorter`** in a `scope: .claimed(installID)` mode, instead of a second pipeline: one set of steps, checks and tests. Rejected: extracting a per-letter pipeline out of the 1,368-line actor.
- **Online readers are `DocumentReading` seams in `DomSorting`**, like `OllamaClient`; bodies and parsing are pure and tested; the key comes in as a closure, so Keychain stays in the app.
- **Online only where it is gated.** The Sorter gets two readers: `documentReader` (the choice; used only by `ask` for the first read and Read again, after the gate) and `localReader` (a `ModelRouter` built without online readers; it throws `OnlineNotAllowed` for an online id). `NumberReader`/`CardReader`, `TidyUpkeep`, `RuleSuggestion` and card reading of filed letters get only `localReader`. No local model here → those steps skip this pass. This is a structural guarantee, not a per-call-site check. Rejected: gating every call site (four places to keep right, easy to miss a fifth).
- **The gate is code, not a model**: known folder, certain walk, word stems. Predictable and testable. Rejected: Apple's AI as a pre-check (not on every device, not deterministic).
- **Apple's AI is an app-level reader** (FoundationModels needs 26; `DomSorting` still builds for Dom Sorter on macOS 15). The pure schema converter lives in `DomSorting` behind `#if canImport(FoundationModels)` + `@available`, so it is unit-tested.
- **Smaller request for Apple's AI**: `ReadingRequest` takes a `ReadingBudget`; `DocumentReading.budget(for:)` defaults to today's full budget.

### Readers and models (agent's, from the decision)
- **Model ids** route by Dom's own names, never Ollama names (Ollama names have no spaces): "Gemma 4 12B (built in)", "Qwen3 4B (built in)", "Apple's AI (on device)", "Mistral (online)", "Claude (online)". The provider's real model id lives only inside its reader.
- **Gemma 4**: `mlx-community/gemma-4-12B-it-4bit`, revision `73bcf09092aa277861d5a191b989b666f7f32e8f` (checked with the Hugging Face API on 2026-12-16): `chat_template.jinja` 17,466 B; `config.json` 5,415 B; `generation_config.json` 260 B; `model-00001-of-00002.safetensors` 5,351,756,584 B, SHA-256 `0d58feed0c98a69c07317b4481aeae5ab2785f12a496ea96ab24c4842808de78`; `model-00002-of-00002.safetensors` 1,389,282,927 B, SHA-256 `5b00a1bcb596ce6e827b4cdea6ecf2a0f35bb01306eb87c1ea4b3bcde36c7755`; `model.safetensors.index.json` 135,329 B; `processor_config.json` 868 B; `tokenizer.json` 32,169,626 B, SHA-256 `cc8d3a0ce36466ccc1278bf987df5f71db1719b9ca6b4118264f45cb627bfe0f`; `tokenizer_config.json` 2,719 B. Total 6,773,372,848 B → "6.8 GB" (replaces the mockup's 7.2 GB). The QAT repo was rejected: 11.0 GB. `mlx-swift-lm` 3.33.0 has `MLXLLM/Models/Gemma4.swift` and `Gemma4Text.swift`; P4 starts with a load spike (`LLMModelFactory`, else `MLXVLM`'s factory with text-only input). **Stop rule:** if both loaders fail, P4 halts, Dom's own AI stays Qwen3 4B on every Mac, and the owner is told in the PR.
- **Memory**: `ProcessInfo.physicalMemory` ≤ 8 GiB → Qwen3 4B as Dom's own AI, else Gemma 4.
- **Mistral**: `POST https://api.mistral.ai/v1/chat/completions`, `Authorization: Bearer <key>`, `response_format: {type: "json_schema", json_schema: {name: "letter", schema, strict: true}}`, temperature 0. Model: the newest dated Mistral Medium id at build time, pinned (never `-latest`); recorded in `MistralMessages.model`.
- **Claude**: `POST https://api.anthropic.com/v1/messages`, Explain's headers (`anthropic-version: 2026-10-21`, beta `server-side-fallback-2026-07-01`, `fallbacks: "default"`), `model: "claude-sonnet-5-5"`, `output_config: {effort: "low", format: {type: "json_schema", schema}}`, `max_tokens` 4,096, no tools. `stop_reason: "refusal"` = a failed answer.
- **Strict schemas**: the online message builders apply `OnlineSchema.strict(_:)`, which adds `additionalProperties: false` to every object recursively (inside `anyOf` too); `ReadingRequest.schema` itself is unchanged. Providers limit schema size and enum length: the place enum is sent while it has at most `OnlineSchema.maxEnum` values (start at 100, set from each provider's docs at build time); above it, the field is a plain string and `ModelAnswer.validate` (which already refuses unlisted places) does the check. Owner check: one real request per provider with the real schema on a made-up letter.
- **Errors** (`OnlineReaderError`): `noKey`, `keyLocked` (`errSecInteractionNotAllowed`: device locked), `keyRejected` (401/403), `noCredit` (402 or the billing error), `busy` (429, 529, 5xx), `offline` (`URLError` not connected), `timeout`. In `Sorter.ask` and Read again: `noKey`/`keyRejected`/`noCredit` block the queue with `ReaderState.needsKey`; `keyLocked`/`busy`/`offline` wait like today's `waitingForOllama` ("Can't reach the AI"); `timeout` counts as `modelTimeout`; none of the blocking or waiting ones counts as an attempt. `CardReader.ask`, `TidyUpkeep.ask` and `askTopic` never get an online reader; if one ever did, `OnlineNotAllowed` is treated as "no answer, no attempt". `Sorter.kind` names each `OnlineReaderError` case for the log.

### Who reads which letter (`ReadingPlan`, pure, in `DomSorting`)
Input: the household choice, this device (iPhone or Mac, named reader or not), what is ready here (key, Apple availability, Gemma files, Ollama model), the letter's gate result. Output: the reader for this letter now, or `leave` (another device reads it) or `wait(reason)`.
- Choice online, gate allows, key here → that online reader.
- Choice online, gate says local, or no key on this device → local: Mac: Dom's own AI if ready, else Ollama if running, else Apple's AI; iPhone: Apple's AI. None → iPhone `leave`, Mac `wait(noLocalReader)`.
- Choice Apple → Apple's AI if available here, else iPhone `leave`, Mac `wait(appleUnavailable)`.
- Choice Dom's own AI → Mac: Gemma (or Qwen3) when complete and checked, else Apple's AI, else `wait(download)`; iPhone `leave`.
- Choice Ollama → Mac: Ollama model when running, else `wait(ollama)`; iPhone `leave`.
- The local reader for the Sorter's `localReader` steps follows the same local order.

### The gate (`OnlineGate`, pure, in `DomCore`)
`OnlineGate.check(knownFolder:certainFolder:text:excluded:mePapers:)` → `.allowed` or `.local(reason)`, in this order:
1. **Known folder** (`details.folder` for a letter already filed, e.g. Read again): top folder on the list → local.
2. **Certain walk** (`Doors.certain(text:).path.folder`): top folder on the list → local.
3. **Word stems** (case-, umlaut- and ß-folded substrings, so compounds match): Health, whenever Health is excluded: `arzt`, `ärzt`, `klinik`, `krankenhaus`, `befund`, `diagnos`, `therap`, `rezept`, `apothek`, `pflege`, `reha`, `impf`, `labor`, `praxis`, `patient`, `behandlung`, `heilmittel`, `krankenkasse`, `krankenversicherung`, `gesundheitskarte`, `doctor`, `clinic`, `hospital`, `prescription`. Me papers, whenever `mePapers` is on: `reisepass`, `personalausweis`, `aufenthalt`, `niederlassungserlaubnis`, `ausländerbehörde`, `visum`, `meldebescheinigung`, `anmeldung`, `geburtsurkunde`, `führerschein`, `einbürgerung`, `staatsangehörigkeit`, `passport`, `id card`, `residence permit`, `birth certificate`, `driving licence`.
- Wide on purpose (privacy first): a payslip mentioning the Krankenkasse is read locally too. Tests on made-up letters cover hits, compounds ("Zahnarztpraxis", "Pflegeversicherung") and the accepted false positives.
- The Health stems apply when Health is excluded even if the person renamed or removed the Health folder; a missing excluded folder shows as missing in Settings.
- Logged only as `local: folder`, `local: health`, `local: mePapers` with the short ID.
- Renaming a top folder through Dom renames it in `reading.json` in the same edit (`FolderEditor`).

### Read once (claims)
- A claim: `{installID, device: iPhone|mac, claimedAt, released}` at `.dom/claims/<id>.json`, written with `Coordinated.create` (fails when it exists).
- **The iPhone claims before the PDF lands**: `InboxWriter.write` gains a `beforeMove` step; the scan, Files import and share-queue drain compute the `DocumentID` from the temp file and write the claim, then move the PDF into Inbox. So the claim reaches iCloud no later than the PDF.
- **Mac grace period**: while the choice is iPhone-reads (online or Apple), the Mac leaves an unclaimed Inbox letter alone until it has seen it for 2 minutes (first seen by this run, not the file date), so a claim still syncing arrives first.
- **Conflicts**: iCloud can still give two claims for one letter (two devices offline). Every reader reads the claim's unresolved conflict versions too; the earliest `claimedAt` wins, ties by install ID; the loser skips. Claims are never deleted or resolved by Dom.
- **Release**: the iPhone that gives a letter up (Apple refused it, or the gate needs a local reader it lacks) replaces its own claim with `released: true`; a released claim counts as no claim. Only the device that made a claim changes it.
- **Stale**: a claim older than 30 minutes on a letter still unread lets the named Mac read it. The iPhone resumes only its own claims younger than 30 minutes, and only when the letter has no details yet.
- If two devices still read one letter, nothing is overwritten: the rename happens once (the second sees its details), details merge as today.
- Claim files pile up, one small file per letter; `dom-folder.md` says so. Pruning is a later idea, not this plan.

## Files

### P1 — Household choice, gate and claims (DomCore)
- `Packages/DomCore/Sources/DomCore/ReadingChoice.swift` — new: `ReaderKind` (builtIn, apple, ollama, mistral, claude; unknown values decode as nil), `ReadingChoice` (reader, macReader, ollamaModel, `excludedFolders: [String]`, `mePapersExcluded: Bool`), defaults (Health, Me papers on).
- `Packages/DomCore/Sources/DomCore/ReadingChoiceStore.swift` — new: coordinated read/write of `.dom/reading.json`, like `RuleStore`; missing or unreadable → `nil`.
- `Packages/DomCore/Sources/DomCore/OnlineGate.swift` — new: the gate and its stems.
- `Packages/DomCore/Sources/DomCore/ReadClaim.swift` — new: model, `create` via `Coordinated.create`, `release` (own claim only, `Coordinated.replace`), read with conflict versions → the winning claim, `isFresh(now:)`.
- `Packages/DomCore/Sources/DomCore/DomFolder.swift` — `readingChoiceURL`, `claimsFolder`, `claimURL(for:)`.
- `Packages/DomCore/Sources/DomCore/InboxWriter.swift` — `beforeMove: (URL) throws -> Void` step (default none).
- `Packages/DomCore/Sources/DomCore/DocumentDetails.swift` — `ReadWith.place` (`iPhone` / `mac`, optional).
- `Packages/DomCore/Sources/DomCore/ReaderStatus.swift` + `ReaderLine.swift` — `ReaderState.needsKey` ("No: needs your key").
- `Packages/DomCore/Sources/DomCore/FolderEditor.swift` — top-folder rename also renames it in `reading.json`.
- `Packages/DomCore/Tests/DomCoreTests/ReadingChoiceTests.swift`, `OnlineGateTests.swift` (made-up letters, false positives), `ReadClaimTests.swift` (race, conflict versions, release, stale) — new.
- `docs/how-it-works/dom-folder.md` — `reading.json` and `claims/` (Planned until P5a/P6b write them; claims pile up).
- `.agents/skills/dom-folder/SKILL.md` — claims: create only, only their maker releases them, never deleted.

### P2 — Online readers and keys
- `Packages/DomCore/Sources/DomSorting/OnlineReader.swift` — new: `OnlineReaderError`; `MistralReader`, `ClaudeReader` (`DocumentReading`, `key: @Sendable () -> KeyLookup` (key / none / locked), ephemeral `URLSession`, timeout = the answer timeout capped at 120 s).
- `Packages/DomCore/Sources/DomSorting/OnlineMessages.swift` — new: pure `MistralMessages`, `ClaudeReadingMessages`, `OnlineSchema.strict` and the enum cap.
- `Packages/DomCore/Tests/DomSortingTests/OnlineMessagesTests.swift` — new: bodies, recursive `additionalProperties`, enum cap, answers, refusal, every error status; a `URLProtocol` test that the key is only in the auth header and the body holds only the messages and schema.
- `Apps/Dom/Explain/ClaudeKey.swift` → `Apps/Dom/Reading/ProviderKey.swift` — `ProviderKey.claude` (same service and account, so saved keys keep working) and `.mistral`; `read()` → key / none / locked; per-provider shape check (Mistral: 20–200 ASCII, no spaces); DOM_TEST fakes per provider.
- `Apps/Dom/Explain/ExplainModel.swift`, `ExplainSettings.swift`, `FakeExplainer.swift` — `ClaudeKey` → `ProviderKey.claude` (names only; locked = "Unlock your iPhone to use this.").
- `scripts/guards.sh` — guard 4 allowlist adds `DomSorting/OnlineReader.swift`; `api.anthropic.com|x-api-key` allowed in `ClaudeClient.swift` and `OnlineReader.swift`; `api.mistral.ai` only in `OnlineReader.swift`.
- `AGENTS.md` — code principle: "Only `ClaudeClient` (one cleaned letter I confirmed) and the online readers in `OnlineReader.swift` (a letter's saved text, only for allowed folders, only with my own key) send anything to a server outside my devices (guard 4 in `scripts/guards.sh`)."
- `.agents/skills/concurrency/SKILL.md` — online readers take the key as a `@Sendable` closure, never a stored string.

### P3 — Apple's AI as a reader
- `Packages/DomCore/Sources/DomSorting/ReadingBudget.swift` — new: max prompt tokens, reserved output tokens, max places, text head/tail; `retryRebuilds` (a retry sends system + letter + the problem, not the earlier answer); `.full` = today.
- `Packages/DomCore/Sources/DomSorting/ReadingRequest.swift` — builds to a budget: every top folder kept, then most-used places; text trimmed; a `measure: (String) -> Int` closure lets the reader count the whole prompt (instructions + letter + schema) and the request shrinks the text until it fits with the output reserve.
- `Packages/DomCore/Sources/DomSorting/Seams.swift` — `DocumentReading.budget(for:)` default `.full`.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — `ask` passes the budget and rebuilds on retry when `retryRebuilds`.
- `Packages/DomCore/Sources/DomSorting/ModelRouter.swift` — `budget(for:)` forwards by id.
- `Packages/DomCore/Sources/DomSorting/AppleSchema.swift` — new, `#if canImport(FoundationModels)`, `@available(macOS 26, iOS 26, *)`: `JSONValue` schema → `DynamicGenerationSchema`.
- `Apps/Dom/Reading/AppleReader.swift` — new (both platforms, created behind `if #available(macOS 26, iOS 26, *)`): `SystemLanguageModel.default`; availability → ready / turn on Apple Intelligence / not on this device / getting ready; token count for the budget (4,096 context unless the API reports another; 800 output tokens reserved); errors: `AppleReaderError.refused` (guardrail, context too long), `.notReady` (model not ready, rate limited).
- `Packages/DomCore/Tests/DomSortingTests/ReadingBudgetTests.swift`, `AppleSchemaTests.swift` — new.

### P4 — Gemma 4 as Dom's own AI (Mac)
- `Packages/DomCore/Sources/DomSorting/BuiltInModel.swift` — `.gemma4` (id "Gemma 4 12B (built in)", repo, revision, files); `forThisMac(memory:)`.
- `Apps/Dom/Mac/Reading/BuiltInReader.swift` — loads Gemma 4 with the loader the spike picked.
- `Apps/Dom/Mac/Reading/ReaderModel.swift` — `builtIn = forThisMac(...)`; Qwen3 keeps reading until Gemma is complete and has given one valid answer, then Dom removes the Qwen3 files.
- `Packages/DomCore/Tests/DomSortingTests/BuiltInModelTests.swift` — memory pick, totals, URLs on the allowed host.
- `docs/how-it-works/mac-app.md` — Get model lines (Gemma 4 / Qwen3 by memory).

### P5a — Sorter: readers, gate on every path, claims, errors (DomSorting)
- `Packages/DomCore/Sources/DomSorting/ReadingPlan.swift` — new: the table; replaces the choose logic of `ReadingEngine` (Ollama guide state stays).
- `Packages/DomCore/Sources/DomSorting/ModelRouter.swift` — routes by Dom id to built-in, Apple, Mistral, Claude, else Ollama; `localOnly` flag: an online id throws `OnlineNotAllowed`.
- `Packages/DomCore/Sources/DomSorting/SorterStatus.swift` — `SorterSettings` gains `choice`, `localModel`, `place`; `SorterActivity.needsKey`, `noLocalReader`.
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — `init` takes `localReader`; `NumberReader`/`CardReader`, `TidyUpkeep`, `RuleSuggestion` and card reading get `localReader` + `localModel` only (skip when nil); first read and Read again: claim check (fresh foreign claim → skip; grace period; create own claim, lost race → skip), gate with known folder → certain walk → stems, then `ReadingPlan`; online error mapping; `ReadWith.place`; `kind` names `OnlineReaderError` cases.
- `Packages/DomCore/Sources/DomSorting/LocalModel.swift` — doc line: Ollama cloud models stay refused.
- `Packages/DomCore/Tests/DomSortingTests/ReadingPlanTests.swift`, `SorterClaimTests.swift`, `SorterGateTests.swift` — new. **The privacy test**: a recording fake online reader across a whole pass with an excluded letter (Health folder, health words, Me papers words, a filed Health letter asked to read again, a card read, a tidy guess, a topic suggestion, a number step) never receives an excluded letter's text, and never receives a call from the number, card, tidy or topic steps at all.
- `.agents/skills/sorter/SKILL.md` — two readers, claims and gate in the pass.

### P5b — The Mac reads with the household choice (app)
- `Apps/Dom/Reading/ReadingChoiceModel.swift` — new (both platforms): reads `reading.json` on each tick; exclusions; key state per provider (key / none / locked); choose / add key / remove key (remove → Apple's AI on this device, else Dom's own AI); Apple availability.
- `Apps/Dom/Mac/Reading/ReaderModel.swift` — builds the full router and the local-only router (Apple, Mistral, Claude readers and keys); Apple fills in while Gemma downloads; writes the first `reading.json` from today's working source when missing; the choice is online and this Mac has no key → reads locally.
- `Apps/Dom/Mac/Reading/ReaderPreferences.swift` — `readerSource`/`readerModel` read once for the first `reading.json`, then no longer written.
- `Apps/Dom/Mac/Reading/ReaderMenu.swift` — the reader's name ("Gemma 4", "Apple's AI", "Mistral", "Claude", the Ollama model).
- `Apps/Dom/AppModel.swift` — holds `ReadingChoiceModel` (shared file with P6b).
- Docs to Built: `mac-app.md` "Which model reads", `sorter.md` (readers and the gate), `explain.md` intent line, `stack.md` (AI, Signing: network for api.mistral.ai and api.anthropic.com), CHANGELOG.

### P6a — The Sorter runs on the iPhone (DomSorting, project)
- `project.yml` — `DomSorting` without `destinationFilters` (MLX stays macOS only).
- `Packages/DomCore/Sources/DomSorting/*` — macOS-only bits behind `#if os(macOS)` so it builds for iOS (check `ThumbnailMaker`, `SorterHeartbeat`, `FileReadiness`).
- `Packages/DomCore/Sources/DomSorting/Sorter.swift` — `SorterScope`: `.namedReader(ReaderIdentity)` (today) and `.claimed(installID)`: only Inbox letters with this install's winning, unreleased, fresh claim and no details (plus unclaimed unread Inbox letters, claimed first, when no Mac reader is fresh and no Dom Sorter heartbeat); no heartbeat writes, no upkeep, tidy, cards, read-again, tags; Apple `refused` → release the claim (leave for the Mac), `notReady` → wait; neither counts as an attempt.
- `Packages/DomCore/Tests/DomSortingTests/SorterClaimedScopeTests.swift` — new: own claims only, no `sorter.json`, skipped steps, release on refusal, nothing while Dom Sorter is fresh, the privacy test repeated in this scope.
- `AGENTS.md` (Factory `layers`).

### P6b — The iPhone reads right after scanning (app)
- `Apps/Dom/Reading/PhoneReader.swift` — new (iOS): the claimed-scope `Sorter`; reads after a scan or import; resumes fresh own claims at launch; `BackgroundTime` while reading; only when the choice is online/Apple and this device can read it.
- `Apps/Dom/Scan/ScanSession.swift`, `Apps/Dom/AppModel.swift` (Files import, share-queue drain) — `InboxWriter.write(beforeMove:)` writes the claim (shared file with P5b).
- `Apps/Dom/Inbox/ReaderLineView.swift`, `InboxRow.swift` — "Reading on this iPhone…"; "Waiting for your Mac" for a left or released letter.
- `Apps/Dom/Document/*` (summary area) — "Read on this iPhone with Mistral." / "Read on your Mac with Gemma 4." from `ReadWith`.
- `Apps/Dom/Reading/FakeReader.swift` — new, `#if DOM_TEST` only: `-DomReadingFake YES` returns a fixed valid answer; no network.
- `DomUITests/PhoneReadingTests.swift` — new: import on a fixture copy with the fake reader → renamed in Inbox, chip, "Read on this iPhone…" line; a claimed letter is not read twice.
- Docs: `inbox-and-filing.md`, `capture.md`, `.agents/skills/ui-tests/SKILL.md` (`-DomReadingFake`), CHANGELOG.

### P7 — Settings › Reading on the Mac and the iPhone
- `Apps/Dom/Reading/ReadingSettings.swift` — new: "Which AI reads your letters" (`OptionRow` + state `Chip` per AI), "Online AIs may read" (while an online AI is chosen), the "chosen, no key on this Mac/iPhone" row; on the Mac also the switch, wait picker and Reminders/Calendar rows moved from `SettingsView` unchanged.
- `Apps/Dom/Reading/KeySheet.swift` — new: "Add your Mistral key" / "Add your Claude key": secure field, Save key, "Get a key", what leaves, "This key reads the letters of everyone who uses this Dom folder.", "Online AIs read every folder except Health and Me papers. Change it in Settings › Reading.", cost line; errors in plain words.
- `Apps/Dom/Reading/OnlineFoldersView.swift` — new: excluded top folders (missing ones marked "not in your Dom folder"), Me papers as its own switch row, + Folder.
- `Apps/Dom/Settings/SettingsView.swift` — the two reading bodies become `ReadingSettings(...)`.
- `Apps/Dom/Mac/Reading/ModelSetup.swift`, `OllamaGuide.swift`, `ReadingRows.swift` — fold into the new rows; delete what is no longer used.
- `Apps/Dom/Explain/ExplainSettings.swift` — remove-key alert adds "Online reading with Claude stops." when Claude is the reader.
- `DomUITests/SettingsTests.swift` (reading tests), new `DomUITests/ReadingSettingsTests.swift` (iPhone): choose Mistral with the fake key → key sheet; remove key → falls back; folder list; Me papers switch; VoiceOver labels.
- Docs: `settings.md`, `screens.md`, CHANGELOG.

### P8 — First open on the Mac
- `Apps/Dom/Onboarding/ReadingSetupView.swift` — rewritten: options, Continue; download page or key page (reuses `KeySheet` content); Open at login row.
- `Apps/Dom/Onboarding/FirstRunView.swift` — the step follows the choice.
- `Apps/Dom/Root/*` (Mac root) — the choice sheet once per device for installs from before, keyed by a per-device `readingChoiceAsked` flag in `UserDefaults` (not by `reading.json` missing, which another device may already have written), current reader selected.
- Docs: `inbox-and-filing.md` First open, `choosing-the-ai.md` → Built, `screens.md`, CHANGELOG.

## Steps

Order: **P1 ∥ P4 ∥ (P2 → P3)** (P2 and P3 both edit `ReadingRequest.swift`/`Seams.swift` neighbours, so in sequence) → **P5a** → **P5b** → then **P6a → P6b** in parallel with **P7** → **P8**. P7 and P8 start only after new-look Phase 1 is merged. Each phase is one PR. Checks: the contract's "changed" set while building; **full before merging P1 (folders), P2, P3, P5a, P6a, P6b (sorting) and the last phase**. Mac screens: builds + a run of Dom Test on the Mac + screenshots (DomUITests are iOS-only).

### P1 — Choice, gate, claims · risk: sends data to another service (the gate decides what may leave)
- [x] 1. `ReaderKind`, `ReadingChoice`, store; tests.
- [x] 2. `OnlineGate` in its order; stems; tests on made-up letters incl. false positives and a missing Health folder.
- [x] 3. `ReadClaim` with `Coordinated.create`, release, conflict versions (earliest wins), freshness; tests.
- [x] 4. `InboxWriter.beforeMove`; `ReadWith.place`; `ReaderState.needsKey`.
- [x] 5. `FolderEditor` rename hook; test.
- [x] 6. `dom-folder.md`, dom-folder rule.
- [ ] 7. Checks: fast; full before merge.

### P2 — Online readers and keys · risk: sends data to another service, secrets
- [x] 1. `OnlineMessages` + `OnlineSchema.strict` + enum cap; tests (made-up letters only).
- [x] 2. `OnlineReader` with key lookup (key / none / locked); never logs.
- [x] 3. `URLProtocol` test: key only in the auth header, body only messages and schema.
- [x] 4. `ProviderKey` (rename + Mistral + locked); Explain call sites.
- [x] 5. `guards.sh`, `AGENTS.md` principle, concurrency rule.
- [ ] 6. Checks: changed (`-only-testing:DomUITests/ExplainTests`); full before merge.

### P3 — Apple's AI · risk: none (on device)
- [x] 1. `ReadingBudget`, budgeted `ReadingRequest` with whole-prompt measuring; tests.
- [x] 2. `budget(for:)` default; `Sorter.ask` passes it and rebuilds on retry; router forwards.
- [x] 3. `AppleSchema` + tests (skipped where FoundationModels is missing).
- [x] 4. `AppleReader` with availability, token count, output reserve, `refused` / `notReady`.
- [ ] 5. Checks: changed; full before merge.

### P4 — Gemma 4 · risk: none (download only) · built on `feat/ai-gemma-builtin` (owner checks open)
1. Spike both loaders on the pinned files with a made-up letter; record the result in the PR. **Both fail → stop: no further P4 steps, Dom's own AI stays Qwen3, the owner is told.**
2. `BuiltInModel.gemma4` + `forThisMac`; tests.
3. `ReaderModel`: Gemma when complete; Qwen3 removed only after Gemma's first valid answer.
4. `mac-app.md` lines.
5. Checks: changed (macOS builds, a run, screenshots of the download states). Owner check: the 6.8 GB download and one reading.

### P5a — Sorter · risk: sends data to another service
- [x] 1. `ReadingPlan` + tests for every row.
- [x] 2. Router by Dom ids; `localOnly`.
- [x] 3. Sorter: two readers; local-only for number, card, tidy, topic steps; claims (grace, conflict, release, stale); gate; error mapping; `kind`.
- [x] 4. The privacy test across every path; claim and gate tests.
- [x] 5. Sorter rule.
- [ ] 6. Checks: changed; full before merge.

### P5b — Mac app wiring · risk: sends data to another service, secrets
- [x] 1. `ReadingChoiceModel`.
- [x] 2. `ReaderModel`: both routers, Apple during download, first `reading.json`, no key here → local.
- [x] 3. Menu words; preferences migration.
- [x] 4. Docs to Built; CHANGELOG: "Dom can read with its own AI, Apple's AI, or Mistral or Claude with your own key."
- [ ] 5. Checks: changed (macOS builds, run with Apple's AI and with a fake online key in Dom Test, screenshots).

### P6a — Sorter on iOS · risk: sends data, moving people's data (the iPhone renames in Inbox and carries out filing requests)
- [x] 1. `project.yml`; iOS build of `DomSorting`.
- [x] 2. `SorterScope.claimed` with release and waits.
- [x] 3. Scope tests + privacy test in scope.
- [x] 4. `AGENTS.md` layers.
- [ ] 5. Checks: changed (Dom/DomTest iOS Simulator builds); full before merge.

### P6b — iPhone reading in the app · risk: sends data, secrets, moving people's data
- [x] 1. `PhoneReader`; claim through `beforeMove` at scan, import, share drain; resume fresh own claims.
- [x] 2. Inbox line, row words, letter page line.
- [x] 3. `FakeReader`, `PhoneReadingTests`.
- [x] 4. Docs, ui-tests rule, CHANGELOG: "Your iPhone reads a letter right after you scan it, when you use an online AI or Apple's AI."
- [ ] 5. Checks: changed (`-only-testing:DomUITests/PhoneReadingTests -only-testing:DomUITests/InboxFlowTests`); full before merge.

### P7 — Settings › Reading · risk: secrets (key entry), sends data (turns it on, sets folders)
- [x] 1. `ReadingSettings` per platform; state chips; selection in Dom blue; the "no key here" row.
- [x] 2. `KeySheet` with the household and folders lines.
- [x] 3. `OnlineFoldersView` with Me papers switch and missing folders.
- [x] 4. `SettingsView` call sites; fold/delete old reading rows.
- [x] 5. Explain remove-key line.
- [ ] 6. UI tests (iPhone) + Mac run and screenshots (light, dark, largest text on iPhone).
- [x] 7. Docs, CHANGELOG.
- [x] 8. Checks: changed (`-only-testing:DomUITests/ReadingSettingsTests -only-testing:DomUITests/SettingsTests -only-testing:DomUITests/ExplainTests -only-testing:DomUITests/AccessibilityAuditTests`; macOS builds).

### P8 — First open on the Mac · risk: secrets (key entry), sends data (the choice)
- [x] 1. `ReadingSetupView` rewrite; Continue writes the choice, names this Mac the reader, starts the download only for Dom's own AI.
- [x] 2. Once-per-device sheet on the `readingChoiceAsked` flag.
- [x] 3. Docs, CHANGELOG.
- [ ] 4. Checks: changed (macOS builds, a run, screenshots of every page in light and dark); full before the last merge.

## Decisions
1. Choice, readers, household sync, read once, online folders, Settings listing every AI — **mine** (decision `2026-12-16-choose-your-ai`, items 1–8).
2. New screens in the new look — **mine** (decision `2026-12-16-new-look`).
3. Learning rules from online answers waits — **mine** (decision item 9).
4. The choice lives in `.dom/reading.json` — **agent's**; hard to undo once households rely on it.
5. Claims in `.dom/claims/`, written before the PDF lands, Mac grace period, earliest claim wins, never deleted, 30-minute staleness — **agent's**; hard to undo (a file format other devices read).
6. Online readers only for the first read and Read again; everything else local-only by construction — **agent's**.
7. Gate order: known folder → certain walk → stems — **agent's**.
8. Gemma 4 = `mlx-community/gemma-4-12B-it-4bit` @ `73bcf090…` (6.8 GB), with a stop rule — **agent's**.
9. ≤ 8 GiB memory → Qwen3 4B — **agent's** (decision item 3).
10. Me papers is its own switch, found by word stems — **agent's**.
11. Mistral model pinned to a dated Mistral Medium id at build time — **agent's**.
12. The iPhone reuses the `Sorter` in a claimed scope; cards, Read folder again, Tidy up and rule upkeep stay on the Mac — **agent's**.
13. Ollama in Settings always, in first open only when found — **agent's** reading of decision items 1 and 8.
14. First-open sheet once per device for existing installs — **agent's**.

Owner's answers at the morning gate (17 Dec 2026, "ok to all 8"):
15. A new letter with no rule, no known folder and none of the stems goes online when the choice is online — follows decision item 7 (all folders except Health and Me papers); the key page says so — **mine (owner, 17 Dec)**.
16. Word stems wide, privacy first (some false positives read locally) — **mine (owner, 17 Dec)**.
17. Keys stay `WhenUnlocked`; a locked device waits — **mine (owner, 17 Dec)**.
18. A Mac without the key, while the choice is online, reads locally — **mine (owner, 17 Dec)**.
19. Qwen3 removed automatically after Gemma 4 answered once — **mine (owner, 17 Dec)**.
20. Claude reads with Sonnet 5.5, the same model as Explain (about 1–2 cents a letter; Haiku 5.5 is about 20× cheaper and weaker) — **mine (owner, 17 Dec)**.
21. The key page says one person's key reads the household's letters — **mine (owner, 17 Dec)**.
22. Mistral Medium 3.5 (`mistral-medium-3-5`) for now; switch to Mistral Large 4 before Medium 3.5 retires on 30 Apr 2027 — **mine (owner, 17 Dec)**.
23. Files shared from other iPhone apps stay unclaimed for now — **mine (owner, 17 Dec)**.
24. The places sent to an online AI leave out every excluded folder and everything inside it (Health, its subfolders, any folder the person excluded); a letter whose best place would be excluded already never goes online — **mine (owner, 17 Dec)**.
25. Qwen3 4B (when on disk) stays behind Gemma 4 until Gemma's first valid answer: a Gemma load or answer failure reads that letter with Qwen3, Qwen3 reads until Dom opens again, and Settings › Reading and the menu say so; Qwen3 is removed only after Gemma's first valid answer — **mine (owner, 17 Dec)**.

## Deviations
- P4, spike: no Metal Toolchain on the build Mac, so the spike was read and partly run instead of a full load: `mlx-swift-lm` 3.33.0 maps `model_type: gemma4_unified` (the pinned repo's) to `Gemma4Model` in `LLMModelFactory`, whose `sanitize` skips the vision and audio weights and names this repo; every weight key in the pinned `model.safetensors.index.json` maps onto that module tree; `config.json` decodes into `Gemma4TextConfiguration`; swift-transformers 1.4.0 loads the pinned `tokenizer.json` (byte fallback, 262,144 tokens, matching the model) and renders `chat_template.jinja` with system and user turns. Loader picked: `LLMModelFactory`, as for Qwen3, so `BuiltInReader` keeps its loader. Not proven: a load on Metal, one answer, memory — owner checks.
- P4: the plan's 6,773,372,848 B total counted `.gitattributes` and `README.md` (1,654 B), which Dom doesn't fetch; the nine model files are 6,773,371,194 B, still 6.8 GB.
- P4: "one valid answer" = Gemma's answer is a JSON object (`BuiltInModel.isValidAnswer`); the guided generation holds it to the reader's schema. No state is kept: if Dom quits first, the next valid answer removes Qwen3.
- P4: on a Mac that still has Qwen3 4B, Settings › Reading offers "Get Gemma 4…" beside the Qwen3 that reads (`BuiltInModelRow` follows the own model's files). Without it, Get model shows only while nothing can read, and a Qwen3 Mac would never move to Gemma 4.

## Assumptions
- A1. With no Mac in the household, card reading of filed letters, Read again, Read folder again, Tidy up and number questions wait for a Mac (no local reader on the iPhone for those steps unless Apple's AI is on). A later round.
- A2. Open at login stays on the first-open reading page as one row (not in the mockup; without it the Mac stops reading after a restart).
- A3. Online readers get the same prompt and folder choices as local ones; quality is checked by the owner.
- A4. Removing the chosen provider's key falls back to Apple's AI on that device, else Dom's own AI.

## Deviations
P1 (coder's calls, file formats as in decisions 4 and 5):
- `InboxWriter.write(named:into:_:beforeMove:)`: `beforeMove` is `(URL) -> Void`, not throwing, and comes after `make`. A throw would lose the scan (the temp file is removed); the caller notes in the closure whether its claim was written.
- Claims live in `ReadClaimStore` (in `ReadClaim.swift`): `find(id)` → `.claim(winner)` / `.downloading` / `.none`; released claims are left out before the earliest wins, and a conflict version not yet on this device means `.downloading`. `create` returns `false` when a file or placeholder is there. `release(claim, for:)` throws `ReadClaimError.notOwnClaim` unless the file holds exactly that claim. A released claim's file still blocks `create`, so P5a reads `create == false` with `find == .none` as "no claim: read".
- `ReadPlace` (`iPhone` / `mac`) is one enum for `ReadWith.place` and `ReadClaim.device`.
- `reading.json` conflict versions: the one changed last wins (`ConflictVersions.mergeAndResolve`), keeping every version's exclusions (review fix: a conflict never lets more go online). Claims' conflicts are never resolved.
- The rename hook is two steps, so an excluded folder is never off the list: `ReadingChoiceStore.addRenamed` before the move (throws only while the file is still coming from iCloud, which stops the rename), `removeRenamed` after. Renaming Health keeps Health on the list as well, so the health words keep applying ("even if renamed"); Settings shows it missing until the person removes it.
- The gate spells umlauts out (`ä` → `ae`, `ß` → `ss`) instead of dropping the dots, so "Ärztin" and "Aerztin" both match, and also checks the form with the dots dropped ("Fuhrerschein", review fix); it also joins words split by a hyphen at a line end and collapses white space ("residence\npermit"). `OnlineGate.check` takes the certain walk's folder as input (`Doors` is in `DomSorting`); P5a passes `Doors.certain(text:).path.folder`.
- `ReaderState.needsKey` also needed an Inbox line (`ReaderLineView`, exhaustive switch): "The chosen AI needs your key on <Mac>. Add it in Settings there." P7 may reword it.

P2 (coder's calls):
- **Owner check, Mistral model:** pinned `mistral-medium-3-5` (Mistral Medium 3.5, 26.04), the newest Mistral Medium on Mistral's models page on 2026-12-16. Its id is versioned but not date-stamped (no dated Medium id is newer than the retired `mistral-medium-2508`). Mistral lists it as deprecated since 2026-10-31, retiring 2027-04-30, with Mistral Large 4 (26.10) as its replacement; Large 4's API id wasn't shown. Moving to Large 4 changes cost and quality, so it's the owner's call before release; it is one constant (`MistralMessages.model`).
- `OnlineSchema.maxEnum` stays 100: neither Mistral's structured-output page nor the Anthropic docs name an enum limit.
- `OnlineReaderError` has two more cases: `noAnswer` (a refusal, empty or unreadable answer: a failed answer, counts as an attempt) and `failed(status:)` (any other status, a redirect, an unknown network error). Cancellation comes back as `CancellationError`. P5a maps both like a bad answer.
- `KeyLookup` lives in `DomCore` (`KeyLookup.swift`), not `DomSorting`: the app's `ProviderKey` returns it on iOS, where `DomSorting` isn't linked until P6a. Its description names only the case, never the key.
- Mistral requests also send `max_tokens: 4096` (as Claude's), so a runaway answer can't cost more. Mistral's content may come as text chunks; they're joined.
- Mistral key check also refuses a Claude key (`sk-ant-…`), so an Anthropic key is never sent to Mistral. `hasKey` counts a key on a locked device as saved.
- Explain: a locked device is a new `ExplainError.keyLocked` ("Unlock your iPhone to use this.", on the Mac "Unlock your Mac to use this.", Try Again).
- Both readers refuse redirects (`NoRedirects`, now shared with `OllamaClient`), so a key never follows one. `installedModels()` returns the reader's Dom id only while a key can be read.

P3 (coder's calls):
- `measure` is a field of `ReadingBudget` (`@Sendable (String) async -> Int`), not a parameter of the request: FoundationModels' `tokenCount(for:)` is async, so `ReadingRequest.fittedUserMessage(text:)` is async too; `userMessage(text:)` stays sync and cuts only by characters. The measured prompt is the instructions, the schema as JSON and the letter message; Apple's own schema encoding differs a little, so the count is close, not exact. A prompt that still overflows ends as `AppleReaderError.refused`. `ReadingBudget` is not `Equatable` (it holds a closure).
- Token counting is the model's own on 26.4 and later (`SystemLanguageModel.tokenCount(for:)`), an estimate (characters / 3) on 26.0–26.3. The context size is `SystemLanguageModel.contextSize` (4,096 on 26.x, the model's own on 27); 800 output tokens reserved and set as `maximumResponseTokens`; sampling greedy.
- "Most used places": `ReadingRequest(placeUses:)` counts the letters filed in each place (`DocumentDetails.folder`, exact path). Ranking is `budget.ranksPlacesByUse` (off in `.full`, so a Mac with more than 100 places keeps today's list order); the small budget keeps 40 places and 1,000 end characters.
- Apple's schemas have no null type: a nullable or not-required field becomes an optional property, and `AppleSchema.withNulls` (pure, not behind `canImport`) writes each missing field as null, since `ModelAnswer.validate` wants every field. Properties follow the schema's `required` order (the order the model writes them; not observable in a test).
- `AppleReader.swift` compiles on both platforms, but `DomSorting` is not linked on iOS until P6a: `AppleAvailability` (ready / turn on Apple Intelligence / not on this device / getting ready) is always there; the reader and its errors sit behind `#if canImport(DomSorting)` and appear on iOS once P6a links it. No `#available(26)` guards: both app targets deploy to 26; `#available(27)` guards only the new error types.
- Errors: `AppleReaderError.refused` (guardrail, refusal, context too long, unsupported language or schema, unreadable answer) and `.notReady` (unavailable, assets missing, rate limited, another request running). A timeout is a race with `Task.sleep` that throws `OllamaError.timeout`, the one `Sorter.ask` already counts as `modelTimeout`. P5a maps the two Apple errors (refused: a failed answer, counts as an attempt; notReady: wait, no attempt).
- A rebuilding retry sends the same system and letter messages plus the problem, never the earlier answer; Apple's reader joins all user messages into one prompt and ignores assistant messages.
- Swift Testing can't mark a test `@available(macOS 26)` in a package that builds for macOS 15: the FoundationModels tests guard on `#available` in their bodies.

P5a (coder's calls):
- **Apple's errors:** `AppleReaderError` (`refused`, `notReady`) moved from the app into `DomSorting` (`Seams.swift`); the app's `AppleReader` throws it, so the Sorter maps it without seeing FoundationModels. Apple's model id is `ReaderKind.appleModel` in `DomSorting` (`AppleReader.id` points at it).
- **A locked device waits:** `MistralReader`/`ClaudeReader.installedModels()` now list their id while a key is saved, locked or not (P2 listed it only while readable), so `ReadingPlan` picks the online reader and `answer()`'s `keyLocked` makes the queue wait. No key at all → not listed → the letter is read locally (decision 18); `noKey` from `answer()` (a key removed meanwhile) → `needsKey`.
- **Unreadable claims:** `ReadClaimStore.Found` gains `.unreadable` (a claim file or conflict version that doesn't decode); the Sorter leaves the letter, never reads it as no claim. `dom-folder.md` and the dom-folder rule say so.
- `ReadingPlan.reader(choice: ReaderKind?, place: ReadPlace, ready: Ready, gate:)`; `Ready(installed:ollamaChosen:)` is built from the full router's `installedModels()` and `choice.ollamaModel` (Gemma before Qwen3, Apple by its id, keys by the online ids, the Ollama model as `ReadingEngine.ollamaModel` picks). A `nil` reader (not chosen, or unknown to this build) reads locally. `macReader` isn't used. `ReadingPlan.localReader(place:ready:)` is the local order, for `SorterSettings.localModel`.
- Waits: `wait(.ollama)` → `SorterActivity.waitingForOllama`; `noLocalReader`, `appleUnavailable` and `download` → `SorterActivity.noLocalReader` (`ReaderState.modelNotInstalled` in `sorter.json`). Both apps got words for `needsKey` and `noLocalReader`; P7 may reword them.
- `ReadingEngine.available/choose/offersDownload/model` stay: the app still uses them until P5b moves `ReaderModel` to `ReadingPlan`; P5b deletes what is then unused.
- With no `SorterSettings.choice` (Dom Sorter; Dom on the Mac until P5b) the old single-model path stays: `settings.model`, no gate, no claims, and an online id is refused (`chooseModel`), since online reading needs the household's exclusions. Number, card, tidy and topic steps go through `localReader` + `localModel` in both paths; today's apps pass the same reader and model (Dom: `ModelRouter.localOnly` over the same locals and Ollama).
- `localModel()` refuses an online or cloud id, so those steps skip rather than reach `OnlineNotAllowed`. A topic question inside a first read with no local model: the door's folder stands.
- Claims only on a first read; Read again (the letter has details, which the iPhone never reads) doesn't claim. Claims need the reader identity (Dom Sorter has none: no claims). The Mac's claim stays when the plan then waits (e.g. a health letter with no local reader); P6a may release it.
- The gate's known folder for Read again is the letter's folder, or in Inbox its suggested folder. Exclusions are the settings' choice joined with `reading.json` read at the gate, so a folder kept offline on another device counts before this Mac's settings catch up.
- The grace period sets `filesWaiting`, so the follow-up rescans every 5 s until it ends.
- `ModelRouter`: the full `init(locals:apple:mistral:claude:ollama:)` and `ModelRouter.localOnly(locals:apple:ollama:)`; an online id with no reader set throws `OnlineNotAllowed`, Apple's id with no reader `AppleReaderError.notReady`.

P5b (coder's calls):
- **Wait words:** `SorterActivity.waitingForAI(AIWait)` (`keyLocked`, `unreachable`, `appleNotReady`) replaces `waitingForOllama` for those errors; `isWaiting` gives it the same growing retry. `sorter.json` still writes `cannotReachModel` (no file-format change), so the iPhone's Inbox line still says "Open Ollama there" for these waits; P6b or P7 may add a state. Mac menu: "Unlock your Mac to continue.", "Can't reach the AI. Dom tries again in a moment.", "Apple's AI isn't ready yet. Dom tries again in a moment."
- `ReadingChoiceModel` is a plain `let` on `AppModel` (both platforms), not the lazy `unowned app` pattern: `ReaderModel` (a `let`) needs it at init. It holds no app; `changed` tells `ReaderModel` to update the Sorter. Exclusions are read by the Sorter from `reading.json`; the model's getters and setters come with P7's folder list. Every write reads the file fresh off the main actor and changes only the field picked (review fix), so a newer exclusion from another device is never replaced.
- Keys go through `ReadingChoiceModel`: `ExplainModel` uses its `claudeKey` and saves and removes through it, so removing Claude's key in Explain already falls back (A4) before P7's alert line. `ProviderKey.state` (saved / none / locked) asks the Keychain without reading the key.
- The first `reading.json`: `ReadingChoiceStore.create` (only when no file or placeholder is there) with `ReadingChoice.first(preferred:available:ollamaModel:)` (DomSorting, tested): what read before, else the old pick, else Dom's own AI. Written only by the named reader, after Ollama was checked. `macReader` is not written (nothing reads it).
- Until P7, Settings › Reading keeps the Model menu and Ollama guide; a pick there writes the household's choice (`ReaderModel.read(with:)`, `ReadingChoiceModel.chooseOllama`). With Apple's AI or an online AI chosen, that menu shows no selection.
- `ReadingEngine.choose` and `.model` deleted; `available`, `offersDownload`, `ollamaModel` and `guide` stay for the Model menu and guide.
- `ReaderModel` sends the Sorter only a changed `SorterSettings` (each update starts a pass). The menu adds "Reads with <name>" under the state.
- Type-checking: the macOS builds of Dom and Dom Test with `-IDEBuildingContinueBuildingAfterErrors=YES` compile every Swift file of both app targets; only the MLX Metal steps fail (no Metal Toolchain here).

P6a (coder's calls):
- `SorterScope` replaces the Sorter's `reader:` parameter: `.everyLetter` (Dom Sorter), `.namedReader(identity)` (Dom on the Mac), `.claimed(installID:)` (the iPhone).
- iOS build: `ThumbnailMaker` uses UIKit's picture on iOS; Finder tags (`SuggestionTag`, `LabelTags`) are macOS-only in `DomCore`, so their calls in `Sorter`, `PathUpkeep`, `RuleUpkeep` and `RequestFiling` sit behind `#if os(macOS)`. The claimed scope also skips tags at run time (testable on the Mac) and leaves `done.tagged` open, so the Mac tags the letter on its next pass. A filing request the iPhone carries out still marks the filed letter `tagged` (as on the Mac); the Mac's path upkeep mirrors its labels.
- "A Mac reader is fresh" = `sorter.json` names a reader, was written in the last 30 minutes (`ReaderStatus.isOn`) and isn't paused or off. A fresh Dom Sorter heartbeat stops the iPhone's pass (`oldSorterReading`).
- The iPhone never reads a letter with a released claim (its own or another's) nor another install's claim, fresh or stale; its own stale claim is left for the Mac. The Mac keeps reading over a stale claim (plan: "lets the named Mac read it").
- The iPhone also releases its claim when `ReadingPlan` says `.leave` before the text is read (no key and no Apple's AI any more), not only after the gate.
- **Carried-forward fix (owner-visible):** with the choice online and nothing local on a Mac, a letter the gate keeps local no longer blocks the queue: it is held for the pass (`heldForLocal`) and the others are read. The pass ends as `SorterActivity.waitingForLocalReader(letters:)` (menu: "1 letter stays off the online AI and waits for an AI on this Mac. Set one up in Settings › Reading."), written as `modelNotInstalled` in `sorter.json` (no file-format change). An allowed letter that can't be read at all still blocks the queue (`noLocalReader`). On the iPhone such a letter is released for the Mac.
- Review fixes: the iPhone treats details still in iCloud (their placeholder) as details, so a letter another device read is never read again; in the claimed scope with no household choice it reads nothing (no claim, no read); it starts a read on its own claim only while the claim stays fresh for two more answers (`phoneMayResume`), so the Mac never takes over mid-read. A letter the Mac holds for a local reader keeps the Mac's claim on purpose: no other device reads it either way.
- `SorterGateTests`' privacy test runs the Mac's whole pass in both places (`wholePass:`); `SorterClaimedScopeTests` repeats it in the claimed scope, where the online reader sees only allowed first reads and the card, tidy and Read again steps ask nobody.

P6b (coder's calls):
- **Share → Dom on the iPhone isn't claimed:** on iOS the share extension writes straight into Inbox (the share queue is the Mac's), and it can't tell whether this iPhone can read. Such a letter is read by the named Mac, or by the iPhone when no Mac reads. A scan claims through `InboxWriter.write(beforeMove:)`; a Files import through a new `InboxWriter.addDropped(beforeCopy:)` (PDFs only; photos are the Mac's).
- `PhoneReader` (iOS) runs only while the household chose an online AI with a key on this iPhone (saved or locked) or Apple's AI ready here; otherwise its Sorter is paused and nothing is claimed. Its install ID uses the same `readerInstallID` default as the Mac. It passes when the folder is opened, after a scan or import, and on each refresh while Inbox has a letter being read (not while the sample letters are open). Background time only while a letter is read. No Ollama on the iPhone: a stand-in that lists nothing.
- `SorterStatus.reading` tells the iPhone which letter it reads, for its row. Asking iOS for the host name blocks on the network, so the claimed scope's Sorter skips it (it writes no heartbeat).
- No new `ReaderState` (no file-format change): the iPhone's Inbox line words follow the household's choice. Only an Ollama household (or none yet) hears "Open Ollama"; otherwise `cannotReachModel` says "Waiting for MacBook Air. It can't reach the AI right now." and `modelNotInstalled` names the letters kept off the online AI. The iPhone's own state wins while it reads or is stuck: "Reading on this iPhone…", "Mistral needs a working key on this iPhone. Check it in Settings › Reading.", "Can't reach the AI right now. Dom tries again in a moment." (`ReaderLine.Kind` gains three cases).
- Rows: "Reading on this iPhone…" while this iPhone reads the letter or holds its fresh claim; "Waiting for your Mac" when a claim was released. Found by reading the claims of letters being read on each refresh.
- Letter page: "Read on this iPhone with Mistral." / "Read on your Mac with Gemma 4." under the letter's date, from `ReadWith` (this/your by the device looking). `ReaderKind.name(of:)` is shared with the Mac menu.
- Review fixes: a refresh starts a pass only while the iPhone isn't reading, waiting for the AI or refused (the Sorter's own 5–60 s wait retries), so a busy or refusing AI isn't sent the letter every 10 seconds; a key added after a refusal starts a pass. No claim while the key is refused or locked, so those letters don't wait 30 minutes for the Mac. The iPhone's stuck lines show only while letters wait and not over the sample letters; a stuck iPhone's rows don't say "Reading on this iPhone…"; "Waiting for your Mac" only for a claim an iPhone released. `FakeReader` also needs `-DomFolderPath`.
- UI tests write `reading.json` into the fixture copy themselves; `-DomImport <path>` (Dom Test, fixture only) adds a file as the Files picker would.

P7 (Settings › Reading):
- Picking Mistral or Claude always opens the key page first, also when the key is already here (Claude's from Explain: "Read with Claude", no field), so what leaves, the household line and the folders are seen before any text goes out. Picking it there makes it the choice.
- Removing a key is a "Your keys" section (shown only with a key saved) with Remove… and a question; for the chosen AI the question says online reading stops and which AI takes over. An `OptionRow` is one button, so it can't hold a second one.
- The key page is presented by `SettingsView` (`ReadingSettings(keyFor:)`): a `.sheet` inside a list section closed the whole Settings sheet on the iPhone. The field isn't focused on open, so the keyboard doesn't cover what leaves.
- The folder line on the key page reads the list as it is ("…except Health and Me papers"), not fixed words. Cost lines: Mistral "Less than a cent a letter", Claude "About 1 to 2 cents a letter" (decision 20).
- `choose(.builtIn)` / `chooseOllama` also write `macReader`, so the iPhone's "Your Mac" picks the Mac's own AI again. Apple's AI can't be picked on a device where it's "Not on this Mac/iPhone".
- The iPhone keeps the Mac's read-only state under "Your Mac" (status, last letter, model, answers, Mac); "No: Ollama isn't running" became "No: can't reach the AI".
- `ExplainModel.hasKey` reads `ReadingChoiceModel`'s key state, so a key removed in Reading shows in Explain at once; Dom Test's fake keys are set up in one place (`ReadingChoiceModel`, `-DomExplainFake`, `-DomExplainNoKey`, new `-DomMistralKey`).
- `ModelSetup.swift` and `OllamaGuide.swift` stay until P8: the old first-run page still uses them; P8 rewrites it and deletes them.
- The mockup's "Reads right after you scan" on the iPhone rows waits for P6b (the iPhone doesn't read before it); P7 says "Only the letter's text goes out." / "On this iPhone, built in.". P6b can add it.
- Review fixes: reading.json changes are written one at a time (`lastWrite`), so two quick changes never read the same file and the second never gets lost; Explain's footer says a Claude key also reads the household's letters while Claude is the choice; Remove buttons are 44 pt with the visible word in their VoiceOver names.
- Mac: no local run or screenshots (no Metal Toolchain on the build Mac). The Mac app was type-checked with a scratch project that stubs `BuiltInReader` (MLX left out); CI "app · Mac" builds it for real.


P8 (first open on the Mac):
- One view, `ReadingSetupView(reader:done:)`, is both the first-run step and the once-per-Mac sheet (`ReadingChoiceSheet`, from `MacRootView`); its pages are the choice, the download and the key page (`KeyPage` with Use Claude Instead and Back).
- Continue names this Mac the reader only when no other Mac or Dom Sorter reads (their words show as the footer); taking over stays Read Here Instead in Settings, so a first open never silently moves the role.
- The flag `readingChoiceAsked` lives with the reader's preferences (`ReaderPreferences`, per Mac) and is set when the question shows, so closing the sheet also counts as asked. Not shown with the sample letters or while Dom Test takes window shots.
- Not Now (Escape) on the choice and key pages leaves without writing anything (review fix: a Mac without the household's online key had no way out). The selection follows the household's reader as it loads, only for options that can be picked here; Apple's AI only when ready.
- Dom's own AI downloads from first open only when this Mac becomes the reader; the meanwhile line names Qwen3 4B, Apple's AI or that letters wait, whichever is true.
- The download page names what reads meanwhile only when Apple's AI is ready; otherwise "New letters wait in Inbox until it's done."
- `ModelSetup.swift`, `OllamaGuide.swift` and `ReaderModel.offersDownload` deleted (no longer used). `ReadingEngine.offersDownload` in `DomSorting` stays (shared with the parallel P6 work).
- Mac: no local run or screenshots (no Metal Toolchain); type-checked with the stubbed scratch project, CI "app · Mac" builds it.

## Verification
- Every phase: fast checks (`solidvibes lint . && scripts/guards.sh && swift test --package-path Packages/DomCore`), then the changed builds and UI test classes in its steps; full set before merging P1, P2, P3, P5a, P6a, P6b and the last phase.
- Unit: gate order, stems on made-up letters incl. false positives; claims (race, conflict versions, release, stale, grace); reading plan; online bodies, strict schema, enum cap, answers and errors; key only in the auth header; **the privacy test on every model path in both scopes**; the claimed scope writes no `sorter.json`.
- Guards: guard 4 passes with exactly `ClaudeClient.swift`, `OnlineReader.swift`, `OllamaClient.swift`, `ModelFiles.swift` making network calls.
- UI (iOS simulator, made-up letters, fake reader): Settings › Reading states, key sheet, folder list, import → read on the iPhone, read once.
- Mac (Dom Test, `~/Documents/Dom Test`): builds, a run (Apple's AI reads a dropped sample; Dom's own AI download with Apple's AI meanwhile), screenshots of Settings › Reading and first open.
- **Owner only**: real Mistral and Claude keys in Dom Test on a few made-up letters (one request per provider with the real schema); the Gemma 4 download and a reading; Apple's AI on his iPhone; scan on the iPhone with the Mac asleep and see it read once; the "Read on…" line.

## Rule gaps
- `.agents/skills/sorter/SKILL.md`: two readers; claims and gate in the pass (applied in P5a).
- `.agents/skills/dom-folder/SKILL.md`: `reading.json` and `claims/` are Dom's own files; claims created only when absent, only their maker releases them, never deleted (applied in P1).
- `.agents/skills/concurrency/SKILL.md`: key as a `@Sendable` closure (applied in P2).
- `AGENTS.md`: the "only ClaudeClient sends" principle (P2) and the Factory `layers` line (P6a).

Owner calls 5 and 6 (17 Dec, coder's calls):
- Call 5: `ReadingRequest(excluded:)` drops every place under an excluded top folder after the `within` step, and the prompt's fixed examples that name Apartment's topics, Car/Insurance or the employer area are left out when that top folder is excluded. Only online readers get the exclusions; the local prompt is unchanged.
- Call 6: `BuiltInFallback` (DomSorting) wraps Gemma with Qwen3 while Qwen3 is complete and Gemma has not answered validly. A thrown error (load, timeout) or an answer that isn't a JSON object marks Gemma failed for this run; the router stops listing Gemma, so the Sorter reads with Qwen3; Remove… or a fresh download gives Gemma another chance. Known gap: the one letter Qwen3 reads in the failing call is recorded as read with Gemma 4.
