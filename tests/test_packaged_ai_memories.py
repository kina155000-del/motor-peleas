import contextlib
import io
import json
import tempfile
from pathlib import Path
import unittest
import zipfile

from tools.verify_packaged_ai_memories import verify, training_sources


class PackagedMemoryTests(unittest.TestCase):
    def test_discovers_every_supported_folder_recursively(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            expected = []
            for folder in ("memorias ia", "entrenamiento IA", "entrenamiento IAM"):
                path = root / folder / "nested" / "part.json"
                path.parent.mkdir(parents=True)
                path.write_text("{}", encoding="utf-8")
                expected.append(path)
            hidden = root / "memorias ia" / ".unused.json"
            hidden.write_text("{}", encoding="utf-8")
            self.assertEqual(set(training_sources(root)), set(expected))

    def test_complete_missing_changed_and_duplicate(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            training = root / "memorias ia" / "temporada 2"
            training.mkdir(parents=True)
            source = training / "IA nueva.json"
            source.write_text(json.dumps({"format": "FIGHT_CLASH_AI", "version": 2}), encoding="utf-8")
            asset = "assets/memorias ia/temporada 2/IA nueva.json"
            apk = root / "test.apk"
            with zipfile.ZipFile(apk, "w") as archive:
                archive.write(source, asset)
            with contextlib.redirect_stdout(io.StringIO()):
                verify(root, apk)
            with zipfile.ZipFile(apk, "w") as archive:
                archive.writestr("assets/other", b"x")
            with self.assertRaisesRegex(ValueError, "Falta"):
                verify(root, apk)
            with zipfile.ZipFile(apk, "w") as archive:
                raw = bytearray(source.read_bytes())
                raw[-1] = ord(" ")
                archive.writestr(asset, raw)
            with self.assertRaisesRegex(ValueError, "Contenido"):
                verify(root, apk)
            import warnings
            with warnings.catch_warnings():
                warnings.simplefilter("ignore", UserWarning)
                with zipfile.ZipFile(apk, "w") as archive:
                    archive.write(source, asset)
                    archive.write(source, asset)
            with self.assertRaisesRegex(ValueError, "duplicada"):
                verify(root, apk)


if __name__ == "__main__":
    unittest.main()
