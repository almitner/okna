#!/bin/sh
set -eu
cd "$(dirname "$0")"
dest=${1:-../Okna.app}
case "$dest" in
    *.app) ;;
    *) echo "Укажите путь к пакету .app." >&2; exit 1 ;;
esac
if [ -L "$dest" ]; then
    echo "Назначение должно быть обычным пакетом приложения." >&2
    exit 1
fi
mode=create
if [ -e "$dest" ]; then
    mode=replace
    expected=$(/usr/bin/plutil -extract CFBundleIdentifier raw Info.plist)
    existing=$(/usr/bin/plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist" 2>/dev/null) || existing=''
    if [ "$existing" != "$expected" ]; then
        echo "Путь уже занят другим файлом или пакетом: $dest" >&2
        exit 1
    fi
fi
mkdir -p "$(dirname "$dest")"
stage=$(mktemp -d "$(dirname "$dest")/.okna-build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
appdir="$stage/Okna.app"
mkdir -p "$appdir/Contents/MacOS"
mkdir -p "$appdir/Contents/Resources"
mkdir "$stage/icons"
xcrun actool Resources/Okna.icon --compile "$stage/icons" --platform macosx \
    --target-device mac --minimum-deployment-target 13.0 --app-icon Okna \
    --output-partial-info-plist "$stage/icon-info.plist"
cp "$stage/icons/Assets.car" "$appdir/Contents/Resources/Assets.car"
cp Resources/Okna.icns "$appdir/Contents/Resources/Okna.icns"
cp -R Resources/en.lproj Resources/ru.lproj "$appdir/Contents/Resources/"
cp Info.plist "$appdir/Contents/Info.plist"
xcrun swiftc -swift-version 5 -O -whole-module-optimization -target arm64-apple-macos13.0 \
  -module-cache-path "$stage/module-cache" Localization.swift Layout.swift HotKeys.swift WindowController.swift main.swift \
  -o "$appdir/Contents/MacOS/Okna"
/usr/bin/codesign --force --sign - --options runtime "$appdir"
/usr/bin/codesign --verify --strict "$appdir"
# Publish a complete, verified directory in one filesystem operation.
xcrun swift -module-cache-path "$stage/module-cache" InstallBundle.swift "$mode" "$appdir" "$dest"
/usr/bin/codesign --verify --strict "$dest"
