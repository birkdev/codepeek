import Foundation

/// File name -> highlight.js grammar, driven by Config/languages.txt (extensions)
/// and Config/filenames.txt (whole names).
struct LanguageMap {
    private var byExtension: [String: String] = [:]

    private var byName: [String: String] = [:]

    private static let byInterpreter: [(String, String)] = [
        ("python", "python"), ("node", "javascript"), ("deno", "typescript"), ("bun", "typescript"),
        ("ruby", "ruby"), ("perl", "perl"), ("php", "php"), ("lua", "lua"), ("swift", "swift"),
        ("sh", "bash"),  // also matches bash, zsh, fish, ksh
    ]

    init(resources: URL) {
        byExtension = Self.table(resources.appendingPathComponent("languages.txt"))
        byName = Self.table(resources.appendingPathComponent("filenames.txt"))
    }

    /// Parses "<grammar> <key> [key…]" lines into key -> grammar, keys lowercased.
    private static func table(_ url: URL) -> [String: String] {
        var result: [String: String] = [:]
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return result }
        for line in text.split(separator: "\n") {
            let fields = line.prefix { $0 != "#" }.split(separator: " ")
            guard let grammar = fields.first else { continue }
            for key in fields.dropFirst() { result[key.lowercased()] = String(grammar) }
        }
        return result
    }

    /// The grammar to use, or nil to show the file unstyled.
    func grammar(for url: URL, text: String) -> String? {
        let name = url.lastPathComponent.lowercased()
        var grammar = byName[name] ?? byExtension[url.pathExtension.lowercased()]

        if grammar == "c-header" {
            // .h is shared by C, C++ and Objective-C; look at what is actually in it.
            let head = text.prefix(20_000)
            if head.contains("@interface") || head.contains("@protocol") || head.contains("#import") {
                grammar = "objectivec"
            } else if head.contains("namespace ") || head.contains("template<") || head.contains("template <")
                        || head.contains("class ") || head.contains("std::") {
                grammar = "cpp"
            } else {
                grammar = "c"
            }
        }

        // Nothing known from the name: let the contents speak.
        if grammar == nil || grammar == "plaintext" {
            if text.hasPrefix("#!") {
                let shebang = text.prefix(200).prefix { !$0.isNewline }
                grammar = Self.byInterpreter.first { shebang.contains($0.0) }?.1 ?? grammar
            } else if text.hasPrefix("<?xml") {
                grammar = "xml"
            }
        }
        return grammar == "plaintext" ? nil : grammar
    }
}
