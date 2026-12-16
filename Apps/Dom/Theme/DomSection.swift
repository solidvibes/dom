import SwiftUI

/// One grouped block of rows, Apple-style: a quiet header, rows on Surface, a small muted footer.
/// `DomSection("Explain letters") { rows } footer: { … }`, or `DomSection("Topics", footer: "One line") { rows }`;
/// a footer may hold a Markdown link.
struct DomSection<Content: View, Footer: View>: View {
    let title: String?
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    init(_ title: String? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        Section {
            content
        } header: {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DomTheme.muted)
                    .textCase(nil)
                    .accessibilityAddTraits(.isHeader)
            }
        } footer: {
            footer
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
        .domRows()
    }
}

extension DomSection where Footer == EmptyView {
    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, content: content) { EmptyView() }
    }
}

extension DomSection where Footer == Text {
    init(_ title: String? = nil, footer: String, @ViewBuilder content: () -> Content) {
        self.init(title, content: content) { Text(LocalizedStringKey(footer)) }
    }
}

private struct DomSectionSample: View {
    var body: some View {
        List {
            DomSection("Topics", footer: "Dom suggests a folder's topics when it sorts a letter.") {
                DomRow("Apartment", value: "3 topics", systemImage: "folder")
                DomRow("Car", value: "1 topic", systemImage: "folder")
            }
            DomSection("Explain letters") {
                Toggle("Explain letters", isOn: .constant(true))
            } footer: {
                Text("A footer can hold a link. [Learn more](https://example.com)")
            }
            DomSection {
                DomRow("Open at login")
            }
        }
        .domList()
        .tint(DomTheme.ink)
    }
}

#Preview("Light") {
    DomSectionSample()
}

#Preview("Dark") {
    DomSectionSample()
        .preferredColorScheme(.dark)
}

#Preview("Largest text") {
    DomSectionSample()
        .dynamicTypeSize(.accessibility5)
}
