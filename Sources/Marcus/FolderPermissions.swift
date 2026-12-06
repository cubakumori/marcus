import AppKit
import MarcusCore

/// Folder permissions for the sandboxed (Mac App Store) build. Opening a
/// document grants Marcus that one file; the images next to it and the
/// files its links point at need the folder, which only the user can
/// give, through an open panel. The grant is kept as a security-scoped
/// bookmark in the preferences, keyed by folder path, and held open while
/// a document of that folder (or of a subfolder) is open.
///
/// Outside the sandbox every entry point returns at once: the files are
/// simply readable and nothing here runs (ROADMAP, «Sandbox»). The path
/// decisions are `FolderAccess` in MarcusCore; this is the system side.
@MainActor
final class FolderPermissions {

    static let shared = FolderPermissions()

    /// Posted when a folder is granted, released or forgotten: previews
    /// render again and their permission strip follows.
    static let didChange = Notification.Name("MarcusFolderPermissionsDidChange")

    nonisolated static let isSandboxed = AppSandbox.isActive(environment: ProcessInfo.processInfo.environment)

    /// `[folder path: bookmark data]`.
    static let defaultsKey = "MarcusFolderBookmarks"

    /// Folders being accessed right now, by path.
    private var held: [String: URL] = [:]
    /// The ones whose `startAccessingSecurityScopedResource` said yes and
    /// therefore need the balancing stop.
    private var started: Set<String> = []

    private var stored: [String: Data] {
        get { UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: Data] ?? [:] }
        set {
            if newValue.isEmpty {
                UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
            } else {
                UserDefaults.standard.set(newValue, forKey: Self.defaultsKey)
            }
        }
    }

    var hasStoredFolders: Bool { !stored.isEmpty }

    // MARK: - Following the open documents

    /// Holds the stored grants that reach an open document and lets go of
    /// the rest. Called when a document opens, closes or changes its file
    /// (`extra`: a document on its way in, not in the controller's list yet).
    func sync(including extra: URL? = nil) {
        guard Self.isSandboxed else { return }
        let stored = self.stored
        guard !stored.isEmpty || !held.isEmpty else { return }
        let files = NSDocumentController.shared.documents.compactMap(\.fileURL) + [extra].compactMap { $0 }
        let folders = files.map { $0.deletingLastPathComponent().path }
        // A folder granted in this session stays reachable until Marcus
        // quits whatever we do, but it is only *held* —counted on— while a
        // document needs it; the bookmark brings it back.
        let needed = FolderAccess.needed(granted: Array(stored.keys), documentFolders: folders)
        var changed = false
        for path in Array(held.keys) where !needed.contains(path) {
            release(path)
            changed = true
        }
        for path in needed where held[path] == nil {
            if let data = stored[path], hold(path, bookmark: data) { changed = true }
        }
        if changed { NotificationCenter.default.post(name: Self.didChange, object: self) }
    }

    /// Resolves a stored bookmark and starts accessing its folder. A stale
    /// bookmark (the system asks for a fresh one after some changes) is
    /// renewed on the spot. One that no longer resolves is kept: the disk
    /// may just be unplugged.
    private func hold(_ path: String, bookmark: Data) -> Bool {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope],
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { return false }
        let didStart = url.startAccessingSecurityScopedResource()
        // The folder was moved or renamed: the grant follows it to its new
        // path, and no longer answers for the old one.
        let current = FolderAccess.normalized(url.path)
        if stale || current != path {
            var all = stored
            all[path] = nil
            all[current] = (try? Self.bookmark(for: url)) ?? bookmark
            stored = all
        }
        guard current == path else {
            if didStart { url.stopAccessingSecurityScopedResource() }
            return false
        }
        held[path] = url
        if didStart { started.insert(path) }
        return true
    }

    private func release(_ path: String) {
        if started.remove(path) != nil { held[path]?.stopAccessingSecurityScopedResource() }
        held[path] = nil
    }

    private static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    // MARK: - What is out of reach

    /// Of these files, the ones Marcus cannot read for lack of permission:
    /// under no held folder, there on disk, and refused. A missing file is
    /// not blocked — asking for the folder would not make it appear.
    func blocked(_ files: [URL]) -> [URL] {
        guard Self.isSandboxed, !files.isEmpty else { return [] }
        let heldFolders = Array(held.keys)
        return files.filter { file in
            guard FolderAccess.grant(covering: file.path, among: heldFolders) == nil else { return false }
            let descriptor = open(file.path, O_RDONLY)
            if descriptor >= 0 {
                close(descriptor)
                return false
            }
            return errno != ENOENT && errno != ENOTDIR
        }
    }

    // MARK: - Asking

    /// Set by verification hooks: `request` records what it would ask for
    /// and answers no, instead of putting up a panel nobody can press.
    var debugSuppressPanel = false
    private(set) var debugLastRequest = ""

    /// Asks for the document's folder with an open panel already showing
    /// it. The user may go up and pick a folder that contains it (the way
    /// to reach `../img`); a folder elsewhere would not help and is turned
    /// down with an explanation. `completion` gets whether access was
    /// granted.
    func request(documentFolder: URL, message: String, window: NSWindow,
                 completion: @escaping @MainActor (Bool) -> Void) {
        guard Self.isSandboxed else {
            completion(true)
            return
        }
        debugLastRequest = documentFolder.path
        guard !debugSuppressPanel else {
            completion(false)
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.directoryURL = documentFolder
        panel.message = message
        panel.prompt = L("Allow")
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let chosen = panel.url else {
                completion(false)
                return
            }
            guard FolderAccess.covers(folder: chosen.path, path: documentFolder.path) else {
                // After the panel's sheet is gone, or the alert cannot attach.
                DispatchQueue.main.async {
                    let alert = NSAlert()
                    alert.messageText = L("That folder doesn't contain this document")
                    alert.informativeText = String(
                        format: L("Choose “%@”, where the document is, or a folder that contains it."),
                        documentFolder.lastPathComponent)
                    alert.beginSheetModal(for: window) { _ in completion(false) }
                }
                return
            }
            self.adopt(chosen)
            completion(true)
        }
    }

    /// Remembers a folder the user handed over and holds it from now on.
    /// Grants it makes redundant (the same folder, its subfolders) go.
    func adopt(_ folder: URL) {
        guard Self.isSandboxed else { return }
        let path = FolderAccess.normalized(folder.path)
        var all = stored
        // Already inside a remembered folder: that grant answers for it.
        if let wider = FolderAccess.grant(covering: path, among: Array(all.keys)), wider != path {
            sync()
            return
        }
        for old in FolderAccess.superseded(by: path, among: Array(all.keys)) {
            all[old] = nil
            release(old)
        }
        // Without a bookmark the access still lasts this session.
        if let data = try? Self.bookmark(for: folder) { all[path] = data }
        stored = all
        release(path)
        held[path] = folder
        if folder.startAccessingSecurityScopedResource() { started.insert(path) }
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    /// Settings → Forget Allowed Folders: drops every bookmark and stops
    /// using the folders. Marcus asks again when it next needs one.
    func forgetAll() {
        for path in Array(held.keys) { release(path) }
        stored = [:]
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    // MARK: - Verification

    /// For `-MarcusDebugDumpDocState`.
    var debugState: [String: Any] {
        [
            "sandboxed": Self.isSandboxed,
            "stored": stored.keys.sorted(),
            "held": held.keys.sorted(),
            "lastRequest": debugLastRequest,
        ]
    }
}
