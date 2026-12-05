import DomCore
import Foundation
import Observation

enum DomTab: String, CaseIterable, Identifiable {
    case inbox, upcoming, folders, search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .upcoming: "Upcoming"
        case .folders: "Folders"
        case .search: "Search"
        }
    }

    var systemImage: String {
        switch self {
        case .inbox: "tray"
        case .upcoming: "calendar"
        case .folders: "folder"
        case .search: "magnifyingglass"
        }
    }
}

/// A screen pushed onto a tab's stack (iPhone) or shown in the detail column (Mac).
enum Route: Hashable {
    case document(DocumentID)
    /// A card, scrolled to a section when one is given.
    case card(CardID, slot: String?)
    case flight(CalendarEvent)
    /// A folder path such as `Work/Norvik GmbH`.
    case folder(String)
    case label(String)
    case paperCopies
    /// The Me page: what the cards know about the owner.
    case me
    /// Upcoming's focus day, pushed from Week or Month on the iPhone.
    case day

    /// On the Mac a list (a folder, a label, To put away) opens in the middle column; a letter or a flight on the right.
    var isList: Bool {
        switch self {
        case .folder, .label, .paperCopies, .me: true
        case .document, .card, .flight, .day: false
        }
    }
}

@MainActor
@Observable
final class Navigation {
    var tab: DomTab = .inbox
    var inboxPath: [Route] = []
    var upcomingPath: [Route] = []
    var foldersPath: [Route] = []
    var searchPath: [Route] = []
    /// The Mac window's detail column.
    var selection: Route?
    #if os(macOS)
    var sidebar: SidebarItem? = .inbox
    /// The Mac window's middle column: subfolders and labels opened from a list, on top of the sidebar's choice.
    var listPath: [Route] = []
    /// A letter or flight opened in Upcoming: a sheet over the calendar. What it opens in turn pushes onto `upcomingSheetPath`.
    var upcomingSheet: Route?
    var upcomingSheetPath: [Route] = []
    #endif
    var searchQuery = ""
    /// The topic or sender picked in the search field, at most one.
    var searchTokens: [SearchToken] = []
    /// Settings as a sheet over the iPhone's Inbox (the Mac has its own Settings window).
    var isShowingSettings = false
    var isSearchPresented = false

    /// A `dom://document/<id>` link from a reminder or event.
    func open(_ id: DocumentID) {
        #if os(macOS)
        show(.document(id))
        #else
        tab = .inbox
        inboxPath = [.document(id)]
        #endif
    }

    /// A `dom://card/<id>/<slot>` link from a deadline reminder.
    func openCard(_ id: CardID, slot: String?) {
        #if os(macOS)
        show(.card(id, slot: slot))
        #else
        tab = .folders
        foldersPath = [.card(id, slot: slot)]
        #endif
    }

    /// On the iPhone pushed onto the current tab; on the Mac a list goes to the middle column, anything else to the right.
    /// In Upcoming a letter or flight opens as a sheet, and whatever that sheet opens pushes inside it.
    func show(_ route: Route) {
        #if os(macOS)
        if upcomingSheet != nil {
            upcomingSheetPath.append(route)
        } else if route.isList {
            listPath.append(route)
        } else if sidebar == .upcoming {
            upcomingSheet = route
        } else {
            selection = route
        }
        #else
        switch tab {
        case .inbox: inboxPath.append(route)
        case .upcoming: upcomingPath.append(route)
        case .folders: foldersPath.append(route)
        case .search: searchPath.append(route)
        }
        #endif
    }

    /// After filing: back to the list the letter was opened from.
    func closeDocument() {
        #if os(macOS)
        selection = nil
        upcomingSheet = nil
        #else
        switch tab {
        case .inbox: inboxPath.removeLast(min(1, inboxPath.count))
        case .upcoming: upcomingPath.removeLast(min(1, upcomingPath.count))
        case .folders: foldersPath.removeLast(min(1, foldersPath.count))
        case .search: searchPath.removeLast(min(1, searchPath.count))
        }
        #endif
    }
}
