#!/bin/sh
# Reject direct references to game scripts and principal game-specific classes.
# A text scan only; tat4d_standalone_check.sh is the proof (it runs the addon with no game there at all).
set -eu
if grep -rnE 'scripts/|\b(HedgePetNode|GardenGame|GardenProps|HabitatPlace|TreeFactory)\b' addons/tat4d; then
    echo 'FAIL tat4d independence: game reference found'
    exit 1
else
    status=$?
    if [ "$status" -ne 1 ]; then
        echo "FAIL tat4d independence: grep exited $status"
        exit "$status"
    fi
fi
echo 'PASS tat4d independence (checked scripts/ and selected game classes)'
