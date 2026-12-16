#!/bin/sh
# Usage: scripts/make-dmg.sh "<path>/College Pomodoro.app" <out.dmg>
# Wraps the app in a compressed disk image with an Applications shortcut, so installing
# is "open, drag the app onto Applications". The volume shows the app's icon.
set -e
APP="$1"; OUT="$2"
[ -d "$APP" ] && [ -n "$OUT" ] || { echo "usage: $0 <College Pomodoro.app> <out.dmg>"; exit 2; }
TMP=$(mktemp -d)
trap 'hdiutil detach "$TMP/mnt" -quiet 2>/dev/null || true; rm -rf "$TMP"' EXIT
mkdir "$TMP/stage" "$TMP/mnt"
ditto "$APP" "$TMP/stage/College Pomodoro.app"
ln -s /Applications "$TMP/stage/Applications"
cp "$APP/Contents/Resources/AppIcon.icns" "$TMP/stage/.VolumeIcon.icns"
hdiutil create -quiet -volname "College Pomodoro" -srcfolder "$TMP/stage" -fs HFS+ -format UDRW -ov "$TMP/rw.dmg"
# Mark the volume as having a custom icon (needs the Xcode command line tools; skipped if missing).
hdiutil attach -quiet -readwrite -noverify -noautoopen -nobrowse -mountpoint "$TMP/mnt" "$TMP/rw.dmg"
if command -v SetFile >/dev/null 2>&1; then SetFile -a C "$TMP/mnt"; fi
hdiutil detach -quiet "$TMP/mnt"
rm -f "$OUT"
hdiutil convert -quiet "$TMP/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$OUT"
echo "Built $OUT"
