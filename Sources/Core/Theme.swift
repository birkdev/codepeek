import AppKit

/// Colours and fonts. GitHub's light and dark palettes, switched by the system appearance.
enum Theme {
    static let fontSize: CGFloat = 12
    static let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    static let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
    static let italicFont = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
    static let lineSpacing: CGFloat = 2
    static let tabWidth = 4

    static let foreground = color(0x24292E, 0xC9D1D9)
    static let background = color(0xFFFFFF, 0x0D1117)
    static let comment = color(0x6A737D, 0x8B949E)

    private struct Style {
        var color: NSColor
        var background: NSColor?
        var bold = false
        var italic = false
    }

    private static let keyword = Style(color: color(0xD73A49, 0xFF7B72))
    private static let entity = Style(color: color(0x6F42C1, 0xD2A8FF))
    private static let constant = Style(color: color(0x005CC5, 0x79C0FF))
    private static let string = Style(color: color(0x032F62, 0xA5D6FF))
    private static let builtin = Style(color: color(0xE36209, 0xFFA657))
    private static let muted = Style(color: comment)
    private static let tag = Style(color: color(0x22863A, 0x7EE787))
    private static let plain = Style(color: foreground)

    /// highlight.js scope -> style. Scopes missing here (params, punctuation, property, …)
    /// take the style of whatever they are nested in.
    private static let styles: [String: Style] = [
        "keyword": keyword, "doctag": keyword, "template-tag": keyword,
        "template-variable": keyword, "type": keyword, "variable.language": keyword,
        "title": entity,
        "attr": constant, "attribute": constant, "literal": constant, "meta": constant,
        "number": constant, "operator": constant, "variable": constant,
        "selector-attr": constant, "selector-class": constant, "selector-id": constant,
        "string": string, "regexp": string,
        "built_in": builtin, "symbol": builtin,
        "comment": muted, "code": muted, "formula": muted,
        "name": tag, "quote": tag, "selector-tag": tag, "selector-pseudo": tag,
        "subst": plain,
        "section": Style(color: color(0x005CC5, 0x1F6FEB), bold: true),
        "bullet": Style(color: color(0x735C0F, 0xF2CC60)),
        "emphasis": Style(color: foreground, italic: true),
        "strong": Style(color: foreground, bold: true),
        "addition": Style(color: color(0x22863A, 0xAFF5B4), background: color(0xF0FFF4, 0x033A16)),
        "deletion": Style(color: color(0xB31D28, 0xFFDCD7), background: color(0xFFEEF0, 0x67060C)),
    ]

    /// Attributes for a scope stack as produced by tokenize.js: outermost scope first,
    /// space separated, each scope dotted ("title.function.invoke"). The innermost scope
    /// that has a style wins. Returns nil when nothing in the stack is styled.
    static func attributes(forScopeStack stack: String) -> [NSAttributedString.Key: Any]? {
        for scope in stack.split(separator: " ").reversed() {
            var name = Substring(scope)
            while true {
                if let style = styles[String(name)] { return attributes(for: style) }
                guard let dot = name.lastIndex(of: ".") else { break }
                name = name[..<dot]
            }
        }
        return nil
    }

    private static func attributes(for style: Style) -> [NSAttributedString.Key: Any] {
        var result: [NSAttributedString.Key: Any] = [.foregroundColor: style.color]
        if let background = style.background { result[.backgroundColor] = background }
        if style.bold { result[.font] = boldFont } else if style.italic { result[.font] = italicFont }
        return result
    }

    private static func color(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1)
        }
    }
}
