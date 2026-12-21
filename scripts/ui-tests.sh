#!/bin/bash
# Usage: ui-tests.sh <scheme> <destination> [xcodebuild settings and options]
# Runs the UI tests, then once more only the ones that failed: shared machines are sometimes too slow to answer.
set -uo pipefail
cd "$(dirname "$0")/.."
scheme=$1 destination=$2
shift 2
log=$(mktemp)
run() {
    xcodebuild "$1" -project KidGuard.xcodeproj -scheme "$scheme" -destination "$destination" "${@:2}" 2>&1 \
        | tee "$log" | grep -E "error:|warning: [^M]|^Test Case|\*\*"
    return "${PIPESTATUS[0]}"
}
run test "$@" && exit 0
again=()
while read -r name; do
    again+=("-only-testing:$name")
done < <(sed -nE "s/^Test Case '-\[([^.]+)\.([^ ]+) ([^]]+)\]' failed.*/\1\/\2\/\3/p" "$log" | sort -u)
# Nothing to repeat means that the build or the runner itself failed.
[ ${#again[@]} -gt 0 ] || { tail -40 "$log"; exit 1; }
echo "Repeating: ${again[*]}"
settings=()
for option in "$@"; do case $option in -only-testing:* | -skip-testing:*) ;; *) settings+=("$option") ;; esac; done
run test "${again[@]}" "${settings[@]}"
