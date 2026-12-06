import Foundation
import Markdown
import MarcusCore

/// The local image files a Markdown document points at, resolved against
/// its folder — what an export will try to read. The app asks this before
/// exporting in the sandbox, to offer the folder permission first instead
/// of silently writing a document without its pictures.
public enum MarkdownImageReferences {

    /// File URLs in document order, without repeats. Remote images
    /// (`https:`), data URIs and anything in the front matter are left
    /// out, as the exporters leave them.
    public static func localFiles(in markdown: String, baseURL: URL?) -> [URL] {
        var text = markdown
        if let block = FrontMatter.block(in: markdown) {
            text = (markdown as NSString).substring(from: block.utf16Length)
        }
        var collector = Collector(baseURL: baseURL)
        collector.visit(Document(parsing: text))
        return collector.files
    }

    private struct Collector: MarkupWalker {
        let baseURL: URL?
        var files: [URL] = []

        mutating func visitImage(_ image: Image) {
            guard let source = image.source,
                  let url = LinkDestination.url(source, relativeTo: baseURL), url.isFileURL else { return }
            let file = url.standardizedFileURL
            if !files.contains(file) { files.append(file) }
        }
    }
}
