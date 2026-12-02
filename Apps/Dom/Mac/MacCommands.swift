#if os(macOS)
import SwiftUI

/// What the Letter menu can do with the letter on the right; set by `DocumentView`, nil when no letter is open.
struct LetterCommands {
    let isEditing: Bool
    let canOpen: Bool
    let open: () -> Void
    let edit: () -> Void
    let cancel: () -> Void
    let done: () -> Void
    /// "File in Car"; nil when the letter isn't in Inbox.
    let fileTitle: String?
    let canFile: Bool
    let file: () -> Void
    let canReadAgain: Bool
    let readAgain: () -> Void
}

/// What the View menu switches while Upcoming is open: the calendar's Week or Month, and today; set by `UpcomingContent`.
struct UpcomingCommands {
    let mode: Binding<UpcomingViewMode>
    let today: () -> Void
    /// `nil` while "+" is off (no Calendar access or no calendar Dom may write to).
    let newEvent: (() -> Void)?
}

extension FocusedValues {
    @Entry var letter: LetterCommands?
    @Entry var upcoming: UpcomingCommands?
}

/// File › New Event (⌘N, instead of New Window) in Upcoming. ⌘F searches and ⌘R refreshes. The Letter menu: Open PDF (⌘O),
/// Edit, "File in <Folder>" (⌘↩), Read again, Done (⌘↩) while editing. The View menu, in Upcoming: Week ⌘1, Month ⌘2, Today ⌘T.
struct MacCommands: Commands {
    let model: AppModel
    @FocusedValue(\.letter) private var letter
    @FocusedValue(\.upcoming) private var upcoming

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Event") { upcoming?.newEvent?() }
                .keyboardShortcut("n")
                .disabled(upcoming?.newEvent == nil)
        }
        CommandGroup(before: .toolbar) {
            ForEach(Array([UpcomingViewMode.week, .month].enumerated()), id: \.element) { index, mode in
                Button(mode.title) { upcoming?.mode.wrappedValue = mode }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                    .disabled(upcoming == nil)
            }
            Button("Today") { upcoming?.today() }
                .keyboardShortcut("t")
                .disabled(upcoming == nil)
            Divider()
        }
        CommandMenu("Letters") {
            Button("Search") {
                model.navigation.sidebar = .search
                model.navigation.isSearchPresented = true
            }
            .keyboardShortcut("f")
            Button("Refresh") {
                Task { await model.refresh() }
            }
            .keyboardShortcut("r")
        }
        CommandMenu("Letter") {
            Button("Open PDF") { letter?.open() }
                .keyboardShortcut("o")
                .disabled(letter?.canOpen != true)
            Divider()
            if let letter, letter.isEditing {
                Button("Cancel", action: letter.cancel)
                Button("Done", action: letter.done)
                    .keyboardShortcut(.return, modifiers: .command)
            } else {
                Button("Edit") { letter?.edit() }
                    .disabled(letter == nil)
                Button(letter?.fileTitle ?? "File") { letter?.file() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(letter?.canFile != true || letter?.fileTitle == nil)
                Button("Read again") { letter?.readAgain() }
                    .disabled(letter?.canReadAgain != true)
            }
        }
    }
}
#endif
