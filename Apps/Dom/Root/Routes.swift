import DomCore
import SwiftUI

extension Route: Identifiable {
    var id: Self { self }
}

struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .document(let id): DocumentView(id: id)
        case .card(let id, let slot): CardPage(id: id, slot: slot)
        case .flight(let event): FlightView(event: event)
        case .folder(let name): FolderDetailView(name: name)
        case .label(let name): LabelView(name: name)
        case .paperCopies: PaperCopiesView()
        case .me: MeView()
        case .day:
            DayView()
                .navigationTitle("Day")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
        }
    }
}

extension EnvironmentValues {
    /// The stack's namespace for zooming from a letter's row into its Document screen.
    @Entry var routeZoom: Namespace.ID?
    /// The bars floating over the iPhone's tabs; every screen in a tab keeps its content clear of them.
    @Entry var floatingBarsHeight: CGFloat = 0
}

extension View {
    func routeDestinations() -> some View {
        modifier(RouteDestinations())
    }

    /// Marks a row a letter zooms out of; only documents zoom, other screens push.
    @ViewBuilder
    func routeZoomSource(_ route: Route, in namespace: Namespace.ID?) -> some View {
        #if os(iOS)
        if case .document = route, let namespace {
            matchedTransitionSource(id: route, in: namespace)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

private struct RouteDestinations: ViewModifier {
    @Namespace private var zoom
    @Environment(\.floatingBarsHeight) private var floatingBars

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, floatingBars)
            .navigationDestination(for: Route.self) { route in
                Group {
                    if case .document = route {
                        RouteView(route: route).zoomTransition(from: route, in: zoom)
                    } else {
                        RouteView(route: route)
                    }
                }
                .safeAreaPadding(.bottom, floatingBars)
                .environment(\.routeZoom, zoom)
            }
            .environment(\.routeZoom, zoom)
    }
}

/// A list whose rows open a screen: on the iPhone they push it; on the Mac a letter shows on the right
/// and a folder or label opens in the middle column (`Navigation.show`).
struct RouteList<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder let content: Content

    var body: some View {
        #if os(macOS)
        List(selection: Binding(get: { model.navigation.selection }, set: { route in
            if let route { model.navigation.show(route) } else { model.navigation.selection = nil }
        })) { content }
            .domList()
        #else
        List { content }
            .domList()
        #endif
    }
}

/// A row in a `RouteList`. On the Mac the selected row is Surface with Dom blue's bar on its leading edge.
struct RouteLink<Label: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.routeZoom) private var zoom
    let route: Route
    @ViewBuilder let label: Label

    init(_ route: Route, @ViewBuilder label: () -> Label) {
        self.route = route
        self.label = label()
    }

    var body: some View {
        #if os(macOS)
        label.tag(route)
            .listRowBackground(SelectedRowBackground(isSelected: model.navigation.selection == route))
        #else
        NavigationLink(value: route) { label.routeZoomSource(route, in: zoom) }
        #endif
    }
}

/// A letter card in a `RouteList`: on the iPhone a button that pushes the screen (no chevron, the card shows the press);
/// on the Mac a selectable row.
struct RouteCard<Label: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.routeZoom) private var zoom
    let route: Route
    @ViewBuilder let label: Label

    init(_ route: Route, @ViewBuilder label: () -> Label) {
        self.route = route
        self.label = label()
    }

    var body: some View {
        #if os(macOS)
        label.tag(route)
            .environment(\.isCardSelected, model.navigation.selection == route)
            .cardRow()
        #else
        Button {
            model.navigation.show(route)
        } label: {
            label.routeZoomSource(route, in: zoom)
        }
        .buttonStyle(CardButtonStyle())
        .cardRow()
        #endif
    }
}

#if os(macOS)
/// A Mac list row's own fill instead of the system highlight: Surface, plus a 3 pt Dom blue bar when selected.
struct SelectedRowBackground: View {
    var isSelected = false

    var body: some View {
        DomTheme.surface.overlay(alignment: .leading) {
            if isSelected {
                DomTheme.accent.frame(width: 3)
            }
        }
    }
}
#endif
