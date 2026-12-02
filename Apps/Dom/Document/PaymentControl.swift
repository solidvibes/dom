import DomCore
import SwiftUI

/// The payment mark as a menu button: To pay, Paid or No payment, saved at once. Disabled while it saves.
/// To pay makes sure the letter has a to-do and a reminder; Paid turns Dom's reminder off.
struct PaymentControl: View {
    @Environment(AppModel.self) private var model
    let item: LibraryItem
    let details: DocumentDetails
    @State private var isSaving = false
    @State private var changes = 0

    var body: some View {
        Menu {
            Picker("Payment", selection: Binding(get: { details.payment }, set: set)) {
                Text("To pay").tag(PaymentMark?.some(.toPay))
                Text("Paid").tag(PaymentMark?.some(.paid))
                Text("No payment").tag(PaymentMark?.none)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: details.payment == .paid ? "checkmark.circle" : "creditcard")
                    .accessibilityHidden(true)
                Text(Self.title(details.payment))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DomTheme.muted)
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(details.payment == .paid || details.payment == nil ? DomTheme.muted : DomTheme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(DomTheme.chip, in: .capsule)
            .contentShape(.capsule)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .disabled(isSaving || details.state == .reading)
        .sensoryFeedback(.selection, trigger: changes)
        .accessibilityLabel("Payment: \(Self.title(details.payment))")
        .accessibilityHint("Opens a menu to change it.")
        .accessibilityIdentifier("payment-menu")
    }

    /// "To pay", "Paid" or "No payment".
    static func title(_ mark: PaymentMark?) -> String {
        mark.map(DomFormat.payment) ?? "No payment"
    }

    private func set(_ mark: PaymentMark?) {
        guard mark != details.payment, !isSaving else { return }
        changes += 1
        isSaving = true
        Task {
            await model.details.setPayment(mark, for: item)
            isSaving = false
        }
    }
}
