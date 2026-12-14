"""Verify skin fill against the original Mac renderer cache. No game data is written."""
from pathlib import Path
import hashlib
import runpy
import sys
import tempfile
import unittest

root = Path(__file__).resolve().parents[2]
shader = runpy.run_path(str(root / "Scripts/mac-skin-light.py"))
profiles = shader["SKIN"]
original = work = None


class MacSkinTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if original is None:
            raise unittest.SkipTest("Run test_skin.py with renderer cache and scratch directory")

    def setUp(self):
        temp = tempfile.TemporaryDirectory(dir=work)
        self.addCleanup(temp.cleanup)
        self.cache = Path(temp.name) / "RendererAssets/MetalCache/b-test"
        self.cache.mkdir(parents=True)
        self.inputs = {}
        for key in profiles:
            path = self.cache / (key + "_b.metallib")
            self.inputs[path] = (original / path.name).read_bytes()
            path.write_bytes(self.inputs[path])

    def test_only_diffuse_in_ibl(self):
        other = self.cache / "npr.metallib"
        other.write_bytes(b"untouched")
        shader["patch_bundle"](self.cache)
        self.assertEqual(other.read_bytes(), b"untouched")
        for path, (digest, anchor, channels) in zip(self.inputs, profiles.values()):
            src = path.read_text()
            start = src.index(anchor) + len(anchor)
            end = src.index("\n    }", start)
            self.assertEqual(hashlib.sha256((src[:start] + src[end:]).encode()).hexdigest(), digest)
            self.assertIn("pjdvSkinBounce", src[start:end])
            for channel in channels:
                self.assertEqual(src.count(channel + " += pjdvSkinBounce."), 1)
            self.assertEqual((original / path.name).read_bytes(), self.inputs[path])

    def test_unknown_second_shader_leaves_both_intact(self):
        target = list(self.inputs)[1]
        target.write_bytes(b"different renderer")
        with self.assertRaises(ValueError):
            shader["patch_bundle"](self.cache)
        first = list(self.inputs)[0]
        self.assertEqual(first.read_bytes(), self.inputs[first])
        self.assertEqual(target.read_bytes(), b"different renderer")

    def test_unstaged_cache_rejected(self):
        with self.assertRaises(ValueError):
            shader["patch_bundle"](self.cache.parent)


if __name__ == "__main__":
    if len(sys.argv) >= 3:
        original = Path(sys.argv.pop(1))
        work = Path(sys.argv.pop(1))
    unittest.main()
