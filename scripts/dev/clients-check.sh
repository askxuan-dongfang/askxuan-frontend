#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FAILED=0

check_url() {
  local name="$1"
  local url="$2"
  local fallback_url="${url/127.0.0.1/localhost}"
  if curl -fsS "$url" >/dev/null 2>&1 || curl -fsS "$fallback_url" >/dev/null 2>&1; then
    echo "OK: $name $url"
  else
    echo "FAIL: $name $url" >&2
    FAILED=1
  fi
}

check_path() {
  local name="$1"
  local path="$2"
  if [ -e "$path" ]; then
    echo "OK: $name $path"
  else
    echo "FAIL: $name $path" >&2
    FAILED=1
  fi
}

check_url "寺院管理台" "http://127.0.0.1:5173/login"
check_url "旧商城地址兼容" "http://127.0.0.1:5175/shop/login"
check_url "统一管理台" "http://127.0.0.1:5175/login"
check_path "问玄东方" "$ROOT_DIR/apps/ios-customer/DongFangApp.xcworkspace"
check_path "问玄大师" "$ROOT_DIR/apps/ios-master/MasterApp.xcworkspace"
check_path "双后台 iOS" "$ROOT_DIR/apps/ios/AskXuan.xcodeproj"
check_path "双后台 Mac" "$ROOT_DIR/apps/macos-admin/AskXuanAdmin.xcodeproj"

if [ "$FAILED" -eq 0 ]; then
  echo "OK: 两个管理应用、旧商城兼容地址及 Apple 应用工程检查通过"
else
  exit 1
fi
