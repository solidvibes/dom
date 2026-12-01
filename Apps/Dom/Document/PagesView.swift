import DomCore
import PDFKit
import SwiftUI

/// The letter's pages. iPhone: one A4 page at a time, swiped sideways, up to 70 % of the screen high, "Page 1 of 2" under it;
/// `compact` (while editing) 280 pt high. Mac: scrolled in place, up to 560 pt high, or `fillsHeight` beside the card
/// in a wide window. A letter iCloud hasn't brought to this device yet is fetched first.
struct PagesView: View {
    let item: LibraryItem
    /// The tallest the pages may be: 70 % of the screen on the iPhone.
    var maxHeight: CGFloat = 560
    var compact = false
    var fillsHeight = false
    @State private var width: CGFloat = 0
    @State private var page = 1

    private var pageCount: Int? { item.details?.pageCount }

    private var height: CGFloat {
        if compact { return 280 }
        #if os(macOS)
        let limit: CGFloat = 560
        #else
        let limit = maxHeight
        #endif
        guard width > 0 else { return min(440, limit) }
        return min(width * 1.414, limit)
    }

    var body: some View {
        if item.isPlaceholder {
            VStack(spacing: 12) {
                ProgressView()
                Text("Getting the letter from iCloud…")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil)
            .frame(minHeight: 200)
            .task(id: item.url) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: item.url)
            }
        } else if fillsHeight {
            pages
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 8) {
                pages
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                #if os(iOS)
                if let pageCount, pageCount > 1 {
                    Text("Page \(page) of \(pageCount)")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(DomTheme.muted)
                }
                #endif
            }
            .animation(nil, value: height)
        }
    }

    private var pages: some View {
        #if os(macOS)
        let pages = PDFPages(url: item.url, page: $page, fillsHeight: fillsHeight)
        #else
        let pages = PDFPages(url: item.url, page: $page)
        #endif
        return pages
            .accessibilityElement()
            .accessibilityLabel(pageCount.map { "Letter, \(DomFormat.pages($0))" } ?? "Letter")
            .accessibilityIdentifier("letter-pages")
    }
}

#if os(iOS)
private struct PDFPages: UIViewRepresentable {
    let url: URL
    @Binding var page: Int

    func makeCoordinator() -> Coordinator { Coordinator(page: $page) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePage
        view.displayDirection = .horizontal
        view.usePageViewController(true)
        view.autoScales = true
        view.backgroundColor = UIColor(DomTheme.surface)
        view.document = PDFDocument(url: url)
        context.coordinator.observe(view)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }

    final class Coordinator: NSObject {
        let page: Binding<Int>
        private var observer: NSObjectProtocol?

        init(page: Binding<Int>) {
            self.page = page
        }

        func observe(_ view: PDFView) {
            observer = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: view, queue: .main) { [weak self, weak view] _ in
                guard let view, let current = view.currentPage, let index = view.document?.index(for: current) else { return }
                self?.page.wrappedValue = index + 1
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}
#else
private struct PDFPages: NSViewRepresentable {
    let url: URL
    @Binding var page: Int
    /// Beside the card: the pages float on Paper with the system's page shadow, instead of filling a Surface box.
    var fillsHeight = false

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = NSColor(fillsHeight ? DomTheme.paper : DomTheme.surface)
        view.pageShadowsEnabled = fillsHeight
        view.document = PDFDocument(url: url)
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
#endif
