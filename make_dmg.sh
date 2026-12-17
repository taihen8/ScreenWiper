#!/bin/bash
# Собирает build/ScreenWiper.dmg: окно с приложением и ярлыком «Программы» — перетащи одно на другое.
# Если приложение ещё не собрано — сначала запускает build_app.sh.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/ScreenWiper.app"
VOL="ScreenWiper"
[ -d "$APP" ] || ./build_app.sh
VER=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")

STAGE=$(mktemp -d)
RW="$(mktemp -d)/rw.dmg"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

# Если том с таким именем уже смонтирован — отмонтируем, иначе Finder настроит не тот.
[ -d "/Volumes/$VOL" ] && hdiutil detach "/Volumes/$VOL" -force -quiet || true

hdiutil create -volname "$VOL" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" -quiet
DEV=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk '/\/Volumes\// {print $1; exit}')

# Раскладка окна: приложение слева, «Программы» справа. Если Finder не разрешил — DMG всё равно рабочий.
osascript <<EOF || echo "Finder не настроил окно — DMG будет без раскладки иконок."
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 760, 480}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set position of item "ScreenWiper.app" of container window to {150, 170}
    set position of item "Applications" of container window to {410, 170}
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF
sync
hdiutil detach "$DEV" -quiet || hdiutil detach "$DEV" -force -quiet

OUT="build/ScreenWiper.dmg"
rm -f "$OUT"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT" -quiet
rm -rf "$STAGE" "$(dirname "$RW")"
echo "Готово: $(pwd)/$OUT (версия $VER)"
