#!/bin/sh
# Build and load into the simulator. Usage: ./run.sh [device]   (default fenix7)
# Simulator runs in the "ciq" Ubuntu 22.04 toolbox: Fedora 44 has no libwebkit2gtk-4.0.
set -e
DEV=${1:-fenix7}
SDK=$(cat ~/.Garmin/ConnectIQ/current-sdk.cfg)
cd "$(dirname "$0")"
"$SDK/bin/monkeyc" -d "$DEV" -f monkey.jungle -o "bin/MiestoPlauciai-$DEV.prg" -y ~/.Garmin/ConnectIQ/developer_key.der -w
pgrep -f bin/simulator >/dev/null || { toolbox run -c ciq "$SDK/bin/connectiq" >/dev/null 2>&1 & sleep 8; }
# stays attached printing the app console (System.println); Ctrl+C to detach
"$SDK/bin/monkeydo" "bin/MiestoPlauciai-$DEV.prg" "$DEV"
