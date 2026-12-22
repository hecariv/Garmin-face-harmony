#!/bin/sh
# Build the fr970 .prg. Usage: ./build.sh [extra monkeyc args, e.g. -r]
# SDK and key default to the local install; override with SDK= / KEY=.
set -e
SDK="${SDK:-$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")bin}"
KEY="${KEY:?set KEY to your developer key path}"
"$SDK/monkeyc" -d fr970 -f monkey.jungle -o bin/firstproyecto.prg -y "$KEY" -w "$@"
