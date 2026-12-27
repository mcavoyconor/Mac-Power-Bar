import SwiftUI

/// Reports when the window it is in opens or closes. macOS keeps the menu bar
/// panel alive after it closes, so its views would otherwise keep updating.
struct WindowVisibility: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> ObservingView { ObservingView() }
    func updateNSView(_ view: ObservingView, context: Context) { view.onChange = onChange }

    final class ObservingView: NSView {
        var onChange: ((Bool) -> Void)?
        private var observation: NSKeyValueObservation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observation = window?.observe(\.isVisible, options: [.initial, .new]) { [weak self] _, _ in
                // Afterwards, because this can happen during a SwiftUI update.
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.onChange?(self.window?.isVisible ?? false)
                }
            }
        }
    }
}
