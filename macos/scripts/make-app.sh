#!/bin/sh
# Builds a universal (Apple Silicon + Intel) College Pomodoro.app into ./dist and ad-hoc signs it.
set -e
cd "$(dirname "$0")/.."
VERSION=${VERSION:-}; [ -n "$VERSION" ] || VERSION=$(grep '^version' ../windows/Cargo.toml | head -1 | cut -d'"' -f2)
./scripts/gen-shared.sh >/dev/null
swift build -c release --arch arm64 --arch x86_64 --product CollegePomodoro
BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/CollegePomodoro
APP="dist/College Pomodoro.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/College Pomodoro"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>College Pomodoro</string>
  <key>CFBundleDisplayName</key><string>College Pomodoro</string>
  <key>CFBundleIdentifier</key><string>dev.manuelr.college-pomodoro</string>
  <key>CFBundleExecutable</key><string>College Pomodoro</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.education</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocalNetworkUsageDescription</key><string>College Pomodoro finds and syncs with your paired Windows PC or Mac on this Wi‑Fi network.</string>
  <key>NSBonjourServices</key><array><string>_cpomo._tcp</string></array>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "Built $APP ($VERSION)"
