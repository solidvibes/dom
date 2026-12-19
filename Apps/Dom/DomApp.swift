import AppIntents
import DomCore
import SwiftUI

@main
struct DomApp: App {
    static let mainWindowID = "main"

    #if os(macOS)
    @NSApplicationDelegateAdaptor private var delegate: MacAppDelegate
    #endif
    @State private var model: AppModel
    @State private var upcoming = UpcomingModel()

    init() {
        let model = AppModel(start: FolderAccess.resolve(), defaults: .standard)
        _model = State(initialValue: model)
        AppDependencyManager.shared.add(dependency: model)
        // Read-only copies from the last run's Open PDF and previews; only Dom's own temporary folder.
        Task.detached(priority: .utility) { ReadOnlyCopy().clear() }
    }

    var body: some Scene {
        WindowGroup(id: Self.mainWindowID) {
            ContentRoot()
                .environment(model)
                .environment(upcoming)
                .tint(DomTheme.ink)
                // Dom Test's UI tests audit dark mode with `-DomDark YES`; the simulator ignores XCUIDevice's appearance.
                .preferredColorScheme(Flavor.current.isTest && UserDefaults.standard.bool(forKey: "DomDark") ? .dark : nil)
                .onOpenURL { url in
                    if let id = DomLink.id(from: url) {
                        model.navigation.open(id)
                    } else if let card = DomLink.card(from: url) {
                        model.navigation.openCard(card.id, slot: card.slot)
                    }
                    #if os(macOS)
                    if url.isFileURL { model.receiveOutside(url) }
                    #endif
                }
        }
        #if os(macOS)
        // Tall enough that every first-run screen fits without scrolling.
        .defaultSize(width: 1100, height: 820)
        .commands { MacCommands(model: model) }
        #endif
        #if os(macOS)
        // A scene doesn't inherit the window's environment.
        Settings {
            SettingsView()
                .environment(model)
                .environment(upcoming)
                .tint(DomTheme.ink)
        }
        MenuBarExtra(Flavor.current.appName, systemImage: model.reading.symbol) {
            ReaderMenu(reader: model.reading)
        }
        #endif
    }
}

#if os(macOS)
/// Dom keeps reading with its window closed. A launch at login opens no window, only the menu bar icon; opening Dom
/// again from the Dock, Applications or Spotlight shows the window.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        !Self.launchedAtLogin
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        true
    }

    private static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
#endif

/// On a first open, the first-run screens around the folder pick. The folder pick until there is a folder, then the tabs (the Mac window on the Mac), refreshed every 10 seconds while in front.
struct ContentRoot: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let step = model.firstRun, step != .folder {
                FirstRunView(step: step)
                    .id(step)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            } else {
                folderOrTabs
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.4), value: model.firstRun)
        .sensoryFeedback(.selection, trigger: model.firstRun)
        .sensoryFeedback(.success, trigger: model.filedCount)
        .sensoryFeedback(.warning, trigger: model.notice?.id) { _, id in id != nil && model.notice?.isGood != true }
        .sensoryFeedback(.success, trigger: model.notice?.id) { _, id in id != nil && model.notice?.isGood == true }
        .alert(
            model.notice?.title ?? "",
            isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } }),
            presenting: model.notice
        ) { notice in
            if let access = notice.access, access.isUndecided {
                Button("Allow") { Task { _ = await access.ensure() } }
                Button("Not Now", role: .cancel) {}
            } else if let access = notice.access {
                Button("Open Settings") { openURL(access.settingsURL) }
                Button("Not Now", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: { notice in
            Text(notice.message)
        }
    }

    @ViewBuilder
    private var folderOrTabs: some View {
        switch model.access {
        case .choose(let problem):
            ChooseFolderView(problem: problem)
        case .ready:
            Group {
                #if os(macOS)
                MacRootView()
                #else
                RootTabView()
                #endif
            }
            #if os(macOS)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if model.isSample { SampleBar() }
            }
            #endif
            .task(id: scenePhase) {
                if scenePhase == .active {
                    model.details.refreshToDoAccess()
                    await model.keepFresh()
                }
            }
        }
    }
}
