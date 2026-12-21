#!/bin/bash
#
# Kept for compatibility: downloads @mliebelt/pgn-viewer from npm.
# Same as ./prepare-pgnviewer.sh --npm [<version>]
#
# Usage:
#   ./update-pgnviewer.sh          # latest version
#   ./update-pgnviewer.sh 1.5.1    # specific version
#
exec "$(cd "$(dirname "$0")" && pwd)/prepare-pgnviewer.sh" --npm "$@"
