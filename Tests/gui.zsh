#!/bin/zsh
set -eu
cd "${0:A:h:h}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="$PWD/.DerivedData/Checks"
probe="$out/RecallProbe.app"
mkdir -p "$probe/Contents/MacOS"
source Tests/sources.zsh
args=(-swift-version 5 -warnings-as-errors -module-cache-path "$out/ModuleCache.noindex" -parse-as-library)
xcrun swiftc $args Tests/Probe.swift -o "$probe/Contents/MacOS/RecallProbe"
cat > "$probe/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.recall.test-probe</string>
<key>CFBundleExecutable</key><string>RecallProbe</string>
<key>CFBundleName</key><string>RecallProbe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSBackgroundOnly</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$probe"
xcrun swiftc $args Recall/Core/*.swift Recall/Input/*.swift Recall/Overlay/InputPanel.swift Tests/FocusChecks.swift -o "$out/FocusChecks"
xcrun swiftc $args $app_sources Tests/FlowChecks.swift -o "$out/FlowChecks"
xcrun swiftc $args $settings_sources Tests/SettingsChecks.swift -o "$out/SettingsChecks"
if [[ "${1:-}" != "--build-only" ]]; then
    "$out/FocusChecks"
    "$out/FlowChecks" "$probe" -AppleShowScrollBars Always
    "$out/SettingsChecks" -AppleShowScrollBars Always
    "$out/SettingsChecks" --no-motion
fi
