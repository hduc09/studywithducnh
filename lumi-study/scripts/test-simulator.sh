#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/Screenshots
device="$(xcrun simctl list devices available -j | python3 -c 'import sys,json; d=[x for a in json.load(sys.stdin)["devices"].values() for x in a if x.get("isAvailable") and x["name"].startswith("iPhone")]; print(next((x["udid"] for x in d if x["name"]=="iPhone 16"),d[0]["udid"]))')"
xcrun simctl boot "$device" 2>/dev/null || true
xcrun simctl bootstatus "$device" -b
xcodebuild -project LUMIStudy.xcodeproj -scheme LUMIStudy -configuration Debug \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath .build/Simulator \
  -resultBundlePath .build/LUMI-UITests.xcresult CODE_SIGNING_ALLOWED=NO test > .build/simulator-tests.log 2>&1 || { tail -160 .build/simulator-tests.log; exit 1; }
xcrun simctl status_bar "$device" override --time '9:41' --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState charged --batteryLevel 100
xcrun simctl ui "$device" appearance dark
for tab in 0 1 2 3 4; do
  xcrun simctl terminate "$device" com.hduc09.lumistudy 2>/dev/null || true
  xcrun simctl launch "$device" com.hduc09.lumistudy --demo --tab "$tab"
  sleep 2
  xcrun simctl io "$device" screenshot ".build/Screenshots/0$tab-dark.png"
done
xcrun simctl ui "$device" appearance light
xcrun simctl terminate "$device" com.hduc09.lumistudy 2>/dev/null || true
xcrun simctl launch "$device" com.hduc09.lumistudy --demo --tab 0
sleep 2
xcrun simctl io "$device" screenshot .build/Screenshots/05-light.png
xcrun simctl ui "$device" content_size accessibility-extra-extra-extra-large
xcrun simctl terminate "$device" com.hduc09.lumistudy 2>/dev/null || true
xcrun simctl launch "$device" com.hduc09.lumistudy --demo --tab 0
sleep 2
xcrun simctl io "$device" screenshot .build/Screenshots/06-dynamic-type.png
xcrun simctl ui "$device" content_size large
echo 'SIMULATOR UI TESTS AND REAL SCREENSHOTS COMPLETED (demo data is labeled).'
