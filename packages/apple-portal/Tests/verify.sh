#!/bin/bash
# Start fixture-server.mjs in a separate terminal after building the four web directories.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$1"
mkdir -p "$out"
node Tests/routes.mjs > "$out/routes.json"

run_suite() {
    local suite="$1"
    shift
    xcrun swiftc -module-cache-path "$out/cache" "$@" "Tests/$suite.swift" -o "$out/$suite"
    case "$suite" in
        PortalRouteCheck) "$out/$suite" "$out/routes.json" ;;
        PersonalRoutesCheck) "$out/$suite" "$out/routes.json" "$out/personal.json" ;;
        ManagementRoutesCheck) "$out/$suite" "$out/routes.json" "$out/management.json" ;;
        *) "$out/$suite" ;;
    esac
}
run_suite PortalRouteCheck Core/PortalRoute.swift
run_suite PersonalBridgeTests Personal/PersonalBridge.swift
run_suite PersonalNotificationTests Personal/PortalNotifications.swift
run_suite ManagementBridgeCheck Management/ManagementBridge.swift
run_suite PersonalRoutesCheck Core/PortalRoute.swift Personal/PersonalBridge.swift
run_suite ManagementRoutesCheck Core/PortalRoute.swift Management/ManagementBridge.swift
