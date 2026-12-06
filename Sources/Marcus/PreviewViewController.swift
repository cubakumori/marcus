import AppKit

/// Read-only rendered view of the document. Display only: all parsing and
/// attributed-string building happens off the main thread before show(_:).
final class PreviewViewController: NSViewController {

    private var textView: NSTextView!
    private var scrollView: NSScrollView!

    override func loadView() {
        let scrollView = NSTextView.scrollableTextView()
        let textView = scrollView.documentView as! NSTextView
        textView.isEditable = false
        textView.isSelectable = true
        // VoiceOver would otherwise announce this identically to the editor;
        // name it so the two read-only vs. editable panes are distinguishable.
        textView.setAccessibilityLabel(L("Rendered preview"))
        textView.textContainerInset = NSSize(width: 24, height: 20)
        textView.autoresizingMask = [.width]
        scrollView.hasVerticalScroller = true
        scrollView.frame = NSRect(x: 0, y: 0, width: 400, height: 640)
        scrollView.autoresizingMask = [.width, .height]
        self.textView = textView
        self.scrollView = scrollView
        // Plain container so overlays (the mode badge) can use Auto Layout:
        // NSScrollView tiles its own subviews and never lays out foreign
        // ones — a constraint-based subview added to it stays at zero size.
        let container = NSView(frame: scrollView.frame)
        container.addSubview(scrollView)
        view = container
    }

    func apply(background: NSColor) {
        _ = view  // the collapsed split item may not have loaded the view yet
        textView.backgroundColor = background
    }

    // MARK: - Full-window mode badge

    private var modeBadge: NSImageView?

    /// Discreet eye icon pinned to the top-right corner while the preview
    /// owns the whole window. The window subtitle covers the normal case,
    /// but in macOS full screen the title bar auto-hides — the content
    /// itself has to say the editor is hidden. Tinted with the theme's
    /// secondary ink so it reads on any palette.
    func setModeBadge(visible: Bool, tint: NSColor) {
        _ = view
        guard visible else {
            modeBadge?.removeFromSuperview()
            modeBadge = nil
            return
        }
        let badge: NSImageView
        if let existing = modeBadge {
            badge = existing
        } else {
            badge = NSImageView()
            badge.image = NSImage(systemSymbolName: "eye",
                                  accessibilityDescription: L("Full-window preview"))
            badge.symbolConfiguration = .init(pointSize: 13, weight: .regular)
            badge.toolTip = L("Full-window preview")
            // The badge is the only on-screen cue in macOS full screen (the
            // title bar auto-hides), so it must be reachable and self-explaining.
            badge.setAccessibilityElement(true)
            badge.setAccessibilityRole(.staticText)
            badge.setAccessibilityLabel(L("Full-window preview"))
            badge.alphaValue = 0.8
            badge.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(badge)
            let top = badge.topAnchor.constraint(equalTo: view.topAnchor, constant: 12)
            NSLayoutConstraint.activate([
                top,
                badge.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            ])
            modeBadgeTop = top
            modeBadge = badge
            view.needsLayout = true
        }
        badge.contentTintColor = tint
    }

    // MARK: - Folder permission strip (sandbox)

    private var permissionStrip: PermissionStrip?
    private var modeBadgeTop: NSLayoutConstraint?
    /// Only once a strip has existed: until then the layout is untouched.
    private var managesScrollFrame = false

    /// The strip above the preview that offers the folder permission when
    /// images cannot be read in the sandbox (`FolderPermissions`). Built
    /// the first time it is needed: outside the sandbox it never exists
    /// and the preview's layout is the one it always had.
    func setPermissionStrip(visible: Bool, palette: EditorPalette, onAllow: @escaping () -> Void) {
        _ = view
        guard visible else {
            guard let strip = permissionStrip else { return }
            strip.removeFromSuperview()
            permissionStrip = nil
            view.needsLayout = true
            return
        }
        let strip: PermissionStrip
        if let existing = permissionStrip {
            strip = existing
        } else {
            strip = PermissionStrip()
            strip.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(strip)
            NSLayoutConstraint.activate([
                strip.topAnchor.constraint(equalTo: view.topAnchor),
                strip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                strip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
            permissionStrip = strip
            managesScrollFrame = true
            view.needsLayout = true
        }
        strip.onAllow = onAllow
        strip.apply(palette)
    }

    /// For `-MarcusDebugDumpDocState`.
    var debugPermissionStripVisible: Bool { permissionStrip != nil }

    /// The scroll view keeps its autoresizing frame; with the strip up it
    /// gives the strip's height (which follows the wrapping of its text)
    /// and the full-window badge steps down below it.
    override func viewDidLayout() {
        super.viewDidLayout()
        guard managesScrollFrame else { return }
        let stripHeight = permissionStrip?.frame.height ?? 0
        let target = NSRect(x: 0, y: 0, width: view.bounds.width, height: max(0, view.bounds.height - stripHeight))
        if scrollView.frame != target { scrollView.frame = target }
        if let modeBadgeTop, modeBadgeTop.constant != 12 + stripHeight { modeBadgeTop.constant = 12 + stripHeight }
    }

    func show(_ rendered: NSAttributedString) {
        guard let storage = textView.textStorage else { return }
        // Keep the reading position stable across re-renders.
        let origin = scrollView.contentView.bounds.origin
        storage.setAttributedString(rendered)
        scrollView.documentView?.scroll(origin)
    }

    /// Scroll position and content height, for the sync verification hook
    /// (`-MarcusDebugDumpSyncState`).
    var debugScrollState: (originY: CGFloat, documentHeight: CGFloat) {
        _ = view
        return (scrollView.contentView.bounds.origin.y,
                scrollView.documentView?.frame.height ?? 0)
    }

    /// First line of what the preview shows, for `-MarcusDebugDumpDocState`
    /// (asserts render vs. honest no-preview message without a screenshot).
    var debugPreviewText: String {
        _ = view
        let text = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(80)).replacingOccurrences(of: "\"", with: "'")
            .replacingOccurrences(of: "\n", with: " ")
    }

    /// Accessibility labels for `-MarcusDebugDumpA11y` — asserts the
    /// VoiceOver naming of the read-only preview and the full-window badge
    /// without needing VoiceOver itself.
    var debugPreviewA11yLabel: String { textView.accessibilityLabel() ?? "" }
    var debugBadgeA11yLabel: String { modeBadge?.accessibilityLabel() ?? "no badge" }

    /// Point size of the first rendered glyph, for asserting the preview
    /// scales with the system text size (Dynamic Type, v0.7.0).
    var debugFirstFontSize: CGFloat {
        _ = view
        guard let storage = textView.textStorage, storage.length > 0,
              let font = storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        else { return 0 }
        return font.pointSize
    }

    /// Badge diagnostics for the same hook.
    var debugBadgeInfo: String {
        guard let badge = modeBadge else { return "no badge" }
        return "frame=\(badge.frame) hidden=\(badge.isHidden) " +
            "hasImage=\(badge.image != nil) inHierarchy=\(badge.superview != nil) " +
            "superviewBounds=\(badge.superview?.bounds ?? .zero)"
    }

    /// Scrolls so the character at `location` (a heading anchor) sits at
    /// the top of the visible area — where a reader expects the section to
    /// land when the editor caret enters it.
    func scroll(toCharacterLocation location: Int) {
        let length = (textView.string as NSString).length
        let target = NSRange(location: max(0, min(location, length)), length: 0)
        // Forces layout up to the target so its fragment frame is real.
        textView.scrollRangeToVisible(target)
        guard let layoutManager = textView.textLayoutManager,
              let contentManager = layoutManager.textContentManager,
              let textLocation = contentManager.location(contentManager.documentRange.location,
                                                         offsetBy: target.location),
              let fragment = layoutManager.textLayoutFragment(for: textLocation)
        else { return }
        let clipView = scrollView.contentView
        let top = fragment.layoutFragmentFrame.minY
        let maxY = max(0, (scrollView.documentView?.frame.height ?? 0) - clipView.bounds.height)
        clipView.animator().setBoundsOrigin(NSPoint(x: 0, y: max(0, min(top, maxY))))
        scrollView.reflectScrolledClipView(clipView)
    }
}

/// «Marcus needs permission to show the images in this folder · Allow…»,
/// across the top of the preview, in the editor theme's inks. A strip and
/// not a dialog: nothing interrupts, and the preview below stays readable
/// with the images' names in their place.
private final class PermissionStrip: NSView {

    var onAllow: (() -> Void)?

    private let label = NSTextField(wrappingLabelWithString:
        L("Marcus needs permission to show the images in this folder."))
    private var background = NSColor.windowBackgroundColor
    private var wash = NSColor.quaternarySystemFill
    private var rule = NSColor.separatorColor

    init() {
        super.init(frame: .zero)
        label.font = .systemFont(ofSize: DynamicType.scaled(NSFont.smallSystemFontSize))
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let button = NSButton(title: L("Allow…"), target: self, action: #selector(allow(_:)))
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = NSStackView(views: [label, button])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.edgeInsets = NSEdgeInsets(top: 8, left: 24, bottom: 9, right: 16)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        // VoiceOver meets it as one group before the preview's text.
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(label.stringValue)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func apply(_ palette: EditorPalette) {
        background = palette.background
        wash = palette.preview.codeBackground
        rule = palette.preview.tertiaryText
        label.textColor = palette.preview.text
        needsDisplay = true
    }

    @objc private func allow(_ sender: Any?) { onAllow?() }

    override func draw(_ dirtyRect: NSRect) {
        background.setFill()
        bounds.fill()
        wash.setFill()
        bounds.fill(using: .sourceOver)
        rule.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill(using: .sourceOver)
    }
}
