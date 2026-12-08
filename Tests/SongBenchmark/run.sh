#!/bin/sh
set -eu
suite=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(CDPATH= cd -- "$suite/../.." && pwd)
host="${PJDV_RUNTIME_DIR:-$root/Runtime/dm}/host"
work=$(mktemp -d "${TMPDIR:-/tmp}/pjdv-song-benchmark.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/profile" "$work/input"
"${CC:-cc}" -g -fsanitize=undefined,address -I"$host" "$suite/guest-catalog-test.c" -o "$work/catalog"
"$work/catalog"
"${CC:-cc}" -g -fsanitize=thread -I"$host" "$suite/guest-state-test.c" -o "$work/state"
"$work/state"
"${CC:-cc}" -g -fsanitize=undefined,address -I"$host" "$suite/guest-isolation-test.c" "$host/pjdv_benchmark.c" -o "$work/isolation"
"$work/isolation" "$work/profile"
"${CC:-cc}" -g -fsanitize=thread -I"$host" "$suite/guest-file-reuse.c" -o "$work/file-reuse"
"$work/file-reuse"
"${CC:-cc}" -g -DDM_GAME_M39 -fsanitize=undefined,address -I"$host" "$suite/guest-input-test.c" "$host/hle_touch.c" "$host/pjdv_benchmark.c" -o "$work/input-test"
"$work/input-test" "$work/input"
"${CC:-cc}" -g -fsanitize=undefined,address -I"$host" "$suite/guest-exit-test.c" -o "$work/exit-test"
"$work/exit-test"
swiftc -module-cache-path "$work/SwiftModules" "$root/Sources/SongBenchmark.swift" "$suite/main.swift" -o "$work/pacing"
"$work/pacing"
