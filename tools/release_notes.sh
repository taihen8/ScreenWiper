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
**Установка:** скачай `ScreenWiper.dmg`, открой и перетащи ScreenWiper в «Программы». Сборка не нотаризована Apple, поэтому при первом запуске: правый клик → «Открыть» → «Открыть».

Все изменения: [CHANGELOG.md](https://github.com/taihen8/ScreenWiper/blob/main/CHANGELOG.md)
TXT
