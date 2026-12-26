# Mac Power Widget

A small floating window that shows how many watts your Mac is drawing from its
charger, updated every second. It also shows the charger's rated maximum, what
the Mac is using, and what is going into or out of the battery.

Needs macOS 15 or later, an Apple silicon MacBook, and the Xcode Command Line Tools.

## Use

```bash
./build.sh install
```

Then open **Power Widget** from Spotlight or the Dock. Drag it anywhere; it stays
on top of other windows, on every Space and over full-screen apps. Closing the
window quits the app, so nothing is left running.

## Develop in VS Code

- **Cmd+Shift+B** rebuilds the widget and reopens it with your changes.
- **F5** runs it in the debugger, with breakpoints. This needs the Swift
  extension. Close any other copy of the widget first.

## How it works

- `SMC.swift` reads the live power sensors: `PDTR` (from charger) and `PPBR`
  (battery). Apple does not document these, so a macOS update or a different
  model could change them. A missing sensor shows as "–".
- "Mac is using" is charger plus battery power, so the numbers add up. It
  includes conversion losses.
- `PowerReader.swift` combines those with the charger's rating and the battery
  level from IOKit.
- `WidgetView.swift` is the SwiftUI window.
