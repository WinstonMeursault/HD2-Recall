#!/bin/zsh
# Package the existing Release app. Usage: zsh Tools/dmg.zsh [output-directory]
set -euo pipefail
out="${1:-${0:A:h:h}/build}"
out="${out:A}"
cd "${0:A:h:h}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

app="$PWD/build/Recall.app"
plist="$app/Contents/Info.plist"
codesign --verify --deep --strict "$app"
[[ "$(plutil -extract CFBundleIdentifier raw "$plist")" == app.recall.launcher ]]
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
[[ "$version" =~ '^[0-9]+(\.[0-9]+){0,2}$' ]] || { print -u2 "版本号无效 $version"; exit 1; }
name="Recall-$version.dmg"
mkdir -p "$out"

# Both mount points are private to this run. Never search by disk name or
# detach an existing Recall volume on the user's desktop.
work=$(mktemp -d /private/tmp/RecallDMG.XXXXXXXX)
volume="$work/stage"
detach_volume() {
    if [[ -d "$volume" && "$(stat -f %d "$volume")" != "$(stat -f %d "$work")" ]]; then
        hdiutil detach -quiet "$volume" || { sleep 1; hdiutil detach -quiet "$volume"; }
    fi
}
trap 'detach_volume && rm -rfx "$work"' EXIT
trap 'exit 1' INT TERM HUP

xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library \
    -import-objc-header Installer/FinderAlias.h -module-cache-path "$work/cache" \
    Recall/App/Brand.swift Installer/DiskLayout.swift -o "$work/layout"
sizeMB=$(( $(du -sm "$app" | cut -f1) + 32 ))
hdiutil create -quiet -size "${sizeMB}m" -volname Recall -fs HFS+ -nospotlight "$work/writable.dmg"
hdiutil attach -quiet -nobrowse -noautoopen -mount required -mountpoint "$volume" "$work/writable.dmg"
ditto "$app" "$volume/Recall.app"
ln -s /Applications "$volume/Applications"
cp "$app/Contents/Resources/Recall.icns" "$volume/.VolumeIcon.icns"
xcrun SetFile -a C "$volume"
"$work/layout" "$volume" "$version"
detach_volume

# Convert, verify checksums, and inspect the actual compressed image before publishing it.
hdiutil convert -quiet "$work/writable.dmg" -format UDZO -imagekey zlib-level=9 -o "$work/$name"
hdiutil verify -quiet "$work/$name"
volume="$work/verify"
hdiutil attach -quiet -nobrowse -noautoopen -readonly -mount required -mountpoint "$volume" "$work/$name"
[[ -L "$volume/Applications" && "$(readlink "$volume/Applications")" == /Applications ]]
diff -qr "$app" "$volume/Recall.app"
codesign --verify --deep --strict "$volume/Recall.app"
"$work/layout" "$volume" --verify
detach_volume
# Use a relative filename so the checksum works in any download directory.
(cd "$work" && LC_ALL=C shasum -a 256 "$name" > "$name.sha256")
mv "$work/$name" "$work/$name.sha256" "$out/"
(cd "$out" && LC_ALL=C shasum -a 256 -c "$name.sha256")
