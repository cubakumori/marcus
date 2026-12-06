import XCTest
@testable import MarcusCore

final class SpreadsheetNumberTests: XCTestCase {

    private func comma(_ text: String) -> SpreadsheetNumber.Reading { SpreadsheetNumber.read(text, as: .commaDecimal) }
    private func point(_ text: String) -> SpreadsheetNumber.Reading { SpreadsheetNumber.read(text, as: .pointDecimal) }

    func testPlainIntegersAndDecimals() {
        XCTAssertEqual(comma("42"), .number("42"))
        XCTAssertEqual(comma("3,14"), .number("3.14"))
        XCTAssertEqual(point("3.14"), .number("3.14"))
        XCTAssertEqual(comma("0"), .number("0"))
        XCTAssertEqual(comma("0,5"), .number("0.5"))
    }

    func testThousandsFollowTheConvention() {
        XCTAssertEqual(comma("1.234,5"), .number("1234.5"))
        XCTAssertEqual(point("1,234.5"), .number("1234.5"))
        XCTAssertEqual(comma("1.234.567"), .number("1234567"))
        // The same characters, two different numbers: the reason to ask.
        XCTAssertEqual(comma("1.234"), .number("1234"))
        XCTAssertEqual(point("1.234"), .number("1.234"))
    }

    func testTheOtherConventionIsAMismatch() {
        XCTAssertEqual(comma("1,234.5"), .mismatch)
        XCTAssertEqual(point("1.234,5"), .mismatch)
        XCTAssertEqual(comma("1.5"), .mismatch)
        XCTAssertEqual(point("1,5"), .mismatch)
    }

    func testMalformedGroupsAreMismatches() {
        XCTAssertEqual(comma("12.34.56"), .mismatch)
        XCTAssertEqual(comma("1234.567"), .mismatch)
        XCTAssertEqual(comma("1,2,3"), .mismatch)
        XCTAssertEqual(point("1..5"), .mismatch)
    }

    func testSigns() {
        XCTAssertEqual(comma("-5"), .number("-5"))
        XCTAssertEqual(comma("+5"), .number("5"))
        XCTAssertEqual(comma("\u{2212}1.000,25"), .number("-1000.25"))
    }

    func testSurroundingSpacesAreIgnored() {
        XCTAssertEqual(comma("  12,5 "), .number("12.5"))
    }

    func testEverythingElseIsText() {
        for text in ["", "abc", "12 %", "12%", "€ 5", "5 €", "2026-12-06", "12/05/2026", "10:30",
                     "1 234", "1e5", "v1.2", "-", "1,", ",5", "3 kg"] {
            XCTAssertEqual(comma(text), .text, text)
            XCTAssertEqual(point(text), .text, text)
        }
    }

    func testCodesWithLeadingZerosStayText() {
        XCTAssertEqual(comma("007"), .text)
        XCTAssertEqual(comma("08001"), .text)
        XCTAssertEqual(point("00.5"), .text)
    }

    func testLongDigitRunsStayText() {
        XCTAssertEqual(comma("123456789012345"), .number("123456789012345"))
        XCTAssertEqual(comma("1234567890123456"), .text)
    }

    func testTextConventionConvertsNothing() {
        XCTAssertEqual(SpreadsheetNumber.read("42", as: .text), .text)
        XCTAssertEqual(SpreadsheetNumber.read("1,234.5", as: .text), .text)
    }

    func testConventionFromLocaleSeparator() {
        XCTAssertEqual(SpreadsheetNumber.Convention.matching(decimalSeparator: ","), .commaDecimal)
        XCTAssertEqual(SpreadsheetNumber.Convention.matching(decimalSeparator: "."), .pointDecimal)
        XCTAssertEqual(SpreadsheetNumber.Convention.matching(decimalSeparator: nil), .pointDecimal)
    }
}
