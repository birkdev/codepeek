import AppKit

/// A read-only, selectable code view: scrolls both ways, no wrapping unless the
/// document asks for it.
final class CodeView: NSScrollView {
    let textView: NSTextView
    private static let inset = NSSize(width: 14, height: 12)

    /// True from `show` until the reader first scrolls, clicks or types. While it is set
    /// the view is held at the top: Quick Look resizes the preview after the text is in,
    /// and re-wrapping during that resize otherwise leaves it scrolled a few lines down.
    private var holdsTop = false

    init() {
        // TextKit 1 on purpose: it sizes unwrapped text reliably and, with
        // non-contiguous layout, opens large files without laying them out first.
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        layout.allowsNonContiguousLayout = true
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        layout.addTextContainer(container)
        let textView = InputReportingTextView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), textContainer: container)
        self.textView = textView

        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        autoresizingMask = [.width, .height]
        borderType = .noBorder
        hasVerticalScroller = true
        autohidesScrollers = true
        drawsBackground = true
        backgroundColor = Theme.background

        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.drawsBackground = true
        textView.backgroundColor = Theme.background
        textView.textContainerInset = Self.inset
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.linkTextAttributes = [:]
        documentView = textView
        setWraps(false)

        textView.onInput = { [weak self] in self?.holdsTop = false }
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(clipViewMoved), name: NSView.boundsDidChangeNotification, object: contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(readerScrolled), name: NSScrollView.willStartLiveScrollNotification, object: self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ document: Document) {
        setWraps(document.wraps)
        textView.textStorage?.setAttributedString(document.content)
        holdsTop = true
        scrollToTop()
    }

    override func scrollWheel(with event: NSEvent) {
        holdsTop = false
        super.scrollWheel(with: event)
    }

    @objc private func readerScrolled() {
        holdsTop = false
    }

    @objc private func clipViewMoved() {
        if holdsTop, contentView.bounds.origin.y != 0 { scrollToTop() }
    }

    private func scrollToTop() {
        contentView.scroll(to: NSPoint(x: contentView.bounds.origin.x, y: 0))
        reflectScrolledClipView(contentView)
    }

    /// A window size that fits the document, within sane bounds, so a ten-line
    /// config file does not open in a huge empty panel.
    static func preferredSize(for document: Document) -> NSSize {
        let lineHeight = NSLayoutManager().defaultLineHeight(for: Theme.font) + Theme.lineSpacing
        let columns = CGFloat(min(document.longestLine, 400))
        let width = columns * Renderer.characterWidth + 2 * inset.width + 30
        let height = CGFloat(document.lineCount) * lineHeight + 2 * inset.height + 4
        return NSSize(width: min(max(width.rounded(.up), 620), 1100), height: min(max(height.rounded(.up), 360), 820))
    }

    private func setWraps(_ wraps: Bool) {
        guard let container = textView.textContainer else { return }
        hasHorizontalScroller = !wraps
        textView.isHorizontallyResizable = !wraps
        container.widthTracksTextView = wraps
        if wraps {
            textView.autoresizingMask = [.width]
            textView.setFrameSize(NSSize(width: contentSize.width, height: textView.frame.height))
            container.size = NSSize(width: contentSize.width - 2 * Self.inset.width, height: .greatestFiniteMagnitude)
        } else {
            textView.autoresizingMask = [.width, .height]
            container.size = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        }
    }
}

/// Tells its owner when the reader interacts with the text.
private final class InputReportingTextView: NSTextView {
    var onInput: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        onInput?()
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        onInput?()
        super.mouseDown(with: event)
    }
}
