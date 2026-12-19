---
name: ui-tests
description: Use when running or changing the UI tests — DomUITests, `xcodebuild test`, `-only-testing:DomUITests/<Class>`, the simulator they run on, the test fixture in DomUITests/Fixture/Dom, `-DomReaderState`, `-DomReadingFake`, `-DomImport`.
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
- The fixture has no `sorter.json` and three letters being read (one a Heimschutz policy whose number is on the Lindenstr. 12 card, so the iPhone shows File in Insurance; one a Lichtwerke bill with a labelled total, pay-by day, recipient and IBAN, so it shows Payment details), so every default launch shows "No Mac reads your letters yet." under the greeting. A test that needs a reader state passes `-DomReaderState <kind>` (Dom Test, debug only), which writes a fresh `sorter.json` into the fixture copy at launch; never commit one, it would go stale.
- The filed HKV letter in Car and the two Kestrel letters in Car › Kestrel have short made-up saved texts that share "Schadenfreiheitsklasse", so Suggest rules on the HKV letter offers "Letters that mention Schadenfreiheitsklasse" (`SuggestRulesTests`).
- The filed Hausverwaltung Meier lease has a made-up saved text (`.dom/text/19305fb2….txt`, addressee Alex Example, the documented example IBAN DE89 3704 0044 0532 0130 00) for `ExplainTests` and the explain audit; search finds its words too. Explain tests pass `-DomExplainFake YES` (Dom Test's fake explainer, its own fake key in a device-only Keychain item), `-explainOn YES`, and `-DomExplainNoKey YES` or `-DomExplainFakeFailOnce YES` as needed; the network is never touched.
- `ReadingSettingsTests` write `.dom/reading.json` into the fixture copy before launch and pass `-DomExplainFake YES` too: Dom Test then uses device-only fake key items, a fake Claude key unless `-DomExplainNoKey YES`, and a fake Mistral key only with `-DomMistralKey YES` (removed at every other launch, so tests don't see each other's keys).
- `Fixture/Bills` holds two more made-up bills a test copies into the fixture copy (no labelled recipient; a saved second reading with another valid IBAN). `FixtureLetters.writeBills` writes them and the Inbox bill (`DOM_MAKE_FIXTURE_BILLS=1`).
- The fixture's Inbox holds a ready Sportverein Example letter to Jamie Muster with `forYou: asking` (`FixtureLetters.writeNotForYou`, no to-do or due date, so answering touches no Reminders or Calendar): Inbox has four ready letters, the "1 letter asks: Not for you?" line (`not-for-you-line`) and the question card (`not-for-you`); File all as suggested leaves it in Inbox.
- Dark mode: relaunch with `-DomDark YES` (Dom Test only; the app sets its colour scheme to dark). The simulator ignores `XCUIDevice.shared.appearance`: it reports dark while the app stays light.
- Every class that opens Search passes `-recentSearches "()"`, so a search remembered by an earlier test never shows under Recent.
- Typing a sender in Search first shows its suggestion ("Hausverwaltung Meier, sender, …"), whose label starts like the letter's card. To open the letter, match the card by more than the sender (`label BEGINSWITH "Hausverwaltung Meier" AND label CONTAINS "Lease"`).
- Don't wait for File all as suggested to know the Inbox is up: with four ready letters and the "Not for you?" card it starts below the fold. Wait for the "Ready to file" header.
- The fixture's Other holds the Me card (`Other/Me.md`: Alex Example, two addresses, an ID card the owner typed) and the made-up Meldebescheinigung it was filled from (`FixtureLetters.writeMe`), so Other's folder home has a card and a letter, and the Me page (`me-button`, rows `me-row`, sources `me-source`) has every group.
- Lists only hold rows near the screen. In the folder picker an open folder's last row (`new-folder-in-<path>`) and the rule sheet's fits line (`rule-fits`) often sit below the fold, and `InboxFlowTests` keeps Recent folders between tests, which pushes the tree down: scroll to them before tapping or asserting, never just wait.
- On a folder page a card row can start with a subfolder's name (Car's "Insurance, Kestrel …" card row above the Insurance subfolder). Match subfolders by `identifier == "subfolder"`, and cards by `card-title`; What goes here names cards too ("From your Lindenstr. 12 card").
- iPhone reading tests (`PhoneReadingTests`) write a made-up `.dom/reading.json` (Mistral) into the fixture copy and pass `-DomReadingFake YES` (Dom Test's fake online reader: a fixed made-up answer after 3 s, `-DomReadingFakeDelay <s>` for screenshots; no network, no key). `-DomImport <path>` adds a file outside the Dom folder to Inbox as the Files picker would, after the choice is read, so it is claimed for this iPhone; only into the `-DomFolderPath` fixture. Without a `reading.json` the iPhone never reads, so every other class is unchanged.
