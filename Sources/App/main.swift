import AppKit

// The app exists to carry the Quick Look extension and the file type declarations.
// Opening it only shows what it is.

// build.sh opens the app like this once after installing. Until an app has been
// launched, macOS ranks its file type declarations below every launched app's, so
// another app's declaration for the same extension would win. There is nothing to
// show for that launch.
if CommandLine.arguments.contains("--register") { exit(0) }

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "CodePeek"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

        let menu = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        appItem.submenu?.addItem(withTitle: "Quit \(name)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(appItem)
        NSApp.mainMenu = menu

        let title = NSTextField(labelWithString: "\(name) \(version)")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        let body = NSTextField(wrappingLabelWithString:
            "Quick Look previews for source code, with syntax highlighting, and for archives, as a list of what is inside. Select a file in Finder and press Space.\n\n"
            + "Nothing to configure here. The extension can be switched off in System Settings under Extensions, Quick Look.")
        body.textColor = .secondaryLabelColor
        body.preferredMaxLayoutWidth = 360

        let stack = NSStackView(views: [title, body])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 28, bottom: 28, right: 28)

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 416, height: 186),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = name
        window.contentView = stack
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.regular)
NSApplication.shared.run()
