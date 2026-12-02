import DomCore
import SwiftUI

/// Your folders with how many documents each holds (subfolders included), suggested moves out of old folders,
/// your labels, and the paper copies still to put away.
struct FoldersView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isEditing = false

    var body: some View {
        @Bindable var navigation = model.navigation
        NavigationStack(path: $navigation.foldersPath) {
            content
                .navigationTitle("Folders")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Edit") { isEditing = true }
                            .disabled(model.library == nil)
                    }
                }
                .sheet(isPresented: $isEditing) { EditFoldersView() }
                .routeDestinations()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let library = model.library, model.load == .loaded {
            List {
                Section {
                    ForEach(library.folderNames, id: \.self) { name in
                        RouteLink(.folder(name)) {
                            LabeledContent {
                                count(library.items(under: name).count)
                            } label: {
                                Label(name, systemImage: "folder")
                            }
                        }
                    }
                } footer: {
                    Text(model.isSample
                        ? "These folders hold the sample letters. Choose your \(Flavor.current.folderName) folder to see your own."
                        : "These are your folders in iCloud Drive › Documents › \(Flavor.current.folderName). Folders you add or rename in Files show here too.")
                        .foregroundStyle(DomTheme.muted)
                }
                .domRows()
                if !model.tidySuggestions.isEmpty {
                    Section {
                        ForEach(model.tidySuggestions) { TidyCard(suggestion: $0) }
                    } header: {
                        SectionHeader(title: "Tidy up", count: model.tidySuggestions.count)
                    }
                }
                let labels = library.labelsInUse
                if !labels.isEmpty {
                    Section {
                        ForEach(labels) { label in
                            RouteLink(.label(label.name)) {
                                LabeledContent {
                                    count(label.count)
                                } label: {
                                    Label(label.name, systemImage: "tag")
                                }
                            }
                        }
                    } header: {
                        SectionHeader(title: "Labels")
                    }
                    .domRows()
                }
                Section {
                    RouteLink(.paperCopies) {
                        LabeledContent {
                            count(PaperCopiesView.toPutAway(in: library).count)
                        } label: {
                            Label("To put away", systemImage: "tray.and.arrow.down")
                        }
                    }
                } header: {
                    SectionHeader(title: "Paper copies")
                }
                .domRows()
            }
            .domList()
            .animation(reduceMotion ? nil : .default, value: library.items.map(\.id))
            .refreshable { await model.refresh() }
        } else if model.load == .failed {
            ContentUnavailableView("Can't open your folder", systemImage: "exclamationmark.icloud", description: Text("Check that iCloud Drive is on, then try again."))
                .domScreen()
        } else {
            ProgressView("Opening your folder…")
                .domScreen()
        }
    }

    /// Rolls to the new number when a letter is filed (fades under Reduce Motion).
    private func count(_ value: Int) -> some View {
        Text(value, format: .number)
            .foregroundStyle(DomTheme.muted)
            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(value)))
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .default, value: value)
    }
}
