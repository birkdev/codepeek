import Foundation
import JavaScriptCore

/// highlight.js running in a bare JavaScriptCore context (no web view).
final class Highlighter {
    struct Tokens {
        /// Unique scope stacks, see `Theme.attributes(forScopeStack:)`.
        let scopes: [String]
        /// Flat triples: scope index, UTF-16 start, UTF-16 length.
        let runs: [Int]
    }

    private let context: JSContext
    private let tokenize: JSValue

    init?(resources: URL) {
        guard let context = JSContext() else { return nil }
        for name in ["highlight.bundle.js", "grammars.js", "tokenize.js"] {
            let url = resources.appendingPathComponent(name)
            guard let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            context.evaluateScript(source, withSourceURL: url)
        }
        guard context.exception == nil,
              let tokenize = context.objectForKeyedSubscript("__tokenize"),
              tokenize.isObject
        else { return nil }
        self.context = context
        self.tokenize = tokenize
    }

    /// Returns nil when the grammar is unknown or highlight.js throws; the caller
    /// then shows the text unstyled.
    func tokens(for code: String, grammar: String) -> Tokens? {
        context.exception = nil
        guard let result = tokenize.call(withArguments: [code, grammar]),
              context.exception == nil,
              result.isObject,
              result.forProperty("length").toInt32() == Int32(clamping: code.utf16.count),
              let scopes = result.forProperty("scopes").toArray() as? [String],
              let runs = result.forProperty("runs").toArray() as? [Int],
              runs.count % 3 == 0
        else {
            context.exception = nil
            return nil
        }
        return Tokens(scopes: scopes, runs: runs)
    }
}
