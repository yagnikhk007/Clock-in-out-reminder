#!/bin/zsh
# Builds ClockGuard, copies it to ~/Applications and starts it (it adds itself as a login item).
set -e
cd "$(dirname "$0")"
DEST="$HOME/Applications/ClockGuard.app"

./build.sh
pkill -x ClockGuard 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST" && ditto build/ClockGuard.app "$DEST"
open "$DEST"
echo "✅ ClockGuard installed at $DEST and running (look for the clock icon in the menu bar)."
