#!/bin/bash
# Use a dedicated, already booted simulator. The debug app replaces the same bundle on this device.
set -euo pipefail
cd "$(dirname "$0")"
udid="${1:?Provide a booted simulator UUID}"
output="${2:?Provide an output directory}"
derived="${3:-$output/DerivedData}"
mkdir -p "$output"
curl -fsS http://127.0.0.1:18766/c/ | grep -q 'demo-session' || {
  echo 'Start fixture-server.mjs --signed-in first.' >&2
  exit 2
}
for name in AskXuanCustomer AskXuanMaster AskXuanAdmin AskXuanTemple; do
    if [[ "${4:-}" != "--skip-build" ]]; then
        xcodebuild -quiet -project AskXuan.xcodeproj -scheme "$name" \
        -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
        -derivedDataPath "$derived" OTHER_SWIFT_FLAGS=-DPORTAL_CHECK ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build
    fi
    app="$derived/Build/Products/Debug-iphonesimulator/$name.app"
    bundle=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")
    xcrun simctl install "$udid" "$app"
    docs="$(xcrun simctl get_app_container "$udid" "$bundle" data)/Documents"
    started="$output/$name.start"
    touch "$started"
    SIMCTL_CHILD_ASKXUAN_IOS_TEST_ORIGIN=http://127.0.0.1:18766 xcrun simctl launch --terminate-running-process \
      "$udid" "$bundle" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
    for _ in {1..75}; do
        if [[ "$docs/checks.txt" -nt "$started" ]]; then break; fi
        sleep 1
    done
    if [[ ! "$docs/checks.txt" -nt "$started" ]]; then
        echo "$name did not return a fresh result" >&2
        exit 1
    fi
    cp "$docs/checks.txt" "$output/$name.txt"
    for screen in home detail tools failure; do
        if [[ "$docs/$screen.png" -nt "$started" ]]; then
            cp "$docs/$screen.png" "$output/$name-$screen.png"
        fi
    done
    echo "$name"
    cat "$output/$name.txt"
    echo
    xcrun simctl terminate "$udid" "$bundle"
done
for check in "$output"/AskXuan*.txt; do grep -qx PASS "$check"; done
