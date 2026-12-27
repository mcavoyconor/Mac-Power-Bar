import SwiftUI

/// SwiftUI's `@State` under another name. Since the macOS 27 SDK, `@State` is a macro
/// that the Command Line Tools can't build without Xcode. This name skips the macro,
/// so use `@ViewState` instead.
typealias ViewState = SwiftUI.State
