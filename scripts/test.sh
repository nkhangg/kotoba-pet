#!/usr/bin/env bash
# Runs swift test. With Command Line Tools only, Testing.framework is not on the
# default search path, so pass it explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
if xcode-select -p | grep -q CommandLineTools; then
  F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
  L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
  exec swift test -Xswiftc -F"$F" -Xlinker -F"$F" \
    -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L" "$@"
else
  exec swift test "$@"
fi
