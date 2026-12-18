import Testing
@testable import FinancePOC

struct AmountParsingTests {
    @Test func parsesWholeRubles() {
        #expect(AmountParsing.parseMinor(from: "850") == 85_000)
    }

    @Test func parsesCommaFraction() {
        #expect(AmountParsing.parseMinor(from: "12,50") == 1_250)
    }

    @Test func parsesDotFraction() {
        #expect(AmountParsing.parseMinor(from: "12.50") == 1_250)
    }

    @Test func trimsSurroundingWhitespace() {
        #expect(AmountParsing.parseMinor(from: " 850 ") == 85_000)
    }

    @Test func parsesSubRubleAmount() {
        #expect(AmountParsing.parseMinor(from: "0,50") == 50)
    }

    @Test func rejectsEmptyInput() {
        #expect(AmountParsing.parseMinor(from: "") == nil)
        #expect(AmountParsing.parseMinor(from: "   ") == nil)
    }

    @Test func rejectsZero() {
        #expect(AmountParsing.parseMinor(from: "0") == nil)
        #expect(AmountParsing.parseMinor(from: "0,00") == nil)
    }

    @Test func rejectsNegativeValues() {
        #expect(AmountParsing.parseMinor(from: "-5") == nil)
        #expect(AmountParsing.parseMinor(from: "−5") == nil)
    }

    @Test func rejectsMalformedInput() {
        #expect(AmountParsing.parseMinor(from: "abc") == nil)
        #expect(AmountParsing.parseMinor(from: "12a") == nil)
        #expect(AmountParsing.parseMinor(from: "1,2,3") == nil)
        #expect(AmountParsing.parseMinor(from: "12,") == nil)
        #expect(AmountParsing.parseMinor(from: "12,500") == nil)
    }

    @Test func rejectsOverflowingValues() {
        #expect(AmountParsing.parseMinor(from: "92233720368547759") == nil)
        #expect(AmountParsing.parseMinor(from: "92233720368547758,99") == nil)
        #expect(AmountParsing.parseMinor(from: "9223372036854775807") == nil)
        #expect(AmountParsing.parseMinor(from: "99999999999999999") == nil)
    }
}