import AppKit
import MarcusCore
import MarcusPreview
import UniformTypeIdentifiers

/// The document's side of the sandbox folder permission
/// (`FolderPermissions`): asking for its folder, the sheet before an
/// export that would lose its images, and ⌘-click on links to local
/// files. Outside the sandbox every path here falls straight through to
/// what Marcus always did.
extension MarkdownDocument {

    /// The open panel on the document's folder, as a sheet on its window.
    /// `completion` gets whether the folder (or one containing it) was
    /// granted; nothing happens for a document without a file or a window.
    func requestFolderPermission(message: String, completion: (@MainActor (Bool) -> Void)? = nil) {
        guard let folder = fileURL?.deletingLastPathComponent(), let window = windowForSheet else {
            completion?(false)
            return
        }
        FolderPermissions.shared.request(documentFolder: folder, message: message, window: window) { granted in
            completion?(granted)
        }
    }

    // MARK: - Exports, printing and sharing

    enum ImageUse {
        case export, print
    }

    /// The local images of the document that an export could not read for
    /// lack of permission. Always empty outside the sandbox.
    func imagesBlockedForExport() -> [URL] {
        guard FolderPermissions.isSandboxed, format.supportsMarkdown,
              let folder = fileURL?.deletingLastPathComponent() else { return [] }
        return FolderPermissions.shared.blocked(
            MarkdownImageReferences.localFiles(in: textStorage.string, baseURL: folder))
    }

    /// Runs `action` — an export, a print job, a share — after settling
    /// the images: when some are out of reach in the sandbox, a sheet
    /// offers the folder permission first, or going on without them (each
    /// image then leaves as its alternative text, as the exporters do with
    /// one that is missing). With nothing blocked, and always outside the
    /// sandbox, `action` runs at once.
    func afterImagePermission(_ use: ImageUse, _ action: @escaping @MainActor () -> Void) {
        guard !imagesBlockedForExport().isEmpty, let window = windowForSheet else {
            action()
            return
        }
        let alert = NSAlert()
        alert.messageText = L("Marcus doesn't have permission to read this document's images")
        alert.informativeText = L("Allow access to the document's folder to include them, or go on without them: each image will be replaced by its description.")
        alert.addButton(withTitle: L("Allow…"))
        alert.addButton(withTitle: use == .print ? L("Print Without Images") : L("Export Without Images"))
        alert.addButton(withTitle: L("Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            // After the alert's sheet is gone, or the next panel cannot
            // attach to the window.
            DispatchQueue.main.async {
                guard let self else { return }
                switch response {
                case .alertFirstButtonReturn:
                    self.requestFolderPermission(
                        message: L("Choose the folder with this document's images, so Marcus can include them.")
                    ) { granted in
                        if granted { action() }
                    }
                case .alertSecondButtonReturn:
                    action()
                default:
                    break
                }
            }
        }
    }

    // MARK: - ⌘-click on a local link (sandbox only)

    /// Opens the file a link points at: with the permission in hand, text
    /// opens in Marcus and anything else goes to the system; without it,
    /// the folder is asked for first — the ⌘-click is the user asking.
    func openLocalLink(_ url: URL) {
        let file = URL(fileURLWithPath: url.path).standardizedFileURL
        guard !FolderPermissions.shared.blocked([file]).isEmpty else {
            Self.open(file)
            return
        }
        requestFolderPermission(
            message: String(format: L("Choose this document's folder, so Marcus can open “%@”."), file.lastPathComponent)
        ) { granted in
            if granted { Self.open(file) }
        }
    }

    /// Text is Marcus's to open (the formats it treats as Markdown, and
    /// whatever the system knows as plain text: code, logs, config);
    /// images, PDFs, folders and the rest go to their own apps.
    static func opensInMarcus(_ file: URL) -> Bool {
        let pathExtension = file.pathExtension
        if DocumentFormat.classify(pathExtension: pathExtension).supportsMarkdown { return true }
        return UTType(filenameExtension: pathExtension)?.conforms(to: .plainText) ?? false
    }

    private static func open(_ file: URL) {
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory)
        guard exists, !isDirectory.boolValue, opensInMarcus(file) else {
            NSWorkspace.shared.open(file)
            return
        }
        NSDocumentController.shared.openDocument(withContentsOf: file, display: true) { _, _, error in
            if let error { NSApp.presentError(error) }
        }
    }
}
