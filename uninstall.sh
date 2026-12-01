#!/bin/zsh
# Removes ClockGuard. Also remove it from System Settings → General → Login Items if it's still listed.
osascript -e 'tell application "ClockGuard" to quit' 2>/dev/null
pkill -x ClockGuard 2>/dev/null
rm -rf "$HOME/Applications/ClockGuard.app"
defaults delete dev.local.clockguard 2>/dev/null
echo "ClockGuard removed."
