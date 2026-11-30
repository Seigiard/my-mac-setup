#!/bin/bash
# Expose the local Paseo daemon to this Mac's tailnet, so the Paseo app on
# another device connects directly (Settings -> Add host -> Direct connection,
# the Tailscale IP, port 6767, SSL off).
#
# Paseo's own Tailscale recipe sets daemon.listen to the Tailscale IP, but
# listen takes one address, and the desktop app reaches its daemon only on
# 127.0.0.1:6767. The daemon keeps the loopback default; Tailscale forwards the
# tailnet port to it. The serve entry lives in tailscaled's state, so this
# runs on every apply and changes nothing once the entry exists. Tailscale
# that is missing or logged out is skipped: the next apply retries.
#
# The daemon has no password, and through serve every tailnet peer reaches it
# as 127.0.0.1. That is safe only while the tailnet holds the owner's devices
# alone; add a password or a Tailscale ACL on tcp:6767 before anyone else joins.
#
# Roll back on a machine: tailscale serve --tcp=6767 off

set -euo pipefail

port=6767
target="127.0.0.1:${port}"

# A disposable home (CI, test containers) must not change the runner's
# tailscaled state, and a freshly installed Tailscale.app there answers no CLI
# call: the job hangs until its timeout.
if [ "${MMS_DISPOSABLE_HOME:-}" = "1" ]; then
  echo "paseo: skipping the tailnet port in disposable home"
  exit 0
fi

app_bin=/Applications/Tailscale.app/Contents/MacOS/Tailscale
ts=$(command -v tailscale || true)
if [ -z "$ts" ] && [ -x "$app_bin" ]; then
  # The app binary doubles as the CLI, but while the app is not running it
  # starts the GUI and never returns. Call it only when the app already runs.
  if ! pgrep -x Tailscale >/dev/null 2>&1; then
    echo "paseo: Tailscale is not running; tailnet port ${port} not exposed"
    exit 0
  fi
  ts=$app_bin
fi
if [ -z "$ts" ]; then
  echo "paseo: Tailscale is not installed; tailnet port ${port} not exposed"
  exit 0
fi

if ! "$ts" status >/dev/null 2>&1; then
  echo "paseo: Tailscale is not running or logged out; tailnet port ${port} not exposed"
  exit 0
fi

if "$ts" serve status --json 2>/dev/null |
  jq -e --arg port "$port" --arg target "$target" \
    '.TCP[$port].TCPForward == $target' >/dev/null 2>&1; then
  exit 0
fi

echo "paseo: exposing ${target} to the tailnet on port ${port}"
"$ts" serve --bg --tcp "$port" "tcp://${target}"
