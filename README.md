# Power Bar

A menu bar app that shows how many watts your Mac is drawing from its charger,
updated live. It also shows the charger's rated maximum, what the Mac is using, and
what is going into or out of the battery.

Needs macOS 15 or later, an Apple silicon MacBook, and the Xcode Command Line Tools.

## Install

With [Homebrew](https://brew.sh), which builds the app on your Mac:

```bash
brew install mcavoyconor/tap/mac-power-bar
```

Then run the two commands it prints, which copy the app to Applications. To update,
run `brew upgrade mac-power-bar`, quit the app and run those two commands again. If
Homebrew says your Command Line Tools are too outdated, update them in System
Settings > General > Software Update.

Or without Homebrew, from a copy of this repo:

```bash
./build.sh install
```

To update, run the same command again. If the app is running, it is reopened as the
new version.

## Use

Open **Power Bar** from Spotlight. It lives in the menu bar, with no Dock icon or
window.

The menu bar shows live watts: charger power with a bolt when plugged in, otherwise
what the Mac is using from its battery. Click it for a panel with the full details,
**Settings…** and **Quit Power Bar**.

The panel also shows time left on battery, or time to full while charging. If you
have set a charge limit in System Settings, such as 80%, it shows the time to that
instead. These come from macOS's own estimate, so they shift as your power use
changes.

Below that, two graphs show what the Mac has been using and the battery level over
the same time. Point at either one to read both at any moment. The battery graph is
orange while draining, red while draining at 20% or below, and green the rest of the
time, including when full or at a charge limit.

In Settings you can choose how often the watts update, from every second (the
default) to every 30 seconds. Longer gaps use less power. You can also turn each
graph on or off, and choose how far back they go: 10 minutes, 1 hour or 24 hours.
History is still saved while the graphs are off.

Over 1 hour and 24 hours the lines are averages, with a paler area up to the highest
reading. Readings only happen while the app is open and the Mac is awake, so there
are gaps for other times. One average a minute is saved in
`~/Library/Application Support/Power Bar/history.csv`, and old ones are deleted
after a day or two.

### Devices

Rings show the battery levels of AirPods, their case, Magic Mouse, Magic Keyboard
and other accessories that macOS reports. A ring turns red at 20% or below, and a
bolt means it is charging. Point at one for its full name and the level of each
AirPod. You can turn them off in Settings.

## Uninstall

Quit the app and drag it from Applications to the Bin. To remove its saved history
and settings too:

```bash
rm -r ~/Library/Application\ Support/Power\ Bar
```

```bash
defaults delete io.github.mcavoyconor.powerbar
```

If you installed it with Homebrew, also run:

```bash
brew uninstall mac-power-bar
```

## Develop in VS Code

- **Cmd+Shift+B** rebuilds the app and reopens it with your changes.
- **F5** runs it in the debugger, with breakpoints. This needs the Swift
  extension. Close any other copy of the app first.
- `./build.sh test` in the terminal runs the tests, which are in `Tests`. Plain
  `swift test` only works with Xcode, because it can't find Swift Testing in the
  Command Line Tools.
- `./build.sh` on its own builds the app in `~/Library/Caches/Power Bar Build`
  without opening it.

## Release a new version

1. Raise the version in `build.sh` and the tag in `Formula/mac-power-bar.rb`, and
   commit.
2. Tag that commit to match, such as `v1.1`, and push both.
3. Copy `Formula/mac-power-bar.rb` to the `Formula` folder of the `homebrew-tap` repo
   and push it. Homebrew only reads it from there.

## How it works

- `SMC.swift` reads the live power sensors: `PDTR` (from charger), and `B0AV` and
  `B0AC` (battery millivolts and milliamps). Apple does not document these, so a
  macOS update or a different model could change them. A missing sensor shows as "–".
- "Mac is using" is charger plus battery power, so the numbers add up. It
  includes conversion losses. For a few seconds after plugging in or unplugging, the
  sensors don't agree, so `PlugChange.swift` keeps the last good figure and leaves
  those readings out of the graphs.
- `PowerReader.swift` combines those with the charger's rating and the battery
  level from IOKit.
- `ChargeLimit.swift` reads the charge limit from `pmset -g battlimit`, at most every
  30 seconds. Apple does not document this. If a macOS update removes it, times go
  back to being for a full charge.
- `DeviceReader.swift` reads accessory batteries from the same macOS list that
  `pmset -g accps` prints, and `DeviceRings.swift` draws them. That call is
  undocumented too. If it goes away, the rings are hidden. It is only used while the
  panel is open with Devices turned on.
- `PowerMonitor.swift` takes readings at the chosen interval and shares them with
  `MenuBarView.swift` (the menu bar item and its panel). `PowerText.swift` holds
  the panel's wording, and `WindowVisibility.swift` tells the panel when it opens and
  closes, so it does nothing while closed.
- `PowerHistory.swift` keeps every reading from the last hour and a day of minute
  averages, and `HistoryFile.swift` saves the averages. `HistoryGraphs.swift` works
  out what the graphs show, and `HistoryPlot.swift` draws each one.
- `PowerBarApp.swift` is where the app starts. `AppSettings.swift` lists every
  setting with its default, and `SettingsView.swift` is the window that changes them.
- `ViewState.swift` stands in for SwiftUI's `@State`, which the Command Line Tools
  can't build without Xcode since the macOS 27 SDK. Use `@ViewState` instead.

## License

[MIT](LICENSE)
