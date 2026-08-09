#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift run -c debug TrackTypeCoreTests
printf '\nAll cross-platform TrackTypeCore tests passed.\n'
read -r -p "Press Return to close..."
