import SwiftUI
import UIKit

/// Reports a sideways swipe over the view it sits behind.
///
/// SwiftUI's own drag gesture gets lost when it competes with a List and the sheet's drag, so this
/// uses a UIKit pan recognizer on the sheet's hosting view instead. It only begins for a mostly
/// sideways drag that starts inside this view, and it lets the List and the sheet keep working.
/// `onSwipe` gets +1 for a swipe to the left (next page) and -1 for a swipe to the right (previous).
struct HorizontalSwipe: UIViewRepresentable {

    var enabled: Bool = true
    let onSwipe: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        context.coordinator.catcher = view
        view.onWindowChange = { [weak coordinator = context.coordinator] in coordinator?.attach() }
        return view
    }

    func updateUIView(_ view: CatcherView, context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.onSwipe = onSwipe
        context.coordinator.attach()
    }

    static func dismantleUIView(_ view: CatcherView, coordinator: Coordinator) {
        coordinator.detach()
    }

    /// An invisible view that tells the coordinator when it joins a window.
    final class CatcherView: UIView {
        var onWindowChange: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?()
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var catcher: UIView?
        weak var host: UIView?
        var recognizer: UIPanGestureRecognizer?
        var enabled = true
        var onSwipe: (Int) -> Void = { _ in }

        /// Puts the recognizer on the nearest view that belongs to a view controller: the sheet's own view.
        func attach() {
            guard recognizer == nil, let catcher, catcher.window != nil else { return }

            var view: UIView? = catcher
            while let current = view {
                if current.next is UIViewController { break }
                view = current.superview
            }
            guard let host = view else { return }

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handle(_:)))
            pan.cancelsTouchesInView = false
            pan.delegate = self
            host.addGestureRecognizer(pan)
            self.host = host
            recognizer = pan
        }

        func detach() {
            if let recognizer { host?.removeGestureRecognizer(recognizer) }
            recognizer = nil
        }

        @objc private func handle(_ pan: UIPanGestureRecognizer) {
            guard pan.state == .ended else { return }
            let move = pan.translation(in: pan.view)
            guard abs(move.x) > 60, abs(move.x) > abs(move.y) * 2 else { return }
            onSwipe(move.x < 0 ? 1 : -1)
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard enabled, let pan = gestureRecognizer as? UIPanGestureRecognizer, let catcher else { return false }
            guard catcher.bounds.contains(pan.location(in: catcher)) else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
