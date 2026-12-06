import Foundation

/// Whether the process runs inside the App Sandbox (the Mac App Store
/// build). The system sets `APP_SANDBOX_CONTAINER_ID` for every sandboxed
/// process; outside it, everything about folder permissions is a no-op.
public enum AppSandbox {

    public static func isActive(environment: [String: String]) -> Bool {
        environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }
}

/// Folder permissions in the sandbox, as path logic (ROADMAP, «Sandbox»):
/// the user grants a folder once, the grant is remembered by folder path
/// and covers everything below it. Pure; the app keeps the security-scoped
/// bookmarks and does the asking.
public enum FolderAccess {

    /// A path as the grants are keyed: standardized, without the trailing
    /// slash and without the `/private` alias of `/tmp` and `/var`.
    public static func normalized(_ path: String) -> String {
        var p = (path as NSString).standardizingPath
        if p.hasPrefix("/private/") { p = String(p.dropFirst("/private".count)) }
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        return p
    }

    /// Whether a grant on `folder` reaches `path`: the folder itself or
    /// anything inside it, at any depth. `/a/img` does not cover `/a/img2`.
    public static func covers(folder: String, path: String) -> Bool {
        let folder = normalized(folder)
        let path = normalized(path)
        if folder == path || folder == "/" { return true }
        return path.hasPrefix(folder + "/")
    }

    /// The granted folder that reaches `path`, if any; the broadest one
    /// when several do, so one grant serves the most documents.
    public static func grant(covering path: String, among granted: [String]) -> String? {
        granted.map(normalized)
            .filter { covers(folder: $0, path: path) }
            .min { $0.count < $1.count }
    }

    /// The grants worth holding open: those that reach the folder of some
    /// open document. Access lasts while such a document stays open.
    public static func needed(granted: [String], documentFolders: [String]) -> [String] {
        var result: [String] = []
        for folder in documentFolders {
            guard let grant = grant(covering: folder, among: granted), !result.contains(grant) else { continue }
            result.append(grant)
        }
        return result.sorted()
    }

    /// Stored grants a new grant on `folder` makes redundant: the same
    /// folder and the ones inside it.
    public static func superseded(by folder: String, among granted: [String]) -> [String] {
        granted.filter { covers(folder: folder, path: $0) }
    }

    /// Of the files a document wants to read, the ones no held grant
    /// reaches.
    public static func uncovered(_ paths: [String], held: [String]) -> [String] {
        paths.filter { grant(covering: $0, among: held) == nil }
    }

    /// The folder to ask the user for: always the document's own, and only
    /// when something it needs is out of reach. Never a parent guessed
    /// from the paths (`../img` is settled by the user picking a higher
    /// folder in the panel) and nothing for a document without a file.
    public static func folderToRequest(documentFolder: String?, blocked: [String]) -> String? {
        guard let documentFolder, !blocked.isEmpty else { return nil }
        return normalized(documentFolder)
    }
}
