#!/bin/sh
set -eu
project=$(cd "$(dirname "$0")/.." && pwd)
root="${PJDV_TEST_BUILD_ROOT:-/Volumes/Switch-iOS-Dev/Build}"
mkdir -p "$root"
work=$(mktemp -d "$root/MacUpdater.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
# iOS must have no updater framework, plug-in or SDK fetch. Other build environment
# variables are intentionally unset in this invocation.
env -i EFFECTIVE_PLATFORM_NAME=-iphoneos /bin/sh "$project/Sources/MacLifecycle/build.sh"
app="$work/Check.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS"
env EFFECTIVE_PLATFORM_NAME=-maccatalyst TARGET_TEMP_DIR="$work/tmp" TARGET_BUILD_DIR="$work" \
    PLUGINS_FOLDER_PATH=Check.app/Contents/PlugIns FRAMEWORKS_FOLDER_PATH=Check.app/Contents/Frameworks \
    UNLOCALIZED_RESOURCES_FOLDER_PATH=Check.app/Contents/Resources SRCROOT="$project" \
    CODE_SIGNING_ALLOWED=YES EXPANDED_CODE_SIGN_IDENTITY=- /bin/sh "$project/Sources/MacLifecycle/build.sh"
cp "$project/Info.plist" "$contents/Info.plist"
plist=/usr/libexec/PlistBuddy
"$plist" -c 'Set CFBundleIdentifier com.local.pjdv.mac-updater-fixture' "$contents/Info.plist"
"$plist" -c 'Set CFBundleExecutable Check' "$contents/Info.plist"
"$plist" -c 'Set SUEnableAutomaticChecks false' "$contents/Info.plist"
xcrun --sdk macosx clang -Werror -Wno-nonnull -fobjc-arc -arch arm64 -mmacosx-version-min=11.0 \
    -F "$contents/Frameworks" -framework Foundation -framework AppKit \
    "$project/Tests/ReleaseUpdates/mac-bridge.m" -o "$contents/MacOS/Check"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
"$contents/MacOS/Check"
