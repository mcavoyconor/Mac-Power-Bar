#!/bin/bash
# Builds "build/Power Widget.app".
#   ./build.sh run      also quits the running copy and opens the new build
#   ./build.sh install  also copies it to /Applications
set -euo pipefail
cd "$(dirname "$0")"

name="Power Widget.app"

# Assemble and sign outside the repo: in a synced folder such as Documents,
# macOS adds Finder metadata to app bundles, which makes codesign refuse them.
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
app="$staging/$name"

swift build -c release
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/PowerWidget" "$app/Contents/MacOS/PowerWidget"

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

mkdir -p build
rm -rf "build/$name"
cp -R "$app" "build/$name"
echo "Built build/$name"

if [[ "${1:-}" == "install" ]]; then
    rm -rf "/Applications/$name"
    cp -R "$app" "/Applications/$name"
    echo "Installed to /Applications"
fi

if [[ "${1:-}" == "run" ]]; then
    # Wait for the old copy to exit, or "open" would only bring it forward.
    pkill -x PowerWidget || true
    while pgrep -x PowerWidget > /dev/null; do sleep 0.1; done
    open "build/$name"
    echo "Running build/$name"
fi
