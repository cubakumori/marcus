import Foundation

/// Format → Insert Link (⌘K, also on right-click): writes the Markdown
/// link and leaves selected the part still to be typed. Pure logic — the
/// editor supplies the selected text, the clipboard's string and the
/// localized placeholder, and inserts what comes back. No dialog: the
/// link is text, and the rest gets typed like text.
public enum LinkInsert {

    /// Placeholder for a destination not known yet; the same word in every
    /// language, as in the guide's `[text](url)`.
    public static let destinationPlaceholder = "url"

    /// The link that should replace `selection` and the range to select
    /// afterwards (UTF-16, relative to the start of the inserted text):
    ///
    /// - no selection: `[text](url)` with the placeholder text selected;
    /// - a URL selected: it becomes the destination, placeholder selected;
    /// - text selected: it becomes the link text, with `url` selected.
    ///
    /// A URL on the clipboard fills the destination instead of `url`; with
    /// both parts known the caret lands after the link. Whitespace at the
    /// selection's edges stays outside. Nil when the selection spans lines
    /// or contains brackets (would need escaping): the editor beeps.
    public static func insertion(selection: String, clipboard: String?, textPlaceholder: String)
        -> (text: String, selection: NSRange)? {
        let leading = String(selection.prefix(while: { $0 == " " || $0 == "\t" }))
        let trailing = String(selection.reversed().prefix(while: { $0 == " " || $0 == "\t" }).reversed())
        let core = String(selection.dropFirst(leading.count).dropLast(leading.count == selection.count ? 0 : trailing.count))
        guard !core.contains(where: \.isNewline), !core.contains("["), !core.contains("]") else { return nil }

        let copied = clipboard.flatMap(LinkPaste.destination(from:))
        let label: String
        let destination: String
        // What is left to type: the text, the destination or nothing.
        enum Pending { case text, destination, nothing }
        let pending: Pending
        if core.isEmpty {
            (label, destination, pending) = (textPlaceholder, copied ?? destinationPlaceholder, .text)
        } else if let own = LinkPaste.destination(from: core) {
            (label, destination, pending) = (textPlaceholder, own, .text)
        } else if let copied {
            (label, destination, pending) = (core, copied, .nothing)
        } else {
            (label, destination, pending) = (core, destinationPlaceholder, .destination)
        }

        let head = (core.isEmpty ? "" : leading) + "["
        let link = head + label + "](" + destination + ")"
        let text = link + (core.isEmpty ? "" : trailing)
        let selected: NSRange
        switch pending {
        case .text:
            selected = NSRange(location: head.utf16.count, length: label.utf16.count)
        case .destination:
            selected = NSRange(location: (head + label + "](").utf16.count, length: destination.utf16.count)
        case .nothing:
            selected = NSRange(location: link.utf16.count, length: 0)
        }
        return (text, selected)
    }
}
