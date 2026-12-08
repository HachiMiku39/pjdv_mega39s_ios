#!/bin/sh
set -eu
suite=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
headers="${PJDV_RUNTIME_DIR:-$suite/../../Runtime/dm}/gfx/nvn/chart120"
tempdir=$(mktemp -d "${TMPDIR:-/tmp}/pjdv-chart-tests.XXXXXXXX")
trap 'rm -f "$tempdir/display_clock" "$tempdir/snapshots"; rmdir "$tempdir"' EXIT
for test in display_clock snapshots; do
    "${CC:-cc}" -std=c11 -Wall -Wextra -Werror -pthread -I"$headers" "$suite/$test.c" -o "$tempdir/$test"
    "$tempdir/$test"
done
