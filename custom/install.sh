#!/bin/bash
# Retired timer installer. Fail so legacy commands chained with && cannot restart the service.
cat >&2 <<'MESSAGE'
The delayed screen timer installer has been retired.
To install the paired Linux updater once, use the following commands:
curl -fsSL https://raw.githubusercontent.com/plasticimg/PocketRisu/main/custom/paired.sh -o ~/pocketrisu-paired.sh &&
bash ~/pocketrisu-paired.sh
MESSAGE
exit 1
