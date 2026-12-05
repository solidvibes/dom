import DomCore
import SwiftUI

/// iPhone: payment details for a letter the Mac hasn't read yet, from its saved texts: the rows to copy, the GiroCode when the
/// letter labels a recipient, and what the Mac adds later. Dom never pays.
struct PaymentSheet: View {
    @Environment(\.dismiss) private var dismiss
    let payment: PaymentDetails
    let amount: Amount?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PaymentRows(payment: payment, amount: amount, recipient: payment.recipient)
                } footer: {
                    if payment.readingsDiffer != true {
                        Text(
                            PaymentRows.hasGiroCode(payment, amount: amount)
                                ? "Found on your iPhone. Your Mac adds the rest when it reads the letter."
                                : "Your Mac adds the recipient and the GiroCode when it reads the letter."
                        )
                        .foregroundStyle(DomTheme.muted)
                        .accessibilityIdentifier("payment-sheet-line")
                    }
                }
                .domRows()
            }
            .domList()
            .navigationTitle("Payment details")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("payment-sheet")
    }
}
