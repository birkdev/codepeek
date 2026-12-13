import Foundation

/// File name -> highlight.js grammar, driven by Config/languages.txt.
struct LanguageMap {
    private var byExtension: [String: String] = [:]

    /// Whole-file-name matches, checked before the extension.
    private static let byName: [String: String] = [
        "makefile": "makefile", "gnumakefile": "makefile",
        "cargo.lock": "ini", "poetry.lock": "ini", "uv.lock": "ini",
        "flake.lock": "json", "bun.lock": "json", "pipfile.lock": "json",
    ]

    private static let byInterpreter: [(String, String)] = [
        ("python", "python"), ("node", "javascript"), ("deno", "typescript"), ("bun", "typescript"),
        ("ruby", "ruby"), ("perl", "perl"), ("php", "php"), ("lua", "lua"), ("swift", "swift"),
        ("sh", "bash"),  // also matches bash, zsh, fish, ksh
    ]

    init(contentsOf url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        for line in text.split(separator: "\n") {
            let fields = line.prefix { $0 != "#" }.split(separator: " ")
            guard let grammar = fields.first else { continue }
            for ext in fields.dropFirst() { byExtension[ext.lowercased()] = String(grammar) }
        }
    }

    /// The grammar to use, or nil to show the file unstyled.
    func grammar(for url: URL, text: String) -> String? {
        let name = url.lastPathComponent.lowercased()
        var grammar = Self.byName[name] ?? byExtension[url.pathExtension.lowercased()]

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

        if grammar == nil || grammar == "plaintext", text.hasPrefix("#!") {
            let shebang = text.prefix(200).prefix { !$0.isNewline }
            grammar = Self.byInterpreter.first { shebang.contains($0.0) }?.1 ?? grammar
        }
        return grammar == "plaintext" ? nil : grammar
    }
}
