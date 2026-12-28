#!/bin/bash

# Removes the bar widget and the collector from Omarchy, for the current user.
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/brunoalonso/AiSessionLimitViewer/main/uninstall-omarchy.sh)

set -euo pipefail

ID=brunoalonso.ai-limits-viewer
DATA="$HOME/.ai-session-limit-viewer"
PLUGIN="$HOME/.config/omarchy/plugins/$ID"

# In a function, so that nothing runs before the whole script has arrived
main() {
  if [[ -f $DATA/collector.py ]]; then
    python3 "$DATA/collector.py" --disconnect || {
      echo "Nothing was removed." >&2
      exit 1
    }
    rm "$DATA/collector.py"
  fi

  if [[ -d $PLUGIN ]]; then
    omarchy plugin disable "$ID" || true
    rm -rf "$PLUGIN"
    omarchy-shell shell rescanPlugins >/dev/null || true
    echo "Deleted $PLUGIN"
  fi

  if [[ -d $DATA ]]; then
    answer=""
    read -r -p "Delete your saved readings too? [y/N] " answer || echo
    if [[ $answer == [yY] || $answer == [yY][eE][sS] ]]; then
      rm -rf "$DATA"
      echo "Deleted $DATA"
    else
      echo "Kept your readings in $DATA"
    fi
  fi
  echo "Done."
}

main
