import DomCore
import SwiftUI

/// While editing: what to do. The switches for the reminder and calendar event sit on the summary card.
struct ToDoSection: View {
    @Binding var edit: DetailsEdit?

    var body: some View {
        Section {
            TextField("To do", text: Binding(get: { edit?.toDo ?? "" }, set: { edit?.toDo = $0 }), axis: .vertical)
        } header: {
            SectionHeader(title: "To do")
        }
        .domRows()
    }
}
