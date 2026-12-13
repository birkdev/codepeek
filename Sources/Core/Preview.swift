import AppKit

/// What a file turned out to be.
enum PreviewContent {
    case code(Document)
    case archive(ArchiveListing)
}

/// Decides how a file is previewed and does the reading.
enum Preview {
    private static var archiveExtensions: (resources: URL, extensions: Set<String>)?
    private static let lock = NSLock()

    static func content(for url: URL, resources: URL) throws -> PreviewContent {
        if isArchive(url, resources: resources) {
            return .archive(try ArchiveReader.list(url))
        }
        return .code(try Renderer.document(for: url, resources: resources))
    }

    /// Archives are recognised by the extensions in Config/archives.txt; the format
    /// itself is detected from the file's contents.
    private static func isArchive(_ url: URL, resources: URL) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if archiveExtensions?.resources != resources {
            let text = (try? String(contentsOf: resources.appendingPathComponent("archives.txt"), encoding: .utf8)) ?? ""
            let extensions = text.split(separator: "\n").compactMap { line in
                line.prefix { $0 != "#" }.split(separator: " ").first?.lowercased()
            }
            archiveExtensions = (resources, Set(extensions))
        }
        return archiveExtensions?.extensions.contains(url.pathExtension.lowercased()) ?? false
    }
}

/// Hosts whichever view suits the content.
final class PreviewView: NSView {
    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        autoresizingMask = [.width, .height]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Shows the content and returns the window size that suits it.
    @discardableResult
    func show(_ content: PreviewContent) -> NSSize {
        subviews.forEach { $0.removeFromSuperview() }
        let view: NSView
        let size: NSSize
        switch content {
        case .code(let document):
            let code = CodeView()
            code.show(document)
            (view, size) = (code, CodeView.preferredSize(for: document))
        case .archive(let listing):
            let archive = ArchiveView()
            (view, size) = (archive, archive.show(listing))
        }
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        return size
    }
}
