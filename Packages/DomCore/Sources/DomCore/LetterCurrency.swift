import Foundation

/// The currency a letter writes next to its money: a symbol ($, €, £) or an ISO 4217 code (USD, EUR) right before
/// or after a number. Read from the letter's own text, so the model's guess never wins over what is printed.
public enum LetterCurrency {
    /// Symbols that name one currency. Longer ones first, so "US$" is not read as "$". "kr" and "Fr." are left out:
    /// several countries use them.
    static let symbols: [(String, String)] = [
        ("US$", "USD"), ("CA$", "CAD"), ("AU$", "AUD"), ("NZ$", "NZD"), ("HK$", "HKD"), ("R$", "BRL"),
        ("C$", "CAD"), ("A$", "AUD"), ("CN¥", "CNY"), ("zł", "PLN"), ("Kč", "CZK"), ("лв", "BGN"),
        ("$", "USD"), ("€", "EUR"), ("£", "GBP"), ("¥", "JPY"), ("₹", "INR"), ("₩", "KRW"), ("₺", "TRY"), ("₽", "RUB"),
        ("₴", "UAH"),
    ]
    /// ISO codes, without those that are also English words ("ALL 3 rooms", "TOP 10").
    static let codes = Set(Locale.commonISOCurrencyCodes).subtracting(["ALL", "TOP", "CUP", "MOP", "BOB", "GEL", "MAD", "PEN", "SOS"])

    private static let pattern: NSRegularExpression = {
        let marker = symbols.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|") + "|(?<![A-Za-z])[A-Z]{3}(?![A-Za-z])"
        let number = #"\d(?:[\d.,']*\d)?"#
        let space = #"[  ]?"#
        return try! NSRegularExpression(pattern: "(\(marker))\(space)(\(number))|(\(number))\(space)(\(marker))")
    }()

    /// The currency written by the amount; when the amount is not found, the one currency the letter uses. `nil` when
    /// the text names none, or more than one with nothing to tell them apart.
    public static func detect(in text: String, minor: Int64) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        let mentions: [(currency: String, minor: Int64?)] = pattern.matches(in: text, range: range).compactMap { match in
            let before = match.range(at: 1).location != NSNotFound
            guard let marker = Range(match.range(at: before ? 1 : 4), in: text).map({ String(text[$0]) }),
                  let number = Range(match.range(at: before ? 2 : 3), in: text).map({ String(text[$0]) }),
                  let currency = currency(marker)
            else { return nil }
            return (currency, self.minor(number))
        }
        let atAmount = Set(mentions.filter { $0.minor == minor }.map(\.currency))
        if atAmount.count == 1 { return atAmount.first }
        let all = Set(mentions.map(\.currency))
        return atAmount.isEmpty && all.count == 1 ? all.first : nil
    }

    public static func currency(_ marker: String) -> String? {
        if let symbol = symbols.first(where: { $0.0 == marker }) { return symbol.1 }
        return codes.contains(marker) ? marker : nil
    }

    /// "45", "45.00", "45,00", "1,234.56", "1.234,56", "1'234.50" in minor units. The last "." or "," is the decimal
    /// mark when one or two digits follow it.
    public static func minor(_ number: String) -> Int64? {
        let digits = number.replacingOccurrences(of: "'", with: "")
        var whole = digits
        var fraction = ""
        if let mark = digits.lastIndex(where: { $0 == "." || $0 == "," }) {
            let after = digits[digits.index(after: mark)...]
            if after.count <= 2 {
                whole = String(digits[..<mark])
                fraction = String(after)
            }
        }
        whole.removeAll { $0 == "." || $0 == "," }
        guard let units = Int64(whole), units < 1_000_000_000_000, let cents = Int64(fraction.padding(toLength: 2, withPad: "0", startingAt: 0))
        else { return nil }
        return units * 100 + cents
    }
}
