#!/usr/bin/env bash
# tmux and Rex file picker over the files Claude wrote/edited this session, newest
# first. Preview with bat; on Enter, open per ~/.config/tmux/claude-openers.conf
# (terminal apps in a full-height left split, GUI apps detached). ctrl-o opens a
# terminal app in its own new Ghostty window instead, which closes on quit.
#
# Meant to be launched from a display-popup binding, given the ORIGIN pane id:
#   bind C-f display-popup -w 80% -h 80% -E \
#     "~/.config/tmux/claude-file-picker.sh '#{pane_id}'"
# (Inside the popup $TMUX_PANE is the popup's own pane, so the origin pane must
# be passed in.)
#
# In Rex, the claude_files action in ~/.config/rex/init.lua runs it in a floating
# pane as: claude-file-picker.sh --rex <origin block id>
# There, ctrl-o opens a new Rex tab, and GUI types go through `rex open`, so they
# open on the computer you're viewing the session from.
#
# Data is written by the claude-session-files plugin's record.sh hook.
#
# Typing or pasting a path also works: absolute, ~/..., or relative to the
# Claude pane's cwd (quotes/backticks and a trailing :line or :line-line are
# stripped). When it names an existing file, it's offered as the top row, with
# preview. With no recorded session the picker is just that path prompt.

set -uo pipefail

# The query path as an absolute existing file, or nothing.
resolve_query() {
  local q="$1" base="$2"
  q="${q#"${q%%[![:space:]]*}"}"; q="${q%"${q##*[![:space:]]}"}"
  case "$q" in \"*\"|\'*\'|\`*\`) q="${q:1:${#q}-2}" ;; esac
  q="$(printf '%s' "$q" | sed -E 's/:[0-9]+(-[0-9]+|:[0-9]+)?$//')"
  [ -n "$q" ] || return 0
  case "$q" in
    "~") q="$HOME" ;;
    "~/"*) q="$HOME/${q#"~/"}" ;;
    /*) ;;
    *) q="$base/$q" ;;
  esac
  [ -f "$q" ] && printf '%s' "$q"
}

# fzf reload hook: the typed path's row (if it resolves) above the session list.
# The row's display is the query itself, so it always matches the query.
if [ "${1:-}" = --list ]; then
  p="$(resolve_query "${4:-}" "$2")"
  if [ -n "$p" ]; then
    printf '%s\t%s\n' "$4" "$p"
    awk -F'\t' -v p="$p" '$2 != p' "$3"
  else
    cat "$3"
  fi
  exit 0
fi

# Resolve the origin pane (the one focused when the popup opened). A display-popup
# does NOT expand formats in its shell-command arg and runs with $TMUX_PANE unset,
# so a passed-in "#{pane_id}" arrives literal and cannot be trusted. The popup does
# not change the session's active pane, so tmux's active pane is the reliable source.
# Order: an explicit real pane id arg (manual/CLI use) -> active pane -> $TMUX_PANE.
mux=tmux
if [ "${1:-}" = --rex ]; then mux=rex; shift; fi
origin="${1:-}"
if [ "$mux" = tmux ]; then
case "$origin" in %[0-9]*) ;; *) origin="" ;; esac
[ -n "$origin" ] || origin="$(tmux display-message -p '#{pane_id}' 2>/dev/null || true)"
[ -n "$origin" ] || origin="${TMUX_PANE:-}"
fi
state="/tmp/claude-session-files-$(id -u)"
conf="${HOME}/.config/tmux/claude-openers.conf"

note() { printf '%s\n' "$1"; sleep 1.5; }

# Rex tracks the command that would resume the program in each pane, which for
# Claude holds its session id: {"program":"claude","cwd":...,"command":
# ["claude","--resume","<id>",...]}
rex_claude_record() {
  rex block call -b "$1" program_resume_records '{}' 2>/dev/null |
    jq -c 'first(.records[] | select(.program == "claude"))' 2>/dev/null
}

session_for_pane() {
  if [ "$mux" = rex ]; then
    rex_claude_record "$1" |
      jq -r '.command | .[(index("--resume") // empty) + 1] // empty' 2>/dev/null
    return
  fi
  local f="$state/panes/${1#%}"
  [ -f "$f" ] && cat "$f"
}

# All panes in the origin pane's window.
window_panes() {
  if [ "$mux" = rex ]; then
    rex api call session.list_blocks -s "$1" '{}' 2>/dev/null | jq -r --arg b "$1" '
      (.blocks[] | select(.block_id == $b) | .window_id) as $w
      | .blocks[] | select(.window_id == $w) | .block_id' 2>/dev/null
    return
  fi
  local win
  win="$(tmux display-message -p -t "$1" '#{window_id}' 2>/dev/null || true)"
  [ -n "$win" ] && tmux list-panes -t "$win" -F '#{pane_id}' 2>/dev/null
}

pane_cwd() {
  if [ "$mux" = rex ]; then
    local d
    d="$(rex_claude_record "$1" | jq -r '.cwd // empty' 2>/dev/null)"
    [ -n "$d" ] || d="$(rex block call -b "$1" process '{}' 2>/dev/null |
      jq -r '.foreground.cwd // .child.cwd // empty' 2>/dev/null)"
    printf '%s' "$d"
    return
  fi
  tmux display-message -p -t "$1" '#{pane_current_path}' 2>/dev/null || true
}

# Resolve the session for the origin pane. If the picker was triggered from a
# side pane (nvim/lazygit/yazi) rather than the Claude pane, fall back to the
# most-recently-active session among all panes in the origin's window.
sid="$(session_for_pane "$origin")"
sid_pane="$origin"
if [ -z "$sid" ] && [ -n "$origin" ]; then
  best="" best_mtime=0
  while IFS= read -r p; do
    s="$(session_for_pane "$p")"; [ -n "$s" ] || continue
    lg="$state/sessions/$s.log"; [ -f "$lg" ] || continue
    m="$(stat -f %m "$lg" 2>/dev/null || echo 0)"
    if [ "$m" -gt "$best_mtime" ]; then best_mtime="$m"; best="$s"; best_pane="$p"; fi
  done < <(window_panes "$origin")
  sid="$best" sid_pane="${best_pane:-}"
fi

# No session (or no files yet) still opens the picker, for typed/pasted paths.
log=""
[ -n "$sid" ] && log="$state/sessions/$sid.log"

# Display paths relative to the Claude pane's cwd (else ~-abbreviated). The
# same cwd anchors relative paths typed into the picker.
base="$(pane_cwd "${sid_pane:-$origin}")"
[ -n "$base" ] || base="/nonexistent"  # never match, never strip "/"
display_path() {
  case "$1" in
    "$base"/*) printf '%s' "${1#"$base"/}" ;;
    "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;;
    *)         printf '%s' "$1" ;;
  esac
}

# Newest first, de-duplicated, existing files only. Lines are
# "<display>\t<absolute path>"; fzf shows field 1, previews/opens field 2.
existing=""
if [ -n "$log" ] && [ -f "$log" ]; then
  while IFS= read -r f || [ -n "$f" ]; do
    [ -n "$f" ] && [ -e "$f" ] && existing="${existing}$(display_path "$f")"$'\t'"${f}"$'\n'
  done < <(tail -r "$log" | awk '!seen[$0]++')
fi
prompt='claude files > '
[ -n "$existing" ] || prompt='path > '

listfile="$(mktemp -t claude-file-picker)"
trap 'rm -f "$listfile"' EXIT
printf '%s' "$existing" > "$listfile"
rbase="$base"
[ "$rbase" = /nonexistent ] && rbase="$PWD"
reload="$(printf '%q --list %q %q' "$0" "$rbase" "$listfile") {q}"

window_name='new Ghostty window'
[ "$mux" = rex ] && window_name='new tab'

out="$(fzf < "$listfile" \
  --prompt="$prompt" \
  --header="enter: open   ctrl-o: $window_name   or paste any path" \
  --bind "change:reload-sync:$reload" \
  --expect=ctrl-o \
  --delimiter=$'\t' --with-nth=1 --keep-right \
  --preview 'bat --color=always --style=numbers --line-range=:500 {2} 2>/dev/null || cat {2}' \
  --preview-window='right,60%,border-left')" || exit 0
key="$(printf '%s\n' "$out" | sed -n 1p)"
sel="$(printf '%s\n' "$out" | sed -n 2p)"
sel="${sel#*$'\t'}"
[ -n "$sel" ] || exit 0

# Look up the opener by extension (exact match wins; "*" is the fallback).
ext="$(printf '%s' "${sel##*.}" | tr '[:upper:]' '[:lower:]')"
mode="" cmd="" dmode="" dcmd=""
if [ -f "$conf" ]; then
  while read -r cext cmode ccmd || [ -n "$cext" ]; do
    case "$cext" in ''|'#'*) continue ;; esac
    if [ "$cext" = '*' ]; then dmode="$cmode"; dcmd="$ccmd"; continue; fi
    if [ "$cext" = "$ext" ]; then mode="$cmode"; cmd="$ccmd"; fi
  done < "$conf"
fi
[ -n "$mode" ] || { mode="$dmode"; cmd="$dcmd"; }
[ -n "$mode" ] || { mode="split"; cmd="bat --paging=always"; }
# ctrl-o detaches terminal openers into their own window (GUI apps already are).
[ "$key" = ctrl-o ] && [ "$mode" != gui ] && mode=window

# New Ghostty window (via its AppleScript API) running "<cmd> <file>"; the
# ghostty-run-and-close.sh wrapper closes it when the command exits. Ghostty starts commands with a bare launchd PATH, so
# pass ours (and a few other vars the viewers care about) through.
open_window() {
  local env=() v
  for v in PATH XDG_CONFIG_HOME EDITOR LANG LC_ALL BAT_THEME; do
    [ -n "${!v:-}" ] && env+=("$v=${!v}")
  done
  osascript - "$1" "$2" "${env[@]}" >/dev/null <<'OSA'
on run argv
  set envs to {}
  repeat with i from 3 to count of argv
    set end of envs to item i of argv
  end repeat
  tell application "Ghostty"
    set cfg to new surface configuration
    set command of cfg to item 1 of argv
    set initial working directory of cfg to item 2 of argv
    set environment variables of cfg to envs
    activate
    new window with configuration cfg
  end tell
end run
OSA
}

if [ "$mux" = rex ]; then
  # $cmd is left unquoted to split into words; Rex runs it without parsing it.
  # --shell bash: for the PATH; see LOGIN_SHELL in rex/init.lua.
  dir="$(dirname "$sel")"
  case "$mode" in
    # rex open returns before the download starts, and the download goes through
    # the pane it names. This popup is about to close, so name the origin pane.
    gui)    err="$(REX_BLOCK="$origin" rex -v open "$sel" 2>&1)" ;;
    window) err="$(rex window new "$(basename "$sel")" -s "$origin" --cwd "$dir" --shell bash -- $cmd "$sel" 2>&1)" ;;
    *)      err="$(rex split -b "$origin" --split=left --ratio 40 --cwd "$dir" --shell bash -- $cmd "$sel" 2>&1)" ;;
  esac || {
    printf "Couldn't open the file:\n%s\n\nPress any key to close." "$err"
    read -rsn1
  }
  exit 0
fi

case "$mode" in
  gui)
    # Non-terminal app; launch detached, no split.
    nohup $cmd "$sel" >/dev/null 2>&1 &
    ;;
  window)
    open_window "$HOME/.config/tmux/ghostty-run-and-close.sh $cmd $(printf '%q' "$sel")" \
      "$(dirname "$sel")" \
      || note "Couldn't open a Ghostty window (Automation permission?)."
    ;;
  *)
    # Split beside the origin pane, matching toggle-side-pane.sh: the workmux
    # sidebar stays at the window edge, side from @side_pane_side.
    qsel="$(printf '%q' "$sel")"
    target="$origin"
    case "$(tmux display -p -t "$origin" '#{pane_start_command}' 2>/dev/null)" in
      *_sidebar-run*)
        target=$(tmux list-panes -t "$origin" -F '#{pane_width} #{pane_id} #{pane_start_command}' |
          grep -v '_sidebar-run' | sort -rn | awk 'NR == 1 { print $2 }')
        ;;
    esac
    before=-b
    [ "$(tmux show -gqv @side_pane_side)" = right ] && before=
    newp="$(tmux split-window -h $before -l 40% -c "$(dirname "$sel")" -t "$target" \
              -P -F '#{pane_id}' "$cmd $qsel" 2>/dev/null)" || exit 0
    [ -n "$newp" ] && tmux select-pane -t "$newp" 2>/dev/null
    ;;
esac
exit 0
