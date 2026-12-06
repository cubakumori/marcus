import XCTest
@testable import MarcusCore

final class FolderAccessTests: XCTestCase {

    func testSandboxIsDetectedByTheContainerVariable() {
        XCTAssertTrue(AppSandbox.isActive(environment: ["APP_SANDBOX_CONTAINER_ID": "com.cubakumori.marcus"]))
        XCTAssertFalse(AppSandbox.isActive(environment: ["HOME": "/Users/ana"]))
        XCTAssertFalse(AppSandbox.isActive(environment: [:]))
    }

    func testNormalizedDropsTrailingSlashDotsAndThePrivateAlias() {
        XCTAssertEqual(FolderAccess.normalized("/Users/ana/notas/"), "/Users/ana/notas")
        XCTAssertEqual(FolderAccess.normalized("/Users/ana/notas/../notas/./img"), "/Users/ana/notas/img")
        XCTAssertEqual(FolderAccess.normalized("/private/tmp/x"), "/tmp/x")
        XCTAssertEqual(FolderAccess.normalized("/"), "/")
    }

    func testAFolderCoversItselfAndEverythingBelow() {
        XCTAssertTrue(FolderAccess.covers(folder: "/Users/ana/notas", path: "/Users/ana/notas"))
        XCTAssertTrue(FolderAccess.covers(folder: "/Users/ana/notas", path: "/Users/ana/notas/foto.png"))
        XCTAssertTrue(FolderAccess.covers(folder: "/Users/ana/notas/", path: "/Users/ana/notas/img/2026/foto.png"))
        XCTAssertTrue(FolderAccess.covers(folder: "/Users/ana/notas", path: "/Users/ana/notas/img/../foto.png"))
    }

    func testAFolderDoesNotCoverSiblingsParentsOrLookalikes() {
        XCTAssertFalse(FolderAccess.covers(folder: "/Users/ana/notas", path: "/Users/ana/notas2/foto.png"))
        XCTAssertFalse(FolderAccess.covers(folder: "/Users/ana/notas", path: "/Users/ana"))
        XCTAssertFalse(FolderAccess.covers(folder: "/Users/ana/notas", path: "/Users/ana/img/foto.png"))
        // `../img` leaves the folder: only a grant on the parent reaches it.
        XCTAssertFalse(FolderAccess.covers(folder: "/Users/ana/notas", path: "/Users/ana/notas/../img/foto.png"))
        XCTAssertTrue(FolderAccess.covers(folder: "/Users/ana", path: "/Users/ana/notas/../img/foto.png"))
    }

    func testGrantCoveringPrefersTheBroadest() {
        let granted = ["/Users/ana/notas/viajes", "/Users/ana/notas", "/Users/ana/otra"]
        XCTAssertEqual(FolderAccess.grant(covering: "/Users/ana/notas/viajes/roma.md", among: granted), "/Users/ana/notas")
        XCTAssertEqual(FolderAccess.grant(covering: "/Users/ana/otra/x.png", among: granted), "/Users/ana/otra")
        XCTAssertNil(FolderAccess.grant(covering: "/Users/ana/Desktop/x.png", among: granted))
        XCTAssertNil(FolderAccess.grant(covering: "/Users/ana/notas", among: []))
    }

    func testNeededKeepsOnlyGrantsWithAnOpenDocument() {
        let granted = ["/Users/ana/notas", "/Users/ana/otra", "/Users/ana/trabajo"]
        XCTAssertEqual(
            FolderAccess.needed(granted: granted,
                                documentFolders: ["/Users/ana/notas/viajes", "/Users/ana/notas", "/Users/ana/Desktop"]),
            ["/Users/ana/notas"])
        XCTAssertEqual(
            FolderAccess.needed(granted: granted, documentFolders: ["/Users/ana/trabajo/a", "/Users/ana/otra"]),
            ["/Users/ana/otra", "/Users/ana/trabajo"])
        XCTAssertEqual(FolderAccess.needed(granted: granted, documentFolders: []), [])
    }

    func testANewGrantSupersedesTheSameFolderAndItsSubfolders() {
        let granted = ["/Users/ana/notas/viajes", "/Users/ana/notas", "/Users/ana/otra"]
        XCTAssertEqual(FolderAccess.superseded(by: "/Users/ana/notas", among: granted),
                       ["/Users/ana/notas/viajes", "/Users/ana/notas"])
        XCTAssertEqual(FolderAccess.superseded(by: "/Users/ana/notas/viajes", among: granted),
                       ["/Users/ana/notas/viajes"])
        XCTAssertEqual(FolderAccess.superseded(by: "/Users/ana/Desktop", among: granted), [])
    }

    func testUncoveredListsWhatNoHeldGrantReaches() {
        let paths = ["/Users/ana/notas/img/a.png", "/Users/ana/img/b.png", "/Users/ana/notas/c.png"]
        XCTAssertEqual(FolderAccess.uncovered(paths, held: ["/Users/ana/notas"]), ["/Users/ana/img/b.png"])
        XCTAssertEqual(FolderAccess.uncovered(paths, held: []), paths)
        XCTAssertEqual(FolderAccess.uncovered(paths, held: ["/Users/ana"]), [])
    }

    func testTheFolderToRequestIsAlwaysTheDocumentsOwn() {
        XCTAssertEqual(
            FolderAccess.folderToRequest(documentFolder: "/Users/ana/notas/", blocked: ["/Users/ana/notas/img/a.png"]),
            "/Users/ana/notas")
        // An image above the document does not make Marcus guess a parent.
        XCTAssertEqual(
            FolderAccess.folderToRequest(documentFolder: "/Users/ana/notas", blocked: ["/Users/ana/img/b.png"]),
            "/Users/ana/notas")
        // Nothing blocked, nothing asked; an untitled document has no folder.
        XCTAssertNil(FolderAccess.folderToRequest(documentFolder: "/Users/ana/notas", blocked: []))
        XCTAssertNil(FolderAccess.folderToRequest(documentFolder: nil, blocked: ["/Users/ana/img/b.png"]))
    }
}
