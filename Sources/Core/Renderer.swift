import AppKit
import os

/// What the preview shows for one file.
struct Document {
    let content: NSAttributedString
    let lineCount: Int
    /// Length of the longest line in UTF-16 units.
    let longestLine: Int

    /// Minified one-liners are unusable (and slow to lay out) unwrapped.
    var wraps: Bool { longestLine > 4000 }
}

/// File in, styled text out.
enum Renderer {
    /// Above this many UTF-16 units the text is shown without colours.
    static let highlightLimit = 2_000_000

    private static let log = Logger(subsystem: "CodePeek", category: "render")
    private static let lock = NSLock()
    private static var engine: (resources: URL, highlighter: Highlighter?, languages: LanguageMap)?

    static func document(for url: URL, resources: URL) throws -> Document {
        let start = DispatchTime.now()
        let file = try SourceFile.load(url)
        let text = file.text
        let content = NSMutableAttributedString(string: text, attributes: baseAttributes)

        lock.lock()
        defer { lock.unlock() }
        if engine?.resources != resources {
            engine = (resources, Highlighter(resources: resources),
                      LanguageMap(contentsOf: resources.appendingPathComponent("languages.txt")))
        }
        let grammar = engine?.languages.grammar(for: url, text: text)
        var highlighted = false
        let length = content.length
        if let grammar, length <= highlightLimit,
           let tokens = engine?.highlighter?.tokens(for: text, grammar: grammar) {
            let styles = tokens.scopes.map(Theme.attributes(forScopeStack:))
            content.beginEditing()
            for i in stride(from: 0, to: tokens.runs.count, by: 3) {
                let (scope, location, count) = (tokens.runs[i], tokens.runs[i + 1], tokens.runs[i + 2])
                guard styles.indices.contains(scope), let style = styles[scope],
                      location >= 0, count > 0, location + count <= length else { continue }
                content.addAttributes(style, range: NSRange(location: location, length: count))
            }
            content.endEditing()
            highlighted = true
        }

        if let total = file.truncatedFrom {
            let format = ByteCountFormatter()
            let note = "\n… showing the first \(format.string(fromByteCount: Int64(SourceFile.maxBytes))) of \(format.string(fromByteCount: Int64(total)))\n"
            var attributes = baseAttributes
            attributes[.foregroundColor] = Theme.comment
            content.append(NSAttributedString(string: note, attributes: attributes))
        }

        let (lines, longest) = measure(text)
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e6
        log.info("grammar=\(grammar ?? "none", privacy: .public) highlighted=\(highlighted) chars=\(length) lines=\(lines) ms=\(ms, format: .fixed(precision: 1))")
        return Document(content: content, lineCount: lines, longestLine: longest)
    }

    static let baseAttributes: [NSAttributedString.Key: Any] = {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = Theme.lineSpacing
        paragraph.tabStops = []
        paragraph.defaultTabInterval = CGFloat(Theme.tabWidth) * characterWidth
        return [.font: Theme.font, .foregroundColor: Theme.foreground, .paragraphStyle: paragraph]
    }()

    static let characterWidth = ("0" as NSString).size(withAttributes: [.font: Theme.font]).width

    private static func measure(_ text: String) -> (lines: Int, longest: Int) {
        var lines = 1, longest = 0, current = 0
        for unit in text.utf16 {
            if unit == 0x0A {
                lines += 1
                longest = max(longest, current)
                current = 0
            } else {
                current += 1
            }
        }
        if text.hasSuffix("\n") { lines -= 1 }
        return (max(lines, 1), max(longest, current))
    }
}
