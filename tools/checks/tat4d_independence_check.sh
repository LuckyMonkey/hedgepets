#!/bin/sh
# Reject direct references to game scripts and principal game-specific classes.
set -eu
if rg -n 'scripts/|\b(HedgePetNode|GardenGame|GardenProps|HabitatPlace|TreeFactory)\b' addons/tat4d; then
    echo 'FAIL tat4d independence: game reference found'
    exit 1
else
    status=$?
    if [ "$status" -ne 1 ]; then
        echo "FAIL tat4d independence: rg exited $status"
        exit "$status"
    fi
fi
echo 'PASS tat4d independence (checked scripts/ and selected game classes)'
