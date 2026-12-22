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

    def neural_model(self, offset=0.0):
        return {
            "w1": [[offset for _ in range(MERGER.NN_INPUTS)] for _ in range(MERGER.NN_HIDDEN)],
            "b1": [offset for _ in range(MERGER.NN_HIDDEN)],
            "w2": [offset for _ in range(MERGER.NN_HIDDEN)],
            "b2": offset,
        }

    def test_fuses_neural_replay_and_keeps_best_base_model(self):
        with tempfile.TemporaryDirectory() as folder:
            first_data = self.memory(10, 2, 1.0, 1)
            first_data.update({
                "version": 2,
                "neural_samples": 40,
                "neural_model": self.neural_model(0.1),
                "replay_samples": [{"x": [0.1] * MERGER.NN_INPUTS, "y": 0.8}],
            })
            second_data = self.memory(20, 3, 2.0, 2)
            second_data.update({
                "version": 2,
                "neural_samples": 80,
                "neural_model": self.neural_model(0.2),
                "replay_samples": [
                    {"x": [0.1] * MERGER.NN_INPUTS, "y": 0.8},
                    {"x": [0.2] * MERGER.NN_INPUTS, "y": -0.5},
                ],
            })
            first = Path(folder) / "first.json"
            second = Path(folder) / "second.json"
            first.write_text(json.dumps(first_data), encoding="utf-8")
            second.write_text(json.dumps(second_data), encoding="utf-8")
            merged = MERGER.merge_memories([first, second])
            self.assertEqual(merged["version"], 2)
            self.assertEqual(len(merged["replay_samples"]), 2)
            self.assertNotAlmostEqual(merged["neural_model"]["b2"], 0.2)
            self.assertEqual(len(merged["neural_experts"]), 1)
            self.assertNotAlmostEqual(merged["neural_experts"][0]["model"]["b2"], 0.1)
            self.assertEqual(merged["neural_samples"], 80)

    def test_preserves_two_legacy_neural_models_without_replay_data(self):
        with tempfile.TemporaryDirectory() as folder:
            first_data = self.memory(10, 1, 1.0, 1)
            first_data.update({"neural_samples": 50, "neural_model": self.neural_model(0.1)})
            second_data = self.memory(12, 2, 2.0, 2)
            second_data.update({"neural_samples": 40, "neural_model": self.neural_model(0.2)})
            first = Path(folder) / "legacy_first.json"
            second = Path(folder) / "legacy_second.json"
            first.write_text(json.dumps(first_data), encoding="utf-8")
            second.write_text(json.dumps(second_data), encoding="utf-8")
            merged = MERGER.merge_memories([first, second])
            self.assertEqual(merged["version"], 2)
            self.assertEqual(len(merged["neural_experts"]), 1)
            self.assertAlmostEqual(merged["neural_model"]["b2"], 0.1)
            self.assertAlmostEqual(merged["neural_experts"][0]["model"]["b2"], 0.2)

    def test_accepts_legacy_memory_and_rejects_corrupt_replay(self):
        with tempfile.TemporaryDirectory() as folder:
            legacy = Path(folder) / "legacy.json"
            modern = Path(folder) / "modern.json"
            legacy.write_text(json.dumps(self.memory(1, 1, 1.0, 1)), encoding="utf-8")
            modern_data = self.memory(1, 1, 1.0, 1)
            modern_data.update({
                "version": 2,
                "neural_samples": 1,
                "neural_model": self.neural_model(),
                "replay_samples": [{"x": [float("nan")] * MERGER.NN_INPUTS, "y": 0.5}],
            })
            modern.write_text(json.dumps(modern_data), encoding="utf-8")
            with self.assertRaises(ValueError):
                MERGER.merge_memories([legacy, modern])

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
