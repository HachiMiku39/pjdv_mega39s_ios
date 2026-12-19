#!/bin/sh
set -eu
project=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$project"
build=$(mktemp -d "${TMPDIR:-/tmp}/pjdv-mac-note.XXXXXXXX")
trap 'rm -f "$build"/cadence "$build"/composition "$build"/scratch "$build"/history "$build"/scratch-sanitized "$build"/replay "$build"/PJDVMacReplay.inc "$build"/PJDVMacNoteResolver.inc; rmdir "$build"' EXIT
headers="${PJDV_RUNTIME_DIR:-$project/Runtime/dm}/gfx/nvn"
compiler=${CC:-clang}
compile_cadence() {
    "$compiler" -std=c11 -Wall -Wextra -Werror -pthread -ISources/MacRenderer -I"$headers" Tests/MacNoteReplay/cadence.c -o "$build/cadence" "$@"
}
compile_cadence
"$build/cadence"
"$compiler" -Wall -Wextra -Werror -std=c11 -ISources/MacRenderer Tests/MacNoteReplay/composition.c -o "$build/composition"
"$build/composition"
"$compiler" -fobjc-arc -framework Foundation -framework Metal -I"$headers" -I"$headers/include" \
    Tests/InternalFramebuffer/scene_history.m -o "$build/history"
"$build/history"
compile_scratch() {
    "$compiler" -std=gnu11 -O1 -Wall -Wextra -Werror -fobjc-arc -fblocks -ISources/MacRenderer \
        -framework Foundation -framework Metal Tests/MacNoteReplay/scratch.m "$@"
}
compile_scratch -o "$build/scratch"
MTL_DEBUG_LAYER=1 "$build/scratch" "$@"
if [ "${1:-}" != "--cpu-only" ]; then
    for pair in replay_geometry:MacReplay note_quad_resolver:MacNoteResolver; do
        input=${pair%:*}
        name=${pair#*:}
        dest="$build/PJDV$name.inc"
        cp "$headers/chart120/$input.inc" "$dest"
        /usr/bin/patch -s -F 0 -f "$dest" "$project/Sources/MacRenderer/$name.patch"
    done
    "$compiler" -std=gnu11 -O1 -fobjc-arc -fblocks -I"$headers" -I"$build" -ISources/MacRenderer \
        -framework Foundation -framework Metal Tests/MacNoteReplay/replay.m -o "$build/replay"
    MTL_DEBUG_LAYER=1 "$build/replay"
fi
if [ "${PJDV_TEST_SANITIZERS:-0}" = 1 ]; then
    for check in thread address,undefined; do
        compile_scratch -fno-omit-frame-pointer -fsanitize="$check" -fno-sanitize-recover=all -o "$build/scratch-sanitized"
        echo "$check"
        compile_cadence -O1 -fno-omit-frame-pointer -fsanitize="$check" -fno-sanitize-recover=all
        "$build/cadence"
        "$build/scratch-sanitized" --cpu-only
    done
fi
sh Tests/ChartRefresh/run.sh
