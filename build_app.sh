#!/bin/bash
# Собирает ScreenWiper.app. Нужны Xcode или Command Line Tools: xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"

# Версия приложения: VERSION=1.1.0 ./build_app.sh
VERSION="${VERSION:-1.0.0}"

swift build -c release

APP="build/ScreenWiper.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/ScreenWiper "$APP/Contents/MacOS/ScreenWiper"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>ScreenWiper</string>
  <key>CFBundleDisplayName</key><string>ScreenWiper</string>
  <key>CFBundleIdentifier</key><string>io.github.taihen8.screenwiper</string>
  <key>CFBundleExecutable</key><string>ScreenWiper</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDesktopFolderUsageDescription</key><string>Поиск скриншотов, установщиков и старых выгрузок на Рабочем столе.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>Поиск скриншотов в Документах.</string>
  <key>NSAppleEventsUsageDescription</key><string>ScreenWiper спрашивает у Finder, где лежат иконки на рабочем столе, и просит пароль администратора, чтобы перекладывать или удалять приложения.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>Поиск установщиков и старых выгрузок в Загрузках.</string>
</dict>
</plist>
EOF

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"

codesign --force --deep -s - "$APP"
echo "Готово: $(pwd)/$APP"
echo "Перенеси в /Applications и дай «Полный доступ к диску» в Системных настройках → Конфиденциальность."
