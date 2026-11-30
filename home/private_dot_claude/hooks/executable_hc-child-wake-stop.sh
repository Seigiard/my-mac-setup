#!/usr/bin/env bash

set -uo pipefail

[ -n "${HC_TERMINAL_ID:-}" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
command -v hc >/dev/null 2>&1 || exit 0

terminal=$(hc get --json "$HC_TERMINAL_ID" 2>/dev/null) || exit 0
foreground_pid=$(printf '%s' "$terminal" | jq -er '.foreground.pid | select(type == "number")' 2>/dev/null) || exit 0
[ "$foreground_pid" = "$PPID" ] || exit 0

input=$(cat) || exit 0
printf '%s' "$input" | jq -e '
  type == "object"
  and (.background_tasks | type == "array")
  and (.session_crons | type == "array")
' >/dev/null 2>&1 || exit 0

listing=$(hc ls --json 2>/dev/null) || exit 0
printf '%s' "$listing" | jq -e 'type == "object" and (.terminals | type == "array")' >/dev/null 2>&1 || exit 0

wake_armed=$(printf '%s' "$input" | jq -r '
  (.session_crons | length) > 0
  or any(.background_tasks[]; .status == "running" and .type != "subagent")
' 2>/dev/null) || exit 0
[ "$wake_armed" = false ] || exit 0

children=$(printf '%s' "$listing" | jq -r --arg parent "$HC_TERMINAL_ID" '
  .terminals[]
  | select(.state == "live" and .parent == $parent and .status == "working")
  | .address
  | select(type == "string" and length > 0)
' 2>/dev/null) || exit 0
[ -n "$children" ] || exit 0

while IFS= read -r address; do
  [ -n "$address" ] || continue
  printf 'A child terminal is still working: %s. Arm a background wake with: hc wait --json --timeout 600 %s\n' \
    "$address" "$address" >&2
done <<< "$children"

exit 2
