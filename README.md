# Mac Power Widget

A small floating window that shows how many watts your Mac is drawing from its
charger, updated live. It also shows the charger's rated maximum, what the Mac is
using, and what is going into or out of the battery.

Needs macOS 15 or later, an Apple silicon MacBook, and the Xcode Command Line Tools.

## Use

```bash
./build.sh install
```

Then open **Power Widget** from Spotlight or the Dock. Drag it anywhere; it stays
on top of other windows, on every Space and over full-screen apps.

The menu bar shows live watts too: charger power with a bolt when plugged in,
otherwise what the Mac is using from its battery. Click it for a panel with the
full details, a switch for the floating widget, **Settings…** and **Quit Power
Widget**. Closing the widget only hides it, so quit from the panel to stop the app.

The panel also shows time left on battery, or time to full while charging. This is
macOS's own estimate, so it shifts as your power use changes.

Below that, two graphs show what the Mac has been using and the battery level over
the same time. Point at either one to read both at any moment. The battery graph is
green while charging, orange while draining and red while draining at 20% or below.

In Settings you can choose how often the watts update, from every second (the
default) to every 30 seconds. Longer gaps use less power. You can also turn each
graph on or off, and choose how far back they go: 10 minutes, 1 hour or 24 hours.
History is still saved while the graphs are off.

Over 24 hours the lines are averages, with a paler area up to the highest reading.
Readings only happen while the app is open and the Mac is awake, so there are gaps
for other times. One average a minute is saved in
`~/Library/Application Support/Power Widget/history.csv`, and old ones are deleted
after a day or two.

## Develop in VS Code

- **Cmd+Shift+B** rebuilds the widget and reopens it with your changes.
- **F5** runs it in the debugger, with breakpoints. This needs the Swift
  extension. Close any other copy of the widget first.

## How it works

- `SMC.swift` reads the live power sensors: `PDTR` (from charger), `PPBR` (from
  battery, when unplugged), and `SBAV` and `SBAC` (battery volts and amps, when
  plugged in). Apple does not document these, so a macOS update or a different
  model could change them. A missing sensor shows as "–".
- "Mac is using" is charger plus battery power, so the numbers add up. It
  includes conversion losses.
- `PowerReader.swift` combines those with the charger's rating and the battery
  level from IOKit.
- `PowerMonitor.swift` takes readings at the chosen interval and shares them with
  `WidgetView.swift` (the window) and `MenuBarView.swift` (the menu bar item and
  its panel). `PowerText.swift` holds the wording they share.
- `PowerHistory.swift` keeps every reading from the last hour and a day of minute
  averages, `HistoryFile.swift` saves the averages, and `HistoryGraphs.swift` draws
  them.
