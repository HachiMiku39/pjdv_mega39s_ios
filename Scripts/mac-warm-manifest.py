"""Validate shared PSO descriptors before packaging. Keep the writable cache limited to 32."""
from pathlib import Path
import hashlib
import os
import re
import sys
import tempfile

def generate(source: Path, output: Path, mobile=False):
    seen = set()
    assets = {}
    manifests = ("MacPipelineWarm.tsv", "MacSongWarm.tsv")
    if not mobile:
        manifests += ("MacRhythmWarm.tsv", "MacStyleWarm.tsv")
    for name in manifests:
        rows = (source / name).read_bytes().splitlines()
        # Only the offline Mac seed lives in the larger read-only manifest.
        # Do not raise the parsers' limit for user caches or for mobile.
        limit = 96 if name == "MacStyleWarm.tsv" else 32
        if not 0 < len(rows) <= limit:
            raise ValueError(f"Bad row count for {name}")
        extra = []
        for number, row in enumerate(rows, 1):
            digest, _, key = row.partition(b"\t")
            if (not re.fullmatch(b"[0-9a-f]{864}", key)
                or hashlib.sha256(key).hexdigest().encode() != digest or digest in seen):
                raise ValueError(f"Invalid or duplicated pipeline in {name} line {number}")
            # Plain VS + FS descriptors only. Keep host pointers, merged
            # and function-specialized states out of portable style seeds.
            if name in ("MacSongWarm.tsv", "MacStyleWarm.tsv"):
                sk = bytes.fromhex(key.decode("ascii"))
                if (not re.fullmatch(rb"([0-9a-f]{16}_b\x00{6}){2}", sk[:48])
                    or sk[48:52] != bytes((0, 1, 0, 0)) or any(sk[52:104] + sk[424:])
                    or int.from_bytes(sk[144:148], "little") not in (1, 2, 4, 8)):
                    raise ValueError(f"Unsupported pipeline descriptor in {name} line {number}")
            seen.add(digest)
            extra.append(b"R\t" + key)
        if mobile:
            # Only signed, independently verifiable sets. Do not turn on
            # the legacy unbounded user manifest reader on mobile.
            assets[name.replace("Mac", "Mobile", 1)] = rows
        elif name == "MacPipelineWarm.tsv":
            assets[name] = rows
        else:
            assets.setdefault("pso_manifest.tsv", []).extend(extra)
    for name, rows in assets.items():
        with tempfile.TemporaryDirectory(dir=output) as temp:
            f = Path(temp) / name
            f.write_bytes(b"\n".join(rows) + b"\n")
            os.replace(f, output / name)

if __name__ == "__main__":
    generate(Path(sys.argv[1]), Path(sys.argv[2]), "--mobile" in sys.argv[3:])
