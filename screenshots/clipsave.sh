#!/bin/bash
# Keyboard-shortcut entry point: copy an image, press the shortcut, then Cmd+V
# into Claude on homeslice.
#
#   1. save the clipboard image to ~/Screenshots/clip-*.png (clipsave)
#   2. sync it to homeslice now, so the path exists there before you paste
#   3. replace the clipboard with the file's path
#
# Same path on both machines (/Users/lritter/Screenshots/...), so the pasted
# path works in a remote Claude session and in a local one.

set -u
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
HERE="$(cd "$(dirname "$0")" && pwd)"

if ! file=$("$HOME/.local/bin/clipsave"); then
  afplay /System/Library/Sounds/Basso.aiff &
  exit 1
fi

if "$HERE/sync.sh" >/dev/null 2>&1; then
  printf '%s' "$file" | pbcopy
  afplay /System/Library/Sounds/Tink.aiff &
else
  # Saved locally but not on the mini; still hand back the path.
  printf '%s' "$file" | pbcopy
  afplay /System/Library/Sounds/Funk.aiff &
  exit 3
fi
