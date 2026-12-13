import AppKit

// Development aid: renders a file through the same code path as the Quick Look
// extension and writes a PNG, so the output can be checked without Finder.
//   render <resources dir> <source file> <out.png> [dark|light]

@main
enum RenderTool {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count >= 4 else {
            FileHandle.standardError.write(Data("usage: render <resources dir> <source file> <out.png> [dark|light]\n".utf8))
            exit(2)
        }
        _ = NSApplication.shared
        let dark = args.count < 5 || args[4] != "light"

        let content = try Preview.content(for: URL(fileURLWithPath: args[2]), resources: URL(fileURLWithPath: args[1]))
        // Show first and resize afterwards, the order Quick Look does it in.
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let view = PreviewView()
        window.contentView = view
        let size = view.show(content)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        window.setContentSize(size)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()

        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[3]))
        switch content {
        case .code(let document):
            print("\(Int(size.width))x\(Int(size.height)) lines=\(document.lineCount) longest=\(document.longestLine) wraps=\(document.wraps)")
        case .archive(let listing):
            print("\(Int(size.width))x\(Int(size.height)) files=\(listing.fileCount) folders=\(listing.folderCount) format=\(listing.format) incomplete=\(listing.incomplete ?? "no")")
        }
    }
}
