---
name: app-models
description: Use when code changes the Dom app's models or adds app logic — AppModel, Navigation, FilingModel, OrganizeModel, DetailsModel, CardQuestionsModel, CardEditsModel, Notice, UndoOffer, RuleOffer, FolderPlacement, RecentFolders, LibrarySnapshot, or a view calling `model.navigation`, `model.filing`, `model.organize`, `model.details`, `model.cardQuestions` or `model.cardEdits`.
---

# The app's models

> This rule covers: `Apps/Dom/{AppModel,Navigation,FilingModel,OrganizeModel,DetailsModel,CardQuestionsModel,CardEditsModel}.swift` and the pure decisions they call in `Packages/DomCore` (`FolderPlacement`, `RecentFolders`, `LibrarySnapshot`, `InboxWriter.addDropped`, `TidyResult.stayedMessage`).

- `AppModel` is the root and holds only what every screen shares: folder access, sample letters, first run, `library`, `topics`, `rules`, `tidySuggestions`, `cards`, `heartbeat`, `reader`, `readerLine`, `searchIndex`, `load`, `refreshes`, `refresh()`, `notice`, `filedCount`, `placement`, `sortSoon()`, the lookups over the library and the cards (`cardsHome`, `card`, `filledCard`), iPhone letter heads and scan, and drop into Inbox. It never resolves the folder bookmark or reads `UserDefaults.standard` itself: `DomApp` resolves the folder and passes the defaults.
- `Navigation` (`model.navigation`, a `let` owned by `AppModel`) holds where the owner is: `tab`, the tab paths, `selection`, the Mac `sidebar` and columns, search, `open`, `show`, `closeDocument`. It holds no `app`; views bind with `@Bindable var navigation = model.navigation` and `$navigation.…` (a binding through `$model.navigation` does not compile on a `let`).
- A feature goes in its own `@MainActor @Observable final class` holding `unowned let app: AppModel`, created by `AppModel` as `@ObservationIgnored private(set) lazy var`. Views keep `@Environment(AppModel.self)` and call `model.filing.…`; App Intents keep `@Dependency var model: AppModel`. Never put a child model in the environment on its own.
- A child writes shared state only through `app` (`app.notice`, `app.filedCount`, `app.rules` for an instant reorder, `app.filing.offerUndo` for the one Undo toast; a card change's Undo comes back to `app.cardEdits.undo`) and ends each change with `await app.refresh()`.
- A pure decision (where a letter goes, what to count, which sentence) goes in DomCore with Swift Testing tests, not in an app model; there is no app unit test target. Words the owner reads stay in the app, unless a sentence is built from core values only (`InboxSentence`, `TidyResult.stayedMessage`). Moved words keep their exact text.
- Every move goes through `Filer` or `Tidier`, every folder through `FolderEditor`, every rule through `RuleStore` (see the `dom-folder` rule); copies into Inbox through `InboxWriter`; the models never move, rename or copy a file themselves.
