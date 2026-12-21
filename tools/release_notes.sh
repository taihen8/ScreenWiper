#!/bin/bash
# Печатает текст для описания релиза на GitHub: раздел версии из CHANGELOG.md + блок установки.
# Пример: tools/release_notes.sh 1.2.0 | pbcopy
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?Укажи версию, например: tools/release_notes.sh 1.2.0}"
BODY=$(awk -v v="$VERSION" '
  $0 ~ "^## \\[" v "\\]" { on = 1; next }
  on && /^## \[/ { exit }
  on && /^\[[^]]+\]: / { exit }
  on { print }
' CHANGELOG.md | sed -e '/./,$!d')
if [ -z "$BODY" ]; then
  echo "В CHANGELOG.md нет раздела [$VERSION]" >&2
  exit 1
fi
printf '%s\n\n' "$BODY"
cat <<'TXT'
**Установка:** скачай `ScreenWiper.dmg`, открой и перетащи ScreenWiper в «Программы».

**Первый запуск.** ScreenWiper пока не подписан платным сертификатом Apple, поэтому macOS покажет предупреждение. Это нормально, разрешить запуск нужно один раз:
1. Открой ScreenWiper. В окне с предупреждением нажми **«Готово»**.
2. Открой **Системные настройки → Конфиденциальность и безопасность**.
3. Пролистай вниз до строки про ScreenWiper и нажми **«Всё равно открыть»**.
4. Введи пароль от Mac (или используй Touch ID) и подтверди запуск.

<details>
<summary>First launch (English)</summary>

ScreenWiper isn't signed with a paid Apple certificate yet, so macOS shows a warning the first time. That's expected, and you only need to allow it once:
1. Open ScreenWiper. In the warning window, click **Done**.
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the line about ScreenWiper and click **Open Anyway**.
4. Enter your Mac password (or use Touch ID) and confirm.
</details>

Все изменения: [CHANGELOG.md](https://github.com/taihen8/ScreenWiper/blob/main/CHANGELOG.md)
TXT
