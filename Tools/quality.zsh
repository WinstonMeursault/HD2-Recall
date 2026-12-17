#!/bin/zsh
# Use the same release archives in CI and locally, without installing global tools.
set -euo pipefail
cd "${0:A:h:h}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
tools=.DerivedData/Tools
mkdir -p "$tools"

prepare_tool() {
    local name=$1 release=$2 checksum=$3
    local archive="$tools/$name-${release:h:t}.zip"
    if [[ ! -f "$archive" ]]; then
        curl --fail --silent --show-error --location --proto '=https' --retry 3 \
            "https://github.com/$release" --output "$archive.part"
        mv "$archive.part" "$archive"
    fi
    printf '%s  %s\n' "$checksum" "$archive" | LC_ALL=C shasum -a 256 --check --status || {
        print -u2 "Checksum mismatch. Remove $archive before retrying."
        return 1
    }
    # Replace the executable atomically so macOS never sees a partially written binary.
    local binary
    binary=$(mktemp "$tools/$name.XXXXXXXX")
    unzip -p "$archive" "$name" > "$binary"
    chmod u+x "$binary"
    mv "$binary" "$tools/$name"
}

prepare_tool swiftlint realm/SwiftLint/releases/download/0.65.1/portable_swiftlint.zip \
    c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0
prepare_tool swiftformat nicklockwood/SwiftFormat/releases/download/0.64.8/swiftformat.zip \
    0e72c4bbd35c795723fcb1d9baf672eecac1a9569fed1bd8afc2f79f0c0ce67b

"$tools/swiftlint" lint --strict --no-cache --quiet
"$tools/swiftformat" Recall Installer Tests Tools --lint --cache ignore
