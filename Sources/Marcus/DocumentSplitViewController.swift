import AppKit
import MarcusCore
import MarcusPreview

/// Editor on the left, optional preview on the right. The preview costs
/// nothing while hidden: no parsing, no rendering (manifesto: the editing
/// path never waits).
final class DocumentSplitViewController: NSSplitViewController, NSMenuItemValidation {

    private let document: MarkdownDocument
    // Preview and outline are built on first toggle, never at launch: a
    // collapsed pane must not cost its view hierarchy on the typing path
    // (manifesto; startup audit after Fase 6).
    private var previewController: PreviewViewController?
    private var outlineController: OutlineViewController?
    private var editorController: EditorViewController!
    private var editorItem: NSSplitViewItem!
    private var previewItem: NSSplitViewItem?
    private var outlineItem: NSSplitViewItem?
    private var previewVisible = false
    private var outlineVisible = false

    private var renderGeneration = 0
    private var debounce: DispatchWorkItem?
    private var outlineDebounce: DispatchWorkItem?

    init(document: MarkdownDocument) {
        self.document = document
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        // Layer-backed so the full-window crossfade (a dissolving snapshot
        // overlay, see crossfade(_:)) composites smoothly.
        view.wantsLayer = true
        splitView.isVertical = true
        splitView.dividerStyle = .thin

        editorController = EditorViewController(document: document)
        editorItem = NSSplitViewItem(viewController: editorController)
        editorItem.minimumThickness = 320
        editorItem.canCollapse = true
        addSplitViewItem(editorItem)
        editorController.onCaretMove = { [weak self] caret in
            self?.scheduleSync(caret: caret)
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(storageDidChange(_:)),
            name: NSTextStorage.didProcessEditingNotification,
            object: document.textStorage
        )
        // Re-apply layout if the preview-mode setting changes while visible.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(defaultsDidChange(_:)),
            name: UserDefaults.didChangeNotification,
            object: UserDefaults.standard
        )
        // A folder granted from another window, or forgotten in Settings:
        // the images of this one may have come within reach, or left.
        if FolderPermissions.isSandboxed {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(folderPermissionsDidChange(_:)),
                name: FolderPermissions.didChange,
                object: nil
            )
        }
    }

    @objc private func folderPermissionsDidChange(_ notification: Notification) {
        scheduleRender(afterDelay: 0)
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // The subtitle needs the window, which viewDidLoad does not have
        // yet — and Save As can change the format afterwards.
        updateModeIndicator()
        if fileURLObservation == nil {
            fileURLObservation = document.observe(\.fileURL) { [weak self] _, _ in
                Task { @MainActor in
                    self?.updateModeIndicator()
                    // Save As may have moved the document to another folder.
                    FolderPermissions.shared.sync()
                    self?.scheduleRender(afterDelay: 0)
                }
            }
        }
        // Testability hook: `Marcus doc.md -MarcusDebugShowPreview YES` opens
        // the preview without user interaction (used by automated UI checks).
        if UserDefaults.standard.bool(forKey: "MarcusDebugShowPreview"), !previewVisible {
            togglePreview(nil)
        }
        if UserDefaults.standard.bool(forKey: "MarcusDebugShowOutline"), !outlineVisible {
            toggleOutline(nil)
        }
        // Same idea for PDF export: `Marcus doc.md -MarcusDebugExportPDF /tmp/out.pdf`
        // writes the paginated PDF without touching the save panel.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugExportPDF"), !debugPDFExported {
            debugPDFExported = true
            document.runPrintJob(.pdfFile(URL(fileURLWithPath: path)))
        }
        // And for RTF: `-MarcusDebugExportRTF /tmp/out.rtf`.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugExportRTF"), !debugRTFExported {
            debugRTFExported = true
            document.writeRTF(to: URL(fileURLWithPath: path))
        }
        // And for Word: `-MarcusDebugExportDocx /tmp/out.docx`.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugExportDocx"), !debugDocxExported {
            debugDocxExported = true
            document.writeDocx(to: URL(fileURLWithPath: path))
        }
        // And for Excel: `-MarcusDebugExportXlsx /tmp/out.xlsx` writes the
        // workbook (numbers read as `-MarcusXlsxNumbers comma|point|text`
        // says) and `/tmp/out.xlsx.json` with the sheet names, the cells
        // left as text and the alert the user would get.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugExportXlsx"), !debugXlsxExported {
            debugXlsxExported = true
            document.writeXlsx(to: URL(fileURLWithPath: path), numbers: MarkdownDocument.xlsxNumbers,
                               reporting: false) { export in
                let report = MarkdownDocument.xlsxReport(export)
                let payload: [String: Any] = [
                    "sheets": export?.sheetNames ?? [],
                    "mismatches": (export?.mismatches ?? []).map { "\($0.sheet)!R\($0.row)C\($0.column)=\($0.text)" },
                    "alertTitle": report?.title ?? "",
                    "alertDetail": report?.detail ?? "",
                ]
                let json = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
                try? json?.write(to: URL(fileURLWithPath: path + ".json"))
            }
        }
        // Copies the table under a UTF-16 offset 2 s in to a private
        // pasteboard and dumps what landed: `-MarcusDebugCopyTable
        // "offset;/out.json"`.
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugCopyTable"), !debugTableCopied {
            debugTableCopied = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 2, let offset = Int(parts[0]) else { return }
                let result = self.editorController.debugCopyTable(caret: offset)
                let payload: [String: Any] = [
                    "handled": result.handled, "tabSeparated": result.tabSeparated, "html": result.html,
                ]
                let json = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
                try? json?.write(to: URL(fileURLWithPath: parts[1]))
            }
        }
        // Places the caret at a UTF-16 offset once the first render had
        // time to finish — exercises the caret→preview sync end to end.
        let caretAt = UserDefaults.standard.integer(forKey: "MarcusDebugCaretAt")
        if caretAt > 0, !debugCaretScheduled {
            debugCaretScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.editorController.goTo(range: NSRange(location: caretAt, length: 0))
            }
        }
        // Dumps the preview scroll state as JSON once the sync above had
        // time to run — lets automated checks assert the scroll happened
        // without needing a screenshot.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugDumpSyncState"),
           !debugSyncDumpScheduled {
            debugSyncDumpScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
                guard let self else { return }
                let state: (originY: CGFloat, documentHeight: CGFloat) =
                    self.previewController?.debugScrollState ?? (originY: 0, documentHeight: 0)
                let list = self.lastAnchors.map { "[\($0.sourceLine), \($0.location)]" }
                    .joined(separator: ", ")
                let json = "{\"clipOriginY\": \(state.originY), " +
                    "\"documentHeight\": \(state.documentHeight), " +
                    "\"anchors\": [\(list)], " +
                    "\"syncedLocation\": \(self.lastSyncedLocation), " +
                    "\"editorCaret\": \(self.editorController.position.selection.location), " +
                    "\"textLength\": \(self.document.textStorage.length), " +
                    "\"badge\": \"\(self.previewController?.debugBadgeInfo ?? "no preview")\"}"
                try? json.write(toFile: path, atomically: true, encoding: .utf8)
            }
        }
        // Applies a super/subscript command (D17) to a range — or the word at
        // a caret when the length is 0 — and dumps the resulting document text,
        // so the Format-menu wiring (selection handling, word-at-caret, toggle)
        // is verifiable without keyboard interaction. Value:
        // "super|sub;loc,len;/out.json".
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugApplyScript"),
           !debugScriptApplied {
            debugScriptApplied = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 3,
                      case let loc = parts[1].components(separatedBy: ","),
                      loc.count == 2, let l = Int(loc[0]), let n = Int(loc[1]) else { return }
                let text = self.editorController.debugApplyScript(
                    variant: parts[0], selection: NSRange(location: l, length: n))
                let escaped = text.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                try? "{\"text\": \"\(escaped)\"}".write(
                    toFile: parts[2], atomically: true, encoding: .utf8)
            }
        }
        // Pastes a string over a range through the ⌘V path, 2 s in, and
        // dumps the result: `-MarcusDebugPaste "https://x;loc,len;/out.json"`
        // asserts the paste-URL-over-selection link aid end to end.
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugPaste"),
           !debugPasted {
            debugPasted = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 3,
                      case let loc = parts[1].components(separatedBy: ","),
                      loc.count == 2, let l = Int(loc[0]), let n = Int(loc[1]) else { return }
                let result = self.editorController.debugPaste(
                    parts[0], selection: NSRange(location: l, length: n))
                let escaped = result.text.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                try? "{\"text\": \"\(escaped)\", \"caret\": \(result.caret), \"linked\": \(result.linked)}".write(
                    toFile: parts[2], atomically: true, encoding: .utf8)
            }
        }
        // Runs Insert Link over a range 2 s in and dumps text and selection:
        // `-MarcusDebugInsertLink "loc,len;/out.json"`, with an optional
        // third field standing in for the clipboard (`…;https://x`).
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugInsertLink"), !debugLinkInserted {
            debugLinkInserted = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count >= 2,
                      case let loc = parts[0].components(separatedBy: ","),
                      loc.count == 2, let l = Int(loc[0]), let n = Int(loc[1]) else { return }
                let result = self.editorController.debugInsertLink(
                    selection: NSRange(location: l, length: n), clipboard: parts.count > 2 ? parts[2] : nil)
                let escaped = result.text.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                let json = "{\"text\": \"\(escaped)\", \"selection\": [\(result.selection.location), " +
                    "\(result.selection.length)], \"handled\": \(result.handled)}"
                try? json.write(toFile: parts[1], atomically: true, encoding: .utf8)
            }
        }
        // Pastes image files as if copied in Finder and dumps the result:
        // `-MarcusDebugInsertImage "/a.png,/b.png;loc,len;/out.json"`.
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugInsertImage"), !debugImagesInserted {
            debugImagesInserted = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 3,
                      case let loc = parts[1].components(separatedBy: ","),
                      loc.count == 2, let l = Int(loc[0]), let n = Int(loc[1]) else { return }
                let files = parts[0].components(separatedBy: ",").map { URL(fileURLWithPath: $0) }
                let result = self.editorController.debugPasteImages(files, selection: NSRange(location: l, length: n))
                let escaped = result.text.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                let json = "{\"text\": \"\(escaped)\", \"selection\": [\(result.selection.location), " +
                    "\(result.selection.length)], \"handled\": \(result.handled), \"sheet\": \(result.sheet)}"
                try? json.write(toFile: parts[2], atomically: true, encoding: .utf8)
            }
        }
        // Formats the table under a UTF-16 offset 2 s in and dumps the text
        // and the caret: `-MarcusDebugFormatTable "offset;/out.json"`.
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugFormatTable"), !debugTableFormatted {
            debugTableFormatted = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 2, let caret = Int(parts[0]) else { return }
                let result = self.editorController.debugFormatTable(caret: caret)
                let escaped = result.text.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                    .replacingOccurrences(of: "\n", with: "\\n")
                let json = "{\"text\": \"\(escaped)\", \"caret\": \(result.caret)}"
                try? json.write(toFile: parts[1], atomically: true, encoding: .utf8)
            }
        }
        // Inserts an empty table at a UTF-16 offset without the sheet:
        // `-MarcusDebugInsertTable "offset;rows;columns;/out.json"`; and
        // Tab/Shift-Tab inside a table: `-MarcusDebugTableTab
        // "offset;forward|backward;/out.json"`. Both dump text and selection.
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugInsertTable"), !debugTableInserted {
            debugTableInserted = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 4, let caret = Int(parts[0]),
                      let rows = Int(parts[1]), let columns = Int(parts[2]) else { return }
                let result = self.editorController.debugInsertTable(caret: caret, rows: rows, columns: columns)
                try? Self.debugJSON(text: result.text, selection: result.selection, handled: true)
                    .write(toFile: parts[3], atomically: true, encoding: .utf8)
            }
        }
        // Opens the Insert Table sheet itself (to look at it):
        // `-MarcusDebugShowInsertTable YES`.
        if UserDefaults.standard.bool(forKey: "MarcusDebugShowInsertTable"), !debugInsertTableShown {
            debugInsertTableShown = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.editorController.insertMarkdownTable(nil)
            }
        }
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugTableTab"), !debugTableTabbed {
            debugTableTabbed = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 3, let caret = Int(parts[0]) else { return }
                let result = self.editorController.debugTableTab(caret: caret, forward: parts[1] != "backward")
                try? Self.debugJSON(text: result.text, selection: result.selection, handled: result.handled)
                    .write(toFile: parts[2], atomically: true, encoding: .utf8)
            }
        }
        // Types one key over a selection, as the keyboard would, and dumps
        // text, selection and whether it wrapped: `-MarcusDebugWrap
        // "*;loc,len;/out.json"`; with ";dead" the dead-key calls are made
        // by hand (marked text, then the character); with ";keys" the first
        // field is a list of key codes ("41+option 49") fed as real events
        // through the input context, dead keys of the current layout included.
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugWrap"), !debugWrapped {
            debugWrapped = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count >= 3 else { return }
                let range = parts[1].components(separatedBy: ",").compactMap { Int($0) }
                guard range.count == 2 else { return }
                let result = self.editorController.debugWrap(
                    typed: parts[0], selection: NSRange(location: range[0], length: range[1]),
                    mode: parts.count > 3 ? parts[3] : "insert")
                try? Self.debugJSON(text: result.text, selection: result.selection, handled: result.handled)
                    .write(toFile: parts[2], atomically: true, encoding: .utf8)
                // Sidecar: the setMarkedText / insertText calls the keys produced.
                try? result.trace.write(toFile: parts[2] + ".trace.txt", atomically: true, encoding: .utf8)
            }
        }
        // Shares the document as HTML or PDF 2 s in and, 3 s later, dumps
        // what the share sheet got — the file (path, bytes), the services the
        // picker proposed and the visible non-document windows (the sheet's
        // popover): `-MarcusDebugShare "pdf;/out.json"` (or html, rtf, docx).
        if let spec = UserDefaults.standard.string(forKey: "MarcusDebugShare"), !debugShared {
            debugShared = true
            let parts = spec.components(separatedBy: ";")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self, parts.count == 2 else { return }
                switch parts[0] {
                case "pdf": self.document.shareAsPDF(nil)
                case "rtf": self.document.shareAsRTF(nil)
                case "docx": self.document.shareAsDocx(nil)
                default: self.document.shareAsHTML(nil)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    guard let self else { return }
                    let url = self.document.debugSharedFileURL
                    let bytes = url.flatMap {
                        (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.size] as? Int
                    } ?? -1
                    let services = self.document.debugProposedSharingServices
                        .map { "\"\($0)\"" }.joined(separator: ", ")
                    let windows = NSApp.windows
                        .filter { $0.isVisible && !($0 is DocumentWindow) }
                        .map { "\"\(String(describing: type(of: $0)))\"" }.joined(separator: ", ")
                    let json = "{\"file\": \"\(url?.path ?? "")\", \"bytes\": \(bytes), " +
                        "\"services\": [\(services)], \"otherWindows\": [\(windows)]}"
                    try? json.write(toFile: parts[1], atomically: true, encoding: .utf8)
                }
            }
        }
        // ⌘-clicks a link target 1 s in, without the mouse and without the
        // permission panel (what it would have asked for lands in the
        // dump's `permissions.lastRequest`): `-MarcusDebugOpenLink otro.md`.
        if let target = UserDefaults.standard.string(forKey: "MarcusDebugOpenLink"), !debugLinkOpened {
            debugLinkOpened = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                FolderPermissions.shared.debugSuppressPanel = true
                self?.debugOpenLink(target)
            }
        }
        // Dumps the document's identity as JSON after 2 s — format
        // classification, subtitle and count bar (Fase 6), asserted by
        // automated checks without a screenshot.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugDumpDocState"),
           !debugDocDumpScheduled {
            debugDocDumpScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self else { return }
                // The font at the start tells whether Markdown styling was
                // applied: "# título" opens 24 pt bold in Markdown, 14 pt
                // regular in honest plain text.
                let font = self.document.textStorage.length > 0
                    ? self.document.textStorage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
                    : nil
                // Cloud files waited for before opening (DownloadWait).
                let waits = DownloadWait.debugWaits.map {
                    "{\"name\": \"\($0.name)\", \"ms\": \(Int($0.milliseconds)), " +
                        "\"message\": \"\($0.message)\", \"cancelled\": \($0.cancelled)}"
                }.joined(separator: ", ")
                let json = "{\"displayName\": \"\(self.document.displayName ?? "")\", " +
                    "\"fileURL\": \"\(self.document.fileURL?.path ?? "")\", " +
                    "\"formatName\": \"\(self.document.format.displayName)\", " +
                    "\"isMarkdown\": \(self.document.format.isMarkdown), " +
                    "\"supportsMarkdown\": \(self.document.format.supportsMarkdown), " +
                    "\"fontAtStart\": \"\(font.map { "\($0.fontName) \($0.pointSize)" } ?? "none")\", " +
                    "\"subtitle\": \"\(self.view.window?.subtitle ?? "")\", " +
                    "\"countBar\": \"\(self.editorController.debugCountBarText)\", " +
                    "\"spellChecking\": \(self.editorController.debugSpellChecking), " +
                    "\"spellingLanguage\": \"\(SpellingLanguage.debugDescription)\", " +
                    "\"downloadWaits\": [\(waits)], " +
                    "\"windowIsKey\": \(self.view.window?.isKeyWindow ?? false), " +
                    "\"tabSelected\": \(self.view.window.map { $0.tabGroup?.selectedWindow === $0 } ?? false), " +
                    "\"tabCount\": \(self.view.window?.tabGroup?.windows.count ?? 0), " +
                    "\"permissions\": \(self.debugPermissionsJSON()), " +
                    "\"previewText\": \"\(self.previewController?.debugPreviewText ?? "(preview not shown)")\"}"
                try? json.write(toFile: path, atomically: true, encoding: .utf8)
            }
        }
        // Dumps the accessibility naming of the own views (outline rows,
        // count bar, preview, editor, full-window badge) plus the last
        // mode-change announcement and the key-view loop — lets automated
        // checks assert the VoiceOver wiring (v0.7.0) without VoiceOver.
        // Pair with -MarcusDebugShowPreview / -MarcusDebugShowOutline /
        // -MarcusShowWordCount to populate the views first.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugDumpA11y"),
           !debugA11yDumpScheduled {
            debugA11yDumpScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.dumpAccessibility(to: path)
            }
        }
        // Types text into the editor 1 s after appearing, through the same
        // insertText path as the keyboard (delegate, undo, highlighting), so
        // typing-time behavior (layout, spelling) can be reproduced without
        // simulated key events. "\n" in the value is a Return.
        if let text = UserDefaults.standard.string(forKey: "MarcusDebugTypeText"), !debugTyped {
            debugTyped = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.editorController.debugType(text.replacingOccurrences(of: "\\n", with: "\n"))
            }
        }
        // Writes a PNG of the window's content 3 s after appearing, drawn by
        // the app itself (cacheDisplay) — no screen-recording permission and
        // nothing of the user's screen, unlike screencapture.
        if let path = UserDefaults.standard.string(forKey: "MarcusDebugSnapshot"), !debugSnapshotScheduled {
            debugSnapshotScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                guard let content = self?.view.window?.contentView,
                      let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
                content.cacheDisplay(in: content.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                // Sidecar with the editor's geometry, for diagnosing layout
                // from numbers rather than pixels.
                guard let self else { return }
                let panes = self.splitView.arrangedSubviews.map { "\($0.frame.width)" }.joined(separator: ", ")
                let json = String(self.editorController.debugGeometry.dropLast()) +
                    ", \"paneWidths\": [\(panes)], \"previewVisible\": \(self.previewVisible), " +
                    "\"outlineVisible\": \(self.outlineVisible), " +
                    "\"scrollTranslates\": \(self.editorController.debugScrollTranslatesMask)}"
                try? String(json).write(toFile: path + ".json", atomically: true, encoding: .utf8)
                try? self.editorController.debugHorizontalConstraints.joined(separator: "\n")
                    .write(toFile: path + ".constraints.txt", atomically: true, encoding: .utf8)
            }
        }
        // Toggles the preview N seconds after appearing — lets automated
        // checks capture the show/hide transition (e.g. full-window mode).
        let toggleAfter = UserDefaults.standard.double(forKey: "MarcusDebugTogglePreviewAfter")
        if toggleAfter > 0, !debugToggleScheduled {
            debugToggleScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + toggleAfter) { [weak self] in
                self?.togglePreview(nil)
            }
        }
    }

    /// Folder permission state for `-MarcusDebugDumpDocState`: the grants
    /// stored and held, the images of this document out of reach, whether
    /// the strip is up, whether an export would ask first, and the open
    /// documents (for the ⌘-click hook).
    private func debugPermissionsJSON() -> String {
        var state = FolderPermissions.shared.debugState
        state["blockedImages"] = blockedImages.map(\.lastPathComponent)
        state["strip"] = previewController?.debugPermissionStripVisible ?? false
        state["exportWouldAsk"] = !document.imagesBlockedForExport().isEmpty
        state["documents"] = NSDocumentController.shared.documents.map { $0.displayName ?? "" }
        state["sheet"] = view.window?.attachedSheet.map { String(describing: type(of: $0)) } ?? ""
        let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    private var debugLinkOpened = false
    private var debugPDFExported = false
    private var debugXlsxExported = false
    private var debugTableCopied = false
    private var debugLinkInserted = false
    private var debugToggleScheduled = false
    private var debugCaretScheduled = false
    private var debugSyncDumpScheduled = false
    private var debugDocDumpScheduled = false
    private var debugA11yDumpScheduled = false
    private var debugScriptApplied = false
    private var debugPasted = false
    private var debugShared = false
    private var debugImagesInserted = false
    private var debugRTFExported = false
    private var debugDocxExported = false
    private var debugTableFormatted = false
    private var debugTableInserted = false
    private var debugTableTabbed = false
    private var debugInsertTableShown = false

    private static func debugJSON(text: String, selection: NSRange, handled: Bool) -> String {
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "{\"text\": \"\(escaped)\", \"selection\": [\(selection.location), \(selection.length)], \"handled\": \(handled)}"
    }
    private var debugTyped = false
    private var debugWrapped = false
    private var debugSnapshotScheduled = false
    private var fileURLObservation: NSKeyValueObservation?

    // MARK: - Lazy panes

    /// The preview pane, created and attached on first show. Always the
    /// last pane: outline | editor | preview.
    @discardableResult
    private func ensurePreview() -> PreviewViewController {
        if let existing = previewController { return existing }
        let controller = PreviewViewController()
        let item = NSSplitViewItem(viewController: controller)
        item.minimumThickness = 280
        item.canCollapse = true
        item.isCollapsed = true
        addSplitViewItem(item)
        controller.apply(background: EditorTheme.current.palette.background)
        previewController = controller
        previewItem = item
        return controller
    }

    /// The outline pane, created and attached on first show. Always the
    /// first pane.
    @discardableResult
    private func ensureOutline() -> OutlineViewController {
        if let existing = outlineController { return existing }
        let controller = OutlineViewController()
        let item = NSSplitViewItem(viewController: controller)
        item.minimumThickness = 160
        item.maximumThickness = 320
        item.canCollapse = true
        item.isCollapsed = true
        insertSplitViewItem(item, at: 0)
        controller.onSelect = { [weak self] item in
            self?.editorController.goTo(range: item.range)
        }
        outlineController = controller
        outlineItem = item
        return controller
    }

    // MARK: - Toggle

    @objc func togglePreview(_ sender: Any?) {
        setPreviewVisible(!previewVisible, announcing: true)
    }

    private func setPreviewVisible(_ visible: Bool, announcing: Bool) {
        previewVisible = visible
        if previewVisible { ensurePreview() }
        applyPreviewLayout()
        if previewVisible { scheduleRender(afterDelay: 0) }
        view.window?.invalidateRestorableState()
        // The layout shift is silent to VoiceOver; say what changed.
        if announcing {
            announce(previewVisible ? L("Preview shown") : L("Preview hidden"))
        }
    }

    // MARK: - Window state restoration

    private static let previewStateKey = "MarcusPreviewVisible"
    private static let outlineStateKey = "MarcusOutlineVisible"

    /// Called by the window when AppKit saves its restorable state.
    func encodePaneState(with coder: NSCoder) {
        coder.encode(previewVisible, forKey: Self.previewStateKey)
        coder.encode(outlineVisible, forKey: Self.outlineStateKey)
    }

    /// Called by the window after NSDocument reopened it at relaunch. No
    /// animation and no VoiceOver announcement: the panes were there when
    /// the user left, nothing is changing before their eyes.
    func restorePaneState(with coder: NSCoder) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            if coder.decodeBool(forKey: Self.previewStateKey), !previewVisible {
                setPreviewVisible(true, announcing: false)
            }
            if coder.decodeBool(forKey: Self.outlineStateKey), !outlineVisible {
                setOutlineVisible(true, announcing: false)
            }
        }
    }

    /// Latest VoiceOver announcement, for `-MarcusDebugDumpA11y`.
    private(set) var lastAccessibilityAnnouncement = ""

    /// Posts a VoiceOver announcement for a mode change. High priority so it
    /// survives the user's own navigation; posted to the window (VoiceOver
    /// routes app-wide announcements through the key window).
    private func announce(_ message: String) {
        lastAccessibilityAnnouncement = message
        guard let window = view.window else { return }
        NSAccessibility.post(
            element: window,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }

    private func applyPreviewLayout() {
        guard let previewItem else { return }  // preview never shown yet
        if PreviewMode.current == .full {
            // Full-window mode swaps the whole window between editor and
            // preview, so it crossfades: sliding panes animate to widths
            // that never sum to the window and flash a bare two-pane split.
            crossfade {
                previewItem.isCollapsed = !previewVisible
                editorItem.isCollapsed = previewVisible
            }
        } else {
            // Side panel: the slide reads naturally here; keep it. The
            // editor is restored instantly if full mode left it collapsed
            // (e.g. the setting changed while the preview was visible).
            editorItem.isCollapsed = false
            previewItem.animator().isCollapsed = !previewVisible
        }
        updateModeIndicator()
    }

    /// Full-window preview replaces the editor entirely, so the window
    /// subtitle says which mode it is in while it lasts — plus a discreet
    /// badge on the content, because in macOS full screen the title bar
    /// (and the subtitle with it) auto-hides. Panel mode needs neither:
    /// the editor stays visible next to the preview.
    ///
    /// When the preview indicator is not showing, the subtitle names the
    /// format of non-Markdown documents (Fase 6): a `.txt` announces
    /// itself as plain text because it *is* plain text.
    private func updateModeIndicator() {
        let showing = previewVisible && PreviewMode.current == .full
        let format = document.format
        view.window?.subtitle = showing ? L("Preview")
            : (format.isMarkdown ? "" : format.displayName)
        previewController?.setModeBadge(visible: showing,
                                        tint: EditorTheme.current.palette.preview.secondaryText)
    }

    /// Applies a layout change under a dissolving snapshot of the current
    /// content. NOT a `CATransition` on the backing layer: AppKit owns the
    /// layers of layer-backed views, and mutating them detaches the window's
    /// surface from the window server (the window goes blank and off screen).
    private var fadeSnapshot: NSImageView?

    private func crossfade(_ change: () -> Void) {
        // A rapid re-toggle mid-fade must not bake the dissolving snapshot
        // into the next one.
        fadeSnapshot?.removeFromSuperview()
        fadeSnapshot = nil
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            change()
            return
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        let snapshot = NSImageView(frame: view.bounds)
        snapshot.image = image
        snapshot.imageScaling = .scaleAxesIndependently
        snapshot.autoresizingMask = [.width, .height]
        view.addSubview(snapshot, positioned: .above, relativeTo: nil)
        fadeSnapshot = snapshot
        change()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            snapshot.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // AppKit calls this on the main thread; the API just predates
            // the @MainActor annotations, so Swift 6 can't see it.
            MainActor.assumeIsolated {
                snapshot.removeFromSuperview()
                if self?.fadeSnapshot === snapshot { self?.fadeSnapshot = nil }
            }
        })
    }

    private var appliedTheme = EditorTheme.current
    private var appliedZoom = EditorZoom.factor
    private var appliedPreviewMode = PreviewMode.current

    @objc private func defaultsDidChange(_ notification: Notification) {
        // UserDefaults.didChangeNotification fires for any key — ours or the
        // system's (open/save panels write theirs). Only a real mode change
        // re-applies the layout: in full-window mode that is a snapshot
        // crossfade, not something to run on every zoom step.
        let mode = PreviewMode.current
        if mode != appliedPreviewMode {
            appliedPreviewMode = mode
            if previewVisible { applyPreviewLayout() }
        }
        // The preview follows the editor theme's inks and the text zoom (D18).
        let theme = EditorTheme.current
        let zoom = EditorZoom.factor
        if theme != appliedTheme || zoom != appliedZoom {
            appliedTheme = theme
            appliedZoom = zoom
            previewController?.apply(background: theme.palette.background)
            if previewVisible { scheduleRender(afterDelay: 0) }
        }
    }

    /// The editor's caret and scroll, for the document to keep across a
    /// silent reload.
    var editorPosition: EditorViewController.Position {
        get { editorController.position }
        set { editorController.position = newValue }
    }

    /// A heading reached from the Help menu: caret there and the line at
    /// the top of the editor, as the outline does.
    func revealHeading(at range: NSRange) {
        editorController.goTo(range: range)
    }

    // MARK: - Editor commands reachable from any pane

    /// Word count and Copy as HTML act on the editor, but are handled here
    /// so they stay available when the preview's text view (full-window
    /// mode puts the focus there) or the outline is the first responder —
    /// the editor controller is not in those responder chains.
    @objc func toggleWordCount(_ sender: Any?) {
        editorController.toggleWordCount()
    }

    @objc func copyAsHTML(_ sender: Any?) {
        editorController.copyAsHTML()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(togglePreview(_:)) {
            menuItem.title = previewVisible ? L("Hide Preview") : L("Show Preview")
        }
        if menuItem.action == #selector(toggleWordCount(_:)) {
            menuItem.title = editorController.isWordCountVisible ? L("Hide Word Count") : L("Show Word Count")
        }
        if menuItem.action == #selector(copyAsHTML(_:)) {
            // Interprets the document as Markdown: off for honest plain text.
            return document.format.supportsMarkdown
        }
        if menuItem.action == #selector(toggleOutline(_:)) {
            menuItem.title = outlineVisible ? L("Hide Outline") : L("Show Outline")
            // The outline reads Markdown headings; a .conf's "# comment"
            // lines are not sections (Fase 6).
            return document.format.supportsMarkdown
        }
        return true
    }

    // MARK: - Outline

    @objc func toggleOutline(_ sender: Any?) {
        setOutlineVisible(!outlineVisible, announcing: true)
    }

    private func setOutlineVisible(_ visible: Bool, announcing: Bool) {
        outlineVisible = visible
        if outlineVisible { ensureOutline() }
        outlineItem?.animator().isCollapsed = !outlineVisible
        if outlineVisible { refreshOutline() }
        view.window?.invalidateRestorableState()
        if announcing {
            announce(outlineVisible ? L("Outline shown") : L("Outline hidden"))
        }
    }

    /// Derives the outline from the highlighter's scan — already fresh after
    /// every edit, so nothing is re-parsed here.
    private func refreshOutline() {
        guard let outlineController else { return }
        // Belt and braces: the menu item is disabled for non-Markdown, but
        // the sidebar may already be open when Save As flips the format.
        guard document.format.supportsMarkdown else {
            outlineController.show([])
            return
        }
        let text = document.textStorage.string
        let scan = document.highlighter.lastScan ?? MarkdownScanner.scan(text)
        outlineController.show(MarkdownOutline.items(from: scan, in: text))
    }

    private func scheduleOutlineRefresh() {
        guard outlineVisible else { return }
        outlineDebounce?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refreshOutline() }
        outlineDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    // MARK: - Editor → preview sync (Fase 5)

    /// Anchors from the last completed render; empty while the preview is
    /// hidden (nothing renders, nothing to sync).
    private var lastAnchors: [PreviewAnchor] = []
    private var lastSyncedLocation = -1
    private var syncDebounce: DispatchWorkItem?

    /// In panel mode, the preview follows the caret by section. Debounced:
    /// selection changes fire on every keystroke. Full-window mode has no
    /// editor on screen, so there is nothing to follow.
    private func scheduleSync(caret: Int) {
        guard previewVisible, PreviewMode.current == .panel, !lastAnchors.isEmpty else { return }
        syncDebounce?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.performSync(caret: caret) }
        syncDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func performSync(caret: Int) {
        guard previewVisible, PreviewMode.current == .panel else { return }
        let text = document.textStorage.string
        let scan = document.highlighter.lastScan ?? MarkdownScanner.scan(text)
        let line = scan.lineNumber(at: caret)
        let location = PreviewSync.location(forSourceLine: line, anchors: lastAnchors)
        // Only move when the target section changes — re-anchoring on every
        // caret step inside a section would fight the preview's own scroll.
        guard location != lastSyncedLocation else { return }
        lastSyncedLocation = location
        previewController?.scroll(toCharacterLocation: location)
    }

    // MARK: - Accessibility verification hook

    /// Writes the own views' VoiceOver naming as JSON for `-MarcusDebugDumpA11y`.
    private func dumpAccessibility(to path: String) {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "\n", with: " ")
        }
        func array(_ items: [String]) -> String {
            items.map { "\"\(esc($0))\"" }.joined(separator: ", ")
        }
        let json = "{" +
            "\"editorLabel\": \"\(esc(editorController.debugEditorA11yLabel))\", " +
            "\"countBarLabel\": \"\(esc(editorController.debugCountBarA11yLabel))\", " +
            "\"previewLabel\": \"\(esc(previewController?.debugPreviewA11yLabel ?? "(no preview)"))\", " +
            "\"badgeLabel\": \"\(esc(previewController?.debugBadgeA11yLabel ?? "(no preview)"))\", " +
            "\"outlineTableLabel\": \"\(esc(outlineController?.debugTableA11yLabel ?? "(no outline)"))\", " +
            "\"outlineRows\": [\(array(outlineController?.debugRowA11yLabels ?? []))], " +
            "\"lastAnnouncement\": \"\(esc(lastAccessibilityAnnouncement))\", " +
            "\"firstResponder\": \"\(esc(firstResponderLabel()))\", " +
            "\"dynamicTypeScale\": \(DynamicType.scale), " +
            "\"previewFontAtStart\": \(previewController?.debugFirstFontSize ?? 0), " +
            "\"paneOrder\": [\(array(paneOrderLabels()))]}"
        try? json.write(toFile: path, atomically: true, encoding: .utf8)
    }

    /// The split's arranged panes in visual (leading→trailing) order. This is
    /// the order VoiceOver walks the panes and the logical focus order the
    /// v0.7.0 scope asks for: outline → editor → preview.
    private func paneOrderLabels() -> [String] {
        // Each arranged subview is an _NSSplitViewItemViewWrapper; the
        // controller's view lives inside it, so match by descent, not identity.
        splitView.arrangedSubviews.map { sub in
            if outlineController?.view.isDescendant(of: sub) == true { return "outline" }
            if editorController?.view.isDescendant(of: sub) == true { return "editor" }
            if previewController?.view.isDescendant(of: sub) == true { return "preview" }
            return String(describing: type(of: sub))
        }
    }

    /// Where keyboard focus initially lands (the editor, so the user can type
    /// at once) — for the same hook.
    private func firstResponderLabel() -> String {
        guard let responder = view.window?.firstResponder as? NSView else { return "none" }
        return responder.accessibilityLabel()?.isEmpty == false
            ? responder.accessibilityLabel()!
            : String(describing: type(of: responder))
    }

    // MARK: - Rendering pipeline

    private func honestPreviewMessage() -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let text = String(
            format: L("This format (%@) has no preview. Marcus is a primary tool for text, optimized for Markdown."),
            document.format.displayName
        )
        return NSAttributedString(string: "\n\n" + text, attributes: [
            .font: NSFont.systemFont(ofSize: DynamicType.scaled(13)),
            .foregroundColor: EditorTheme.current.palette.preview.secondaryText,
            .paragraphStyle: paragraph,
        ])
    }

    @objc private func storageDidChange(_ notification: Notification) {
        scheduleRender(afterDelay: 0.3)
        scheduleOutlineRefresh()
    }

    private func scheduleRender(afterDelay delay: TimeInterval) {
        guard previewVisible else { return }
        debounce?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.startRender() }
        debounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func startRender() {
        renderGeneration += 1
        let generation = renderGeneration
        // Honest preview (Fase 6): the plain-text formats get a message,
        // not a render that would pretend the file is Markdown.
        guard document.format.supportsMarkdown else {
            previewController?.show(honestPreviewMessage())
            lastAnchors = []
            updatePermissionStrip(unloadedImages: [])
            return
        }
        let text = document.textStorage.string
        let options = PreviewRenderOptions(
            baseURL: document.fileURL?.deletingLastPathComponent(),
            palette: EditorTheme.current.palette.preview,
            // Captured on the main thread; the render runs off it. Dynamic
            // Type (v0.7.0) and the in-app zoom (D18) compose here.
            fontScale: DynamicType.scale * EditorZoom.factor
        )
        Task.detached(priority: .userInitiated) {
            let rendered = MarkdownPreviewRenderer.render(text, options: options)
            await MainActor.run { [weak self] in
                guard let self, generation == self.renderGeneration else { return }
                self.previewController?.show(rendered.string)
                self.lastAnchors = rendered.anchors
                self.updatePermissionStrip(unloadedImages: rendered.unloadedImages)
            }
        }
    }

    // MARK: - Folder permission (sandbox)

    /// Images the last render could not read for lack of permission.
    private var blockedImages: [URL] = []

    /// In the sandbox, images out of reach put a strip over the preview
    /// offering the folder permission — never a dialog nobody asked for.
    /// Outside the sandbox nothing is ever blocked and no strip exists.
    private func updatePermissionStrip(unloadedImages: [URL]) {
        guard FolderPermissions.isSandboxed else { return }
        blockedImages = FolderPermissions.shared.blocked(unloadedImages)
        let folder = FolderAccess.folderToRequest(
            documentFolder: document.fileURL?.deletingLastPathComponent().path,
            blocked: blockedImages.map(\.path))
        previewController?.setPermissionStrip(visible: folder != nil, palette: EditorTheme.current.palette) { [weak self] in
            guard let self else { return }
            // Granting posts FolderPermissions.didChange, which renders again.
            self.document.requestFolderPermission(
                message: L("Choose the folder with this document's images, so Marcus can show them."))
        }
    }

    /// ⌘-click on a link, from the verification hook.
    func debugOpenLink(_ target: String) {
        editorController.open(linkTarget: target)
    }
}
