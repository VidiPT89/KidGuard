#!/usr/bin/env bash
# Runs the checks of the UI-free core. No Xcode project or simulator needed.
set -euo pipefail
cd "$(dirname "$0")/../KidGuardCore"
swift test "$@"
