#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/Screenshots
device="$(xcrun simctl list devices available -j | python3 -c 'import sys,json; d=[x for a in json.load(sys.stdin)["devices"].values() for x in a if x.get("isAvailable") and x["name"].startswith("iPhone")]; print(next((x["udid"] for x in d if x["name"]=="iPhone 16"),d[0]["udid"]))')"
xcrun simctl boot "$device" 2>/dev/null || true
python3 - "$device" <<'PY'
import subprocess, sys
subprocess.run(['xcrun', 'simctl', 'bootstatus', sys.argv[1], '-b'], timeout=180, check=True)
PY
set +e
xcodebuild -project LUMIStudy.xcodeproj -scheme LUMIStudy -configuration Debug \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath .build/Simulator \
  -destination-timeout 120 -parallel-testing-enabled NO -test-timeouts-enabled YES \
  -default-test-execution-time-allowance 180 -maximum-test-execution-time-allowance 240 \
  -resultBundlePath .build/LUMI-UITests.xcresult CODE_SIGNING_ALLOWED=NO test > .build/simulator-tests.log 2>&1
test_status=$?
set -e
if [[ "$test_status" != 0 ]]; then
  tail -160 .build/simulator-tests.log
  xcrun simctl io "$device" screenshot .build/Screenshots/ui-test-failure.png || true
  xcrun xcresulttool export attachments --path .build/LUMI-UITests.xcresult --output-path .build/TestAttachments || true
  exit "$test_status"
fi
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
