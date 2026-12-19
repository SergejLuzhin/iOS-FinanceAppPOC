import Foundation

enum AmountParsing {
    static func parseMinor(from text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var whole = trimmed[...]
        var fraction: Substring?
        if let separatorIndex = trimmed.firstIndex(where: { $0 == "," || $0 == "." }) {
            whole = trimmed[..<separatorIndex]
            fraction = trimmed[trimmed.index(after: separatorIndex)...]
        }
        guard isDigits(whole) else { return nil }
        var fractionMinor = 0
        if let fraction {
            guard isDigits(fraction), fraction.count <= 2 else { return nil }
            let padded = fraction.count == 1 ? "\(fraction)0" : String(fraction)
            guard let parsed = Int(padded) else { return nil }
            fractionMinor = parsed
        }
        guard let wholeValue = Int(whole), wholeValue >= 0 else { return nil }
        let (wholeMinor, wholeOverflow) = wholeValue.multipliedReportingOverflow(by: 100)
        guard !wholeOverflow else { return nil }
        let (total, totalOverflow) = wholeMinor.addingReportingOverflow(fractionMinor)
        guard !totalOverflow, total > 0 else { return nil }
        return total
    }

    static func amountText(fromMinor minor: Int) -> String? {
        guard minor > 0 else { return nil }
        let rubles = minor / 100
        let fraction = minor % 100
        guard fraction > 0 else { return "\(rubles)" }
        let fractionText = fraction < 10 ? "0\(fraction)" : "\(fraction)"
        return "\(rubles),\(fractionText)"
    }

    private static func isDigits(_ substring: Substring) -> Bool {
        !substring.isEmpty && substring.allSatisfy { $0 >= "0" && $0 <= "9" }
    }
}