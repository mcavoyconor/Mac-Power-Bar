import SwiftUI

/// Keeps the window visible on every Space, including over full-screen apps.
/// SwiftUI has no modifier for this, so it reaches the underlying NSWindow.
struct ShowOnAllSpaces: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { SpacesView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class SpacesView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary]
        }
    }
}
