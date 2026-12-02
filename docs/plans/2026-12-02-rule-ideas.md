---
status: implemented
---

# Rule ideas: Dom offers rules it spots in your folders
**Date**: 2026-12-02
**Status**: Implemented 2026-12-02, approved 2026-12-02 (owner picked option C, 2 letters, To rules too, Just this once = No thanks)
**Touches**: docs/decisions/2026-12-02-rule-ideas.md, docs/how-it-works/inbox-and-filing.md, docs/how-it-works/settings.md, docs/how-it-works/dom-folder.md, docs/design/screens.md, CHANGELOG.md

One phase, one pull request. Options page: https://claude.ai/artifact/Tjwr75iZQMQQ8opeV9mUhj

## TL;DR
- `RuleIdeas.find` (DomCore) looks at filed letters' details: a sender (From) or addressee (To) with at least 2 letters, all inside one top folder, becomes an idea for their deepest shared folder. Skipped: names with fewer than 2 letters or digits, the most common addressee (the owner), a name a rule of the same kind already fits, and declined ideas.
- `.dom/rule-ideas.json` (schema 1): `declined`, a sorted list of keys `kind\tfolded name\tfolder path in lower case`. Conflict versions merge as a union. Older apps ignore the file; Dom Sorter never reads it.
- Inbox (iPhone and Mac, also when Inbox is empty): one card at the top. One idea: "Always put letters from Kestrel in Car?" with "4 letters from them are there already.", Always / No thanks; Always adds the rule at the bottom, says "Saved. Dom puts the next letter from Kestrel in Car." for 8 seconds. Several: "Dom has 3 rule ideas" with Review (opens Settings) / Later.
- Later: this device remembers the ideas it hid (`UserDefaults`), and the card comes back only when a new idea appears.
- The card waits while the filing question or Undo shows.
- Settings › Sorting rules (iPhone list, Mac Sorting tab): a Suggested section above the rules, each row "From Kestrel" / "Car · 4 letters" with Add and No thanks.
- Today's question: Just this once now declines that sender and folder.

## Constraints
- Rules: `AGENTS.md`; `.agents/skills/dom-folder/SKILL.md` (a new `.dom` file). Craft: `sv:accessibility`, `sv:writing`.
- On device only; nothing moves; Dom never adds a rule without a tap. Logs: none added.

## Checks
- `swift test` with new `RuleIdeasTests` (finding, skips, declined, union merge).
- Builds of Dom and DomTest for iOS and macOS; UI test classes `RuleOfferTests`, `SettingsTests`, `InboxFlowTests` plus a new `RuleIdeaTests` on the fixture (Kestrel's 4 letters in Car › Insurance and Car › Kestrel make one idea).
