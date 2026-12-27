#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
platform="${1:-iphonesimulator}"
out="${2:-${TMPDIR:-/tmp}/askxuan-ios}"
case "$platform" in
    iphonesimulator) destination='generic/platform=iOS Simulator' ;;
    iphoneos) destination='generic/platform=iOS' ;;
    *) echo 'Use iphonesimulator or iphoneos' >&2; exit 2 ;;
esac
mkdir -p "$out"
for target in AskXuanAdmin AskXuanTemple; do
    echo "Building $target for $platform"
    xcodebuild -quiet -jobs 2 -project AskXuan.xcodeproj -scheme "$target" \
        -configuration Release -sdk "$platform" -destination "$destination" \
        -derivedDataPath "$out" CODE_SIGNING_ALLOWED=NO 'OTHER_SWIFT_FLAGS=$(inherited) -j2' build
done
