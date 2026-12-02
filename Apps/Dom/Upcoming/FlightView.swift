import DomCore
import SwiftUI

/// A flight from the calendar: what the event says about it (nothing guessed), its documents, and a way to Calendar.
struct FlightView: View {
    @Environment(AppModel.self) private var model
    @Environment(UpcomingModel.self) private var upcoming
    @Environment(\.openURL) private var openURL
    let event: CalendarEvent
    @State private var isLinking = false

    private var flight: Flight { event.flight ?? Flight() }

    private var documents: [LibraryItem] {
        DocumentLinks.documents(forEvent: event.externalID, in: model.library?.items ?? [])
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    if let route = flight.route {
                        Text("\(route.from) → \(route.to)")
                            .font(.largeTitle.weight(.bold))
                            .accessibilityLabel("From \(route.from) to \(route.to)")
                    }
                    Text(event.title)
                        .font(.headline)
                }
                .padding(.vertical, 4)
                if let number = flight.number {
                    LabeledContent("Flight") { Text(number).foregroundStyle(DomTheme.muted) }
                }
                LabeledContent("When") { Text(when).foregroundStyle(DomTheme.muted) }
                LabeledContent("Calendar") { Text(event.calendarTitle).foregroundStyle(DomTheme.muted) }
                if let location = event.location, !location.isEmpty {
                    LabeledContent("Place") { Text(location).foregroundStyle(DomTheme.muted) }
                }
                if let code = flight.bookingCode {
                    LabeledContent("Booking code") {
                        Text(code).foregroundStyle(DomTheme.muted).textSelection(.enabled)
                    }
                }
            }
            Section {
                ForEach(documents) { item in
                    NavigationLink(value: Route.document(item.details!.id)) {
                        Text(InboxRow.title(of: item))
                    }
                    .swipeActions {
                        if item.details?.linkedEvents?.contains(event.externalID) == true {
                            Button("Remove Link", role: .destructive) { unlink(item) }
                        }
                    }
                    .contextMenu {
                        if item.details?.linkedEvents?.contains(event.externalID) == true {
                            Button("Remove Link") { unlink(item) }
                        }
                    }
                }
                Button("Link a document…") { isLinking = true }
                    .frame(minHeight: 44)
            } header: {
                Text("Documents").foregroundStyle(DomTheme.muted)
            }
            Section {
                Button("Open in Calendar") { openURL(calendarURL) }
                    .frame(minHeight: 44)
            }
        }
        .navigationTitle(flight.number ?? "Flight")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if event.readOnly == nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { upcoming.eventSheet = .edit(event) }
                }
            }
        }
        .sheet(isPresented: $isLinking) {
            LinkDocumentSheet(eventID: event.externalID, linked: Set(documents.compactMap(\.details?.id)))
        }
    }

    private func unlink(_ item: LibraryItem) {
        guard let id = item.details?.id else { return }
        Task { await model.details.unlink(id, fromEvent: event.externalID) }
    }

    /// "Tue 4 Nov, 07:10–09:35" or "Tue 4 Nov, all day".
    private var when: String {
        let day = DomFormat.weekday(Day(date: event.start))
        if event.isAllDay { return "\(day), all day" }
        let start = event.start.formatted(date: .omitted, time: .shortened)
        let end = event.end.formatted(date: .omitted, time: .shortened)
        return "\(day), \(start)–\(end)"
    }

    private var calendarURL: URL {
        #if os(iOS)
        URL(string: "calshow:\(Int(event.start.timeIntervalSinceReferenceDate))")!
        #else
        URL(filePath: "/System/Applications/Calendar.app", directoryHint: .isDirectory)
        #endif
    }
}
