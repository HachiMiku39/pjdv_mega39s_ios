"""Assemble the Catalyst renderer without writing into the mounted SDK."""
from pathlib import Path
import os
import subprocess
import tempfile

source = Path(os.environ["SRCROOT"]) / "Runtime/dm/gfx/nvn"
changes = Path(os.environ["SRCROOT"]) / "Sources/MacRenderer"
out = Path(os.environ["DERIVED_FILE_DIR"])
out.mkdir(parents=True, exist_ok=True)

# Keep the three translation-unit fragments in sync. Apply all patches
# successfully in isolation before publishing anything to DerivedSources.
parts = (
    ("pjdv_game_fg.inc", "MacGameFG"),
    ("chart120/replay_geometry.inc", "MacReplay"),
    ("nvn_mtl.m", "MacNVN"),
)
with tempfile.TemporaryDirectory(dir=out) as tmp:
    for original, name in parts:
        dest = Path(tmp) / f"PJDV{name}.inc"
        if os.getenv("EFFECTIVE_PLATFORM_NAME") == "-maccatalyst":
            dest.write_bytes((source / original).read_bytes())
            subprocess.run(["/usr/bin/patch", "-s", "-F", "0", "-f", str(dest),
                            str(changes / f"{name}.patch")], cwd=tmp, check=True)
        else:
            dest.write_text("/* Non-Catalyst builds compile the original renderer. */\n")
    for _, name in parts:
        dest = Path(tmp) / f"PJDV{name}.inc"
        target = out / dest.name
        if not target.exists() or dest.read_bytes() != target.read_bytes():
            os.replace(dest, target)
