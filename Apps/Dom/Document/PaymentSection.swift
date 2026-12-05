import CoreImage.CIFilterBuiltins
import DomCore
import SwiftUI

/// How to pay a letter marked To pay, as Dom read it from the text: recipient, IBAN, BIC, reference and amount, each
/// with a copy button, and the GiroCode a banking app scans. A letter paid by direct debit only says so. Dom never pays.
struct PaymentSection: View {
    let details: DocumentDetails

    var body: some View {
        if details.payment == .toPay, let payment = details.paymentDetails, payment.iban != nil || payment.directDebit == true {
            Section {
                if payment.directDebit == true {
                    Label("Paid by direct debit", systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                        .frame(minHeight: 44)
                } else {
                    PaymentRows(payment: payment, amount: details.amount, recipient: payment.recipient ?? details.senderFull ?? details.sender)
                }
            } header: {
                SectionHeader(title: "Payment")
            }
            .domRows()
        }
    }
}

/// The rows of a payment with an IBAN, each with a copy button, then the GiroCode when there is a recipient. When the
/// letter's two readings hold different IBANs, no GiroCode: it says to check the letter.
struct PaymentRows: View {
    let payment: PaymentDetails
    let amount: Amount?
    let recipient: String?

    var body: some View {
        if let iban = payment.iban {
            if let recipient {
                CopyRow(title: "Recipient", value: recipient)
            }
            CopyRow(title: "IBAN", value: PaymentDetails.grouped(iban), copied: iban, monospaced: true)
            if let bic = payment.bic {
                CopyRow(title: "BIC", value: bic, monospaced: true)
            }
            if let reference = payment.reference {
                CopyRow(title: "Reference", value: reference)
            }
            if let amount {
                CopyRow(title: "Amount", value: DomFormat.amount(amount), copied: Self.plain(amount))
            }
            if payment.readingsDiffer == true {
                Label("Dom read two different IBANs on this letter. Check it against the letter.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.ink)
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("readings-differ")
            } else if let payload = GiroCode.payload(payment, amount: amount) {
                GiroCodeView(payload: payload)
            }
        }
    }

    /// Whether the rows end with a GiroCode.
    static func hasGiroCode(_ payment: PaymentDetails, amount: Amount?) -> Bool {
        payment.readingsDiffer != true && GiroCode.payload(payment, amount: amount) != nil
    }

    /// "84,20" in a German region, "84.20" in a British one: what a banking app's amount field takes.
    private static func plain(_ amount: Amount) -> String {
        (Decimal(amount.minor) / 100).formatted(.number.precision(.fractionLength(2)).grouping(.never))
    }
}

/// "IBAN" over its value, and a copy button that says "Copied" for a moment.
private struct CopyRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let value: String
    var copied: String?
    var monospaced = false
    @State private var copies = 0
    @State private var showsCopied = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
                Text(value)
                    .font(monospaced ? .body.monospaced() : .body)
                    .foregroundStyle(DomTheme.ink)
                    .textSelection(.enabled)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button(action: copy) {
                HStack(spacing: 6) {
                    Image(systemName: showsCopied ? "checkmark" : "doc.on.doc")
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        .accessibilityHidden(true)
                    if showsCopied {
                        Text("Copied")
                            .transition(.opacity)
                    }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(DomTheme.ink)
                .padding(.horizontal, 14)
                .frame(minWidth: 44, minHeight: 44)
                .background(DomTheme.chip, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy \(title)")
            .accessibilityIdentifier("copy-\(title.lowercased())")
        }
        .padding(.vertical, 2)
        .sensoryFeedback(.impact(weight: .light), trigger: copies)
        .task(id: copies) {
            guard copies > 0 else { return }
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(reduceMotion ? nil : .smooth) { showsCopied = false }
        }
    }

    private func copy() {
        let text = copied ?? value
        #if os(iOS)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        copies += 1
        withAnimation(reduceMotion ? nil : .smooth) { showsCopied = true }
        AccessibilityNotification.Announcement("\(title) copied").post()
    }
}

/// The GiroCode, black on white in light and dark, with a quiet zone of at least four modules.
private struct GiroCodeView: View {
    let image: CGImage?

    init(payload: String) {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        image = filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }

    var body: some View {
        if let image {
            VStack(spacing: 10) {
                Image(image, scale: 1, label: Text("GiroCode"))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 176, height: 176)
                    .padding(18)
                    .background(.white, in: .rect(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel("GiroCode with these payment details")
                Text("Scan it in your banking app, then check the transfer there before you send it.")
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("giro-code")
        }
    }
}
