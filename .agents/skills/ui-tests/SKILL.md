---
name: ui-tests
description: Use when running or changing the UI tests — DomUITests, `xcodebuild test`, `-only-testing:DomUITests/<Class>`, the simulator they run on, the test fixture in DomUITests/Fixture/Dom.
---

# Running the UI tests

> This rule covers: every `xcodebuild test` run of `DomUITests`, by a person, a session or an agent.

- Run them on your own clone of the simulator, never on the shared "iPhone 17 Pro Max". Two sessions on one simulator fail each other's tests: on 2026-12-02 two false failures came from that.
- Clone, run on the clone's ID, delete it after, also when the run fails:

  ```sh
  sim=$(xcrun simctl clone "iPhone 17 Pro Max" "Dom UI $$")
  xcodebuild test -project Dom.xcodeproj -scheme DomTest -destination "id=$sim" -collect-test-diagnostics never
  xcrun simctl delete "$sim"
  ```
