#!/usr/bin/env bash
# wayland-state.sh — one JSON view of Hyprland's monitors, workspaces and clients.
#
# Every display question otherwise costs 2-5 `hyprctl` calls, each needing the
# `env -u LD_LIBRARY_PATH` prefix (a GLIBCXX error otherwise reads like
# "Hyprland is down") and an inline JSON parse. This returns the three views
# together, because the answer usually requires crossing them — e.g. a client
# that is `mapped: true` on a workspace no monitor displays.
#
# Usage: tools/wayland-state.sh [--pretty] [--summary]
#
# Must run inside the Hyprland session (HYPRLAND_INSTANCE_SIGNATURE set); a
# bare agent shell outside it exits 2 with a clear message.
set -euo pipefail

PRETTY=0
SUMMARY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --pretty) PRETTY=1; shift ;;
    --summary) SUMMARY=1; shift ;;
    -h|--help) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "wayland-state: unknown arg: $1" >&2; exit 2 ;;
  esac
done

command -v hyprctl >/dev/null 2>&1 || { echo "wayland-state: hyprctl not on PATH" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || { echo "wayland-state: jq not on PATH" >&2; exit 2; }

# The trap: agent shells leak gcc libs into LD_LIBRARY_PATH, and hyprctl then
# dies with a GLIBCXX error that looks like the compositor is down.
hctl() { env -u LD_LIBRARY_PATH hyprctl "$@"; }

if ! hctl version >/dev/null 2>&1; then
  echo "wayland-state: Hyprland is not reachable (HYPRLAND_INSTANCE_SIGNATURE unset or compositor down)" >&2
  echo "  run this from inside the Hyprland session, not a bare agent shell" >&2
  exit 2
fi

monitors=$(hctl monitors -j)
workspaces=$(hctl workspaces -j)
clients=$(hctl clients -j)

if [[ "$SUMMARY" == 1 ]]; then
  jq -n --argjson m "$monitors" --argjson w "$workspaces" --argjson c "$clients" '
    {
      monitors: [$m[] | {name, x, y, width, height, scale, focused, activeWorkspace: .activeWorkspace.id}],
      workspaces: [$w[] | {id, name, monitor, windows}],
      clients: [$c[] | {class, title, workspace: .workspace.id, monitor, mapped, hidden, at, size}]
    }'
else
  if [[ "$PRETTY" == 1 ]]; then
    jq -n --indent 2 --argjson m "$monitors" --argjson w "$workspaces" --argjson c "$clients" \
      '{monitors: $m, workspaces: $w, clients: $c}'
  else
    jq -cn --argjson m "$monitors" --argjson w "$workspaces" --argjson c "$clients" \
      '{monitors: $m, workspaces: $w, clients: $c}'
  fi
fi
