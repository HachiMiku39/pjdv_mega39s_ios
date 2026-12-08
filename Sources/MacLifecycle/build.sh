#!/bin/sh
set -eu
[ "${EFFECTIVE_PLATFORM_NAME:-}" = '-maccatalyst' ] || exit 0
version=2.9.6
digest=52bf9e88cdd972fc0c81501377a880e90d47031bd8ca5462488f843e2609e192
name="Sparkle-$version.tar.xz"
cache="$TARGET_TEMP_DIR/PJDVUpdates"
mkdir -p "$cache"
work=$(mktemp -d "$cache/build.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
archive="${PJDV_SPARKLE_ARCHIVE:-$SRCROOT/PrivateTrials/UpdateDistribution/$name}"
if [ ! -f "$archive" ]; then
  if [ -n "${PJDV_SPARKLE_ARCHIVE:-}" ]; then
    echo "Missing configured Sparkle SDK archive: $archive" >&2
    exit 1
  fi
  archive="$cache/$name"
  if [ ! -f "$archive" ]; then
    /usr/bin/curl --fail --location --proto '=https' --proto-redir '=https' --retry 2 \
      "https://github.com/sparkle-project/Sparkle/releases/download/$version/$name" -o "$work/$name"
    mv "$work/$name" "$archive"
  fi
fi
actual=$(/usr/bin/shasum -a 256 "$archive" | cut -c 1-64)
if [ "$actual" != "$digest" ]; then
  echo "Invalid SHA-256 for the Sparkle $version SDK: $archive" >&2
  exit 1
fi
if [ "$(/usr/libexec/PlistBuddy -c 'Print SUPublicEDKey' "$SRCROOT/Info.plist")" != "$(cat "$SRCROOT/Tools/release/sparkle-public-key.txt")" ]; then
  echo "Mac update signing public key differs from the release key." >&2
  exit 1
fi
/usr/bin/tar -xpf "$archive" -C "$work" ./Sparkle.framework ./LICENSE
framework="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH/Sparkle.framework"
mkdir -p "$(dirname "$framework")" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
/usr/bin/ditto "$work/Sparkle.framework" "$framework"
cp "$work/LICENSE" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Sparkle-LICENSE.txt"
identity="${EXPANDED_CODE_SIGN_IDENTITY:-}"
if [ "${CODE_SIGNING_ALLOWED:-NO}" = YES ] && [ -n "$identity" ] && [ "$identity" != '-' ]; then
  contents="$framework/Versions/B"
  for code in "$contents"/XPCServices/*.xpc "$contents/Autoupdate" "$contents/Updater.app" "$framework"; do
    /usr/bin/codesign --force --sign "$identity" --preserve-metadata=entitlements,flags "$code"
  done
fi
plugin="$TARGET_BUILD_DIR/$PLUGINS_FOLDER_PATH/PJDVMacLifecycle.bundle"
mkdir -p "$plugin/Contents/MacOS"
sdk=$(/usr/bin/xcrun --sdk macosx --show-sdk-path)
/usr/bin/xcrun --sdk macosx clang -fobjc-arc -arch arm64 -mmacosx-version-min=11.0 -isysroot "$sdk" -bundle \
  -framework Foundation -framework AppKit -framework CoreGraphics -framework IOKit \
  -F "$work" -framework Sparkle -Wl,-rpath,@executable_path/../Frameworks "$SRCROOT/Sources/MacLifecycle/PJDVMacLifecycle.m" \
  -o "$plugin/Contents/MacOS/PJDVMacLifecycle"
/usr/bin/plutil -create xml1 "$plugin/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleIdentifier -string com.local.switchioslab.mac-lifecycle "$plugin/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleExecutable -string PJDVMacLifecycle "$plugin/Contents/Info.plist"
/usr/bin/plutil -insert CFBundlePackageType -string BNDL "$plugin/Contents/Info.plist"
/usr/bin/plutil -insert NSPrincipalClass -string PJDVMacLifecycle "$plugin/Contents/Info.plist"
if [ "${CODE_SIGNING_ALLOWED:-NO}" = YES ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
 /usr/bin/codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" "$plugin"
fi
