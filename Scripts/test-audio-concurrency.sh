#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
runtime="${PJDV_RUNTIME_SOURCE:-$project/Runtime/dm}"
if [ ! -e "$runtime/host/hle_audio.c" ] && [ -z "${PJDV_RUNTIME_SOURCE:-}" ]; then
    runtime=/Volumes/Switch-iOS-Dev/Runtime/PJDV/dm
fi
case "${1:-}" in
    ""|--with-coreaudio) ;;
    *) echo "Usage: $0 [--with-coreaudio]" >&2; exit 2 ;;
esac
output="$(mktemp -d "${PJDV_TEST_ROOT:-${TMPDIR:-/tmp}}/AudioConcurrency.XXXXXX")"
cat > "$output/guest_sym_fixture.c" <<'C'
// Buffer-order tests never invoke the guest graph serializer.
void *guest_sym(const char *name) { (void)name; return (void *)0; }
C
run_case() {
    local name="$1"
    shift
    xcrun clang -O1 -g -fsanitize=thread -ffunction-sections -fdata-sections \
        -Wl,-dead_strip -I"$runtime/host" "$runtime/host/tests/$name.c" "$@" \
        -framework AudioToolbox -o "$output/$name"
    TSAN_OPTIONS=halt_on_error=1 python3 - "$output/$name" <<'PY'
import subprocess, sys
subprocess.run([sys.argv[1]], check=True, timeout=30)
PY
}
run_case t_audio_lifecycle
run_case t_audio_spsc "$output/guest_sym_fixture.c"
if [ "${1:-}" = "--with-coreaudio" ]; then
    run_case t_audio "$output/guest_sym_fixture.c"
fi
