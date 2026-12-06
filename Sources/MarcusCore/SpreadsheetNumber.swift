import Foundation

/// Decides whether a table cell goes to a spreadsheet as a number or as
/// text (Export as Excel). Pure logic. The trap it exists for: `1.234,5`
/// and `1,234.5` are the same number written under two conventions, and
/// `1.234` is a different number in each — so the user names the
/// convention, and whatever does not fit it stays text, never a guess.
public enum SpreadsheetNumber {

    public enum Convention: String, Sendable, CaseIterable {
        /// `1.234,5` — comma for decimals, point for thousands.
        case commaDecimal = "comma"
        /// `1,234.5` — point for decimals, comma for thousands.
        case pointDecimal = "point"
        /// Nothing is converted.
        case text

        /// The convention of a locale's decimal separator.
        public static func matching(decimalSeparator: String?) -> Convention {
            decimalSeparator == "," ? .commaDecimal : .pointDecimal
        }
    }

    public enum Reading: Equatable, Sendable {
        /// A number, in the spreadsheet's own notation (`-1234.5`).
        case number(String)
        /// Not a number: words, dates, percentages, currency, codes.
        case text
        /// Digits and separators only, but not a number under the chosen
        /// convention (`1,234.5` read with a decimal comma). Exported as
        /// text and reported.
        case mismatch
    }

    /// Excel keeps 15 significant digits; longer runs are identifiers
    /// (card numbers, order ids) that a number cell would corrupt.
    static let maximumDigits = 15

    public static func read(_ raw: String, as convention: Convention) -> Reading {
        guard convention != .text else { return .text }
        var body = Substring(raw.trimmingCharacters(in: .whitespaces))
        var negative = false
        if let sign = body.first, sign == "-" || sign == "+" || sign == "\u{2212}" {
            negative = sign != "+"
            body = body.dropFirst()
        }
        // Shape first: digits with points and commas, starting and ending
        // on a digit. Anything else (%, €, letters, dates, spaces) is text.
        guard let first = body.first, let last = body.last, first.isASCIIDigit, last.isASCIIDigit,
              body.allSatisfy({ $0.isASCIIDigit || $0 == "." || $0 == "," })
        else { return .text }

        let decimal: Character = convention == .commaDecimal ? "," : "."
        let grouping: Character = convention == .commaDecimal ? "." : ","
        let halves = body.split(separator: decimal, omittingEmptySubsequences: false)
        guard halves.count <= 2 else { return .mismatch }
        let fraction = halves.count == 2 ? halves[1] : Substring()
        guard fraction.allSatisfy(\.isASCIIDigit), halves.count == 1 || !fraction.isEmpty else { return .mismatch }

        let groups = halves[0].split(separator: grouping, omittingEmptySubsequences: false)
        guard groups.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCIIDigit) }),
              groups.count == 1 || (groups[0].count <= 3 && groups.dropFirst().allSatisfy { $0.count == 3 })
        else { return .mismatch }
        let integer = groups.joined()

        // `007`, `08001`: codes, not quantities. `0` and `0,5` are numbers.
        if integer.count > 1, integer.hasPrefix("0") { return .text }
        guard integer.count + fraction.count <= maximumDigits else { return .text }

        return .number((negative ? "-" : "") + integer + (fraction.isEmpty ? "" : "." + fraction))
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
