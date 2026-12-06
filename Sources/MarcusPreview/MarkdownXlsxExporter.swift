import Foundation
import Markdown
import MarcusCore

public struct XlsxExportOptions: Sendable {
    /// How number-looking cells are read; see `SpreadsheetNumber`.
    public var numbers: SpreadsheetNumber.Convention
    /// Localized word for sheets of tables with no heading above them
    /// ("Table 1", "Table 2"…).
    public var tableName: String

    public init(numbers: SpreadsheetNumber.Convention = .pointDecimal, tableName: String = "Table") {
        self.numbers = numbers
        self.tableName = tableName
    }
}

/// What an Excel export produced: the package, plus what the user should
/// hear about — cells that look like numbers but do not fit the chosen
/// convention went out as text.
public struct XlsxExport: Sendable {
    public struct Mismatch: Equatable, Sendable {
        public let sheet: String
        /// 1-based, as the spreadsheet shows them (row 1 is the header).
        public let row: Int
        public let column: Int
        public let text: String
    }

    public var package: DocxPackage
    public var sheetNames: [String]
    public var mismatches: [Mismatch]

    public var data: Data { package.data }
}

/// Exports every table of a Markdown document as one Excel workbook
/// (`.xlsx`), a sheet per table, written by hand like the Word export: a
/// zip of SpreadsheetML parts, no dependency. Numbers, Google Sheets and
/// LibreOffice open it too.
///
/// What travels: cell text without Markdown syntax (a link is its text),
/// the header row in bold and frozen, column alignment, column widths
/// from the content, and numbers as numbers under the convention the user
/// picked. Out on purpose: formulas, colors, merged cells, dates and
/// currency as typed values.
public enum MarkdownXlsxExporter {

    /// Nil when the document has no tables.
    public static func export(from markdown: String, options: XlsxExportOptions = .init()) -> XlsxExport? {
        var text = markdown
        if let block = FrontMatter.block(in: markdown) {
            text = (markdown as NSString).substring(from: block.utf16Length)
        }
        var found: [(table: Table, heading: String?)] = []
        var heading: String?
        collect(Document(parsing: text), heading: &heading, into: &found)
        guard !found.isEmpty else { return nil }

        var names: [String] = []
        var sheets: [String] = []
        var mismatches: [XlsxExport.Mismatch] = []
        for (index, entry) in found.enumerated() {
            let name = sheetName(entry.heading, fallback: "\(options.tableName) \(index + 1)", taken: names)
            names.append(name)
            sheets.append(worksheet(entry.table, name: name, numbers: options.numbers, mismatches: &mismatches))
        }

        var parts: [(path: String, data: Data)] = []
        func add(_ path: String, _ xml: String) { parts.append((path, Data(xml.utf8))) }
        add("[Content_Types].xml", contentTypes(sheets: sheets.count))
        add("_rels/.rels", rootRelationships)
        add("xl/workbook.xml", workbook(names))
        add("xl/_rels/workbook.xml.rels", workbookRelationships(sheets: sheets.count))
        add("xl/styles.xml", styles)
        for (index, sheet) in sheets.enumerated() {
            add("xl/worksheets/sheet\(index + 1).xml", sheet)
        }
        return XlsxExport(package: DocxPackage(parts: parts), sheetNames: names, mismatches: mismatches)
    }

    // MARK: - Finding tables

    /// Tables in document order, wherever they sit (quotes, list items),
    /// each with the nearest heading above it.
    private static func collect(_ markup: Markup, heading: inout String?,
                                into found: inout [(table: Table, heading: String?)]) {
        for child in markup.children {
            if let table = child as? Table {
                found.append((table, heading))
            } else if let title = child as? Heading {
                heading = plainText(of: title)
            } else if child is BlockMarkup {
                collect(child, heading: &heading, into: &found)
            }
        }
    }

    /// A cell as plain text: emphasis, code and links leave their text,
    /// images their description, `<br>` a line break inside the cell.
    static func plainText(of markup: Markup) -> String {
        var out = ""
        for child in markup.children {
            switch child {
            case let text as Text: out += text.string
            case let code as InlineCode: out += code.code
            case is LineBreak: out += "\n"
            case is SoftBreak: out += " "
            case let html as InlineHTML:
                let tag = html.rawHTML.lowercased().filter { !$0.isWhitespace }
                if tag == "<br>" || tag == "<br/>" { out += "\n" }
            default: out += plainText(of: child)
            }
        }
        return out
    }

    // MARK: - Sheet names

    /// Excel's rules: at most 31 characters, none of `[ ] : * ? / \`, no
    /// apostrophe at the edges, not empty, unique whatever the case.
    static func sheetName(_ heading: String?, fallback: String, taken: [String]) -> String {
        let limit = 31
        var base = (heading ?? "").filter { !"[]:*?/\\".contains($0) && !$0.isNewline }
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "'")))
        if base.isEmpty { base = fallback }
        base = String(base.prefix(limit)).trimmingCharacters(in: .whitespaces)
        let used = Set(taken.map { $0.lowercased() })
        var name = base
        var copy = 2
        while used.contains(name.lowercased()) {
            let suffix = " \(copy)"
            name = String(base.prefix(limit - suffix.count)).trimmingCharacters(in: .whitespaces) + suffix
            copy += 1
        }
        return name
    }

    // MARK: - Worksheet

    /// `A`, `B`… `Z`, `AA`… for a 0-based column.
    static func columnLetters(_ index: Int) -> String {
        var number = index + 1
        var letters = ""
        while number > 0 {
            let remainder = (number - 1) % 26
            letters = String(UnicodeScalar(UInt8(65 + remainder))) + letters
            number = (number - 1) / 26
        }
        return letters
    }

    /// Index into `cellXfs` in `styles`: four alignments, plain then bold.
    private static func style(bold: Bool, alignment: Table.ColumnAlignment?) -> Int {
        let aligned = switch alignment {
        case .none: 0
        case .left: 1
        case .center: 2
        case .right: 3
        }
        return (bold ? 4 : 0) + aligned
    }

    private static func worksheet(_ table: Table, name: String, numbers: SpreadsheetNumber.Convention,
                                  mismatches: inout [XlsxExport.Mismatch]) -> String {
        let alignments = table.columnAlignments
        var widths: [Int] = []
        var rows = ""
        var rowNumber = 0

        func emit(_ cells: some Sequence<Table.Cell>, header: Bool) {
            rowNumber += 1
            var out = "<row r=\"\(rowNumber)\">"
            for (column, cell) in cells.enumerated() {
                let text = plainText(of: cell).trimmingCharacters(in: .whitespaces)
                let width = text.split(separator: "\n", omittingEmptySubsequences: false)
                    .map { TableFormatter.displayWidth(String($0)) }.max() ?? 0
                while widths.count <= column { widths.append(0) }
                widths[column] = max(widths[column], width)
                guard !text.isEmpty else { continue }

                let reference = "\(columnLetters(column))\(rowNumber)"
                let styleIndex = style(bold: header, alignment: column < alignments.count ? alignments[column] : nil)
                var reading = SpreadsheetNumber.Reading.text
                if !header {
                    reading = SpreadsheetNumber.read(text, as: numbers)
                    if reading == .mismatch {
                        mismatches.append(.init(sheet: name, row: rowNumber, column: column + 1, text: text))
                    }
                }
                if case .number(let value) = reading {
                    out += "<c r=\"\(reference)\" s=\"\(styleIndex)\"><v>\(value)</v></c>"
                } else {
                    out += "<c r=\"\(reference)\" s=\"\(styleIndex)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">"
                        + MarkdownDocxExporter.escape(text) + "</t></is></c>"
                }
            }
            rows += out + "</row>"
        }
        emit(table.head.cells, header: true)
        for row in table.body.rows { emit(row.cells, header: false) }

        var columns = ""
        if !widths.isEmpty {
            columns = "<cols>"
            for (index, width) in widths.enumerated() {
                // Character units; a little air, and a ceiling so one long
                // sentence does not push the rest off the screen.
                let fitted = min(max(width + 2, 8), 60)
                columns += "<col min=\"\(index + 1)\" max=\"\(index + 1)\" width=\"\(fitted)\" customWidth=\"1\"/>"
            }
            columns += "</cols>"
        }
        return xmlHeader
            + "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
            + "<sheetViews><sheetView workbookViewId=\"0\">"
            + "<pane ySplit=\"1\" topLeftCell=\"A2\" activePane=\"bottomLeft\" state=\"frozen\"/>"
            + "</sheetView></sheetViews>"
            + columns
            + "<sheetData>\(rows)</sheetData></worksheet>"
    }

    // MARK: - Fixed parts

    private static let xmlHeader = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    private static let officeRelationships = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

    private static func contentTypes(sheets: Int) -> String {
        var out = xmlHeader + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
            + "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
            + "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
            + "<Override PartName=\"/xl/workbook.xml\""
            + " ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
            + "<Override PartName=\"/xl/styles.xml\""
            + " ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>"
        for index in 1...sheets {
            out += "<Override PartName=\"/xl/worksheets/sheet\(index).xml\""
                + " ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        return out + "</Types>"
    }

    private static var rootRelationships: String {
        xmlHeader + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
            + "<Relationship Id=\"rId1\" Type=\"\(officeRelationships)/officeDocument\" Target=\"xl/workbook.xml\"/>"
            + "</Relationships>"
    }

    private static func workbook(_ names: [String]) -> String {
        var out = xmlHeader
            + "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\""
            + " xmlns:r=\"\(officeRelationships)\"><sheets>"
        for (index, name) in names.enumerated() {
            out += "<sheet name=\"\(MarkdownDocxExporter.escape(name))\" sheetId=\"\(index + 1)\" r:id=\"rId\(index + 1)\"/>"
        }
        return out + "</sheets></workbook>"
    }

    private static func workbookRelationships(sheets: Int) -> String {
        var out = xmlHeader + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        for index in 1...sheets {
            out += "<Relationship Id=\"rId\(index)\" Type=\"\(officeRelationships)/worksheet\""
                + " Target=\"worksheets/sheet\(index).xml\"/>"
        }
        out += "<Relationship Id=\"rId\(sheets + 1)\" Type=\"\(officeRelationships)/styles\" Target=\"styles.xml\"/>"
        return out + "</Relationships>"
    }

    /// Two fonts (plain, bold) × four alignments (none, left, center,
    /// right); cells wrap so a `<br>` shows as a second line.
    private static var styles: String {
        var xfs = ""
        for font in 0...1 {
            for alignment in ["", " horizontal=\"left\"", " horizontal=\"center\"", " horizontal=\"right\""] {
                xfs += "<xf numFmtId=\"0\" fontId=\"\(font)\" fillId=\"0\" borderId=\"0\" xfId=\"0\""
                    + (font == 1 ? " applyFont=\"1\"" : "") + " applyAlignment=\"1\">"
                    + "<alignment\(alignment) vertical=\"top\" wrapText=\"1\"/></xf>"
            }
        }
        return xmlHeader
            + "<styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
            + "<fonts count=\"2\"><font><sz val=\"12\"/><name val=\"Calibri\"/><family val=\"2\"/></font>"
            + "<font><b/><sz val=\"12\"/><name val=\"Calibri\"/><family val=\"2\"/></font></fonts>"
            + "<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill>"
            + "<fill><patternFill patternType=\"gray125\"/></fill></fills>"
            + "<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>"
            + "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
            + "<cellXfs count=\"8\">\(xfs)</cellXfs>"
            + "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles>"
            + "</styleSheet>"
    }
}

/// Copy Table: the table under the caret for the pasteboard — tab-separated
/// text (cells in Excel, Numbers and Sheets) and an HTML table (a table in
/// Notes, Mail, Word and Pages). Numbers travel as written: the spreadsheet
/// reads them with the user's own regional settings.
public enum TableCopy {

    /// Nil when `source` (the table's own lines) does not parse as a table.
    public static func content(of source: String) -> (tabSeparated: String, html: String)? {
        guard let table = Document(parsing: source).children.compactMap({ $0 as? Table }).first else { return nil }
        func line(_ cells: some Sequence<Table.Cell>) -> String {
            cells.map { cell in
                // A tab or a line break inside a cell would split it.
                MarkdownXlsxExporter.plainText(of: cell).trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
            }.joined(separator: "\t")
        }
        var lines = [line(table.head.cells)]
        for row in table.body.rows { lines.append(line(row.cells)) }
        let html = "<meta charset=\"utf-8\">" + MarkdownHTMLExporter.body(from: source)
        return (lines.joined(separator: "\n") + "\n", html)
    }
}
