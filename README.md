<p align="center">
  <img src="site/public/icon.png" width="96" height="96" alt="Dom app icon">
</p>

<h1 align="center">Dom</h1>

<p align="center">
  <b>Snap a letter. Dom names it, files it, and reminds you what to do.</b><br>
  A home organiser for iPhone and Mac. Your documents stay in your own iCloud, and you choose the AI that reads them.
</p>

<p align="center">
  <a href="https://apps.apple.com/app/id6841662757"><img src="https://tools.applemarketingtools.com/api/v2/badges/download-on-the-app-store/black/en-us" height="48" alt="Download on the App Store"></a><br>
  For iPhone and Mac · <a href="https://dom.solidvibes.dev">dom.solidvibes.dev</a>
</p>

<!-- TODO: screenshots -->

<p align="center">
  <a href="https://dom.solidvibes.dev">Website</a> ·
  <a href="docs/README.md">Docs</a> ·
  <a href="LICENSE">Apache 2.0</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

*Dom* is Bulgarian for "home". Used by its author on one iPhone and one MacBook since November 2026.

## What you get

| You do | Dom does |
|---|---|
| Scan a letter, share a PDF, or drag files onto Inbox | Puts them in one **Inbox** in your iCloud Drive |
| Nothing | Reads the text with the AI you choose (Mistral or Claude with your own key, or Dom's own AI on your Mac) and gives each file a clear name: `2026-11-02 · HKV · Car insurance · Renewal.pdf` |
| Check the suggestion, tap **File** | Moves it into your folders; each folder gets a home page (the car's plate, the insurance end date, the notice period) |
| Nothing | Puts bills into **Reminders** and deadlines into **Calendar**. Dom never pays, signs or replies for you |
| Write a rule once ("letters from HKV go to Car › Insurance") | Follows it from then on, before the model's guess |

## How it works

```mermaid
flowchart LR
    subgraph iPhone["iPhone · Dom"]
        Scan["Scan or Share"]
        App["Inbox · Upcoming<br/>Folders · Search"]
    end
    subgraph iCloud["iCloud Drive › Documents › Dom"]
        Inbox["Inbox/"]
        Folders["Car/ · Apartment/ · Work/ …"]
    end
    subgraph Mac["Mac · Dom (menu bar icon)"]
        Read["Read the text<br/>(Apple Vision)"]
        Model["The AI you choose<br/>(on your Mac, or Mistral or<br/>Claude with your own key)"]
    end
    Apple["Reminders<br/>and Calendar"]

    Scan --> Inbox --> Read --> Model
    Model -->|"name, folder, labels"| App
    Model -->|"to-dos, deadlines"| Apple
    App -->|"you tap File"| Folders
    Apple --> App
```

## What Dom never does

| Never | Because |
|---|---|
| Send a photo or PDF to an outside service | It is your mail. Only a letter's text leaves, and only with your own key: to Mistral or Claude when you choose one to read, to Claude when you tap Send in Explain. Health and ID papers stay on your devices unless you allow them |
| Delete or overwrite an original | Outside Inbox, renames and moves happen only on your tap or from a list you approved, with Undo; moves fail rather than replace |
| Keep its own copy of your reminders or calendar | Apple's apps keep their data; Dom shows it and writes to it |

The full list, and why: [docs/intent.md](docs/intent.md).

## Or build it yourself

You need a Mac with an Apple chip, **macOS 26** and **Xcode 27** (or later), and [Homebrew](https://brew.sh). Reading letters on the Mac uses your [Ollama](https://ollama.com) if you have it; otherwise Dom can download a small model itself (Qwen3 4B, 2.3 GB), and asks first.

**1. Get the tools**

```bash
brew install xcodegen
```
```bash
xcodebuild -downloadComponent MetalToolchain
```

**2. See the app, on made-up letters.** No Apple developer account needed.

```bash
scripts/run-app.sh
```

It builds **Dom Test**, copies the made-up letters from `Samples/Dom` to a fresh folder, and opens it in the iPhone Simulator.

**3. Try Dom on your Mac.** **Dom Test** uses its own "Dom Test" list and calendar, never your real ones. No team ID needed; the build signs to run on your own Mac.

```bash
xcodegen generate && xcodebuild -project Dom.xcodeproj -scheme DomTest -destination 'platform=macOS' -configuration Debug -derivedDataPath build build && open "build/Build/Products/Debug/Dom Test.app"
```

Choose a Dom Test folder (copy `Samples/Dom` for made-up letters), turn on reading in Settings › Reading, drop a PDF into its Inbox and watch it get a name.

**4. Run it for real.** Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` (gitignored) and fill in your team ID and your own reverse-domain prefix:

```
DEVELOPMENT_TEAM = <your team id>
DOM_BUNDLE_PREFIX = com.example.dom
```

Run `xcodegen generate`, open `Dom.xcodeproj`, and run the **Dom** scheme on your iPhone (iOS 26+) and Mac. Dom Sorter, the older menu bar app, still builds with `scripts/export-sorter.sh`. Step by step: [docs/how-it-works/sorter.md](docs/how-it-works/sorter.md).

## What's where

| Folder | What |
|---|---|
| `Apps/Dom/` | The iPhone and Mac app (on the Mac it also reads new letters) |
| `Apps/DomShare/` | Share → Dom on the iPhone and the Mac |
| `Apps/DomSorter/` | Dom Sorter, the older Mac menu bar app that reads new letters (kept until it is retired) |
| `Apps/Shared/` | Source that Dom and the share extension both compile |
| `Packages/DomCore/` | The shared core (`DomCore`) and the reading logic (`DomSorting`), with tests |
| `DomUITests/` | UI tests, and the made-up letters they run on |
| `docs/` | Why it exists, how each part works, decisions and plans. Start at [docs/README.md](docs/README.md) |
| `site/` | The website, [dom.solidvibes.dev](https://dom.solidvibes.dev) |

## Built with Solid Vibes

Dom was built with Claude Code and [Solid Vibes](https://solidvibes.dev), a set of skills that take an app from an idea to a checked, reviewed change. Everything the AI worked from is in this repo: the rules ([AGENTS.md](AGENTS.md)), the decisions ([docs/decisions/](docs/decisions/)) and the plans ([docs/plans/](docs/plans/)).

**Want a feature? Build it.** Dom is free and open source. Open the repo in Claude Code with Solid Vibes installed. The rules and skills are already set up, so you start where Dom left off.

How to contribute and run the checks: [CONTRIBUTING.md](CONTRIBUTING.md). Security reports: [SECURITY.md](SECURITY.md).

## Licence

Copyright 2026 Solid Vibes, a brand of Stojanov Ventures UG (haftungsbeschränkt) (https://stojanovventures.com)

Open source under the [Apache License 2.0](LICENSE). Keep [NOTICE](NOTICE) with any copy you share.

The licence covers the code, not the Dom name or app icon. A copy you share needs its own name and icon.
