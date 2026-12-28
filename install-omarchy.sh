#!/bin/bash

# Installs the collector and the bar widget on Omarchy, for the current user.
# Run it again to update. It downloads what it needs, unless it is run from a copy of the
# repository.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/install-omarchy.sh)

set -euo pipefail

ID=bruno.ai-session-limit-viewer
SOURCE=https://github.com/brunoalonso/AiSessionLimitViewer/archive/refs/heads/main.tar.gz
DATA="$HOME/.ai-session-limit-viewer"
PLUGIN="$HOME/.config/omarchy/plugins/$ID"

fail() {
  echo "Error: $*" >&2
  exit 1
}

# "true", "false", or nothing while the shell does not know the widget
enabled() {
  omarchy plugin list --json 2>/dev/null | jq -r --arg id "$ID" '.[] | select(.id == $id) | .enabled' 2>/dev/null || true
}

# In a function, so that nothing runs before the whole script has arrived
main() {
  (( EUID != 0 )) || fail "run this as your own user, without sudo."
  command -v omarchy-plugin-enable >/dev/null || fail "this needs Omarchy 4 or later."
  command -v python3 >/dev/null || fail "Python is missing. Install it with: sudo pacman -S python"

  REPO=$(dirname "${BASH_SOURCE[0]:-.}")
  if [[ ! -f $REPO/omarchy/manifest.json ]]; then
    REPO=$(mktemp -d)
    trap 'rm -rf "$REPO"' EXIT
    echo "Downloading AI Session Limit Viewer..."
    curl -fsSL "$SOURCE" | tar -xz -C "$REPO" --strip-components=1 || fail "the download failed."
  fi
  omarchy plugin validate "$REPO/omarchy" || fail "Omarchy does not accept the widget. Nothing was installed."

  mkdir -p "$DATA"
  cp "$REPO/collector/collector.py" "$DATA/"
  echo "Copied the collector to $DATA"

  connected=true
  python3 "$DATA/collector.py" --connect python3 || {
    (( $? == 3 )) || exit 1
    connected=false
  }

  mkdir -p "$PLUGIN"
  cp "$REPO"/omarchy/* "$PLUGIN/"
  echo "Copied the widget to $PLUGIN"
  omarchy-shell shell rescanPlugins >/dev/null || true
  for _ in {1..20}; do
    state=$(enabled)
    [[ -z $state ]] || break
    sleep 0.5
  done
  case "$state" in
    true) echo "Updated $ID" ;;
    false) omarchy plugin enable "$ID" ;;
    *) fail "the Omarchy shell did not find the widget. Run this in a terminal on the Omarchy desktop." ;;
  esac

  echo
  if $connected; then
    echo "Done. Send a message in Claude Code in a terminal, and the widget fills in after the reply."
  else
    echo "Done, but the widget stays empty until the collector is the status line of Claude Code."
  fi
}

main
