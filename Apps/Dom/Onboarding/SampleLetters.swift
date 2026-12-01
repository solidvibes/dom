import DomCore
import Foundation
import SwiftUI

/// "Try with sample letters": a fresh copy of the made-up letters that ship with the app, in the app's own container.
/// While it is open nothing reads letters, writes Reminders or Calendar, or touches a real folder; the copy is never
/// the bookmark, so the next launch asks for the Dom folder again.
enum SampleLetters {
    /// Set while the sample letters are open; Upcoming then shows a made-up calendar instead of the real one.
    @MainActor static var isOn = false

    /// Replaces the last copy, so the samples always start as shipped.
    static func makeCopy() throws -> URL {
        guard let bundled = Bundle.main.url(forResource: "Samples/Dom", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let copy = URL.applicationSupportDirectory.appending(path: "Sample Letters", directoryHint: .isDirectory)
        let manager = FileManager.default
        if manager.fileExists(atPath: copy.path(percentEncoded: false)) {
            try manager.removeItem(at: copy)
        }
        try manager.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try manager.copyItem(at: bundled, to: copy)
        return copy
    }
}

/// Reminders and Calendar stay untouched with the sample letters: a to-do switch flips, but nothing is written.
struct SampleToDos: ToDoSyncing {
    func updateReminder(_ item: ToDoItem, now: Date) async throws -> ExternalItem? {
        ExternalItem(externalID: "sample")
    }

    func updateEvent(_ item: ToDoItem) async throws -> ExternalItem? {
        ExternalItem(externalID: "sample")
    }

    func removeReminder(_ item: ToDoItem) async throws -> Bool { true }

    func removeEvent(_ item: ToDoItem) async throws -> Bool { true }
}

/// Along the bottom of every screen while the sample letters are open; tapping it goes to the folder pick.
struct SampleBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button {
            model.chooseAgain()
        } label: {
            HStack(spacing: 6) {
                Text("Sample letters")
                    .fontWeight(.semibold)
                Text("·")
                    .accessibilityHidden(true)
                Text("Choose your \(Flavor.current.folderName) folder")
                    .underline()
            }
            .font(.subheadline)
            .foregroundStyle(DomTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 16)
            .background(DomTheme.chip)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sample letters. Choose your \(Flavor.current.folderName) folder")
        .accessibilityHint("Leaves the sample letters and opens the folder pick.")
    }
}
