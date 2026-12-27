#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d -t master-workflow)
trap 'rm -rf "$work"' EXIT
# Compile the screen models on macOS without the iOS-only view declarations.
awk '/^struct CalendarView:/ {exit} {print}' MasterApp/Features/Calendar/CalendarView.swift > "$work/Schedule.swift"
awk '/^struct MasterStatusPicker/ {exit} {print}' MasterApp/Features/Profile/ReviewsView.swift > "$work/Reviews.swift"
awk '/^struct BlessingTasksView:/ {exit} {print}' MasterApp/Features/Blessing/BlessingTasksView.swift > "$work/Tasks.swift"
python3 -c 'import json, runpy; print(json.dumps(runpy.run_path("Tests/native-chat-fixture.py")["data"]))' > "$work/data.json"
xcrun swiftc -j 2 -swift-version 5 -module-cache-path "$work/modules" \
  "$work/"*.swift MasterApp/Core/Network/{Endpoint,APIResponse}.swift \
  MasterApp/Models/{Review,BlessingTask,Message,MasterProfile}.swift \
  MasterApp/Utils/DateFormatter.swift Tests/MasterWorkflowRegression.swift -o "$work/regression"
"$work/regression" "$work/data.json"
