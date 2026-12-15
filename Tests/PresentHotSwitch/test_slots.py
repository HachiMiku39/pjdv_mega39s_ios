"""Run the normal present path against controlled Metal feedback on macOS."""
from pathlib import Path
import os
import subprocess
import tempfile


def main():
    fixtures = Path(__file__).resolve().parent
    runtime = Path(os.environ.get("PJDV_RUNTIME_SOURCE", fixtures.parents[1] / "Runtime/dm/gfx/nvn"))
    source = Path(os.environ.get("PJDV_TEST_RENDERER", runtime / "nvn_mtl.m")).read_text()
    helpers = source.index("static void present_acquire_slot(")
    present = source.index("// Optional hardware-presented timestamp", helpers)
    begin = source.index("if (secondary) {", source.index("static int present_surface(", present))
    end = source.index("if (!secondary && target_ts > 0)", begin)
    with tempfile.TemporaryDirectory(dir=os.environ.get("PJDV_TEST_ROOT")) as tmp:
        output = Path(tmp)
        (output / "slot_functions.inc").write_text(source[helpers:present])
        (output / "encode_and_feedback.inc").write_text(source[begin:end])
        for legacy in (1, 0):
            binary = output / f"test-slots-{legacy}"
            command = ["xcrun", "clang", "-fobjc-arc", "-fblocks", "-O1",
                       "-fsanitize=" + os.environ.get("PJDV_TEST_SANITIZER", "address,undefined"), "-framework", "Foundation",
                       f"-DDM_NVN_M3={legacy}", "-I", str(output), str(fixtures / "slots.m"),
                       "-o", str(binary)]
            subprocess.run(command, check=True, timeout=30)
            subprocess.run([str(binary)], check=True, timeout=10)


if __name__ == "__main__":
    main()
