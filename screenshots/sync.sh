#!/bin/bash
# Copy recent images in ~/Screenshots to homeslice:~/Screenshots and keep
# latest.png pointing at the newest. Run by a LaunchAgent whenever the folder
# changes, and directly by clipsave.sh.
#
# Retention (SCREENSHOTS_KEEP_DAYS, default 7):
#   - only files modified in that window are sent; the mini deletes older ones
#     itself (receive.sh), so old images don't sit on the mini
#   - on the laptop, clipsave's clip-*.png older than that are deleted;
#     regular screenshots are left alone
#
# Uses its own key (~/.ssh/screenshots_sync), not the 1Password agent, so it
# never pops an approval dialog. On the mini that key may only run
# screenshots/receive.sh, which allows nothing but an rsync into ~/Screenshots.

set -u
DIR="$HOME/Screenshots"
REMOTE="${SCREENSHOTS_REMOTE:-homeslice}"
KEY="$HOME/.ssh/screenshots_sync"
KEEP_DAYS="${SCREENSHOTS_KEEP_DAYS:-7}"
IMAGES='\.(png|jpe?g|gif|heic|webp|tiff?)$'

cd "$DIR" || exit 0

find . -maxdepth 1 -type f -name 'clip-*.png' -mtime "+$KEEP_DAYS" -delete

# Only relink when the newest file changed: rewriting the link changes the
# folder, which would fire this agent again forever.
newest=$(ls -t | grep -vx 'latest.png' | grep -iE "$IMAGES" | head -1)
if [ -n "$newest" ] && [ "$(readlink latest.png 2>/dev/null)" != "$newest" ]; then
  ln -sfn "$newest" latest.png
elif [ -z "$newest" ] && [ -L latest.png ]; then
  rm -f latest.png
fi

recent=()
while IFS= read -r f; do recent+=("$f"); done < <(
  find . -maxdepth 1 -type f -mtime "-$KEEP_DAYS" ! -name '.*' | grep -iE "$IMAGES"
)
[ ${#recent[@]} -eq 0 ] && exit 0
[ -L latest.png ] && recent+=(./latest.png)

exec rsync -a \
  -e "ssh -i $KEY -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -o ConnectTimeout=5" \
  -- "${recent[@]}" "$REMOTE:Screenshots/"
