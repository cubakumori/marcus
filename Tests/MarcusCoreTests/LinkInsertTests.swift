import XCTest
@testable import MarcusCore

final class LinkInsertTests: XCTestCase {

    private func insert(_ selection: String, clipboard: String? = nil) -> (text: String, selection: NSRange)? {
        LinkInsert.insertion(selection: selection, clipboard: clipboard, textPlaceholder: "texto")
    }

    private func selected(_ result: (text: String, selection: NSRange)?) -> String? {
        result.map { ($0.text as NSString).substring(with: $0.selection) }
    }

    func testNoSelectionInsertsSkeletonWithTextSelected() {
        let result = insert("")
        XCTAssertEqual(result?.text, "[texto](url)")
        XCTAssertEqual(selected(result), "texto")
    }

    func testSelectedTextBecomesLabelWithURLSelected() {
        let result = insert("Marcus")
        XCTAssertEqual(result?.text, "[Marcus](url)")
        XCTAssertEqual(selected(result), "url")
    }

    func testSelectedURLBecomesDestinationWithTextSelected() {
        let result = insert("https://example.com/a")
        XCTAssertEqual(result?.text, "[texto](https://example.com/a)")
        XCTAssertEqual(selected(result), "texto")
    }

    func testClipboardURLFillsDestination() {
        let result = insert("Marcus", clipboard: " https://example.com\n")
        XCTAssertEqual(result?.text, "[Marcus](https://example.com)")
        XCTAssertEqual(result?.selection, NSRange(location: 29, length: 0))
    }

    func testClipboardURLWithoutSelectionKeepsTextSelected() {
        let result = insert("", clipboard: "mailto:ana@example.com")
        XCTAssertEqual(result?.text, "[texto](mailto:ana@example.com)")
        XCTAssertEqual(selected(result), "texto")
    }

    func testClipboardThatIsNotAURLIsIgnored() {
        XCTAssertEqual(insert("Marcus", clipboard: "example.com")?.text, "[Marcus](url)")
        XCTAssertEqual(insert("Marcus", clipboard: "Hora:tarde")?.text, "[Marcus](url)")
        XCTAssertEqual(insert("Marcus", clipboard: "javascript:alert(1)")?.text, "[Marcus](url)")
    }

    func testSelectedURLWinsOverClipboard() {
        XCTAssertEqual(insert("https://a.example", clipboard: "https://b.example")?.text,
                       "[texto](https://a.example)")
    }

    func testEdgeWhitespaceStaysOutside() {
        let result = insert("  Marcus\t")
        XCTAssertEqual(result?.text, "  [Marcus](url)\t")
        XCTAssertEqual(selected(result), "url")
    }

    func testWhitespaceOnlySelectionIsReplacedBySkeleton() {
        let result = insert("  ")
        XCTAssertEqual(result?.text, "[texto](url)")
        XCTAssertEqual(selected(result), "texto")
    }

    func testUnbalancedParenthesesGoInAngleBrackets() {
        XCTAssertEqual(insert("a", clipboard: "https://example.com/a)")?.text, "[a](<https://example.com/a)>)")
    }

    func testSelectionRangeCountsUTF16() {
        let result = insert("año 😀")
        XCTAssertEqual(result?.text, "[año 😀](url)")
        XCTAssertEqual(selected(result), "url")
    }

    func testRefusesMultilineAndBracketedSelections() {
        XCTAssertNil(insert("dos\nlíneas"))
        XCTAssertNil(insert("ya [es] enlace"))
    }
}
