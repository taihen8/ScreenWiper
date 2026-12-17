#!/bin/bash
# Двойной клик в Finder — собирает ScreenWiper.app и пишет лог в build.log
cd "$(dirname "$0")"
{
  echo "=== $(date) ==="
  echo "xcode-select: $(xcode-select -p 2>&1)"
  swift --version 2>&1
  bash ./build_app.sh
  echo "EXIT CODE: $?"
} 2>&1 | tee build.log
if [ -d build/ScreenWiper.app ]; then open build/ScreenWiper.app; fi
