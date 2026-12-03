#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then echo "Build on a Mac with Xcode Command Line Tools installed."; exit 1; fi
if ! xcrun --find swiftc >/dev/null 2>&1; then echo "Install Apple Command Line Tools: xcode-select --install"; exit 1; fi
mkdir -p build
xcrun swiftc -swift-version 5 Sources/Core.swift Tests/CoreTests.swift -o build/CoreTests
build/CoreTests
if [[ "${1:-}" == --test ]]; then exit 0; fi
app="build/Leaving for Deadlines.app"
mkdir -p "$app/Contents/MacOS"
export MACOSX_DEPLOYMENT_TARGET=14.0
xcrun swiftc -swift-version 5 -O Sources/Core.swift Sources/App.swift Sources/Calendar.swift -o "$app/Contents/MacOS/LeavingForDeadlines" -framework SwiftUI -framework AppKit -framework MapKit -framework EventKit -framework UserNotifications -framework ServiceManagement
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
ditto -c -k --sequesterRsrc --keepParent "$app" build/Leaving-for-Deadlines.zip
echo "Built $app. Drag it to Applications, then open it."
