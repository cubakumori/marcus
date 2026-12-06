import XCTest
import MarcusCore
@testable import MarcusPreview

/// The Excel export, inspected part by part like the Word one: sheet
/// names, cells and number readings in the XML; the zip checked by the
/// system's `unzip`; every part must parse as XML.
final class MarkdownXlsxExporterTests: XCTestCase {

    private let sample = """
    # Ventas

    | Producto | Unidades | Precio |
    |:---------|:--------:|-------:|
    | **Pan**  | 12       | 1,50   |
    | [Leche](https://example.com) | 1.200 | 1,234.5 |

    Texto.

    ## Notas

    | Clave | Valor |
    |-------|-------|
    | `a`   | 007   |
    """

    private func export(_ markdown: String, numbers: SpreadsheetNumber.Convention = .commaDecimal) throws -> XlsxExport {
        try XCTUnwrap(MarkdownXlsxExporter.export(
            from: markdown, options: XlsxExportOptions(numbers: numbers, tableName: "Tabla")))
    }

    private func sheet(_ export: XlsxExport, _ number: Int) throws -> String {
        try XCTUnwrap(export.package.xml("xl/worksheets/sheet\(number).xml"))
    }

    func testNoTablesNoExport() {
        XCTAssertNil(MarkdownXlsxExporter.export(from: "# Título\n\nSolo texto.\n"))
        XCTAssertNil(MarkdownXlsxExporter.export(from: "```\n| a | b |\n|---|---|\n| 1 | 2 |\n```\n"))
    }

    func testOneSheetPerTableNamedAfterTheHeadingAbove() throws {
        let result = try export(sample)
        XCTAssertEqual(result.sheetNames, ["Ventas", "Notas"])
        let workbook = try XCTUnwrap(result.package.xml("xl/workbook.xml"))
        XCTAssertTrue(workbook.contains("<sheet name=\"Ventas\" sheetId=\"1\" r:id=\"rId1\"/>"))
        XCTAssertTrue(workbook.contains("<sheet name=\"Notas\" sheetId=\"2\" r:id=\"rId2\"/>"))
        XCTAssertNotNil(result.package.part("xl/worksheets/sheet2.xml"))
        XCTAssertNil(result.package.part("xl/worksheets/sheet3.xml"))
    }

    func testTablesWithoutHeadingOrSharingOneGetDistinctNames() throws {
        let table = "| a |\n|---|\n| 1 |\n"
        XCTAssertEqual(try export(table + "\n" + table).sheetNames, ["Tabla 1", "Tabla 2"])
        XCTAssertEqual(try export("# Datos\n\n" + table + "\ntexto\n\n" + table).sheetNames, ["Datos", "Datos 2"])
    }

    func testSheetNameRules() {
        XCTAssertEqual(MarkdownXlsxExporter.sheetName("A/B: [c]*?\\", fallback: "T", taken: []), "AB c")
        XCTAssertEqual(MarkdownXlsxExporter.sheetName("'cita'", fallback: "T", taken: []), "cita")
        XCTAssertEqual(MarkdownXlsxExporter.sheetName("[]", fallback: "Tabla 3", taken: []), "Tabla 3")
        let long = String(repeating: "x", count: 40)
        let first = MarkdownXlsxExporter.sheetName(long, fallback: "T", taken: [])
        XCTAssertEqual(first.count, 31)
        let second = MarkdownXlsxExporter.sheetName(long, fallback: "T", taken: [first])
        XCTAssertEqual(second.count, 31)
        XCTAssertTrue(second.hasSuffix(" 2"))
        XCTAssertEqual(MarkdownXlsxExporter.sheetName("ventas", fallback: "T", taken: ["Ventas"]), "ventas 2")
    }

    func testCellsCarryPlainTextWithoutSyntax() throws {
        let xml = try sheet(export(sample), 1)
        XCTAssertTrue(xml.contains("<c r=\"A1\" s=\"5\" t=\"inlineStr\"><is><t xml:space=\"preserve\">Producto</t></is></c>"))
        XCTAssertTrue(xml.contains(">Pan</t>"))
        XCTAssertTrue(xml.contains(">Leche</t>"))
        XCTAssertFalse(xml.contains("**"))
        XCTAssertFalse(xml.contains("example.com"))
    }

    func testHeaderIsBoldAndColumnsKeepTheirAlignment() throws {
        let xml = try sheet(export(sample), 1)
        // Styles: 0–3 plain (none, left, center, right), 4–7 bold.
        XCTAssertTrue(xml.contains("<c r=\"B1\" s=\"6\""))
        XCTAssertTrue(xml.contains("<c r=\"C1\" s=\"7\""))
        XCTAssertTrue(xml.contains("<c r=\"A2\" s=\"1\""))
        XCTAssertTrue(xml.contains("<pane ySplit=\"1\""))
    }

    func testNumbersFollowTheChosenConvention() throws {
        let comma = try sheet(export(sample, numbers: .commaDecimal), 1)
        XCTAssertTrue(comma.contains("<c r=\"B2\" s=\"2\"><v>12</v></c>"))
        XCTAssertTrue(comma.contains("<c r=\"C2\" s=\"3\"><v>1.50</v></c>"))
        XCTAssertTrue(comma.contains("<c r=\"B3\" s=\"2\"><v>1200</v></c>"))

        let point = try sheet(export(sample, numbers: .pointDecimal), 1)
        XCTAssertTrue(point.contains("<c r=\"B3\" s=\"2\"><v>1.200</v></c>"))
        XCTAssertTrue(point.contains("<c r=\"C3\" s=\"3\"><v>1234.5</v></c>"))

        let text = try sheet(export(sample, numbers: .text), 1)
        XCTAssertFalse(text.contains("<v>"))
    }

    func testMismatchesGoOutAsTextAndAreReported() throws {
        let result = try export(sample, numbers: .commaDecimal)
        XCTAssertEqual(result.mismatches, [.init(sheet: "Ventas", row: 3, column: 3, text: "1,234.5")])
        XCTAssertTrue(try sheet(result, 1).contains(">1,234.5</t>"))
        XCTAssertEqual(try export(sample, numbers: .pointDecimal).mismatches,
                       [.init(sheet: "Ventas", row: 2, column: 3, text: "1,50")])
        XCTAssertTrue(try export(sample, numbers: .text).mismatches.isEmpty)
    }

    func testCodesStayTextAndHeaderIsNeverANumber() throws {
        let result = try export("| 2024 | Código |\n|---|---|\n| 5 | 007 |\n")
        let xml = try sheet(result, 1)
        XCTAssertTrue(xml.contains("<c r=\"A1\" s=\"4\" t=\"inlineStr\"><is><t xml:space=\"preserve\">2024</t>"))
        XCTAssertTrue(xml.contains("<c r=\"A2\" s=\"0\"><v>5</v></c>"))
        XCTAssertTrue(xml.contains(">007</t>"))
        XCTAssertTrue(result.mismatches.isEmpty)
    }

    func testEscapingBreaksAndEmptyCells() throws {
        let xml = try sheet(export("| a | b |\n|---|---|\n| x < y & z | uno<br>dos |\n|  | fin |\n"), 1)
        XCTAssertTrue(xml.contains(">x &lt; y &amp; z</t>"))
        XCTAssertTrue(xml.contains(">uno\ndos</t>"))
        XCTAssertFalse(xml.contains("r=\"A3\""))
        XCTAssertTrue(xml.contains("<c r=\"B3\""))
    }

    func testTablesInsideQuotesAndListsAreFound() throws {
        let markdown = "> | a |\n> |---|\n> | 1 |\n\n- elemento\n\n  | b |\n  |---|\n  | 2 |\n"
        XCTAssertEqual(try export(markdown).sheetNames.count, 2)
    }

    func testFrontMatterIsSkipped() throws {
        let result = try export("---\ntitle: x\n---\n\n| a |\n|---|\n| 1 |\n")
        XCTAssertEqual(result.sheetNames, ["Tabla 1"])
    }

    func testColumnLetters() {
        XCTAssertEqual(MarkdownXlsxExporter.columnLetters(0), "A")
        XCTAssertEqual(MarkdownXlsxExporter.columnLetters(25), "Z")
        XCTAssertEqual(MarkdownXlsxExporter.columnLetters(26), "AA")
        XCTAssertEqual(MarkdownXlsxExporter.columnLetters(701), "ZZ")
        XCTAssertEqual(MarkdownXlsxExporter.columnLetters(702), "AAA")
    }

    func testEveryPartIsWellFormedXMLAndTheZipIsSound() throws {
        let result = try export(sample)
        for part in result.package.parts {
            XCTAssertNoThrow(try XMLDocument(data: part.data), part.path)
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".xlsx")
        try result.data.write(to: file)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-tq", file.path]
        unzip.standardOutput = Pipe()
        try unzip.run()
        unzip.waitUntilExit()
        XCTAssertEqual(unzip.terminationStatus, 0)
    }

    // MARK: Copy Table

    func testCopyTableGivesTabSeparatedTextAndAnHTMLTable() throws {
        let source = "| Producto | Precio |\n|---|--:|\n| **Pan** | 1,50 |\n| a<br>b | [x](https://e.com) |"
        let content = try XCTUnwrap(TableCopy.content(of: source))
        XCTAssertEqual(content.tabSeparated, "Producto\tPrecio\nPan\t1,50\na b\tx\n")
        XCTAssertTrue(content.html.hasPrefix("<meta charset=\"utf-8\"><table>"))
        XCTAssertTrue(content.html.contains("<strong>Pan</strong>"))
        XCTAssertTrue(content.html.contains("<td style=\"text-align: right\">1,50</td>"))
    }

    func testCopyTableRefusesWhatIsNotATable() {
        XCTAssertNil(TableCopy.content(of: "solo texto"))
    }
}
