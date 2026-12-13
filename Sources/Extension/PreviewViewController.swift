import Cocoa
import Quartz

@objc(PreviewViewController)
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let preview = PreviewView()
    private static let queue = DispatchQueue(label: "CodePeek.preview", qos: .userInitiated)

    override func loadView() {
        view = preview
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        guard let resources = Bundle.main.resourceURL else {
            handler(CocoaError(.fileNoSuchFile))
            return
        }
        Self.queue.async {
            // An error here (binary file, unreadable archive) makes Quick Look fall back
            // to its standard icon preview.
            let result = Result { try Preview.content(for: url, resources: resources) }
            DispatchQueue.main.async {
                switch result {
                case .success(let content):
                    self.preferredContentSize = self.preview.show(content)
                    handler(nil)
                case .failure(let error):
                    handler(error)
                }
            }
        }
    }
}
