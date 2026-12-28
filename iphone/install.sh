#!/bin/bash
# Builds toban and puts it on the iPhone or iPad that is connected.
#   iphone/install.sh
# Needs Xcode with your Apple account (Xcode → Settings → Accounts). With a free
# account the app runs for 7 days, then this has to be done again.
set -euo pipefail
cd "$(dirname "$0")"
out=../build/iphone
mkdir -p "$out"

xcrun devicectl list devices --json-output "$out/devices.json" >/dev/null
device=$(/usr/bin/python3 - "$out/devices.json" <<'PY'
import json, sys
devices = [
    (device['connectionProperties'].get('transportType') != 'wired', device['hardwareProperties']['udid'])
    for device in json.load(open(sys.argv[1]))['result']['devices']
    if device['hardwareProperties'].get('platform') in ('iOS', 'iPadOS')
    and device['hardwareProperties'].get('reality') == 'physical'
    and device['connectionProperties'].get('transportType')
]
# By cable if there is one, that is faster.
if devices:
    print(min(devices)[1])
PY
)
if [[ -z $device ]]; then
  echo "No iPhone found. Connect it by cable, unlock it and trust this Mac." >&2
  exit 1
fi

echo "Building ..."
xcodebuild -project toban.xcodeproj -scheme toban -configuration Release \
  -destination "id=$device" -derivedDataPath "$out" \
  -allowProvisioningUpdates -quiet build
echo "Installing ..."
xcrun devicectl device install app --device "$device" \
  "$out/Build/Products/Release-iphoneos/toban.app" >/dev/null
xcrun devicectl device process launch --device "$device" com.jeremydix.toban \
  >/dev/null || echo "Installed. Unlock the iPhone and open toban."
