import DomCore
import SwiftUI

/// The words of the Me page.
enum MeWords {
    static let title = "Me"

    static var empty: String {
        "\(Flavor.current.appName) fills this from your letters: ID papers, addresses, cars, homes and insurances. File a Meldebescheinigung or an ID card copy in Other to start."
    }

    /// "Also written: Alexandra Example, Alex M. Example"
    static func alsoWritten(_ names: [String]) -> String? {
        names.isEmpty ? nil : "Also written: \(names.joined(separator: ", "))"
    }

    /// "AE" of "Alex Example": the first letter of the first and last word.
    static func initials(_ name: String?) -> String? {
        let words = (name ?? "").split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return nil }
        let last = words.count > 1 ? words.last?.first.map(String.init) ?? "" : ""
        return (String(first) + last).uppercased()
    }
}

/// What Dom knows about the owner, read from the cards: ID papers, where they live, cars, homes and insurances. A row
/// opens the card at its section, where it is edited; nothing is edited here.
struct MeView: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .title) private var tracking: CGFloat = -0.4

    var body: some View {
        let profile = model.profile
        List {
            header(profile)
                .plainMeRow()
            if profile.entries.isEmpty {
                Text(MeWords.empty)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("me-empty")
                    .plainMeRow()
            }
            group("ID papers", profile.entries.filter { $0.kind == .idPaper })
            addresses(profile.entries.filter { $0.kind == .address })
            group("Cars", profile.entries.filter { $0.kind == .car })
            group("Homes", profile.entries.filter { $0.kind == .home })
            group("Insurance", profile.entries.filter { $0.kind == .insurance })
        }
        .domList()
        .navigationTitle(MeWords.title)
        .refreshable { await model.refresh() }
        .accessibilityIdentifier("me-page")
    }

    @ViewBuilder
    private func header(_ profile: Profile) -> some View {
        if let name = profile.name {
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.title2.weight(.semibold))
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                if let also = MeWords.alsoWritten(profile.otherNames) {
                    Text(also)
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("me-name")
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ entries: [ProfileEntry]) -> some View {
        if !entries.isEmpty {
            MeGroup(title: title) {
                rows(entries)
            }
            .cardRow()
        }
    }

    /// "Where you live": Now, then Earlier.
    @ViewBuilder
    private func addresses(_ entries: [ProfileEntry]) -> some View {
        let now = entries.filter(\.isCurrent)
        let earlier = entries.filter { !$0.isCurrent }
        if !entries.isEmpty {
            MeGroup(title: "Where you live") {
                if !now.isEmpty {
                    subheading("Now")
                    rows(now)
                }
                if !earlier.isEmpty {
                    subheading("Earlier").padding(.top, now.isEmpty ? 0 : 8)
                    rows(earlier)
                }
            }
            .cardRow()
        }
    }

    private func rows(_ entries: [ProfileEntry]) -> some View {
        ForEach(entries) { entry in
            if entry.id != entries.first?.id {
                DomTheme.line.frame(height: 1)
            }
            MeRow(entry: entry)
        }
    }

    private func subheading(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(DomTheme.muted)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One group on the Me page, flat on Surface: its heading, then its rows.
private struct MeGroup<Content: View>: View {
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: title)
                .padding(.bottom, 4)
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("me-group")
    }
}

/// The Me button in the iPhone's Inbox toolbar: the owner's initials on ink, or a person symbol before Dom knows a
/// name. Read out as "Me".
struct MeButton: View {
    @Environment(AppModel.self) private var model
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if let initials = MeWords.initials(model.profile.name) {
                Text(initials)
                    .font(.caption.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .foregroundStyle(DomTheme.onPrimary)
                    .frame(width: 30, height: 30)
                    .background(DomTheme.ink, in: .circle)
            } else {
                Image(systemName: "person.crop.circle")
            }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(.rect)
        .accessibilityLabel(MeWords.title)
        .accessibilityHint("Shows what \(Flavor.current.appName) knows about you.")
        .accessibilityIdentifier("me-button")
    }
}

private extension View {
    func plainMeRow() -> some View {
        listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 16, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
