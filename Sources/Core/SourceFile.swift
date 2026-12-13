import Foundation

/// Reads a file as text: size cap, binary check, encoding detection.
enum SourceFile {
    static let maxBytes = 20 << 20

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
        var data = try handle.read(upToCount: maxBytes + 1) ?? Data()

        var truncatedFrom: Int?
        if data.count > maxBytes {
            truncatedFrom = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? data.count
            // Cut on a line boundary so a multi-byte character is never split.
            let cut = data.prefix(maxBytes).lastIndex(of: UInt8(ascii: "\n")).map { $0 + 1 } ?? maxBytes
            data = data.prefix(cut)
        }
        return Contents(text: try decode(data), truncatedFrom: truncatedFrom)
    }

    private static func decode(_ data: Data) throws -> String {
        // A BOM settles it. UTF-16/32 are full of zero bytes, so check before the binary test.
        let boms: [([UInt8], String.Encoding)] = [
            ([0xEF, 0xBB, 0xBF], .utf8),
            ([0xFF, 0xFE, 0x00, 0x00], .utf32LittleEndian), ([0x00, 0x00, 0xFE, 0xFF], .utf32BigEndian),
            ([0xFF, 0xFE], .utf16LittleEndian), ([0xFE, 0xFF], .utf16BigEndian),
        ]
        for (bom, encoding) in boms where data.starts(with: bom) {
            if let text = String(data: data.dropFirst(bom.count), encoding: encoding) { return text }
        }

        if data.prefix(8192).contains(0) { throw LoadError.binary }
        if let text = String(data: data, encoding: .utf8) { return text }

        var converted: NSString?
        let guess = NSString.stringEncoding(for: data, encodingOptions: nil, convertedString: &converted, usedLossyConversion: nil)
        if guess != 0, let converted { return converted as String }
        return String(decoding: data, as: UTF8.self)  // lossy, but always shows something
    }
}
