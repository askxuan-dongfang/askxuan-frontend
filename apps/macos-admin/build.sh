#!/usr/bin/env bash
set -euo pipefail

app_root="$(cd "$(dirname "$0")" && pwd)"
output_dir="${1:?Usage: build.sh /absolute/output-directory}"
mkdir -p "$output_dir"
output_dir="$(cd "$output_dir" && pwd)"
if [[ -n "${ASKXUAN_DERIVED_DATA:-}" ]]; then
  derived="$ASKXUAN_DERIVED_DATA"
else
  derived="$(mktemp -d "${TMPDIR:-/tmp}/askxuan-mac.XXXXXXXX")"
  trap 'rm -rf "$derived"' EXIT
fi

build_workspace() {
  local scheme="$1" name="$2" icon="$3"
  local app_bundle="$output_dir/$name.app" archive="$output_dir/$scheme-macOS-universal.zip"
  if [[ -e "$app_bundle" || -e "$archive" ]]; then
    printf '输出目录中已存在 %s，请选择空目录。\n' "$name" >&2
    return 1
  fi
  xcodebuild -quiet -jobs 2 -project "$app_root/AskXuanAdmin.xcodeproj" -scheme "$scheme" \
    -configuration Release -derivedDataPath "$derived" -destination 'generic/platform=macOS' \
    ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO 'OTHER_SWIFT_FLAGS=$(inherited) -j2' build
  ditto "$derived/Build/Products/Release/$name.app" "$app_bundle"
  codesign --force --sign - --options runtime --entitlements "$app_root/AskXuanAdmin/AskXuanAdmin.entitlements" "$app_bundle"
  codesign --verify --deep --strict "$app_bundle"
  lipo -verify_arch arm64 "$app_bundle/Contents/MacOS/$name"
  lipo -verify_arch x86_64 "$app_bundle/Contents/MacOS/$name"
  test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconName' "$app_bundle/Contents/Info.plist")" = "$icon"
  ditto -c -k --sequesterRsrc --keepParent "$app_bundle" "$archive"
  printf '已生成 %s\n' "$archive"
}

build_workspace AskXuanAdmin 问玄管理台 AppIcon
build_workspace AskXuanTemple 问玄寺院 TempleIcon
