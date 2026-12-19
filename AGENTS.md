# dom

## Project

Dom ("home" in Bulgarian): my personal home organiser for iPhone and Mac. Paper mail, PDFs and photos go into one inbox in my iCloud Drive; a local AI on my MacBook names and sorts them and puts what I have to do into Apple Reminders and Calendar. Built first for me; anyone can run their own copy.

Everything about the project lives in `docs/`. Start at `docs/README.md`. Why it exists and what must never happen: `docs/intent.md`. Decisions: `docs/decisions/`.

## Non-negotiables

- Documents stay on my devices and my own iCloud; a photo or PDF never goes to an outside service. Only text leaves, in two ways: "Explain this letter" (one cleaned letter, on my tap, after I see it; decision 2026-12-05-explain-a-letter-with-claude) and reading with an online AI and the person's own key, switched on by adding it, only for folders they allow (decisions 2026-12-16-choose-your-ai, 2026-12-19-mistral-reads-everything).
- Never delete or overwrite an original scan or document.
- In Inbox, Dom renames a letter once when it reads it; outside Inbox it renames or moves only on my own tap (Edit, File, Move to…, Tidy up) or from a list I approved (decision 2026-12-19-mistral-reads-everything), with Undo. Nothing is deleted or overwritten; moves fail rather than replace.
- Dom may create and update its own card files in top folders; it never deletes, never overwrites a file it didn't make, and only changes its own lines.
- Never pay, sign or reply for me; only remind.
- Apple's apps keep their data (Reminders, Calendar, Contacts); Dom shows and writes, never keeps a copy.
- Everything in English: file names, folders, to-dos.
- Clean and simple; capture now, sort later.
- Premium feel: Apple-award polish, native animations, Liquid Glass, haptics. Look: moving from Warm Studio to Dieter Rams × Trade Republic × OpenAI × Apple, screen by screen (decision 2026-12-16-new-look: neutral black, white and soft greys, bold titles and numbers, lots of space, one clear button, Dom blue #0066CC only as the to-do dot and selection); values in `docs/design/system.md`, screens in `docs/design/screens.md`

<!-- solidvibes:begin audience -->
<!-- solidvibes:generated from sv 0.1.12 (setup/templates/AGENTS.md). Made by solidvibes init; changes between these markers are replaced the next time it runs. -->
## Who we build for

The person in this conversation may not be a developer. Talk to them that way.

- Plain language, outcomes only. Ask who uses it, what they see, what they do next, what "done" looks like. Never ask a tech question.
- Tech choices come from `docs/stack.md`. Decide them yourself and explain one in a plain sentence when it matters ("Your data stays on the phone first, so the app works without internet"). A tech choice that touches a contract `risk` area is shown to them first, with a visual and that one sentence.
- Every decision gets a visual.
- Assume no knowledge of git, a terminal or any framework. Spell out each step, or do it yourself after saying what you will do.
- Say what you are about to do before you do it. One round at a time; group related questions.
- A choice comes as options, each saying what it means and what it costs later, recommended first. How this agent asks: `.solidvibes/agents.md`.
- Never estimate how long the AI takes; ask when they want it.
- Approved means go: don't ask before the obvious next step.
- Short by default, built for deciding. Lead with what needs their call and what happens next. Tables and lists over paragraphs, a few lines in all.
- Reports say what changed and how it was checked. Explanations only when asked; technical detail goes in the pull request for a reviewer.
<!-- solidvibes:end audience -->

<!-- solidvibes:begin routing -->
<!-- solidvibes:generated from sv 0.1.12 (setup/templates/AGENTS.md). Made by solidvibes init; changes between these markers are replaced the next time it runs. -->
## How every request is handled

Every conversation runs this way. No command needed.

1. **Understand.** First read the titles in `docs/decisions/` and `docs/intent.md`. If the request goes against one, say so with its date and reason ("On 3 March you decided X, because Y") and ask whether to change it; a change is a new decision. Then ask about outcomes, in plain language, until the goal is clear. Restate it in one line.
2. **Size it** with a first estimate: trivial, small, large, several streams, or a new project.
3. **Route.** Say in plain words what happens next, and wait for a go-ahead (except for trivial):

| The request | What happens |
|---|---|
| A new project, or `docs/intent.md` is missing or still the unfilled template (only its italic prompts), or the direction changed | `interview` |
| Unclear or open-ended; a product call; one new screen or a feel change on an existing app; website sections or user-facing words | `brainstorm` |
| The look of a whole new app: "how should the app look", "pick colours", a style for the app; or setup just finished on a new project | `design`, then `plan` |
| Clear and small: one obvious approach, a few files | `brief` (as a sub-agent when the agent has them) |
| "Update the docs" | `brief` |
| "Update everything", "upgrade Flutter", "bring the repo up to date": the tools and packages | `update` |
| "My disk is full", "free up space", "clean up disk": space on this computer | `cleanup` |
| Clear but large or several steps | `plan`; after approval, `/clear`, then `go` |
| Several ideas at once | one `brief` or `plan` per stream, one batched decision gate, then `go` for all of them |
| "Is it secure?", before a first release, or a change to sign-in, payments or personal data | `review` with the security lens, on the whole project |
| "Are the docs still true?" | `review` with the docs lens |
| A thought for later, not now | write one paragraph to docs/ideas/<slug>.md under a status: idea line, unless it is already parked; no plan |
| "Put it live", "release it", "merge it" | `release`, one go per step |
| "How does X work?" | answer directly from the code (trivial) |
| Trivial: a typo, a one-line fix, a question | just do it |
| "Hello", "good morning", "let's start", the start of a session | `hello` |
| "Bye", "good night", "done for today", "wrap up" | `bye` |

4. **Show visuals** for decisions, flows and screens (see Visuals). Every decision gets one.
5. **Building ends at green pull requests.** Merging, deploying and store releases go through `release`, and only on the owner's go, one step at a time. Never amend a pushed commit and never skip a commit hook; a blocked commit gets fixed, then committed again.
6. **Keep the handover current.** After a brief, a plan approval or a green pull request, update `.solidvibes/handover.md`: one line each under Done (at the top, newest first), Open and Next. Keep Open and Next to what is still in progress: drop finished items (a one-liner goes to Done), merge duplicates, at most about 8 lines each. A thought for later goes to `docs/ideas/`, not to Next. Done lines end up in the committed `docs/log/`, so they hold no secrets or personal data. Leave its `## Snapshot` section as it is.
7. **Follow the stack packs.** When `docs/stack.md` lists packs under `## Packs`, load the skill of each pack that covers the files you touch and apply its `## Overrides`. Local overrides win; say in one line when you apply one.
8. **Do each craft well.** The craft skills say how to do one discipline well on any stack: `brand` (logo, app icon, brand board), `design-system` (colours, type, parts), `accessibility` (everyone can use it), `security-basics` (sign-in, payments, personal data, secrets), `writing` (words people read), `visual` (every page that explains or decides something). Follow the one that covers the work, inside whichever step above handles it.
9. **Keep the docs true.** A change that makes a doc untrue fixes it in the same change, trivial ones included: a behavior fact, limit or intent goes to `docs/how-it-works/`, a code rule or gotcha to the rule in `.agents/skills/` (see `docs/CONVENTIONS.md`). Renames and refactors that change no behavior skip it.
10. **Learn from corrections.** A small correction fixes the thing in front of you; don't over-apply it. When one looks bigger than the moment (a taste, a dislike, a way of working) or its reason is unclear, ask once whether to keep it as a rule. On a yes, write it into this project's rules (`docs/CONVENTIONS.md` says where) straight away, and reread it before the next round.

Each backticked name is a skill. An agent without a skill loader reads it at `~/.agents/skills/<name>/SKILL.md`, where `solidvibes install` put it.

### Several ideas at once

1. **Split** the request into streams, one per independent outcome. First read the Factory contract (`## Factory` below; spec: `.solidvibes/factory-contract.md`); if it is missing, follow its missing-contract rule before anything else. Read enough of the code, the plans, `docs/` and the contract's `rules` to know what each stream touches. If a stream's goal is fuzzy, ask now: numbered questions, all streams in one message, with your recommendation per question. Otherwise don't ask; go.
2. **Plan or brief, per stream.** A plan when the stream makes decisions worth reading later: a new behavior, a data shape, a product call, several valid directions. A brief for fixes and adjustments that decide nothing for the future; brief streams go through `brief` (as a sub-agent where possible) and skip the planning step.
3. **Plan sub-agents**, one per plan stream, started together. Each runs the `plan` skill's Phases 1–4 and stops. It does not commit. Then start one fresh review sub-agent per plan from this thread (the `plan` skill's Phase 5), and send its findings back to that plan's planner to fix. It reports: the plan paths, a two-line summary each, the hard-to-undo decisions it made, its assumptions, every changed screen and state, the risk areas touched, and blocking questions.
4. **Commit the plans** together on a branch `plan/<date>-<slug>`.
5. **One decision gate.** One message, numbered across every stream and grouped by stream. Only what is the owner's to call: hard-to-undo decisions, assumptions made without direction, conflicts between plans, setup only the owner can do. Per item: the choice in one or two plain lines, a visual (each screen and state drawn separately), and your recommendation.
6. **Record the answers.** The owner answers per item (`ok`, `3: use X`, `drop 5`). Write each answer into the plans' `## Decisions` as **mine**. Ask again only about what is still open. Then `go` takes all the plans.
<!-- solidvibes:end routing -->

<!-- solidvibes:begin visuals -->
<!-- solidvibes:generated from sv 0.1.12 (setup/templates/AGENTS.md). Made by solidvibes init; changes between these markers are replaced the next time it runs. -->
## Visuals

Show visuals for decisions, flows and screens. Every decision gets one.

How depends on the agent: `.solidvibes/agents.md` says what each agent in use shows (a published page, a local HTML file, or a diagram in the chat). If that file is missing, write a local HTML file and say where it is.

Every page is made with the `visual` skill: it holds the method and the look. A short `## Look` section elsewhere in this file or in `CLAUDE.md` (one line, such as "accent #0055AA, headings in Georgia") sets this project's look.
<!-- solidvibes:end visuals -->

## Working style

- Lead with the answer or the change. Skip preamble.
- Be concise. Short, factual, true.
- Fix what was asked, nothing more. No unasked-for improvements.
- Never invent ratings, reviews, testimonials or user counts.

## Code principles

- Simplest approach that works. No speculative abstractions, feature flags or compatibility shims.
- Validate only where data comes in (user input, other services). Trust the code inside.
- No error handling for things that cannot happen.
- Delete unused code; don't comment it out.
- No comments unless the logic isn't self-evident.
- Never log secrets, tokens or personal data. Never put credentials in the code.
- Never log file names, document text or amounts; only short IDs.
- Only `ClaudeClient` (one cleaned letter I confirmed) and the online readers in `OnlineReader.swift` (a letter's saved text, only for allowed folders, only with my own key) send anything to a server outside my devices (guard 4 in `scripts/guards.sh`).

## Factory

- **layers** — `DomCore` ← `DomSorting` ← `Apps/DomSorter` (until it is retired); `DomCore` ← `Apps/Dom` (plus `DomSorting`: the reader on the Mac, the claimed-letters reader on the iPhone) and its extensions. `Apps/Shared` is plain source compiled into both Dom and the share extension, and imports `DomCore` only. A lower layer never imports a higher one.
- **checks** — fast: `solidvibes lint . && scripts/guards.sh && swift test --package-path Packages/DomCore` · changed (while building, the default): fast plus the builds of what changed, plus `xcodebuild test … -only-testing:DomUITests/<Class>` for only the UI test classes that cover the changed screens · full (only before merging, or when shared parts change: folders, sorting, the letter screen; the owner wants slim checks, it is an app for one person): fast plus `xcodegen generate && xcodebuild -project Dom.xcodeproj -scheme DomSorter -destination 'platform=macOS' build && xcodebuild -project Dom.xcodeproj -scheme DomSorterTest -destination 'platform=macOS' build`, then for each of the schemes `Dom` and `DomTest`: `xcodebuild -project Dom.xcodeproj -scheme <scheme> -destination 'generic/platform=iOS Simulator' build` and `xcodebuild -project Dom.xcodeproj -scheme <scheme> -destination 'platform=macOS' build`, then `xcodebuild test -project Dom.xcodeproj -scheme DomTest -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' -collect-test-diagnostics never` (UI tests on a copy of the made-up letters in `DomUITests/Fixture/Dom`) · needs `solidvibes` on PATH (in Claude Code the plugin puts it there), `xcodegen` and Xcode 27
- **codegen** — `project.yml` → `xcodegen generate` (Dom.xcodeproj, not committed)
- **run** — `xcodegen generate && xcodebuild -project Dom.xcodeproj -scheme DomTest -destination 'platform=macOS' -configuration Debug -derivedDataPath build build && open "build/Build/Products/Debug/Dom Test.app"` (Dom Test on the Mac reads too: Settings › Reading); needs Ollama running; the test app uses `~/Documents/Dom Test` (picked in the app) and the "Dom Test" list and calendar, never the real ones; never run the prod scheme locally; Dom Sorter Test is the older way (`-scheme DomSorterTest`, `Dom Sorter Test.app`) · the app: `scripts/run-app.sh` runs Dom Test in the iPhone 17 Pro Max simulator with `-DomFolderPath` on a fresh copy of `Samples/Dom` (the made-up US household of the sample letters and screenshots; the UI tests keep their own in `DomUITests/Fixture/Dom`); never the prod scheme, never the real folder
- **plans** — `docs/plans/YYYY-MM-DD-<slug>.md`
- **docs** — behavior: `docs/how-it-works/` · direction: `docs/direction/` · which goes where: `docs/CONVENTIONS.md` · changelog: `CHANGELOG.md` under `## Unreleased`, one plain sentence
- **rules** — always-on: `AGENTS.md` · topic: `.agents/skills/*/SKILL.md`; a skill applies when the change touches what its description names
- **risk** — sign-in and accounts, payments, deleting or moving people's data, anything that sends data to another service, secrets
- **ships** — macOS: `build/DomSorter.zip` (`scripts/export-sorter.sh prod`) and `build/DomSorterTest.zip` (`scripts/export-sorter.sh test`), notarised, installed on this MacBook
- **sandbox** — none
- **stack** — `docs/stack.md` (blank 0.1.0)
- **harness** — none
