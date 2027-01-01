#!/bin/bash
set -euo pipefail

mac="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(cd "$mac/.." && pwd)"
dist="$mac/dist"
work="$mac/.build/package"
app="$dist/Access Lens.app"
plist="$mac/Packaging/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
minimum="$(plutil -extract LSMinimumSystemVersion raw "$plist")"
archs="${ACCESS_LENS_ARCHS:-arm64 x86_64}"
identity="${ACCESS_LENS_SIGN_IDENTITY:--}"
profile="${ACCESS_LENS_NOTARY_PROFILE:-}"

cd "$mac"
binaries=()
for arch in $archs; do
  triple="$arch-apple-macosx$minimum"
  swift build -c release --product AccessLens --triple "$triple"
  binaries+=("$(swift build -c release --triple "$triple" --show-bin-path)/AccessLens")
done

rm -rf "$app" "$work"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work"
lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/AccessLens"
# The debug entries hold the full path of every source file, and with it the account name of whoever built the app.
strip -S -x "$app/Contents/MacOS/AccessLens"
cp "$plist" "$app/Contents/Info.plist"
cp "$mac/Resources/sample-map.json" "$app/Contents/Resources/"
# From a checkout, only files Git tracks are shipped, so a note or a scan result left in the folder stays out of the app.
if git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git -C "$repo" ls-files -z access-lens | rsync -a --from0 --files-from=- "$repo/" "$app/Contents/Resources/"
else
  rsync -a --exclude __pycache__ --exclude .DS_Store "$repo/access-lens/" "$app/Contents/Resources/access-lens/"
fi
swift "$mac/scripts/make-icon.swift" "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"

if [ "$identity" = "-" ]; then
  codesign --force --sign - "$app"
else
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
fi
codesign --verify --deep --strict "$app"

image="$dist/Access-Lens-$version.dmg"
mkdir -p "$work/image"
cp -R "$app" "$work/image/"
ln -s /Applications "$work/image/Applications"
hdiutil create -volname "Access Lens" -srcfolder "$work/image" -ov -format UDZO -quiet "$image"

if [ "$identity" != "-" ]; then
  codesign --force --timestamp --sign "$identity" "$image"
  if [ -n "$profile" ]; then
    xcrun notarytool submit "$image" --keychain-profile "$profile" --wait
    xcrun stapler staple "$image"
  fi
fi

rm -rf "$work"
echo "Built $app"
echo "Built $image"
