import SwiftUI

// SwiftUI can prevent a swipe, but UIKit reports the attempted dismissal.
struct DiscardGuard: UIViewControllerRepresentable {
    let protect: Bool
    let attempted: () -> Void

    func makeUIViewController(context: Context) -> Observer { Observer() }

    func updateUIViewController(_ controller: Observer, context: Context) {
        controller.attempted = protect ? attempted : nil
        controller.install()
    }

    static func dismantleUIViewController(_ controller: Observer, coordinator: ()) {
        controller.restore()
    }

    final class Observer: UIViewController, UIAdaptivePresentationControllerDelegate {
        var attempted: (() -> Void)?
        private weak var sheet: UIPresentationController?
        private weak var previous: (any UIAdaptivePresentationControllerDelegate)?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            guard attempted != nil else { restore(); return }
            var host: UIViewController = self
            while let parent = host.parent { host = parent }
            guard let presentation = host.presentationController, presentation.delegate !== self else { return }
            sheet = presentation
            previous = presentation.delegate
            presentation.delegate = self
        }

        func restore() {
            if sheet?.delegate === self { sheet?.delegate = previous }
            sheet = nil
        }

        func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
            false
        }

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            attempted?()
        }
    }
}
