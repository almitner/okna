#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
xcrun swiftc -warnings-as-errors -swift-version 5 -module-cache-path "$scratch/cache" \
    Source/Localization.swift Source/Layout.swift Tests/main.swift -o "$scratch/layout"
"$scratch/layout"
xcrun swiftc -warnings-as-errors -swift-version 5 -module-cache-path "$scratch/cache" \
    Source/Localization.swift Source/Layout.swift Source/HotKeys.swift Tests/HotKeys/main.swift -o "$scratch/hotkeys"
"$scratch/hotkeys"
xcrun swiftc -warnings-as-errors -swift-version 5 -module-cache-path "$scratch/cache" \
    Source/Localization.swift Source/Layout.swift Source/WindowController.swift Tests/MenuTarget/main.swift -o "$scratch/menu-target"
"$scratch/menu-target"
sh Tests/packaging.sh
