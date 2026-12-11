import AppKit
import MarcusCore
import UniformTypeIdentifiers

/// Fase 6 (D15) — opt-in: with "Open any text file" on, the open panel
/// accepts any file and types Marcus did not declare resolve to plain
/// text. Off (the default), the declared types rule, as always — code
/// and logs already opened by conforming to `public.plain-text`.
enum OpenAnyText {
    static let defaultsKey = "MarcusOpenAnyText"

    @MainActor
    static var enabled: Bool {
        UserDefaults.standard.bool(forKey: defaultsKey)
    }
}

/// Installed as the shared controller from main.swift (the first
/// NSDocumentController instantiated becomes `shared`).
final class MarcusDocumentController: NSDocumentController {

    /// Categories that are never text, however hard the user opts in:
    /// a JPEG squeezed through the lossy encoding fallback would show
    /// garbage that autosave could write back over the file.
    private static let neverText: [UTType] = [
        .image, .audiovisualContent, .archive, .executable, .font, .pdf,
    ]

    // MARK: - Files still in the cloud (DownloadWait)

    /// Waits kept alive until their file arrives or the user cancels.
    private var downloadWaits: [DownloadWait] = []

    /// Opening a dataless file would block in the coordinated read with no
    /// word to the user; say what is happening first, then open.
    override func openDocument(
        withContentsOf url: URL, display displayDocument: Bool,
        completionHandler: @escaping (NSDocument?, Bool, Error?) -> Void
    ) {
        // Verification hook for the sandbox (`-MarcusDebugAllowOpenedFolders
        // YES`): a folder handed over by Launch Services (`open -a Marcus
        // doc.md folder/`) is taken as granted, standing in for the open
        // panel that only a person can press.
        if FolderPermissions.isSandboxed, url.hasDirectoryPath,
           UserDefaults.standard.bool(forKey: "MarcusDebugAllowOpenedFolders") {
            FolderPermissions.shared.adopt(url)
            completionHandler(nil, false, CocoaError(.userCancelled))
            return
        }
        let completionHandler = explainingRefusal(of: url, display: displayDocument, completionHandler)
        afterDownload(of: url, completionHandler) { completion in
            super.openDocument(withContentsOf: url, display: displayDocument, completionHandler: completion)
        }
    }

    // MARK: - A refused file, said up front

    /// A file opened from Finder ("Open With → Marcus") that Marcus
    /// refuses used to leave the alert behind the Finder window, and the
    /// alert did not say the file could open after all. Now Marcus comes
    /// forward before any open error, and for a file that would open as
    /// text with "Open any text file" on, the alert offers to turn it on.
    private func explainingRefusal(
        of url: URL, display: Bool,
        _ completionHandler: @escaping (NSDocument?, Bool, Error?) -> Void
    ) -> (NSDocument?, Bool, Error?) -> Void {
        { [weak self] document, alreadyOpen, error in
            guard let error, !Self.isCancellation(error) else {
                completionHandler(document, alreadyOpen, error)
                return
            }
            NSApp.activate(ignoringOtherApps: true)
            guard let self, self.wouldOpenAsText(url) else {
                completionHandler(document, alreadyOpen, error)
                return
            }
            if self.offerOpenAnyText(for: error) {
                UserDefaults.standard.set(true, forKey: OpenAnyText.defaultsKey)
                self.openDocument(withContentsOf: url, display: display, completionHandler: completionHandler)
            } else {
                // Already answered here: AppKit must not show its own alert.
                completionHandler(nil, false, CocoaError(.userCancelled))
            }
        }
    }

    private static func isCancellation(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError
    }

    /// Refused only because "Open any text file" is off: the file exists,
    /// no declared type takes it, and it is not one of the never-text
    /// categories.
    private func wouldOpenAsText(_ url: URL) -> Bool {
        guard !OpenAnyText.enabled, url.isFileURL,
              FileManager.default.fileExists(atPath: url.path),
              !refusesAsText(url),
              let type = try? super.typeForContents(of: url)
        else { return false }
        return documentClass(forType: type) == nil
    }

    /// The system's own words for the refusal, plus the way out.
    private func offerOpenAnyText(for error: Error) -> Bool {
        let error = error as NSError
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = error.localizedDescription
        // localizedDescription already carries the reason ("Marcus cannot
        // open files in the … format"); repeating it below read twice.
        alert.informativeText = L("To open it, turn on “Open any text file” in Settings.")
        alert.addButton(withTitle: L("Turn On and Open"))
        alert.addButton(withTitle: L("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Session restoration at login goes this way; the Desktop may well
    /// have been evicted overnight.
    override func reopenDocument(
        for urlOrNil: URL?, withContentsOf contentsURL: URL, display displayDocument: Bool,
        completionHandler: @escaping (NSDocument?, Bool, Error?) -> Void
    ) {
        afterDownload(of: contentsURL, completionHandler) { completion in
            super.reopenDocument(for: urlOrNil, withContentsOf: contentsURL, display: displayDocument,
                                 completionHandler: completion)
        }
    }

    /// Runs `open` with a completion that first brings the opened
    /// document's window (its tab) to the front, then takes the wait panel
    /// down, then reports. Dismissing before the window exists let AppKit
    /// hand key back to the previous tab over the new one.
    private func afterDownload(
        of url: URL, _ completionHandler: @escaping (NSDocument?, Bool, Error?) -> Void,
        then open: @escaping @MainActor (@escaping (NSDocument?, Bool, Error?) -> Void) -> Void
    ) {
        guard CloudFile.isDataless(url) else {
            open(completionHandler)
            return
        }
        let wait = DownloadWait()
        downloadWaits.append(wait)
        wait.run(for: url) { [weak self] proceed in
            guard proceed else {
                self?.downloadWaits.removeAll { $0 === wait }
                completionHandler(nil, false, CocoaError(.userCancelled))
                return
            }
            open { document, alreadyOpen, error in
                if let window = document?.windowControllers.first?.window {
                    window.tabGroup?.selectedWindow = window
                    window.makeKeyAndOrderFront(nil)
                }
                wait.dismiss()
                self?.downloadWaits.removeAll { $0 === wait }
                completionHandler(document, alreadyOpen, error)
            }
        }
    }

    override func beginOpenPanel(
        _ openPanel: NSOpenPanel,
        forTypes inTypes: [String]?,
        completionHandler: @escaping (Int) -> Void
    ) {
        // nil lifts the filter: the panel accepts any file; whether it is
        // text gets decided when reading it.
        super.beginOpenPanel(openPanel,
                             forTypes: OpenAnyText.enabled ? nil : inTypes,
                             completionHandler: completionHandler)
    }

    override func runModalOpenPanel(_ openPanel: NSOpenPanel, forTypes types: [String]?) -> Int {
        super.runModalOpenPanel(openPanel,
                                forTypes: OpenAnyText.enabled ? nil : types)
    }

    override func typeForContents(of url: URL) throws -> String {
        do {
            let type = try super.typeForContents(of: url)
            // Stock resolution reports the file's own UTI (public.html),
            // not a declared-type match — so a type nobody handles must be
            // caught here, where the document class lookup would fail.
            guard OpenAnyText.enabled, documentClass(forType: type) == nil,
                  !refusesAsText(url) else { return type }
            // If the bytes turn out not to decode as text, the read error
            // is the honest answer (same one as always).
            return "public.plain-text"
        } catch {
            // Types the system cannot resolve at all.
            guard OpenAnyText.enabled, !refusesAsText(url) else { throw error }
            return "public.plain-text"
        }
    }

    private func refusesAsText(_ url: URL) -> Bool {
        guard let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
        else { return false }
        return Self.neverText.contains { type.conforms(to: $0) }
    }
}
