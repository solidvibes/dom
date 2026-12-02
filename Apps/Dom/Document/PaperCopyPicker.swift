import DomCore
import SwiftUI

/// Where the paper letter is: no paper copy, to put away, or kept at a place such as "Blue binder".
struct PaperCopyPicker: View {
    @Environment(AppModel.self) private var model
    let details: DocumentDetails
    @State private var place: String
    @FocusState private var editingPlace: Bool

    init(details: DocumentDetails) {
        self.details = details
        _place = State(initialValue: details.paperCopy?.place ?? "")
    }

    private var status: PaperCopyStatus { details.paperCopy?.status ?? .none }

    var body: some View {
        Picker("Paper copy", selection: Binding(get: { status }, set: { save($0) })) {
            Text("No paper copy").tag(PaperCopyStatus.none)
            Text("To put away").tag(PaperCopyStatus.toPutAway)
            Text("Kept at a place").tag(PaperCopyStatus.kept)
        }
        if status == .kept {
            TextField("Where, e.g. Blue binder", text: $place)
                .focused($editingPlace)
                .onSubmit { save(.kept) }
                .onChange(of: editingPlace) { if !editingPlace { save(.kept) } }
        }
    }

    private func save(_ status: PaperCopyStatus) {
        let paperCopy = PaperCopy(status: status, place: place)
        guard paperCopy != details.paperCopy else { return }
        Task { await model.details.setPaperCopy(paperCopy, for: details.id) }
    }
}
