#!/bin/sh
set -eu
cd "$(dirname "$0")"
: "${OKNA_DEVELOPER_ID:?Укажите имя сертификата Developer ID Application в OKNA_DEVELOPER_ID}"
: "${OKNA_NOTARY_PROFILE:?Укажите имя профиля Связки ключей в OKNA_NOTARY_PROFILE}"
case "$OKNA_DEVELOPER_ID" in
    'Developer ID Application: '*) ;;
    *) echo "Для релиза требуется сертификат Developer ID Application." >&2; exit 1 ;;
esac
version=$(/usr/bin/plutil -extract CFBundleShortVersionString raw Info.plist)
build=$(/usr/bin/plutil -extract CFBundleVersion raw Info.plist)
dest=${1:-"../Okna-$version-$build-arm64.zip"}
case "$dest" in
    *.zip) ;;
    *) echo "Укажите путь к архиву .zip." >&2; exit 1 ;;
esac
if [ -e "$dest" ] || [ -L "$dest" ]; then
    echo "Архив уже существует: $dest" >&2
    exit 1
fi
mkdir -p "$(dirname "$dest")"
stage=$(mktemp -d "$(dirname "$dest")/.okna-release.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM
# The ad hoc development bundle stays private to staging.
app="$stage/Okna.app"
./build.sh "$app"
/usr/bin/codesign --force --sign "$OKNA_DEVELOPER_ID" --options runtime --timestamp "$app"
requirement='anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists'
/usr/bin/codesign --verify --strict --test-requirement "=$requirement" "$app"
/usr/bin/ditto -c -k --keepParent "$app" "$stage/submission.zip"
xcrun notarytool submit "$stage/submission.zip" --keychain-profile "$OKNA_NOTARY_PROFILE" \
    --wait --output-format json > "$stage/result.json" || { cat "$stage/result.json" >&2; exit 1; }
if [ "$(/usr/bin/plutil -extract status raw "$stage/result.json")" != Accepted ]; then
    cat "$stage/result.json" >&2
    exit 1
fi
xcrun stapler staple "$app"
/usr/bin/ditto -c -k --keepParent "$app" "$stage/release.zip"
mkdir "$stage/unpacked"
/usr/bin/ditto -x -k "$stage/release.zip" "$stage/unpacked"
final="$stage/unpacked/Okna.app"
/usr/bin/codesign --verify --strict --test-requirement "=$requirement" "$final"
xcrun stapler validate "$final"
/usr/sbin/spctl --assess --type execute --verbose=2 "$final"
# link(2) publishes the completed archive without replacing an existing file.
/bin/link "$stage/release.zip" "$dest"
/usr/bin/shasum -a 256 "$dest"
