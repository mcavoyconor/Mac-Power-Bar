#!/bin/bash
# Builds "Power Widget.app" in ~/Library/Caches/Power Widget Build.
#   ./build.sh run      also quits the running copy and opens the new build
#   ./build.sh install  also copies it to /Applications, and reopens it if it was running
#   ./build.sh test     only runs the tests
#   ./build.sh bundle <folder> [swift build options]
#                       puts the app in <folder> instead, for the Homebrew formula
set -euo pipefail
cd "$(dirname "$0")"

if [[ "${1:-}" == "test" ]]; then
    # The Command Line Tools include Swift Testing, but "swift test" only looks
    # for it where Xcode keeps it.
    flags=()
    tools="$(xcode-select -p)/Library/Developer"
    if [[ -d "$tools/Frameworks/Testing.framework" ]]; then
        flags=(-Xswiftc -F -Xswiftc "$tools/Frameworks"
               -Xlinker -F -Xlinker "$tools/Frameworks"
               -Xlinker -rpath -Xlinker "$tools/Frameworks"
               -Xlinker -rpath -Xlinker "$tools/usr/lib")
    fi
    exec swift test ${flags[@]+"${flags[@]}"}
fi

name="Power Widget.app"

# Keep the app outside the repo: in a synced folder such as Documents, iCloud
# leaves old copies like "Power Widget 2.app" behind, and Spotlight finds them all.
output="$HOME/Library/Caches/Power Widget Build"
options=(-c release)
if [[ "${1:-}" == "bundle" ]]; then
    output="${2:?usage: ./build.sh bundle <folder> [swift build options]}"
    options+=("${@:3}")
fi

# Quits the running copy, or "open" would only bring it forward. Fails if there
# isn't one.
quit_running() {
    pkill -U "$UID" -x PowerWidget || return 1
    for _ in {1..50}; do
        pgrep -U "$UID" -x PowerWidget > /dev/null || return 0
        sleep 0.1
    done
    echo "Power Widget did not quit. Close it (or stop the debugger) and try again." >&2
    exit 1
}

# Assemble and sign in a temporary folder too, so a failed build leaves the last
# good one alone.
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
app="$staging/$name"

swift build "${options[@]}"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build "${options[@]}" --show-bin-path)/PowerWidget" "$app/Contents/MacOS/PowerWidget"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>PowerWidget</string>
    <key>CFBundleIdentifier</key><string>local.powerwidget</string>
    <key>CFBundleName</key><string>Power Widget</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$app"
codesign --verify --strict "$app"

mkdir -p "$output"
rm -rf "${output:?}/$name"
cp -R "$app" "$output/$name"
echo "Built $output/$name"

if [[ "${1:-}" == "install" ]]; then
    was_running=false
    if quit_running; then was_running=true; fi
    rm -rf "/Applications/$name"
    cp -R "$app" "/Applications/$name"
    echo "Installed to /Applications"
    if $was_running; then open "/Applications/$name"; fi
fi

if [[ "${1:-}" == "run" ]]; then
    quit_running || true
    open "$output/$name"
    echo "Running $output/$name"
fi
