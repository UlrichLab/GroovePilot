#!/bin/bash
# Installs or updates the Ableton side. Restart Live afterwards.
set -euo pipefail
cd "$(dirname "$0")"
DEST="$HOME/Music/Ableton/User Library/Remote Scripts/GroovePilot"
mkdir -p "$DEST"
cp ableton/GroovePilot/*.py "$DEST/"
echo "Installed: $DEST"
