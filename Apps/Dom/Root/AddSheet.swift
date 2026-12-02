#if os(iOS)
import SwiftUI

enum AddChoice {
    case scan, browse
}

/// The + button's sheet: Scan and Browse side by side (stacked at large text sizes), and the share line under them.
struct AddSheet: View {
    @State private var height: CGFloat = 280
    let choose: (AddChoice) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("Add to Inbox")
                .font(.headline)
                .foregroundStyle(DomTheme.ink)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { choices }.fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) { choices }
            }
            Text("Or share a PDF to \(Flavor.current.appName) from any app.")
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 12)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var choices: some View {
        tile("Scan", detail: "Paper letters", symbol: "doc.viewfinder", choice: .scan)
        tile("Browse", detail: "PDFs and photos", symbol: "folder", choice: .browse)
    }

    private func tile(_ title: String, detail: String, symbol: String, choice: AddChoice) -> some View {
        Button {
            choose(choice)
        } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.title)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .foregroundStyle(DomTheme.ink)
            .multilineTextAlignment(.center)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 132, maxHeight: .infinity)
        }
        .buttonStyle(TileStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}

/// Surface, going to Line while pressed, like a letter card.
private struct TileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? DomTheme.line : DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
            .contentShape(.rect(cornerRadius: 24, style: .continuous))
    }
}
#endif
