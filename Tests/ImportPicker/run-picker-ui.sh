#!/bin/bash
# Supply a production simulator build with the isolated QA bundle ID.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "Usage: $0 BOOTED_SIMULATOR_UDID ISOLATED_SIMULATOR_APP EXTERNAL_TEST_OUTPUT" >&2
    exit 2
fi
device=$1
app=$2
root="$(cd "$(dirname "$0")/../.." && pwd)"
bundle=com.local.pjdv.pickerqa
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" = "$bundle"
mkdir -p "$3"
qa="$(mktemp -d "$3/PickerUI.XXXXXX")"
python3 "$root/Tests/ImportVariants/build_fixtures.py" "$qa/Fixtures"
xcrun simctl install "$device" "$app"
container="$(xcrun simctl get_app_container "$device" "$bundle" data)"
folder="$container/Documents/Picker QA"
mkdir -p "$folder"
cp "$qa/Fixtures/fixture.keys" "$folder/QA-Fixture.keys"
cp "$qa/Fixtures/base-only.xci" "$folder/QA-Base.xci"
xcodebuild -project "$root/Tests/ImportPicker/PickerQA.xcodeproj" -scheme PickerQA \
    -destination "platform=iOS Simulator,id=$device" -parallel-testing-enabled NO \
    -derivedDataPath "$qa/DerivedData" -resultBundlePath "$qa/Picker.xcresult" test
cmp "$qa/Fixtures/base-only.xci" "$folder/QA-Base.xci"
cmp "$qa/Fixtures/fixture.keys" "$folder/QA-Fixture.keys"
python3 - "$container/Documents/GameResources" <<'PY'
import json, sys
from pathlib import Path
resources = Path(sys.argv[1])
content = json.loads((resources / "game-content.json").read_text())
assert content["application_id"] == "0100F3100DA46000"
assert content["languages"] == ["ja"] and content["dlc_indexes"] == []
assert (resources / "romfs/complete.json").is_file()
print("Both source files match the fixtures; title, language, DLC count and completion marker passed.")
PY
