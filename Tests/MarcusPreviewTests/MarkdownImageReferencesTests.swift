import XCTest
@testable import MarcusPreview

final class MarkdownImageReferencesTests: XCTestCase {

    private let base = URL(fileURLWithPath: "/Users/ana/notas/", isDirectory: true)

    func testRelativeImagesResolveAgainstTheDocumentFolder() {
        let files = MarkdownImageReferences.localFiles(
            in: "Hola ![a](img/a.png) y ![b](../fuera/b.jpg)\n\n| x |\n|---|\n| ![c](c.png) |\n", baseURL: base)
        XCTAssertEqual(files.map(\.path),
                       ["/Users/ana/notas/img/a.png", "/Users/ana/fuera/b.jpg", "/Users/ana/notas/c.png"])
    }

    func testRemoteImagesAndRepeatsAreLeftOut() {
        let files = MarkdownImageReferences.localFiles(
            in: "![w](https://example.com/w.png) ![a](a.png) ![otra vez](a.png) ![abs](/tmp/z.png)", baseURL: base)
        XCTAssertEqual(files.map(\.path), ["/Users/ana/notas/a.png", "/tmp/z.png"])
    }

    func testAnUntitledDocumentOnlyHasAbsoluteImages() {
        let files = MarkdownImageReferences.localFiles(in: "![a](a.png) ![abs](file:///tmp/z.png)", baseURL: nil)
        XCTAssertEqual(files.map(\.path), ["/tmp/z.png"])
    }

    func testFrontMatterAndCodeAreNotImages() {
        let markdown = "---\ncover: ![x](portada.png)\n---\n\n`![no](codigo.png)`\n\n![si](si.png)\n"
        XCTAssertEqual(MarkdownImageReferences.localFiles(in: markdown, baseURL: base).map(\.path),
                       ["/Users/ana/notas/si.png"])
    }

    func testThePreviewReportsTheImagesItCouldNotLoad() {
        let rendered = MarkdownPreviewRenderer.render(
            "![falta](no-existe.png) ![web](https://example.com/w.png)", options: PreviewRenderOptions(baseURL: base))
        XCTAssertEqual(rendered.unloadedImages.map(\.path), ["/Users/ana/notas/no-existe.png"])
        // Images as text (RTF) never try to read, so they report nothing.
        let asText = MarkdownPreviewRenderer.render(
            "![falta](no-existe.png)", options: PreviewRenderOptions(baseURL: base, imagesAsText: true))
        XCTAssertEqual(asText.unloadedImages, [])
    }
}
