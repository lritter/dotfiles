#!/bin/bash
# Forced command for the laptop's screenshots_sync key in ~/.ssh/authorized_keys
# on homeslice. Allows only an rsync *into* ~/Screenshots; anything else is refused.

set -f # no globbing when the command is re-split below
case "${SSH_ORIGINAL_COMMAND:-}" in
  "rsync --server "*" . Screenshots/")
    mkdir -p "$HOME/Screenshots"
    cd "$HOME" || exit 1
    # shellcheck disable=SC2086
    exec $SSH_ORIGINAL_COMMAND
    ;;
  *)
    echo "screenshots receive: refused: ${SSH_ORIGINAL_COMMAND:-<none>}" >&2
    exit 1
    ;;
esac
