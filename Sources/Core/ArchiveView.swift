import AppKit
import UniformTypeIdentifiers

/// The contents of an archive as a collapsible, sortable tree with a one-line summary above it.
final class ArchiveView: NSView, NSOutlineViewDataSource, NSOutlineViewDelegate {
    private let summary = NSTextField(labelWithString: "")
    private let outline = NSOutlineView()
    private let scroll = NSScrollView()
    private var root = ArchiveNode(name: "", isFolder: true)
    private var icons: [String: NSImage] = [:]

    private static let rowHeight: CGFloat = 22
    private static let nameColumn = NSUserInterfaceItemIdentifier("name")
    private static let sizeColumn = NSUserInterfaceItemIdentifier("size")
    private static let modifiedColumn = NSUserInterfaceItemIdentifier("modified")

    private static let sizeFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        autoresizingMask = [.width, .height]

        summary.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        summary.textColor = .secondaryLabelColor
        summary.lineBreakMode = .byTruncatingTail
        summary.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        addColumn(Self.nameColumn, title: "Name", width: 380, key: .name, ascending: true)
        addColumn(Self.sizeColumn, title: "Size", width: 90, key: .size, ascending: false)
        addColumn(Self.modifiedColumn, title: "Modified", width: 170, key: .modified, ascending: false)
        outline.outlineTableColumn = outline.tableColumns[0]
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.rowHeight = Self.rowHeight
        outline.indentationPerLevel = 14
        outline.backgroundColor = .clear
        outline.allowsMultipleSelection = true
        outline.dataSource = self
        outline.delegate = self

        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        for view in [summary, scroll] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            summary.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            summary.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            summary.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            scroll.topAnchor.constraint(equalTo: summary.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ dirtyRect: NSRect) {
        Theme.background.setFill()
        dirtyRect.fill()
    }

    /// Shows a listing and returns the window size that suits it.
    @discardableResult
    func show(_ listing: ArchiveListing) -> NSSize {
        root = listing.root
        summary.stringValue = Self.describe(listing)
        outline.reloadData()

        // Small archives open fully expanded. Larger ones open one level deep, drilling
        // through any chain of single folders so there is something to look at.
        if listing.fileCount + listing.folderCount <= 200 {
            outline.expandItem(nil, expandChildren: true)
        } else {
            var node = root
            while node.children.count == 1, let only = node.children.first, only.isFolder {
                outline.expandItem(only)
                node = only
            }
        }

        let rows = CGFloat(outline.numberOfRows)
        let height = rows * (Self.rowHeight + outline.intercellSpacing.height) + 90
        return NSSize(width: 760, height: min(max(height.rounded(.up), 360), 760))
    }

    private static func describe(_ listing: ArchiveListing) -> String {
        var parts = [count(listing.fileCount, "file")]
        if listing.folderCount > 0 { parts.append(count(listing.folderCount, "folder")) }
        if let unpacked = listing.root.size {
            parts.append("\(sizeFormatter.string(fromByteCount: unpacked)) unpacked")
        }
        if let onDisk = listing.sizeOnDisk {
            parts.append("\(sizeFormatter.string(fromByteCount: onDisk)) on disk")
        }
        parts.append(listing.format)
        if listing.hasEncryptedEntries { parts.append("encrypted") }
        if let incomplete = listing.incomplete { parts.append(incomplete) }
        return parts.joined(separator: "  ·  ")
    }

    private static func count(_ number: Int, _ noun: String) -> String {
        "\(number.formatted()) \(noun)\(number == 1 ? "" : "s")"
    }

    private func addColumn(_ id: NSUserInterfaceItemIdentifier, title: String, width: CGFloat,
                           key: ArchiveReader.SortKey, ascending: Bool) {
        let column = NSTableColumn(identifier: id)
        column.title = title
        column.width = width
        column.minWidth = id == Self.nameColumn ? 160 : 60
        column.sortDescriptorPrototype = NSSortDescriptor(key: key.rawValue, ascending: ascending)
        if id == Self.sizeColumn { column.headerCell.alignment = .right }
        outline.addTableColumn(column)
    }

    // MARK: - Data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        ((item as? ArchiveNode) ?? root).children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        ((item as? ArchiveNode) ?? root).children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        !((item as? ArchiveNode)?.children.isEmpty ?? true)
    }

    func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let descriptor = outlineView.sortDescriptors.first,
              let key = descriptor.key.flatMap(ArchiveReader.SortKey.init(rawValue:)) else { return }
        ArchiveReader.sort(root, by: key, ascending: descriptor.ascending)
        outlineView.reloadData()
    }

    // MARK: - Delegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? ArchiveNode, let id = tableColumn?.identifier else { return nil }
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? makeCell(id)
        switch id {
        case Self.nameColumn:
            cell.textField?.stringValue = node.name
            cell.imageView?.image = icon(for: node)
        case Self.sizeColumn:
            cell.textField?.stringValue = node.size.map(Self.sizeFormatter.string(fromByteCount:)) ?? "–"
        default:
            cell.textField?.stringValue = node.modified.map(Self.dateFormatter.string(from:)) ?? "–"
        }
        return cell
    }

    private func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = id
        let text = NSTextField(labelWithString: "")
        text.translatesAutoresizingMaskIntoConstraints = false
        text.lineBreakMode = id == Self.nameColumn ? .byTruncatingMiddle : .byTruncatingTail
        cell.addSubview(text)
        cell.textField = text

        var leading = cell.leadingAnchor
        var gap: CGFloat = 2
        if id == Self.nameColumn {
            let image = NSImageView()
            image.translatesAutoresizingMaskIntoConstraints = false
            image.imageScaling = .scaleProportionallyUpOrDown
            cell.addSubview(image)
            cell.imageView = image
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: 16),
                image.heightAnchor.constraint(equalToConstant: 16),
            ])
            leading = image.trailingAnchor
            gap = 6
        } else {
            text.textColor = .secondaryLabelColor
            text.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            text.alignment = id == Self.sizeColumn ? .right : .left
        }
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: leading, constant: gap),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    /// The Finder icon for the kind of file, looked up once per extension.
    private func icon(for node: ArchiveNode) -> NSImage {
        let key = node.isFolder ? "/" : (node.name as NSString).pathExtension.lowercased()
        if let cached = icons[key] { return cached }
        let type = node.isFolder ? UTType.folder : (UTType(filenameExtension: key) ?? .data)
        let image = NSWorkspace.shared.icon(for: type)
        icons[key] = image
        return image
    }
}
