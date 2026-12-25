#!/bin/sh
set -eu
# The cache is a small, versioned host dependency; no ROM/DLC/key data.
render_source="$SRCROOT/PrivateBuild/RendererAssets"
render_chain=b-pjdv-842acf8d7583
render_dest="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/RendererAssets"
test -s "$render_source/Shaders/shader_map.tsv"
test -d "$render_source/MetalCache/$render_chain"
mkdir -p "$render_dest/Shaders" "$render_dest/MetalCache/$render_chain"
cp "$render_source/Shaders/shader_map.tsv" "$render_dest/Shaders/"
# Only shader libraries and their reflection metadata enter the bundle.
for render_file in "$render_source/MetalCache/$render_chain/"*.metallib "$render_source/MetalCache/$render_chain/"*.json; do
    test -s "$render_file"
    cp "$render_file" "$render_dest/MetalCache/$render_chain/"
done

# Patch only the staged app. The shared cache stays untouched.
case "${EFFECTIVE_PLATFORM_NAME:-}" in
    -maccatalyst|-iphoneos)
        /usr/bin/python3 -B "$SRCROOT/Scripts/apple-depth-inline.py" "$render_dest/MetalCache/$render_chain"
        ;;
esac
if [ "${EFFECTIVE_PLATFORM_NAME:-}" = "-maccatalyst" ]; then
    /usr/bin/python3 -B "$SRCROOT/Scripts/mac-warm-manifest.py" "$SRCROOT/Sources/MacRenderer" "$render_dest/Shaders"
    /usr/bin/python3 -B "$SRCROOT/Scripts/mac-skin-light.py" "$render_dest/MetalCache/$render_chain"
elif [ "${EFFECTIVE_PLATFORM_NAME:-}" = "-iphoneos" ]; then
    /usr/bin/python3 -B "$SRCROOT/Scripts/mac-warm-manifest.py" "$SRCROOT/Sources/MacRenderer" "$render_dest/Shaders" --mobile
    /usr/bin/python3 -B "$SRCROOT/Scripts/mac-skin-light.py" "$render_dest/MetalCache/$render_chain"
fi

for locale_source in "$SRCROOT/Assets/Localizations/"*.lproj; do
    locale_name=$(basename "$locale_source")
    mkdir -p "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/$locale_name"
    cp "$locale_source/Localizable.strings" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/$locale_name/"
done

mkdir -p "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ControllerGlyphs"
cp "$SRCROOT/Assets/ControllerGlyphs/recipes.json" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ControllerGlyphs/"

# Hash-only native PC model profiles; no third-party payloads.
cp "$SRCROOT/Assets/PCModelProfiles.json" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/PCModelProfiles.json"

# BSD-licensed decoder fallback, independent of all game and MOD assets.
mkdir -p "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ThirdPartyNotices"
cp "$SRCROOT/ThirdParty/libvpx-1.17.0/LICENSE" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ThirdPartyNotices/libvpx-LICENSE.txt"
cp "$SRCROOT/ThirdParty/libvpx-1.17.0/PATENTS" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/ThirdPartyNotices/libvpx-PATENTS.txt"

# Bundle both original typefaces together with their respective OFL notices.
font_dest="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/GoogleSans"
mkdir -p "$font_dest"
for name in GoogleSans-Regular.ttf NotoSansCJK-Regular.ttc GoogleSans-OFL.txt NotoSansCJK-OFL.txt; do
    if [ ! -s "$SRCROOT/Assets/GoogleSans/$name" ]; then
        echo "Missing $name. Run python3 Scripts/prepare_google_sans.py before building." >&2
        exit 1
    fi
    cp "$SRCROOT/Assets/GoogleSans/$name" "$font_dest/$name"
done
