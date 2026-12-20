#!/bin/bash
# Forced command for the laptop's screenshots_sync key in ~/.ssh/authorized_keys
# on homeslice. Allows only an rsync *into* ~/Screenshots; anything else is refused.
#
# What sync.sh's rsync sends (openrsync), 2026-12:
#   rsync --server -g -l -o -p -D -r -t --dirs . Screenshots/
# Only short flags and --dirs are allowed, so long options such as --log-file=
# (which could write outside the folder) are refused.

set -f # no globbing when the command is re-split below
LOG="$HOME/Library/Logs/screenshots-receive.log"
cmd="${SSH_ORIGINAL_COMMAND:-}"

if [[ "$cmd" =~ ^rsync\ --server(\ -[A-Za-z]+|\ --dirs)*\ \.\ Screenshots/$ ]]; then
  echo "$(date '+%F %T') ok $cmd" >>"$LOG"
  mkdir -p "$HOME/Screenshots"
  # Retention: the mini keeps only recent images (matches sync.sh's window).
  find "$HOME/Screenshots" -maxdepth 1 \( -type f -o -type l \) -mtime +7 -delete
  cd "$HOME" || exit 1
  # shellcheck disable=SC2086
  exec $cmd
fi

echo "$(date '+%F %T') REFUSED $cmd" >>"$LOG"
echo "screenshots receive: refused" >&2
exit 1
