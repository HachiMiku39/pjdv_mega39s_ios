#!/bin/sh
# Run locally from an external working volume. No game files or signing required.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
export TMPDIR="${PJDV_QA_TMP:-$root/.build/Tests}"
mkdir -p "$TMPDIR"
out=$(mktemp -d "$TMPDIR/FX-Checks.XXXXXXXX")
echo "Evidence $out"
export TMPDIR="$out/"
runtime=${PJDV_RUNTIME_DIR:-$root/Runtime/dm}
for san in thread address,undefined; do
    xcrun clang -std=c11 -O1 -g -Wall -Werror -fsanitize="$san" -pthread -I Sources/MacRenderer \
      -I "$runtime/gfx/nvn/chart120" Tests/MacFXConcurrency.c -o "$out/check-$san"
    "$out/check-$san"
    xcrun clang -std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize="$san" -fno-sanitize-recover=all \
      -pthread -I Sources/MacRenderer Tests/MacRenderIO.c -o "$out/io-$san"
    "$out/io-$san"
done
sh Tests/ChartRefresh/run.sh
sh Tests/SongBenchmark/run.sh
for testname in SongRenderProfile DisplayPolicy; do
    xcrun swiftc -module-cache-path "$out/Modules.noindex" Sources/StickLayoutModel.swift Sources/PerformanceCore.swift "Sources/$testname.swift" \
        "Tests/$testname/main.swift" -o "$out/$testname"
    "$out/$testname" "$out"
done
build_gpu_test() {
    xcrun --sdk macosx clang -O2 -fobjc-arc -I Sources/MacRenderer -fmodules-cache-path="$out/Modules.noindex" \
        -mmacosx-version-min=14.4 -framework Foundation -framework Metal -framework MetalFX \
        -framework MetalKit -framework MetalPerformanceShaders "Tests/$1.m" -o "$out/$1"
}
build_gpu_test MacMetalFXTests
MTL_DEBUG_LAYER=1 "$out/MacMetalFXTests"
if test "$#" -gt 0; then
    build_gpu_test MacMetalFXReplay
    MTL_DEBUG_LAYER=1 "$out/MacMetalFXReplay" "$@" >"$out/replay.csv"
fi
