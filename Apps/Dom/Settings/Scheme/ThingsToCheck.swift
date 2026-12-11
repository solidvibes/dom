#if os(macOS)
import DomCore
import SwiftUI

/// Every flag in the scheme in plain words, above it: "Things to check · 3". A click selects the flag's rule in the
/// scheme; an overlap can show its letters.
struct ThingsToCheck: View {
    @Environment(AppModel.self) private var model
    let things: [DoorScheme.Thing]
    let chosen: String?
    let choose: (DoorScheme.Thing) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Things to check · \(things.count)")
                .font(.headline)
                .foregroundStyle(DomTheme.ink)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(things) { thing in
                        row(thing)
                        if thing.id != things.last?.id {
                            Divider().overlay(DomTheme.line)
                        }
                    }
                }
            }
            .frame(maxHeight: 168)
            .fixedSize(horizontal: false, vertical: true)
            .background(DomTheme.surface, in: .rect(cornerRadius: 10, style: .continuous))
        }
    }

    private func row(_ thing: DoorScheme.Thing) -> some View {
        let isChosen = chosen == thing.id
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                choose(thing)
            } label: {
                Label {
                    Text(thing.message)
                        .foregroundStyle(DomTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(DomTheme.ink)
                }
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Selects the rule in the scheme.")
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            if case .overlap(_, let letters, _) = thing.flag {
                DisclosureGroup(letters.count == 1 ? "Show the letter" : "Show the \(letters.count) letters") {
                    ForEach(letters, id: \.self) { id in
                        Text(model.library?.items.first { $0.details?.id == id }.map(InboxRow.title(of:)) ?? "A letter")
                            .foregroundStyle(DomTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
                .padding(.leading, 28)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .overlay(alignment: .leading) {
            if isChosen {
                Rectangle()
                    .fill(DomTheme.accent)
                    .frame(width: 3)
                    .accessibilityHidden(true)
            }
        }
    }
}
#endif
