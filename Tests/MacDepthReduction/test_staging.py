"""Validate the private staged cache boundary with no game resources."""
import runpy
import tempfile
import unittest
from pathlib import Path

script = runpy.run_path(str(Path(__file__).resolve().parents[2] / 'Scripts/apple-depth-inline.py'))


class DepthTests(unittest.TestCase):
    def test_safe_staging(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            cache = base / 'RendererAssets' / 'MetalCache' / 'b-test'
            cache.mkdir(parents=True)
            patch = script['patch_bundle']
            with self.assertRaises(ValueError):
                patch(base)
            self.assertFalse(patch(cache))
            file = cache / script['NAME']
            file.write_bytes(b'new shader version')
            self.assertFalse(patch(cache))
            self.assertEqual(file.read_bytes(), b'new shader version')
            original = base / 'source'
            file.rename(original)
            file.symlink_to(original)
            self.assertFalse(patch(cache))
            self.assertEqual(original.read_bytes(), b'new shader version')
            self.assertTrue(file.is_symlink())


if __name__ == '__main__':
    unittest.main()
