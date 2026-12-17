#!/bin/zsh
# Opt-in desktop measurement. Run separately from the GUI checks.
set -eu
cd "${0:A:h:h}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="$PWD/.DerivedData/Checks"
mkdir -p "$out"
source Tests/sources.zsh
xcrun swiftc -swift-version 5 -O -warnings-as-errors -parse-as-library \
    -module-cache-path "$out/ModuleCache.noindex" $app_sources Tests/PerformanceChecks.swift -o "$out/PerformanceChecks"
if [[ "${1:-}" != "--build-only" ]]; then
    "$out/PerformanceChecks"
fi
