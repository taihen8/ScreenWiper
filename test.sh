#!/bin/bash
# Запускает тесты защиты от лишнего удаления.
# С одними Command Line Tools `swift test` не находит Testing.framework, поэтому подсказываем путь.
set -euo pipefail
cd "$(dirname "$0")"
CLT=/Library/Developer/CommandLineTools/Library/Developer
if [ -d "$CLT/Frameworks/Testing.framework" ] && ! xcode-select -p | grep -q Xcode.app; then
  F="$CLT/Frameworks"; L="$CLT/usr/lib"
  swift test -Xswiftc -F -Xswiftc "$F" -Xlinker -F -Xlinker "$F" \
    -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L" "$@"
else
  swift test "$@"
fi
