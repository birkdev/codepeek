import Foundation

/// Reads a file as text: size cap, binary check, encoding detection.
enum SourceFile {
    static let maxBytes = 20 << 20
    private static let sniffBytes = 8192

    struct Contents {
        let text: String
        /// Size of the file on disk when only the first `maxBytes` were read, otherwise nil.
        let truncatedFrom: Int?
    }

    enum LoadError: Error {
        /// Not text. Quick Look falls back to its generic preview.
        case binary
    }

    static func load(_ url: URL) throws -> Contents {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        // Look at the start before reading the rest: extensionless files land here
        // whatever they are, and a multi-gigabyte binary should be turned away cheaply.
        var data = try handle.read(upToCount: sniffBytes) ?? Data()
        if !hasUnicodeMark(data), data.contains(0) { throw LoadError.binary }
        if data.count == sniffBytes {
            data.append(try handle.read(upToCount: maxBytes + 1 - sniffBytes) ?? Data())
        }

        var truncatedFrom: Int?
        if data.count > maxBytes {
            truncatedFrom = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? data.count
            // Cut on a line boundary so a multi-byte character is never split.
            let cut = data.prefix(maxBytes).lastIndex(of: UInt8(ascii: "\n")).map { $0 + 1 } ?? maxBytes
            data = data.prefix(cut)
        }
        return Contents(text: try decode(data), truncatedFrom: truncatedFrom)
    }

    /// Byte order marks. UTF-16 and UTF-32 text is full of zero bytes, so a mark is
    /// what tells it apart from a binary file.
    private static let marks: [([UInt8], String.Encoding)] = [
        ([0xEF, 0xBB, 0xBF], .utf8),
        ([0xFF, 0xFE, 0x00, 0x00], .utf32LittleEndian), ([0x00, 0x00, 0xFE, 0xFF], .utf32BigEndian),
        ([0xFF, 0xFE], .utf16LittleEndian), ([0xFE, 0xFF], .utf16BigEndian),
    ]

    private static func hasUnicodeMark(_ data: Data) -> Bool {
        marks.contains { data.starts(with: $0.0) }
    }

    private static func decode(_ data: Data) throws -> String {
        for (mark, encoding) in marks where data.starts(with: mark) {
            if let text = String(data: data.dropFirst(mark.count), encoding: encoding) { return text }
        }
        if let text = String(data: data, encoding: .utf8) { return text }

        var converted: NSString?
        let guess = NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &converted, usedLossyConversion: nil)
        if guess != 0, let converted { return converted as String }
        return String(decoding: data, as: UTF8.self)  // lossy, but always shows something
    }
}
