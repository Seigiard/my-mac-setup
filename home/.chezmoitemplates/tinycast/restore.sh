# shellcheck shell=bash
set -euo pipefail

export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"
export GOBIN="$HOME/Library/Application Support/com.abueammar.tinycast/bin"
if [[ ! -x "$GOBIN/opgen" ]]; then
  mise exec go@1.25.5 -- go install go.1password.io/spg/cmd/opgen@v0.1.0
fi
/usr/bin/swift "${source_dir:?}/.chezmoitemplates/tinycast/Tinycast.swift"
