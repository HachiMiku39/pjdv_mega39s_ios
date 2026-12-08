"""End-to-end reads of synthetic ADPs. No game files or keys are required."""
import argparse
import hashlib
import os
from pathlib import Path
import struct
import subprocess
import tempfile

here = Path(__file__).resolve().parent
repo = here.parents[1]
runtime = Path(os.environ.get("PJDV_RUNTIME_SOURCE", repo / "Runtime/dm"))
if not runtime.is_dir() and "PJDV_RUNTIME_SOURCE" not in os.environ:
    runtime = Path(__file__).resolve().parents[2] / "Runtime/dm"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--tsan", action="store_true")
args = parser.parse_args()

def cue(key, value, *, seconds=0., frame=0, alternate=0):
    return struct.pack("<f5IfI", seconds, 12345, frame, 0, alternate, key, value, 0)

def adp(*rows):
    return struct.pack("<3Q", len(rows), len(rows)*32, 24) + b"".join(rows)

ordinary = cue(15, 1.)
ending = cue(31, 0.25, seconds=2., frame=120)
missing = adp(ordinary, cue(78, 0.6875), ending)
fixed = adp(ordinary, cue(77, 0.6875), ending)
asset = Path("rom_switch/rom/add_param/pv_029.adp")

def write_asset(folder, relative, data):
    path = folder / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    return path

with tempfile.TemporaryDirectory(dir=os.environ.get("PJDV_TEST_ROOT")) as temp:
    output = Path(temp)
    binary = output / "read"
    sanitizer = "thread" if args.tsan else "address,undefined"
    subprocess.run(["xcrun", "clang", "-O1", "-g", "-DDM_GAME_M39=1",
                    "-fsanitize="+sanitizer, "-Wl,-dead_strip", "-I"+str(runtime/"host"),
                    str(here/"main.c"), "-o", str(binary)], check=True)
    def run(name, base, action, *, overlay=None, mount="rom", height=1080, mode=0,
            sparse=False, high_fds=False, real_hole=False):
        case = output / name
        rom = case / "rom"
        relative = Path("rom_switch_dlc/dlc14/rom/add_param/pv_029.adp") if mount == "aoc" else asset
        physical = write_asset(rom, relative, base)
        environment = dict(os.environ, TSAN_OPTIONS="halt_on_error=1", UBSAN_OPTIONS="halt_on_error=1")
        environment.pop("DM_ROMFS_OVERLAY", None)
        environment.pop("QA_RESERVE_FDS", None)
        if overlay is not None:
            for index, content in enumerate(overlay):
                dest = case / ("overlay"+str(index))
                if content is None:
                    dest.mkdir()
                else:
                    winner = write_asset(dest, relative, content)
                    if index == 0:
                        physical = winner
            environment["DM_ROMFS_OVERLAY"] = ":".join(str(case/("overlay"+str(i))) for i in range(len(overlay)))
        expected_file = physical
        if real_hole:
            expected_file = case / "logical.bin"
            expected_file.write_bytes(base)
            assert base[4:8] == bytes(4)
            physical.write_bytes(base[:4] + base[8:])
            physical.with_name(physical.name+".holes").write_text(f"size {len(base)}\n4 4\n")
        elif sparse:
            physical.with_name(physical.name+".holes").write_text(f"size {physical.stat().st_size}\n")
        if high_fds:
            environment["QA_RESERVE_FDS"] = "1"
        signature = hashlib.sha256(physical.read_bytes()).digest()
        result = subprocess.run([str(binary), str(rom), mount+":/"+relative.as_posix(),
                                 str(expected_file), str(action), str(height), str(mode)],
                                env=environment, capture_output=True, timeout=20)
        if high_fds and result.returncode == 77:
            print("SKIP descriptor above 4095 (process limit)")
            return
        if result.returncode:
            raise RuntimeError(f"{name}: {result.returncode}\n"+result.stderr.decode(errors="replace"))
        assert signature == hashlib.sha256(physical.read_bytes()).digest()
        print("PASS", name)
    # A positive action inserts a cue. A negative action replaces just its scale field.
    run("base-no-scale", missing, 77)
    run("native-720-static-ghost-rule-scale", fixed, -77, height=720)
    run("native-720-default-dlc-scale", missing, 77, mount="aoc", height=720)
    run("native-720-preserves-mod-scale", missing, 0, overlay=[fixed], height=720)
    run("docked-DLC-uses-handheld-cue", missing, 77, mount="aoc", height=1440, mode=1)
    run("experimental-off", missing, 0, height=0)
    run("known-static-base-scale", fixed, -77)
    run("declared-mod-scale", missing, 0, overlay=[fixed])
    run("missing-mod-scale", fixed, 77, overlay=[missing])
    run("first-mod-wins", missing, 0, overlay=[fixed, missing])
    run("overlay-directory", missing, 77, overlay=[None])
    run("animated-scale", adp(ordinary, cue(77, 0.625, seconds=1., frame=60)), 0)
    run("duplicate-curve", adp(ordinary, cue(77, 0.625), cue(77, 0.75)), 0)
    run("alternate-track", adp(ordinary, cue(77, 0.625, alternate=1)), 0)
    run("unknown-scale-value", adp(ordinary, cue(77, 0.7), ending), 0)
    run("broken-mod-overrides-base", missing, 0, overlay=[fixed[:-1]])
    run("invalid-count", b"\xff"*8 + missing[8:], 0)
    run("invalid-cue-time", adp(ordinary, cue(23, 1., seconds=float("nan"))), 0)
    run("sparse-input", missing, 0, sparse=True)
    run("descriptor-above-4095", missing, 77, high_fds=True)
    run("descriptor-above-4095-real-hole", missing, 0, real_hole=True, high_fds=True)
