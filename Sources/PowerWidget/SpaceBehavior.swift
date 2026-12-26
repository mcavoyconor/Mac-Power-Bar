import SwiftUI

/// Controls which Spaces a window appears on. SwiftUI has no modifier for
/// this, so it reaches the underlying NSWindow.
struct SpaceBehavior: NSViewRepresentable {
    let behavior: NSWindow.CollectionBehavior

    /// Visible on every Space, including over full-screen apps.
    static let everywhere = SpaceBehavior(
        behavior: [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary])

    /// Opens on the Space in use, instead of switching to another one.
    static let currentSpace = SpaceBehavior(
        behavior: [.moveToActiveSpace, .canJoinAllApplications, .fullScreenAuxiliary])

    func makeNSView(context: Context) -> NSView { SpacesView(behavior: behavior) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class SpacesView: NSView {
        let behavior: NSWindow.CollectionBehavior

        init(behavior: NSWindow.CollectionBehavior) {
            self.behavior = behavior
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("Not used from a nib") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.collectionBehavior = behavior
        }
    }
}
