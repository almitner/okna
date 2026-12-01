#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
testdir=$(mktemp -d)
trap 'rm -rf "$testdir"' EXIT
trap 'exit 1' HUP INT TERM
app="$testdir/Okna.app"
./Source/build.sh "$app"
/usr/bin/codesign --verify --strict "$app"
identifier=$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")
/usr/bin/codesign --verify --strict --test-requirement "=identifier \"$identifier\"" "$app"
if /usr/bin/codesign --verify --strict --test-requirement '=anchor apple generic' "$app"; then exit 1; fi
mkdir -p "$app/Contents/Resources"
touch "$app/Contents/Resources/old.txt"
./Source/build.sh "$app"
/usr/bin/codesign --verify --strict "$app"
test ! -e "$app/Contents/Resources/old.txt"
/usr/bin/ditto -c -k --keepParent "$app" "$testdir/roundtrip.zip"
mkdir "$testdir/unpacked"
/usr/bin/ditto -x -k "$testdir/roundtrip.zip" "$testdir/unpacked"
/usr/bin/codesign --verify --strict "$testdir/unpacked/Okna.app"
/usr/bin/cmp "$app/Contents/MacOS/Okna" "$testdir/unpacked/Okna.app/Contents/MacOS/Okna"
mkdir "$testdir/Other.app"
touch "$testdir/Other.app/keep"
if ./Source/build.sh "$testdir/Other.app"; then exit 1; fi
test -f "$testdir/Other.app/keep"
ln -s "$app" "$testdir/Link.app"
if ./Source/build.sh "$testdir/Link.app"; then exit 1; fi
test -L "$testdir/Link.app"
/usr/bin/codesign --verify --strict "$app"
archive="$testdir/public.zip"
if (unset OKNA_DEVELOPER_ID OKNA_NOTARY_PROFILE; ./Source/release.sh "$archive"); then exit 1; fi
if OKNA_DEVELOPER_ID=- OKNA_NOTARY_PROFILE=unused ./Source/release.sh "$archive"; then exit 1; fi
test ! -e "$archive"
echo "Проверки упаковки и отказа без релизной подписи прошли."
