#!/bin/bash
# Sync Claude Code auto-memory between machines through a private git repo.
#
#   memory-sync.sh pull   fetch + rebase other machines' memory (SessionStart hook)
#   memory-sync.sh push   commit this machine's memory changes, rebase, push (Stop hook)
#   memory-sync.sh now    pull then push, in the foreground, with output
#
# The repo's working tree is ~/.claude/projects itself; its .gitignore tracks
# only */memory/** so session transcripts never leave the machine. MEMORY.md
# uses the union merge driver (.gitattributes), and duplicate index lines that
# union can leave are dropped after each sync.
#
# Hook use: pull/push re-exec themselves in the background and return at once,
# so a slow network or a conflict never holds up a Claude session. Problems
# are logged to $LOG; a rebase conflict is aborted and logged with the
# command to resolve it by hand.

set -u

REPO="${CLAUDE_MEMORY_REPO:-$HOME/.claude/projects}"
LOG="${XDG_CACHE_HOME:-$HOME/.cache}/claude-memory-sync.log"
LOCK="$REPO/.git/memory-sync.lock"
MODE="${1:-now}"

[ -d "$REPO/.git" ] || exit 0
mkdir -p "$(dirname "$LOG")"

# Hooks: detach and return immediately.
if [ "$MODE" != now ] && [ -z "${MEMORY_SYNC_FG:-}" ]; then
  # Drain hook JSON on stdin so Claude Code isn't left writing to a closed pipe.
  [ -t 0 ] || cat >/dev/null
  MEMORY_SYNC_FG=1 nohup "$0" "$MODE" >>"$LOG" 2>&1 </dev/null &
  exit 0
fi

cd "$REPO" || exit 0
g() { git -c core.hooksPath=/dev/null "$@"; }
log() { echo "$(date '+%F %T') [$MODE] $*"; }

# One sync at a time; clear a lock left by a run that died.
if ! mkdir "$LOCK" 2>/dev/null; then
  if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +5 2>/dev/null)" ]; then
    rmdir "$LOCK" 2>/dev/null && mkdir "$LOCK" 2>/dev/null || exit 0
  else
    exit 0
  fi
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT

dedupe_indexes() {
  local f changed=1
  while IFS= read -r f; do
    f="./$f" # project dirs start with '-'; keep tools from reading them as options
    [ -f "$f" ] || continue
    # Keep blank lines; drop repeated non-blank lines, first occurrence wins.
    awk 'NF == 0 || !seen[$0]++' "$f" >"$f.tmp" && if ! cmp -s "$f" "$f.tmp"; then
      mv "$f.tmp" "$f"
      changed=0
    else
      rm -f "$f.tmp"
    fi
  done < <(g ls-files '*/memory/MEMORY.md')
  return $changed
}

commit_local() {
  g add -A
  g diff --cached --quiet && return 1
  g commit -q -m "memory: $(hostname -s) $(date '+%F %T')"
}

rebase_on_remote() {
  g fetch -q origin || { log "fetch failed"; return 1; }
  if ! g rebase -q origin/main >/dev/null 2>&1; then
    g rebase --abort >/dev/null 2>&1
    log "rebase conflict; aborted. Resolve by hand: cd $REPO && git rebase origin/main"
    return 1
  fi
  if dedupe_indexes; then
    g add -A && g commit -q -m "memory: dedupe index ($(hostname -s))"
  fi
}

case "$MODE" in
  pull)
    commit_local # keep local edits safe across the rebase; pushed on next Stop
    rebase_on_remote
    ;;
  push)
    commit_local || [ -n "$(g log origin/main..HEAD --oneline 2>/dev/null)" ] || exit 0
    rebase_on_remote && { g push -q origin HEAD:main || log "push failed"; }
    ;;
  now)
    commit_local
    rebase_on_remote && g push -q origin HEAD:main
    g status -sb | head -1
    tail -3 "$LOG" 2>/dev/null
    ;;
  *)
    echo "usage: memory-sync.sh [pull|push|now]" >&2
    exit 2
    ;;
esac
