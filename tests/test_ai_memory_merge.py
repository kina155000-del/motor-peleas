import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

MODULE_PATH = Path(__file__).resolve().parents[1] / "tools" / "merge_ai_memories.py"
SPEC = importlib.util.spec_from_file_location("merge_ai_memories", MODULE_PATH)
MERGER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MERGER)


class MergeMemoryTests(unittest.TestCase):
    def memory(self, observations, matches, weight, wins):
        return {
            "format": "FIGHT_CLASH_AI",
            "version": 1,
            "observations": observations,
            "matches": matches,
            "weights": {"fighter|rival|slot1": weight},
            "wins_by_character": {"fighter|rival": {"wins": wins, "losses": 1, "draws": 0}},
        }

    def test_merges_weights_and_counters(self):
        with tempfile.TemporaryDirectory() as folder:
            first = Path(folder) / "first.json"
            second = Path(folder) / "second.json"
            first.write_text(json.dumps(self.memory(12, 2, 5.5, 3)), encoding="utf-8")
            second.write_text(json.dumps(self.memory(9, 4, 4.0, 2)), encoding="utf-8")
            merged = MERGER.merge_memories([first, second])
            self.assertEqual(merged["observations"], 21)
            self.assertEqual(merged["matches"], 6)
            self.assertEqual(merged["weights"]["fighter|rival|slot1"], 9.5)
            self.assertEqual(merged["wins_by_character"]["fighter|rival"]["wins"], 5)
            output = Path(folder) / "merged.json"
            MERGER.write_memory(output, merged)
            self.assertEqual(json.loads(output.read_text(encoding="utf-8")), merged)

    def test_caps_weights_and_observations(self):
        with tempfile.TemporaryDirectory() as folder:
            files = []
            for index in range(2):
                path = Path(folder) / f"{index}.json"
                path.write_text(json.dumps(self.memory(150000, 1, 17.0, 1)), encoding="utf-8")
                files.append(path)
            merged = MERGER.merge_memories(files)
            self.assertEqual(merged["observations"], MERGER.MAX_OBSERVATIONS)
            self.assertEqual(merged["weights"]["fighter|rival|slot1"], MERGER.MAX_WEIGHT)

    def test_rejects_invalid_memory_and_duplicate_selection(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "invalid.json"
            path.write_text("{}", encoding="utf-8")
            with self.assertRaises(ValueError):
                MERGER.merge_memories([path, path])
            valid = Path(folder) / "valid.json"
            valid.write_text(json.dumps(self.memory(1, 1, 1.0, 1)), encoding="utf-8")
            with self.assertRaises(ValueError):
                MERGER.merge_memories([valid, valid])
            with self.assertRaises(ValueError):
                MERGER.merge_memories([path, valid])


if __name__ == "__main__":
    unittest.main()
