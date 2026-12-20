#!/bin/bash
# Laptop setup for screenshots → homeslice. Safe to re-run.
#
#   - macOS screenshots save to ~/Screenshots
#   - clipwatch (LaunchAgent): clipboard images → ~/Screenshots/clip-*.png
#   - screenshots-sync (LaunchAgent): ~/Screenshots → homeslice:~/Screenshots
#   - ~/.ssh/screenshots_sync: key the sync uses; prints the authorized_keys
#     line to install on homeslice (restricted to screenshots/receive.sh)

set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
DIR="$HOME/Screenshots"
BIN="$HOME/.local/bin"
AGENTS="$HOME/Library/LaunchAgents"
KEY="$HOME/.ssh/screenshots_sync"
UID_NUM="$(id -u)"

mkdir -p "$DIR" "$BIN" "$AGENTS" "$HOME/Library/Logs"

# 1. Screenshot location
if [ "$(defaults read com.apple.screencapture location 2>/dev/null || true)" != "$DIR" ]; then
  defaults write com.apple.screencapture location "$DIR"
  killall SystemUIServer 2>/dev/null || true
fi

# 2. clipwatch binary
swiftc -O -o "$BIN/clipwatch" "$HERE/clipwatch.swift"

# 3. Sync key
if [ ! -f "$KEY" ]; then
  ssh-keygen -q -t ed25519 -N "" -C "screenshots-sync@$(hostname -s)" -f "$KEY"
fi

# 4. LaunchAgents
write_agent() { # label, then the plist body inside <dict>
  local label="$1" body="$2" plist="$AGENTS/$1.plist"
  cat >"$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
$body
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/$label.log</string>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/$label.log</string>
</dict>
</plist>
EOF
  launchctl bootout "gui/$UID_NUM/$label" 2>/dev/null || true
  launchctl bootstrap "gui/$UID_NUM" "$plist"
}

write_agent io.lritter.clipwatch "  <key>ProgramArguments</key><array><string>$BIN/clipwatch</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Background</string>"

write_agent io.lritter.screenshots-sync "  <key>ProgramArguments</key><array><string>$HERE/sync.sh</string></array>
  <key>WatchPaths</key><array><string>$DIR</string></array>
  <key>RunAtLoad</key><true/>
  <key>ThrottleInterval</key><integer>2</integer>"

echo "Installed. On homeslice, append this line to ~/.ssh/authorized_keys:"
echo "restrict,command=\"/Users/$USER/src/dotfiles/screenshots/receive.sh\" $(cat "$KEY.pub")"
