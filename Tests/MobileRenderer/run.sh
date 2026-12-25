#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
cd "$root"
out=$(mktemp -d "${TMPDIR:-/tmp}/MobileCheck.XXXXXXXX")
export SRCROOT="$root" DERIVED_FILE_DIR="$out"
EFFECTIVE_PLATFORM_NAME=-iphoneos python3 -B Scripts/prepare-mac-fx.py
python3 -B - "$out" <<'PY'
import sys, runpy, tempfile
from pathlib import Path
out = Path(sys.argv[1])
src = (out / 'PJDVMobileNVN.inc').read_text()
def section(start, stop):
    pos = src.index(start)
    return src[pos:src.index(stop, pos)] + '\n'
(out / 'Constants.inc').write_text(
    section('#define C1_BANK_SIZE', 'static os_unfair_lock g_c1_lock') +
    'static os_unfair_lock g_c1_lock = OS_UNFAIR_LOCK_INIT;\n' +
    section('static NSMapTable<NSData *, id<MTLBuffer>> *mobileConstants;', 'static NSMutableArray<WarmItem *>'))
def block(start):
    pos = src.index(start)
    return src[pos:src.index('\n}', pos)+2] + '\n'
(out / 'Depth.inc').write_text(block('enum { DS_FREE = 0') + block('static int pass_ds_need(void) {'))
generate = runpy.run_path('Scripts/mac-warm-manifest.py')['generate']
original = Path('Sources/MacRenderer')
generate(original, out, mobile=True)
assert not (out/'pso_manifest.tsv').exists()
for name in ('PipelineWarm.tsv','SongWarm.tsv'):
    assert (original/('Mac'+name)).read_bytes() == (out/('Mobile'+name)).read_bytes()
with tempfile.TemporaryDirectory(dir=out) as tmp:
    tmp = Path(tmp)
    seed = (original/'MacPipelineWarm.tsv').read_bytes()
    (tmp/'MacPipelineWarm.tsv').write_bytes(seed)
    for bad in (seed.splitlines(True)[0], seed[1:100], b'', b'0'*930+b'\n'):
        (tmp/'MacSongWarm.tsv').write_bytes(bad)
        try:
            generate(tmp, tmp, mobile=True)
        except ValueError:
            assert not list(tmp.glob('Mobile*.tsv'))
        else:
            raise AssertionError('Accepted invalid pipeline seeds')
import hashlib
from tempfile import TemporaryDirectory
with TemporaryDirectory(dir=out) as root:
    root = Path(root)
    for name in ['MacPipelineWarm.tsv', 'MacSongWarm.tsv', 'MacRhythmWarm.tsv', 'MacStyleWarm.tsv']:
        (root/name).write_bytes((original/name).read_bytes())
    generate(root, root)
    extra = (root/'MacStyleWarm.tsv').read_bytes().splitlines()
    seeds = (root/'pso_manifest.tsv').read_bytes().splitlines()
    assert len(seeds) == len(set(seeds))
    assert all(b'R\t'+k.split(b'\t')[1] in seeds for k in extra)
    # Ghost Rule EXTREME created both variants on the render thread during play.
    for digest in (b'09c25a62202482c3c17ba13dbf514859fa13029358e75a2e6eaf447147014d49',
                   b'2caea6ec7ad6643c4361916e0e27028ea15e3b12627fb0355d0e7bafe7e3b492'):
        assert sum(row.split()[0] == digest for row in extra) == 1
        assert sum(hashlib.sha256(row[2:]).hexdigest().encode() == digest for row in seeds) == 1
    for offset in (48, 50, 51, 88, 96, 424):
        key = bytearray.fromhex(extra[0].split()[1].decode())
        key[offset] = 1
        text = key.hex().encode()
        (root/'MacStyleWarm.tsv').write_bytes(hashlib.sha256(text).hexdigest().encode()+b'\t'+text+b'\n')
        try: generate(root, root)
        except ValueError: pass
        else: raise AssertionError('Accepted unsafe style seed at byte %d' % offset)
        assert (root/'pso_manifest.tsv').read_bytes().splitlines() == seeds
print('PASS validated manifests, no legacy user cache, corrupted and duplicate entries rejected')
PY
nvn="${PJDV_RUNTIME_DIR:-$root/Runtime/dm}/gfx/nvn"
xcrun --sdk macosx clang -std=c11 -Wall -Werror -O1 -g -fsanitize=address,undefined \
    -fno-sanitize-recover=all -I"$out" -I"$nvn" -I"$nvn/include" \
    Tests/MobileRenderer/DepthPass.c -o "$out/depth"
"$out/depth"
for san in thread address,undefined; do
    xcrun --sdk macosx clang -O1 -g -fobjc-arc -Wall -Werror -mmacosx-version-min=14.4 \
        -fsanitize="$san" -fno-sanitize-recover=all -fmodules-cache-path="$out/Modules" \
        -I"$out" -framework Metal -framework Foundation Tests/MobileRenderer/Constants.m -o "$out/$san"
    MTL_DEBUG_LAYER=1 "$out/$san"
done

python3 -B Tests/MobileRenderer/concurrency.py "$out"
export PJDV_TEST_RENDERER="$out/PJDVMobileNVN.inc"
export TSAN_OPTIONS=halt_on_error=1
for san in thread address,undefined; do
    xcrun --sdk macosx clang -std=gnu11 -Wall -Werror -O1 -g -fsanitize="$san" \
        -fno-sanitize-recover=all -I"$out" -ISources/MacRenderer \
        Tests/MobileRenderer/Concurrency.c -o "$out/queue-$san"
    python3 -B -c 'import subprocess, sys; subprocess.run([sys.argv[1]], timeout=30, check=True)' "$out/queue-$san"
    PJDV_TEST_ROOT="$out" PJDV_TEST_SANITIZER="$san" python3 -B Tests/PresentHotSwitch/test_slots.py
done
PJDV_TEST_ROOT="$out/display" python3 -B Tests/PresentHotSwitch/run.py
