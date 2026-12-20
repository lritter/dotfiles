#!/bin/bash
# Copy ~/Screenshots to homeslice:~/Screenshots and keep latest.png pointing
# at the newest image. Run by a LaunchAgent whenever the folder changes.
#
# Uses its own key (~/.ssh/screenshots_sync), not the 1Password agent, so it
# never pops an approval dialog. On the mini that key may only run
# screenshots/receive.sh, which allows nothing but an rsync into ~/Screenshots.

set -u
DIR="$HOME/Screenshots"
REMOTE="${SCREENSHOTS_REMOTE:-homeslice}"
KEY="$HOME/.ssh/screenshots_sync"

cd "$DIR" || exit 0

# Only relink when the newest file changed: rewriting the link changes the
# folder, which would fire this agent again forever.
newest=$(ls -t | grep -vx 'latest.png' | grep -iE '\.(png|jpe?g|gif|heic|webp|tiff?)$' | head -1)
if [ -n "$newest" ] && [ "$(readlink latest.png 2>/dev/null)" != "$newest" ]; then
  ln -sfn "$newest" latest.png
elif [ -z "$newest" ] && [ -L latest.png ]; then
  rm -f latest.png
fi

exec rsync -a --exclude '.*' \
  -e "ssh -i $KEY -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -o ConnectTimeout=5" \
  ./ "$REMOTE:Screenshots/"
