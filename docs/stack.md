# Stack

The tech choices for this project, each with why. The AI decides tech questions from this file, so you never have to. Changing a choice is a decision: it gets a file in `decisions/`.

Started from the blank 0.1.0 profile. `## Checks at hello` lists what the AI checks at the start of each session.

No choices yet. Each one is added here as it is made, with why.

| Area | Choice | Why |
|---|---|---|
| Platforms | iPhone and Mac, native Swift and SwiftUI, one shared core | Apple's scanner, PDF viewer, text recognition, Reminders, Calendar, Contacts and Siri are built in |
| Reading | Dom on the Mac reads new letters itself (inside the app, from its menu bar icon, window closed), on the one Mac that is named the reader; Dom Sorter, the separate menu bar app, stays until it is retired | One app to install; scans wait in Inbox while the Mac sleeps |
| Where data lives | PDFs in `iCloud Drive/Documents/Dom/<Folder>/`, details in one hidden `Documents/Dom/.dom/` folder; to-dos in Apple Reminders ("Dom" list), deadlines in Apple Calendar ("Dom"), birthdays from Contacts | Everything stays in my own iCloud and makes sense without Dom |
| AI | Local only, on the Mac in this order: Ollama on 127.0.0.1 with a local model, else a model Dom downloads and runs itself after asking (Qwen3 4B, 4-bit, 2.3 GB, MLX Swift: `mlx-swift-lm`, `swift-transformers` for its tokenizer). The owner can pick the other while it can read; cloud models are hidden and refused | No document leaves your devices; nobody has to install another app, and a model the Mac has is never downloaded twice |
| Sign-in | None | Only me, on my own Apple account |
| Payments | None | Personal tool |
| Look | Dieter Rams × Trade Republic × OpenAI × Apple, moving in screen by screen: white and black paper, soft grey surfaces, ink text and buttons, bold titles and numbers, one clear button, Apple grouped lists, Dom blue (#0066CC) only as the to-do dot and selection, a first-page picture on letter cards; Liquid Glass tab bar with a round ink + button. The website and app icon stay Warm Studio until their own round. Values: `docs/design/system.md`; screens: `docs/design/screens.md` | Neutral, ordered and Apple-native; chosen by the owner 2026-12-16 (decision `2026-12-16-new-look`), replacing Warm Studio (`2026-11-29-design-direction.md`) |
| Project | XcodeGen builds `Dom.xcodeproj` from `project.yml`; the project file is not committed | A short, readable file the AI can change safely |
| Reader shape | The reader runs inside the Dom process on the Mac (no helper app, no XPC); shared Swift package: `DomCore` for every app, `DomSorting` for the reading logic (Dom on macOS and Dom Sorter import it) | Reminders, Calendar and folder access belong to the one app; the reading logic is tested without the app |
| Model output | The model answers in a fixed JSON shape (Ollama's `format`; the built-in model uses guided generation from the same schema); every field is checked before use | A letter can't steer the model into odd names or paths |
| Signing | Dom on the Mac is sandboxed (Dom folder by bookmark, network client only for Ollama on 127.0.0.1 and the built-in model's download from Hugging Face, no App Group) and signed for the Mac App Store; Dom Sorter is Developer ID, notarised, until it is retired. Builders without a team ID get an ad-hoc signature on the Mac (`Config/Signing.xcconfig`) | Builds run for anyone; distribution needs a team |
| Flavors | "Dom" (`app.dom`, "Dom" list and calendar) and "Dom Test" (`app.dom.test`, "Dom Test" list and calendar, `~/Documents/Dom Test` or the picked test folder); both read on the Mac and install side by side. Dom Sorter and Dom Sorter Test (`app.dom.sorter`, `.sorter.test`) follow the same split until retired. Targets differ only in build settings and the Info.plist `DomFlavor` | Trying a change never touches the real letters |
| Minimum versions | Dom: iOS 26 and macOS 26, Apple chip. Dom Sorter: macOS 15 | Liquid Glass needs 26; the older Sorter keeps running on macOS 15 until it is retired |

## Checks at hello

_Not written yet. The `hello` skill drafts this from the project and asks: what to check at the start of each session, for example that the tools are current and the tests still pass._
