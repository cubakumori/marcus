<img src="Resources/marcus.png" alt="Marcus logo" width="128" align="right">

# Marcus

A native editor for macOS — a primary tool for text, optimized for
Markdown. Extremely fast, lightweight, and ecosystem-free: it opens,
edits, and saves `.md` and `.txt` exceptionally well, and (opt-in) any
other text format as honest plain text. Nothing else.

> The default experience must be the best experience: install, open, and
> start writing.

## Features

- Native document app (`NSDocument`): new, open, save, autosave, versions,
  Open Recent, native tabs, session restoration.
- Plain text: opens and saves `.txt` alongside `.md`. The type follows the
  file — no content sniffing —, new documents are Markdown, and the save
  panel's format popup is the confirmation. Optional "Open documents in
  tabs" setting groups openings into one window.
- Open any text file (opt-in, Settings): HTML, CSS, logs, config files…
  edited *as text* — highlighting off, an honest message instead of a
  fake preview, Markdown exports disabled, and Print (⌘P) as plain
  monospaced text on white paper, long lines wrapped. A format indicator in the
  word-count bar (and the window subtitle for non-Markdown files) always
  says what you are editing. Formats that are never text — images,
  audio, archives — are still refused.
- TextKit 2 editor with truly incremental Markdown syntax highlighting
  (~4 ms per keystroke in a 10 MB document — only affected lines are
  re-scanned and re-styled).
- YAML front matter: a `---` metadata block on line 1 (Jekyll / Hugo /
  Obsidian style) is dimmed as metadata rather than misread as Markdown,
  and left out of the preview, the exports, Copy as HTML and the word
  count. Positional detection only — no YAML parsing, no validation.
- Native preview (⌘⇧P): reading typography rendered with
  `swift-markdown` + TextKit — no web views. Parsing runs in the background;
  editing never waits. Side-panel or full-window mode (Settings, ⌘,), and it
  follows the editor theme. In the side panel, the preview follows the
  editor caret by section; in full-window mode, the title bar and a
  discreet eye icon say the editor is hidden.
- Document outline (⌘⇧O): heading index in a sidebar, derived from the
  highlighter's scan — click to jump. In memory, per document; nothing is
  indexed or stored.
- Writing aids: opt-in list continuation on Return (bullets, numbered,
  tasks), ⌘B / ⌘I to toggle emphasis on the selection, Unicode
  superscript/subscript (⌃⌘= / ⌃⌘-), Format → Insert Link (⌘K, also on
  right-click: `[text](url)` with the missing part selected, and a copied
  URL as the destination), pasting a URL over a selection to make it a
  link, inserting images as relative links (Format → Insert
  Image… ⌘⇧I, right-click, ⌘V of files copied in Finder, or drag),
  Format → Insert Table… (⌥⌘T, rows × columns, aligned and empty, first
  header cell selected), Tab / Shift-Tab between table cells (Tab on the
  last cell adds a row; a setting, on by default), Format → Format Table
  (⌃⌘T) to align the columns of the table under the caret in one undoable
  step, typing `*` `_` `` ` `` `~` `[` over a selection to wrap it instead
  of replacing it (a setting, on by default; the selection stays inside,
  so twice gives bold or strikethrough), and spell checking while typing
  (on by default; never auto-correction — smart substitutions stay off
  because they corrupt Markdown). The spelling language can be fixed
  per app in Settings, for when the system's automatic detection
  mis-guesses short headings.
- Text zoom (⌘+ / ⌘- / ⌘0) for the editor and the preview, on top of the
  system text size.
- Word/character count (View menu) and ⌘-click to open links.
- Built-in bilingual guide (Help → Marcus Guide, ⌘⇧H): manual and live
  Markdown demo in one read-only document. The Help menu also jumps
  straight to its sections (Markdown syntax, tables, images, shortcuts,
  export) and links to the installed version's notes (the CHANGELOG at
  that version's tag on GitHub) and the issue tracker.
- Export as HTML (⌘⇧E): a single self-contained file — embedded CSS with
  light/dark support, local images inlined as data URIs, no scripts. Copy
  as HTML (⌥⌘C) puts the selection — or the whole document — on the
  clipboard for formatted pasting into mail, forums or blogs.
- Export as PDF and Print (⌘P): paginated output laid out by an on-demand
  `WKWebView` used purely as a layout engine (JavaScript disabled, never on
  the editing path).
- Export as RTF (File → Export as RTF…): opens in Word, Pages and TextEdit
  with headings, emphasis, lists, code and links intact — written by AppKit
  from the preview's rendering, on a fixed light page; images travel as
  their alternative text.
- Export as Word (File → Export as Word…): a `.docx` written from the
  Markdown syntax tree by Marcus's own OOXML writer, no Pandoc — Word's
  named styles (Heading 1…, Quote, List Paragraph), so the navigation pane
  and a table of contents work; real hyperlinks; local images embedded;
  bullet, numbered and task lists as Word numbering; tables with a
  repeating header row; shaded monospaced code. Fixed light page, like
  the RTF.
- Export as Excel (File → Export as Excel…): every table of the document
  in one `.xlsx`, a sheet per table named after the heading above it,
  written by the same hand-made OOXML path as the Word export. The save
  panel asks how to read numbers (decimal comma, decimal point, or as
  text); cells that look numeric but do not fit the choice go out as text
  and are reported. Format → Copy Table (also on right-click) puts the
  table under the caret on the clipboard as tab-separated text and HTML.
- Share (File → Share): the exported HTML, PDF, RTF or Word through the
  system share sheet — Mail, Messages, AirDrop, Notes… — named after the
  document.
- System Services: in any app, right-click → Services → "New Marcus
  Document with Selection" opens the selected text in a new document; in
  Finder, "Open in Marcus" opens the selected text or Markdown files.
  Declared in the Info.plist, so they cost nothing at launch. Services
  follow the copy of Marcus the system knows about, so when Marcus runs
  from Downloads, the Desktop or the disk image it offers to move itself
  to the Applications folder (declinable, once or for good; never in the
  sandboxed App Store build).
- Files still in the cloud: opening a file that iCloud Drive (or any File
  Provider) has evicted from disk shows "Downloading from iCloud…" and
  opens it as soon as the bytes arrive, instead of blocking silently in
  the coordinated read (measured: 25 s for 4 KB).
- Shortcuts actions (App Intents): Open in Marcus, Create Markdown
  Document, Get Text from Document, Append to Document, Export Document
  (HTML / PDF / RTF / Word) and Count Words — on files, in the background
  except for opening, also reachable from Spotlight and Finder's Quick
  Actions. The metadata Shortcuts needs is produced by `build-dmg.sh`
  (SwiftPM does not run Apple's metadata processor; see DEPLOY). Running
  them requires the app to be signed with an Apple team identity: the
  system's App Intents broker rejects ad-hoc signed processes
  ("requiresValidatedBundle"), so the actions show up but do not run in a
  locally built copy. They will in the App Store build.
- Sandbox-ready for the Mac App Store: there, macOS only hands Marcus the
  document you open, so the images next to it and the files its links
  point at need the document's folder. Marcus asks for it only when
  needed — a strip over the preview ("Allow…"), a sheet before an export,
  print or share that would lose its images, or on ⌘-click on a relative
  link — remembers it as a security-scoped bookmark that covers
  subfolders, and holds it only while a document of that folder is open.
  Settings → Forget Allowed Folders takes it all back. Built from source
  (no sandbox) none of this exists: files are simply read.
- AppleScript: the Standard Suite (documents, windows, open, close, save,
  print) plus the document's `text` property, readable and settable —
  for Hazel, Keyboard Maestro, Alfred, Raycast and JXA. Dictionary in
  `Resources/Marcus.sdef`, shipped in the app bundle.
- Localized UI — English and Spanish — following the system language. To use
  a different language just for Marcus: System Settings → General →
  Language & Region → Applications → "+" → choose Marcus and the language.
- Editor themes: System (follows appearance), Sepia, and Midnight
  (Settings, ⌘,).
- Accessibility: VoiceOver labels and announcements on every own view
  (outline rows say their heading level, the count bar reads as one
  phrase, pane changes are announced), and the editor, interface and
  preview follow the system text size.
- Find & replace with the native find bar; undo/redo tied to document state.
- External-change detection: silent reload when there are no unsaved edits,
  a clear choice when there are.
- UTF-8 with or without BOM, UTF-16/32 by BOM, lossless encoding
  detection as a fallback; binary data is refused rather than opened as
  garbage. Always saved as UTF-8 without BOM, keeping the file's own line
  endings (LF, CRLF or CR).
- Print and PDF never touch the network: local images are embedded,
  remote ones are left out — same as the preview.
- Session restore brings each window back with its preview and outline
  as they were. Light/dark mode following the system, with a manual
  override.

## Requirements

- macOS 14 or later.
- To build: Xcode 26 / Swift 6 (the command-line toolchain is enough).

## Build and run

```sh
swift run                # build and launch Marcus
swift test               # run the test suite
swift test -c release    # includes the performance-budget tests
```

CI (GitHub Actions, macOS runner) runs `swift build` and `swift test` on
every push; the performance budgets stay a local, blocking release step.

To produce a distributable `Marcus.app` and `.dmg`, see [DEPLOY.md](DEPLOY.md):

```sh
scripts/build-dmg.sh
```

`scripts/build-sandboxed.sh` builds a test-only `dist/Marcus-sandbox.app`
signed with the App Sandbox entitlements (`Resources/Marcus.entitlements`)
and its own bundle id, to check what the Mac App Store version needs and
to try the folder permissions; the findings are in the ROADMAP.

## Project layout

```
Sources/MarcusCore/      Pure, testable logic (Markdown scanner, outline, document format…) — no AppKit
Sources/MarcusPreview/   Preview renderer (swift-markdown AST → NSAttributedString) and the HTML, RTF, Word and Excel writers
Sources/Marcus/          The app: document, editor, highlighter, preview, menus
Tests/                   Unit, property, and performance tests
.github/workflows/       CI: swift build + swift test on every push
ROADMAP.md               Technical decisions, performance budgets, upcoming work
CHANGELOG.md             Version history
DEPLOY.md                Release build and distribution process
```

## Principles (summary)

Speed is a feature. The file is the source of truth. Native always. No
databases, no permanent indexing, no mandatory workspaces, no built-in sync,
no web views on the editing path. Your files belong to you.

---

## Support this project

If you've found this **Marcus** app useful, please consider supporting me:

[![PayPal](https://img.shields.io/badge/PayPal-Donar-blue?style=for-the-badge&logo=paypal)](https://paypal.me/ernestortiz)

[![Ko-fi](https://img.shields.io/badge/BUY_ME_A-KO_FI-darkseagreen?style=for-the-badge&logo=ko-fi)](https://ko-fi.com/kumoricuba)

---

## License

[GNU Affero General Public License v3.0 or later](LICENSE)
(`AGPL-3.0-or-later`).
