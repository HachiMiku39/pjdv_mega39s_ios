"""Exercise the actual positive SleepThread path with a controllable monotonic clock."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


project = Path(__file__).resolve().parents[2]
runtime = Path(os.environ.get("PJDV_RUNTIME_SOURCE", project / "Runtime/dm"))
if not runtime.is_dir() and "PJDV_RUNTIME_SOURCE" not in os.environ:
    runtime = Path(__file__).resolve().parents[2] / "Runtime/dm"
source = Path(sys.argv[1]) if len(sys.argv) > 1 else runtime / "host/hle_thread.c"
case = source.read_text().split("case 0x0B:", 1)[1].split("} else if (ns > 0) {", 1)[1]
positive = case.split("#if defined(DM_GAME_M39)", 1)[1].split("#else", 1)[0]
with tempfile.TemporaryDirectory(dir=os.environ.get("PJDV_TEST_ROOT")) as tmp:
    out = Path(tmp)
    (out / "positive-sleep.inc").write_text(positive)
    subprocess.run(["xcrun", "clang", "-std=c11", "-Wall", "-Wextra", "-Werror",
                    "-I", str(out), str(Path(__file__).with_name("sleep_deadline.c")),
                    "-o", str(out / "check")], check=True)
    subprocess.run([str(out / "check")], check=True, timeout=4)
