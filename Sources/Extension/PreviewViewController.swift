import Cocoa
import Quartz

@objc(PreviewViewController)
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let codeView = CodeView()
    private static let queue = DispatchQueue(label: "CodePeek.render", qos: .userInitiated)

    override func loadView() {
        view = codeView
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        guard let resources = Bundle.main.resourceURL else {
            handler(CocoaError(.fileNoSuchFile))
            return
        }
        Self.queue.async {
            let result = Result { try Renderer.document(for: url, resources: resources) }
            DispatchQueue.main.async {
                switch result {
                case .success(let document):
                    self.codeView.show(document)
                    self.preferredContentSize = CodeView.preferredSize(for: document)
                    handler(nil)
                case .failure(let error):
                    handler(error)
                }
            }
        }
    }
}
