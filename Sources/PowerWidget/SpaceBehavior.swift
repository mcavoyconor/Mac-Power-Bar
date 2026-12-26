import SwiftUI

/// Opens the window it is in on the Space in use, including over full-screen
/// apps, instead of switching to another one. SwiftUI has no modifier for this,
/// so it reaches the underlying NSWindow.
struct SpaceBehavior: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { SpacesView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class SpacesView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.collectionBehavior = [.moveToActiveSpace, .canJoinAllApplications, .fullScreenAuxiliary]
        }
    }
}
