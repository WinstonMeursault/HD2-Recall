#!/bin/zsh
# Package the prebuilt, locally signed build/Recall.app. Does not run Installer.
# Usage: zsh Tools/package.zsh [output-directory]
set -euo pipefail
out="${1:-${0:A:h:h}/build}"
out="${out:A}"
cd "${0:A:h:h}"

app="$PWD/build/Recall.app"
plist="$app/Contents/Info.plist"
id=app.recall.launcher
codesign --verify --deep --strict "$app"
if [[ "$(plutil -extract CFBundleIdentifier raw "$plist")" != "$id" ]]; then
    print -u2 "应用标识与 $id 不匹配。"
    exit 1
fi
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$plist")
archs=$(lipo -archs "$app/Contents/MacOS/Recall" | tr ' ' ',')
for value in "$version" "$minimum"; do
    [[ "$value" =~ '^[0-9]+(\.[0-9]+){0,2}$' ]] || { print -u2 "版本号无效 $value"; exit 1; }
done

mkdir -p "$out"
work=$(mktemp -d "${TMPDIR:-/tmp}/RecallPackage.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
name="Recall-$version.pkg"
mkdir "$work/root"
ditto "$app" "$work/root/Recall.app"
pkgbuild --root "$work/root" --component-plist Installer/Component.plist \
    --identifier "$id" --version "$version" --install-location /Applications "$work/Recall.pkg"

# The system Installer handles running copies. No install scripts or launch agents.
cat > "$work/Distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>Recall $version</title>
    <options customize="never" require-scripts="false" hostArchitectures="$archs"/>
    <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
    <volume-check><allowed-os-versions><os-version min="$minimum"/></allowed-os-versions></volume-check>
    <welcome file="Welcome.html" mime-type="text/html"/>
    <conclusion file="Conclusion.html" mime-type="text/html"/>
    <choices-outline><line choice="recall"/></choices-outline>
    <choice id="recall" title="Recall"><pkg-ref id="$id"/></choice>
    <pkg-ref id="$id">Recall.pkg</pkg-ref>
    <pkg-ref id="$id"><must-close><app id="$id"/></must-close></pkg-ref>
</installer-gui-script>
XML
productbuild --distribution "$work/Distribution.xml" --package-path "$work" \
    --resources Installer/Resources --identifier "$id" --version "$version" "$work/$name"

# Extract and check the final payload before replacing any previous package.
pkgutil --expand-full "$work/$name" "$work/expanded"
component="$work/expanded/Recall.pkg"
info="$component/PackageInfo"
[[ "$(xmllint --xpath 'string(/pkg-info/@identifier)' "$info")" == "$id" ]]
[[ "$(xmllint --xpath 'string(/pkg-info/@version)' "$info")" == "$version" ]]
[[ "$(xmllint --xpath 'string(/pkg-info/@install-location)' "$info")" == /Applications ]]
[[ "$(xmllint --xpath 'string(/pkg-info/@relocatable)' "$info")" == false ]]
[[ "$(xmllint --xpath 'string(//must-close/app/@id)' "$work/expanded/Distribution")" == "$id" ]]
[[ ! -e "$component/Scripts" ]]
diff -qr "$work/root" "$component/Payload"
codesign --verify --deep --strict "$component/Payload/Recall.app"
mv "$work/$name" "$out/$name"
LC_ALL=C shasum -a 256 "$out/$name"
