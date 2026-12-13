import CArchive
import Foundation
import os

/// One file or folder inside an archive.
final class ArchiveNode: NSObject {
    let name: String
    var isFolder: Bool
    /// Unpacked size; for a folder, the sum of everything below it. Nil when the archive does not say.
    var size: Int64?
    var modified: Date?
    var children: [ArchiveNode] = []
    fileprivate var index: [String: ArchiveNode] = [:]

    init(name: String, isFolder: Bool) {
        self.name = name
        self.isFolder = isFolder
    }
}

/// The contents of an archive as a tree.
struct ArchiveListing {
    let root: ArchiveNode
    let fileCount: Int
    let folderCount: Int
    /// What libarchive calls the format, for example "ZIP 2.0 (deflation)" or "RAR5".
    let format: String
    let sizeOnDisk: Int64?
    let hasEncryptedEntries: Bool
    /// Set when listing stopped early; the tree then holds only what was read up to that point.
    let incomplete: String?
}

enum ArchiveReader {
    /// Listing a compressed tar means decompressing all of it, so there is a ceiling.
    /// It is enforced where the bytes are read, which also interrupts one huge entry.
    static let timeLimit: TimeInterval = 5
    static let entryLimit = 200_000
    private static let log = Logger(subsystem: "CodePeek", category: "archive")

    enum ReadError: Error {
        /// Not an archive libarchive understands, or nothing in it could be listed.
        case unreadable(String)
    }

    static func list(_ url: URL) throws -> ArchiveListing {
        // Entry names are converted through the C locale; without this anything non-ASCII is lost.
        setlocale(LC_CTYPE, "en_US.UTF-8")

        guard let archive = archive_read_new() else { throw ReadError.unreadable("out of memory") }
        defer { archive_read_free(archive) }
        archive_read_support_filter_all(archive)
        archive_read_support_format_all(archive)
        archive_read_support_format_raw(archive)  // a lone .gz/.xz/.zst is a one-file "archive"

        let started = Date()
        guard let source = Source(path: url.path, deadline: started.addingTimeInterval(timeLimit)) else {
            throw ReadError.unreadable("cannot open file")
        }
        archive_read_set_callback_data(archive, Unmanaged.passUnretained(source).toOpaque())
        archive_read_set_read_callback(archive) { _, data, buffer in
            Unmanaged<Source>.fromOpaque(data!).takeUnretainedValue().read(into: buffer)
        }
        archive_read_set_skip_callback(archive) { _, data, request in
            Unmanaged<Source>.fromOpaque(data!).takeUnretainedValue().skip(request)
        }
        archive_read_set_seek_callback(archive) { _, data, offset, whence in
            Unmanaged<Source>.fromOpaque(data!).takeUnretainedValue().seek(offset, whence)
        }
        guard archive_read_open1(archive) == ARCHIVE_OK else {
            throw ReadError.unreadable(message(archive))
        }

        let root = ArchiveNode(name: "", isFolder: true)
        var entries = 0
        var incomplete: String?
        var entry: OpaquePointer?

        while true {
            let status = archive_read_next_header(archive, &entry)
            if status == ARCHIVE_EOF { break }
            if status == ARCHIVE_RETRY { continue }
            if status < ARCHIVE_WARN {
                incomplete = source.timedOut
                    ? "stopped after \(Int(timeLimit)) seconds, there is more"
                    : "stopped at an error: \(message(archive))"
                break
            }
            guard let entry else { break }

            var path = pathname(of: entry)
            if archive_format(archive) == ARCHIVE_FORMAT_RAW {
                // A raw stream has no name of its own: call it what unpacking would produce.
                path = url.deletingPathExtension().lastPathComponent
            }
            let isFolder = archive_entry_filetype(entry) & S_IFMT == S_IFDIR
            let size = archive_entry_size_is_set(entry) != 0 ? archive_entry_size(entry) : nil
            let modified = archive_entry_mtime_is_set(entry) != 0
                ? Date(timeIntervalSince1970: TimeInterval(archive_entry_mtime(entry))) : nil
            insert(path: path, isFolder: isFolder, size: size, modified: modified, into: root)

            entries += 1
            if entries >= entryLimit {
                incomplete = "showing the first \(entries.formatted()) entries"
                break
            }
        }

        guard entries > 0 else { throw ReadError.unreadable(incomplete ?? "empty") }
        let format = describeFormat(archive)
        // The raw fallback accepts any bytes at all; without a compression layer it means
        // "this is not an archive", for instance a damaged or mislabelled .zip.
        guard format != notAnArchive else { throw ReadError.unreadable(format) }
        let encrypted = archive_read_has_encrypted_entries(archive) > 0
        var counts = (files: 0, folders: 0)
        finish(root, counts: &counts)
        let onDisk = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init)
        let ms = Date().timeIntervalSince(started) * 1000
        log.info("archive format=\(format, privacy: .public) entries=\(entries) complete=\(incomplete == nil) ms=\(ms, format: .fixed(precision: 1))")
        return ArchiveListing(root: root, fileCount: counts.files, folderCount: counts.folders, format: format,
                              sizeOnDisk: onDisk, hasEncryptedEntries: encrypted, incomplete: incomplete)
    }

    /// Orders a tree. Sorting by name keeps folders ahead of files; other keys mix them.
    enum SortKey: String { case name, size, modified }

    static func sort(_ node: ArchiveNode, by key: SortKey, ascending: Bool) {
        node.children.sort { a, b in
            switch key {
            case .name:
                if a.isFolder != b.isFolder { return a.isFolder }
                let order = a.name.localizedStandardCompare(b.name)
                return ascending ? order == .orderedAscending : order == .orderedDescending
            case .size:
                let (x, y) = (a.size ?? -1, b.size ?? -1)
                if x != y { return ascending ? x < y : x > y }
            case .modified:
                let (x, y) = (a.modified ?? .distantPast, b.modified ?? .distantPast)
                if x != y { return ascending ? x < y : x > y }
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        for child in node.children where child.isFolder { sort(child, by: key, ascending: ascending) }
    }

    // MARK: - Internals

    /// The archive file as libarchive reads it: plain reads and seeks, plus the deadline.
    private final class Source {
        private let descriptor: Int32
        private let deadline: Date
        private let buffer = UnsafeMutableRawPointer.allocate(byteCount: 1 << 17, alignment: 16)
        private(set) var timedOut = false

        init?(path: String, deadline: Date) {
            descriptor = open(path, O_RDONLY)
            self.deadline = deadline
            if descriptor < 0 {
                buffer.deallocate()
                return nil
            }
        }

        deinit {
            close(descriptor)
            buffer.deallocate()
        }

        func read(into pointer: UnsafeMutablePointer<UnsafeRawPointer?>?) -> Int {
            if Date() > deadline {
                timedOut = true
                return Int(ARCHIVE_FATAL)
            }
            pointer?.pointee = UnsafeRawPointer(buffer)
            let count = Darwin.read(descriptor, buffer, 1 << 17)
            return count < 0 ? Int(ARCHIVE_FATAL) : count
        }

        func skip(_ request: Int64) -> Int64 {
            lseek(descriptor, request, SEEK_CUR) < 0 ? 0 : request
        }

        func seek(_ offset: Int64, _ whence: Int32) -> Int64 {
            let position = lseek(descriptor, offset, whence)
            return position < 0 ? Int64(ARCHIVE_FATAL) : position
        }
    }

    private static let notAnArchive = "not an archive"

    private static func insert(path: String, isFolder: Bool, size: Int64?, modified: Date?, into root: ArchiveNode) {
        let parts = path.split(separator: "/").filter { $0 != "." }
        guard let last = parts.last else { return }
        var node = root
        for part in parts.dropLast() {
            node = child(named: String(part), of: node, isFolder: true)
            node.isFolder = true  // a tar can list "a" as a file and later "a/b"
        }
        let leaf = child(named: String(last), of: node, isFolder: isFolder)
        leaf.modified = modified
        if !isFolder { leaf.size = size }
    }

    private static func child(named name: String, of parent: ArchiveNode, isFolder: Bool) -> ArchiveNode {
        if let existing = parent.index[name] { return existing }
        let node = ArchiveNode(name: name, isFolder: isFolder)
        parent.index[name] = node
        parent.children.append(node)
        return node
    }

    /// Totals folder sizes, counts entries, sorts, and drops the lookup tables used while building.
    private static func finish(_ node: ArchiveNode, counts: inout (files: Int, folders: Int)) {
        node.index = [:]
        var total: Int64 = 0
        var known = false
        for child in node.children {
            if child.isFolder {
                counts.folders += 1
                finish(child, counts: &counts)
            } else {
                counts.files += 1
            }
            if let size = child.size {
                total += size
                known = true
            }
        }
        if node.isFolder { node.size = known ? total : nil }
        node.children.sort { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    private static func pathname(of entry: OpaquePointer) -> String {
        if let utf8 = archive_entry_pathname_utf8(entry) { return String(cString: utf8) }
        guard let raw = archive_entry_pathname(entry) else { return "?" }
        // Old Windows zips store names in the creator's code page with no marker. Valid
        // UTF-8 first, then Shift JIS (strict, so it rarely matches by accident), then
        // the original DOS code page, which accepts any byte.
        let data = Data(bytes: raw, count: strlen(raw))
        let dos = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.dosLatinUS.rawValue)))
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .shiftJIS)
            ?? String(data: data, encoding: dos)
            ?? String(decoding: data, as: UTF8.self)
    }

    private static func describeFormat(_ archive: OpaquePointer) -> String {
        var format = archive_format_name(archive).map { String(cString: $0) } ?? "archive"
        let filter = archive_filter_name(archive, 0).map { String(cString: $0) } ?? "none"
        if archive_format(archive) == ARCHIVE_FORMAT_RAW {
            format = filter == "none" ? notAnArchive : filter
        } else if filter != "none" {
            format += ", \(filter)"
        }
        return format
    }

    private static func message(_ archive: OpaquePointer) -> String {
        archive_error_string(archive).map { String(cString: $0) } ?? "unknown error"
    }
}
