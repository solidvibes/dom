# Contributing

Dom is a personal project: one person's home organiser, published so others can read it and run their own copy. Issues are welcome. Pull requests are welcome once you have signed the Contributor Licence Agreement.

## Build

See [README.md](README.md): install `xcodegen` with Homebrew (Ollama is optional), then `scripts/run-app.sh` for the iPhone app in the Simulator. A device install needs your own `Config/Local.xcconfig`.

## Checks

These need Xcode 27 and `xcodegen`; nothing else:

```
swift test --package-path Packages/DomCore
xcodegen generate
xcodebuild -project Dom.xcodeproj -scheme DomSorterTest -destination 'platform=macOS' build
xcodebuild -project Dom.xcodeproj -scheme DomTest -destination 'generic/platform=iOS Simulator' build
xcodebuild -project Dom.xcodeproj -scheme DomTest -destination 'platform=macOS' build
xcodebuild test -project Dom.xcodeproj -scheme DomTest -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' -collect-test-diagnostics never
```

If you don't have that Simulator, use a name from `xcrun simctl list devices`. The live model tests run only with `DOM_TEST_MODEL=<model>` set and Ollama running.

`solidvibes lint .` also checks the docs and rules. It needs the Solid Vibes tool: https://solidvibes.dev.

## How the repo is worked

[AGENTS.md](AGENTS.md) holds the rules every change follows: what must never happen, the layers, the checks. Topic rules are in `.agents/skills/`. Why things are the way they are: `docs/decisions/`.

Never put a real letter, scan or personal detail in the repo. Test letters are made up.

## Licence and CLA

Dom is open source under the Apache License 2.0 ([LICENSE](LICENSE), [NOTICE](NOTICE)). Every pull request needs a signed Contributor Licence Agreement ([CLA.md](CLA.md)) before it can be merged. A bot comments on your first pull request; sign by replying with the sentence it shows. It gives the UG the rights in your contribution, so Dom can always be licensed as one piece. For contributions, the CLA applies instead of section 5 of the Apache License.

## Releasing

Sending the apps to App Store Connect uses [fastlane](https://fastlane.tools). Run these from the repo root after `bundle install`:

| Command | What it does |
|---|---|
| `bundle exec fastlane ios beta` | Builds the iPhone app and uploads it to TestFlight, internal testers only |
| `bundle exec fastlane mac beta` | The same for the Mac app |
| `bundle exec fastlane ios release` | Builds the iPhone app and uploads it to App Store Connect; not submitted for review, metadata and screenshots untouched |
| `bundle exec fastlane mac release` | The same for the Mac app |

Each lane runs `xcodegen generate`, archives the `Dom` scheme in Release, and sets the build number to the latest TestFlight build plus one (not committed). It builds with the bundle prefix `dev.solidvibes.dom`; the public default stays `app.dom`. To use your own app, change `STORE_PREFIX` in `fastlane/Fastfile` and the identifier in `fastlane/Appfile`.

Copy `fastlane/.env.example` to `fastlane/.env` (gitignored) and fill in:

- `ASC_KEY_ID`, `ASC_ISSUER_ID`: your App Store Connect API key
- `ASC_KEY_PATH`: absolute path to its `.p8` file
- `DOM_TEAM_ID`: the Apple Developer team that signs the build
