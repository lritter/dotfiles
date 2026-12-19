#!/usr/bin/env bash
# Toggle a side-pane running a tool beside the main pane, from a tmux binding.
# The split is of the main pane, not the whole window, so a workmux sidebar
# stays anchored at the window edge. Side: the global tmux option
# @side_pane_side (left | right; default left).
#
# Usage: toggle-side-pane.sh <marker> <mode> <pane> <path> <cmd...>
#   marker  unique tag stored on the pane as @side_marker
#   mode    kill  -> re-press force-closes the pane
#           focus -> re-press just focuses the pane (safe for editors)
#   pane    the pane the key was pressed in ('#{pane_id}' in the binding)
#   path    working dir for a newly created pane
#   cmd...  command to run in the pane
#
# Detection uses a pane user option (@side_marker) rather than the pane title,
# because the running tool can overwrite the title via terminal escapes.
set -euo pipefail

marker="$1"
mode="$2"
pane="$3"
path="$4"
shift 4

existing=$(tmux list-panes -t "$pane" -F '#{pane_id}|#{@side_marker}' |
  awk -F'|' -v m="$marker" '$2 == m { print $1; exit }')

if [ -n "$existing" ]; then
  if [ "$mode" = "focus" ]; then
    tmux select-pane -t "$existing"
  else
    tmux kill-pane -t "$existing"
  fi
  exit 0
fi

# Split the pane the key was pressed in, unless that's the workmux sidebar:
# then the widest other pane.
target="$pane"
case "$(tmux display -p -t "$pane" '#{pane_start_command}')" in
  *_sidebar-run*)
    target=$(tmux list-panes -t "$pane" -F '#{pane_width} #{pane_id} #{pane_start_command}' |
      grep -v '_sidebar-run' | sort -rn | awk 'NR == 1 { print $2 }')
    ;;
esac

before=-b
if [ "$(tmux show -gqv @side_pane_side)" = right ]; then
  before=
fi

new=$(tmux split-window -h $before -t "$target" -l 40% -c "$path" -P -F '#{pane_id}' "$@")
tmux set -p -t "$new" @side_marker "$marker"
