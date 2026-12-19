#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
mkdir -p "${PJDV_QA_TMP:-/tmp}"
work=$(mktemp -d "${PJDV_QA_TMP:-/tmp}/UHD.XXXXXXXX")
runtime=${PJDV_RUNTIME_DIR:-$root/Runtime/dm}
export TMPDIR="$work/" SRCROOT="$root" DERIVED_FILE_DIR="$work" EFFECTIVE_PLATFORM_NAME=-maccatalyst
python3 -B "$root/Scripts/prepare-mac-fx.py"
xcrun --sdk macosx clang -fobjc-arc -O2 -mmacosx-version-min=14.4 -I "$work" -I "$runtime/gfx/nvn" \
    -fmodules-cache-path="$work/Modules.noindex" -framework Foundation -framework Metal \
    -framework AppKit -framework MetalFX -framework QuartzCore "$root/Tests/FrameGenerationSpatial/mac_uhd.m" -o "$work/uhd"
echo "$work"
"$work/uhd" "$@"
