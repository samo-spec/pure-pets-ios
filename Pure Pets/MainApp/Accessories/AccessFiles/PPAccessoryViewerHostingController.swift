import SwiftUI
import UIKit

@available(iOS 16.0, *)
@objc(PPAccessoryViewerHostingController)
final class PPAccessoryViewerHostingController: UIViewController {
    private let store: PPAccessoryViewerStore
    private let contentController:
        UIHostingController<PPAccessoryViewerScreen>

    @objc(initWithAccessory:presenter:)
    init(accessory: PetAccessory?, presenter: UIViewController) {
        let viewerStore = PPAccessoryViewerStore(
            accessory: accessory,
            presenter: presenter
        )
        store = viewerStore
        contentController = UIHostingController(
            rootView: PPAccessoryViewerScreen(store: viewerStore)
        )
        super.init(nibName: nil, bundle: nil)
    }

    /// Called after AccessViewerVC finishes its UIKit navigation transition.
    @objc func hostTransitionDidComplete() {
        store.markHostTransitionDidComplete()
    }

    @objc
    required dynamic init?(coder: NSCoder) {
        return nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        addChild(contentController)
        contentController.view.translatesAutoresizingMaskIntoConstraints =
            false
        contentController.view.backgroundColor = .clear
        view.addSubview(contentController.view)
        NSLayoutConstraint.activate([
            contentController.view.topAnchor.constraint(
                equalTo: view.topAnchor
            ),
            contentController.view.leadingAnchor.constraint(
                equalTo: view.leadingAnchor
            ),
            contentController.view.trailingAnchor.constraint(
                equalTo: view.trailingAnchor
            ),
            contentController.view.bottomAnchor.constraint(
                equalTo: view.bottomAnchor
            )
        ])
        contentController.didMove(toParent: self)
    }
}
