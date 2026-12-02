import DomCore
import SwiftUI

/// The letter's labels from Dom Sorter: tap one to see every letter with it, ✕ to remove it (saved at once).
struct LabelsSection: View {
    @Environment(AppModel.self) private var model
    let item: LibraryItem
    let labels: [String]
    @State private var removed = 0

    var body: some View {
        Section {
            FlowLayout { chips }
                .sensoryFeedback(.impact(weight: .light), trigger: removed)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
        } footer: {
            Text("Labels find a letter across folders.")
                .foregroundStyle(DomTheme.muted)
        }
    }

    private var chips: some View {
        ForEach(labels, id: \.self) { label in
            HStack(spacing: 0) {
                Button {
                    model.navigation.show(.label(label))
                } label: {
                    Label(label, systemImage: "tag")
                        .padding(.leading, 12)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .accessibilityHint("Shows every letter with this label.")
                .accessibilityAction(named: "Remove") { remove(label) }
                Button {
                    remove(label)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Remove \(label)")
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(DomTheme.ink)
            .background(Self.chipFill, in: .capsule)
        }
    }

    /// On the iPhone the chips sit on Paper; on the Mac inside the grouped form's Surface box.
    private static var chipFill: Color {
        #if os(macOS)
        DomTheme.chip
        #else
        DomTheme.surface
        #endif
    }

    private func remove(_ label: String) {
        removed += 1
        Task { await model.details.removeLabel(label, from: item) }
    }
}
