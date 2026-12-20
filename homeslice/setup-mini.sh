#!/bin/bash
# Run on homeslice. Installs a LaunchAgent that starts the tmux "main" session
# at login (auto-login runs this after every reboot). Safe to re-run.
#
# Why at login rather than on first SSH: a tmux server started here lives in
# the desktop session, whose login keychain auto-login has already unlocked, so
# Claude Code in tmux can read keychain items (MCP OAuth tokens) after a reboot
# without anyone typing a password. A server started from SSH sees the keychain
# locked until `security unlock-keychain` is run inside it.

set -euo pipefail
LABEL=io.lritter.tmux-main
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
TMUX_BIN="$(command -v tmux || echo /usr/local/bin/tmux)"

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <!-- login shell, so the server (and every keybinding it runs) gets the
         full PATH from bash_env, not launchd's bare one -->
    <string>/usr/local/bin/bash</string><string>-lc</string>
    <string>$TMUX_BIN has-session -t main 2&gt;/dev/null || $TMUX_BIN new-session -d -s main -c "\$HOME"</string>
  </array>
  <key>RunAtLoad</key><true/>
  <!-- tmux daemonizes; don't let launchd kill the server when this job exits -->
  <key>AbandonProcessGroup</key><true/>
  <key>EnvironmentVariables</key>
  <dict>
    <key>LANG</key><string>en_US.UTF-8</string>
  </dict>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/$LABEL.log</string>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/$LABEL.log</string>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "installed $LABEL"
