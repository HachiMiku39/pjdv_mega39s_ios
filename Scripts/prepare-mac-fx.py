"""Assemble the Apple renderers without writing into the mounted SDK."""
from pathlib import Path
import os
import subprocess
import tempfile

source = Path(os.environ["SRCROOT"]) / "Runtime/dm/gfx/nvn"
changes = Path(os.environ["SRCROOT"]) / "Sources/MacRenderer"
out = Path(os.environ["DERIVED_FILE_DIR"])
out.mkdir(parents=True, exist_ok=True)

# Keep the translation-unit fragments in sync. Apply all patches
# successfully in isolation before publishing anything to DerivedSources.
parts = (
    ("pjdv_game_fg.inc", "MacGameFG"),
    ("chart120/replay_geometry.inc", "MacReplay"),
    ("pjdv_controller_glyphs.inc", "MacGlyphs"),
    ("chart120/note_quad_resolver.inc", "MacNoteResolver"),
    ("nvn_mtl.m", "MacNVN"),
    ("nvn_mtl.m", "MobileNVN"),
)
with tempfile.TemporaryDirectory(dir=out) as tmp:
    for original, name in parts:
        dest = Path(tmp) / f"PJDV{name}.inc"
        mobile = name.startswith("Mobile")
        platform = "-iphoneos" if mobile else "-maccatalyst"
        folder = changes.parent / "MobileRenderer" if mobile else changes
        if os.getenv("EFFECTIVE_PLATFORM_NAME") == platform:
            dest.write_bytes((source / original).read_bytes())
            subprocess.run(["/usr/bin/patch", "-s", "-F", "0", "-f", str(dest),
                            str(folder / f"{name}.patch")], cwd=tmp, check=True)
        else:
            dest.write_text("/* Unused on this platform. */\n")
    for _, name in parts:
        dest = Path(tmp) / f"PJDV{name}.inc"
        target = out / dest.name
        if not target.exists() or dest.read_bytes() != target.read_bytes():
            os.replace(dest, target)
