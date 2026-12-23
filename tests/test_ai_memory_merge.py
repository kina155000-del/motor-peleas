import importlib.util
import subprocess
import sys
from collections import Counter
import json
from pathlib import Path
import tempfile
import zipfile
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
                path.write_text(json.dumps(self.memory(150000, 1 + index, 17.0, 1)), encoding="utf-8")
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
            self.assertEqual(merged["neural_model"], second_data["neural_model"])
            self.assertEqual(len(merged["neural_experts"]), 1)
            self.assertEqual(merged["neural_experts"][0]["model"], first_data["neural_model"])
            self.assertEqual(merged["neural_samples"], 120)
            self.assertEqual(merged["neural_model_samples"], 80)

    def test_primary_sample_count_never_exceeds_total_for_godot(self):
        with tempfile.TemporaryDirectory() as folder:
            first_data = self.memory(1, 1, 1.0, 1)
            first_data.update({"neural_samples": 0, "neural_model": self.neural_model(0.1),
                               "neural_experts": [{"samples": 50, "model": self.neural_model(0.3)}]})
            second_data = self.memory(2, 2, 1.0, 1)
            second_data.update({"neural_samples": 0, "neural_model": self.neural_model(0.2)})
            first, second = Path(folder) / "a.json", Path(folder) / "b.json"
            first.write_text(json.dumps(first_data), encoding="utf-8")
            second.write_text(json.dumps(second_data), encoding="utf-8")
            merged = MERGER.merge_memories([first, second])
            self.assertEqual(merged["neural_samples"], 0)
            self.assertEqual(merged["neural_model_samples"], 0)
            self.assertEqual(merged["neural_model"], first_data["neural_experts"][0]["model"])
            first_data["neural_model_samples"] = 10
            first.write_text(json.dumps(first_data), encoding="utf-8")
            with self.assertRaises(ValueError):
                MERGER.load_memory(first)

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


    def test_trims_large_replay_instead_of_rejecting_memory(self):
        with tempfile.TemporaryDirectory() as folder:
            data = self.memory(1, 1, 1.0, 1)
            data.update({
                "version": 2,
                "neural_samples": MERGER.MAX_NEURAL_SAMPLES + 500,
                "neural_model": self.neural_model(),
                "replay_samples": [
                    {"x": [i / (MERGER.MAX_REPLAY_SAMPLES + 5)] + [0.0] * (MERGER.NN_INPUTS - 1), "y": 0.1}
                    for i in range(MERGER.MAX_REPLAY_SAMPLES + 5)
                ],
            })
            path = Path(folder) / "large.json"
            path.write_text(json.dumps(data), encoding="utf-8")
            loaded = MERGER.load_memory(path)
            self.assertEqual(len(loaded["replay_samples"]), MERGER.MAX_REPLAY_SAMPLES)
            self.assertEqual(loaded["neural_samples"], MERGER.MAX_NEURAL_SAMPLES)

    def test_reads_ai_memory_embedded_in_cha_archive(self):
        with tempfile.TemporaryDirectory() as folder:
            payload = self.memory(7, 3, 2.0, 2)
            cha = Path(folder) / "memory.CHA"
            with zipfile.ZipFile(cha, "w", zipfile.ZIP_DEFLATED) as archive:
                archive.writestr("character/character.json", json.dumps({"id": "fighter"}))
                archive.writestr("ai/fight_clash_ai_training.json", json.dumps(payload))
            loaded = MERGER.load_memory(cha)
            self.assertEqual(loaded["matches"], 3)

    def test_reports_character_cha_without_ai_memory_clearly(self):
        with tempfile.TemporaryDirectory() as folder:
            cha = Path(folder) / "fighter.CHA"
            with zipfile.ZipFile(cha, "w", zipfile.ZIP_DEFLATED) as archive:
                archive.writestr("character.json", json.dumps({"id": "fighter"}))
            with self.assertRaisesRegex(ValueError, "no contiene una memoria de IA"):
                MERGER.load_memory(cha)

    def write(self, folder, name, data):
        p = Path(folder) / name
        p.write_text(json.dumps(data), encoding="utf-8")
        return p

    def test_integral_json_float_counts_and_strict_invalid_counts(self):
        with tempfile.TemporaryDirectory() as folder:
            raw = self.memory(12.0, 3.0, 1.0, 4.0)
            raw.update({"version": 2.0, "neural_samples": 5.0, "neural_model": self.neural_model(),
                        "neural_experts": [{"samples": 2.0, "model": self.neural_model(0.1)}]})
            file = self.write(folder, "godot.json", raw)
            self.assertIs(type(MERGER.load_memory(file)["observations"]), int)
            self.assertIs(type(MERGER.load_memory(file)["neural_experts"][0]["samples"]), int)
            for bad in (True, "10", -1, 1.1, float("inf"), float("nan"), 10**400):
                with self.subTest(bad=bad):
                    raw["neural_samples"] = bad
                    file = self.write(folder, "bad.json", raw)
                    with self.assertRaises(ValueError):
                        MERGER.load_memory(file)

    def test_duplicate_content_across_paths_and_formats(self):
        with tempfile.TemporaryDirectory() as folder:
            raw = self.memory(5, 2, 1.0, 2)
            a = self.write(folder, "a.json", raw)
            b = self.write(folder, "b.json", dict(raw, version=2.0, observations=5.0))
            c = self.write(folder, "c.json", self.memory(6, 3, 2.0, 3))
            report = {}
            data = MERGER.merge_memories([a,b,c], report)
            self.assertEqual(data["matches"], 5)
            self.assertEqual(len(data["imported_memories"]), 3)
            self.assertEqual(len(report["duplicates"]), 1)
            with self.assertRaisesRegex(ValueError, "duplicados"):
                MERGER.merge_memories([a,b])

    def test_shared_lineage_cannot_double_count_aggregate(self):
        with tempfile.TemporaryDirectory() as folder:
            a = self.write(folder, "a.json", self.memory(5, 2, 1.0, 2))
            b = self.write(folder, "b.json", self.memory(6, 3, 2.0, 3))
            c = self.write(folder, "c.json", MERGER.merge_memories([a,b]))
            report = {}
            merged = MERGER.merge_memories([a,c], report)
            self.assertEqual(merged["matches"], 5)
            self.assertEqual(merged["observations"], 11)
            self.assertEqual(merged["weights"]["fighter|rival|slot1"], 3.0)
            self.assertEqual(report["shared_components"], 1)

    def test_device_exports_share_seeds_transitively(self):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for index, lineage, weight in (
                (0, {"a"*64: True}, 5),
                (1, {"a"*64: True, "b"*64: True}, -2),
                (2, {"b"*64: True}, 3),
                (3, {"c"*64: True}, 4),
            ):
                raw = self.memory(10+index, 2+index, weight, 1+index)
                raw.update(version=2, imported_memories=lineage, neural_samples=100+index,
                           neural_model=self.neural_model(index/10),
                           replay_samples=[{"x":[index/10]*MERGER.NN_INPUTS,"y":1}])
                paths.append(self.write(folder, f"device{index}.json",raw))
            report = {}
            data = MERGER.merge_memories(paths, report)
            self.assertEqual(data, MERGER.merge_memories(list(reversed(paths))))
            self.assertEqual(report["shared_components"], 1)
            self.assertEqual(report["independent_components"], 2)
            self.assertEqual(data["matches"], 9)
            self.assertEqual(data["observations"], 25)
            self.assertEqual(data["neural_samples"], 205)
            self.assertEqual(data["wins_by_character"]["fighter|rival"]["wins"], 7)
            self.assertEqual(data["weights"]["fighter|rival|slot1"], 6.0)
            self.assertEqual(len(data["replay_samples"]), 4)
            self.assertEqual(len(data["neural_experts"]), 3)

    def test_matchup_history_preserves_per_pair_outcomes_and_replay_seen(self):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            key = "fighter|rival|slot1"
            base = {"hits": 10, "blocks": 15, "parries": 1, "immune": 0, "misses": 8, "hit_score_sum": 4.0}
            for index, record, provenance in (
                (0, base, {"a"*64: True}),
                (1, dict(base, hits=20, blocks=10, hit_score_sum=10.0), {"a"*64: True}),
                (2, dict(base, hits=2, blocks=3, misses=2, hit_score_sum=1.5), {}),
            ):
                raw = self.memory(10+index, 1, 1.0, 1)
                raw.update(version=2, imported_memories=provenance, matchup_actions={key: record},
                           replay_seen=100+index)
                paths.append(self.write(folder, f"history{index}.json", raw))
            data = MERGER.merge_memories(paths)
            self.assertEqual(data["matchup_actions"][key],
                {"hits":22,"blocks":18,"parries":2,"immune":0,"misses":10,"hit_score_sum":11.5})
            self.assertEqual(data["replay_seen"], 203)
            self.assertEqual(MERGER.validate_memory(data, paths[0]), data)
            for broken in (dict(base, hits=True), dict(base, hits=-1), dict(base, hit_score_sum=11.0)):
                raw["matchup_actions"] = {key: broken}
                with self.assertRaises(ValueError):
                    MERGER.load_memory(self.write(folder, "broken.json", raw))

    def test_permutation_invariant_saturation_and_preserved_experts(self):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for index, weight in enumerate((18,18,-18,-18,-4)):
                raw = self.memory(4+index, 1, weight, 2)
                raw.update({"version": 2, "neural_samples": index+10, "neural_model": self.neural_model(index/10)})
                paths.append(self.write(folder, f"{index}.json", raw))
            a = MERGER.merge_memories(paths)
            b = MERGER.merge_memories(list(reversed(paths)))
            self.assertEqual(a,b)
            self.assertEqual(a["weights"]["fighter|rival|slot1"], -4)
            self.assertEqual(len(a["neural_experts"]), 4)
            self.assertEqual(a["neural_model_samples"], 14)

    def test_balanced_replay_preserves_every_source(self):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for source in range(4):
                raw = self.memory(source+1, 1, 1.0, 2)
                raw.update({"version":2, "neural_samples":6000, "neural_model":self.neural_model(source/10),
                            "replay_samples":[{"x":[source/10, i/10000]+[0.0]*14,"y":0.1} for i in range(6000)]})
                paths.append(self.write(folder,f"{source}.json",raw))
            data = MERGER.merge_memories(paths)
            self.assertEqual(len(data["replay_samples"]), MERGER.MAX_REPLAY_SAMPLES)
            counts = Counter(s["x"][0] for s in data["replay_samples"])
            self.assertEqual(set(counts.values()), {3000})
            for source in range(4):
                timeline = [row["x"][1] for row in data["replay_samples"] if row["x"][0] == source/10]
                self.assertEqual(min(timeline), 0.0)
                self.assertEqual(max(timeline), 0.5999)
                for bucket in range(6):
                    self.assertGreater(sum(bucket/10 <= point < (bucket+1)/10 for point in timeline), 400)
            self.assertEqual(len(data["neural_experts"]), 3)

    def test_zip_rejects_traversal_bad_archives_multiple_memories(self):
        with tempfile.TemporaryDirectory() as folder:
            payload = json.dumps(self.memory(1,1,1.0,1))
            p = Path(folder) / "test.CHA"
            for unsafe in ("../outside.json","/absolute.json","C:/bad.json","dir/../bad.json","dir\\..\\bad.json"):
                with zipfile.ZipFile(p, "w") as archive:
                    archive.writestr(unsafe, payload)
                with self.subTest(unsafe=unsafe), self.assertRaisesRegex(ValueError, "ruta no segura"):
                    MERGER.load_memory(p)
            p.write_bytes(b"bad zip")
            with self.assertRaisesRegex(ValueError,"ZIP"):
                MERGER.load_memory(p)
            with zipfile.ZipFile(p,"w") as archive:
                archive.writestr("first.json",payload)
                archive.writestr("second.json",json.dumps(self.memory(2,1,1.0,1)))
            with self.assertRaisesRegex(ValueError,"varias memorias"):
                MERGER.load_memory(p)

    def test_zip_file_limits_and_duplicate_names(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder) / "limit.CHA"
            previous = MERGER.MAX_ARCHIVE_ENTRIES
            try:
                MERGER.MAX_ARCHIVE_ENTRIES = 1
                with zipfile.ZipFile(p,"w") as archive:
                    archive.writestr("first.json","{}")
                    archive.writestr("second.json","{}")
                with self.assertRaisesRegex(ValueError,"demasiadas entradas"):
                    MERGER.load_memory(p)
            finally:
                MERGER.MAX_ARCHIVE_ENTRIES = previous
            with zipfile.ZipFile(p,"w") as archive:
                archive.writestr("first.json","{}")
                archive.writestr("FIRST.JSON","{}")
            with self.assertRaisesRegex(ValueError,"nombre duplicado"):
                MERGER.load_memory(p)

    def test_cli_output_does_not_replace_source_or_existing(self):
        with tempfile.TemporaryDirectory() as folder:
            a = self.write(folder,"a.json",self.memory(1,2,1.0,1))
            b = self.write(folder,"b.json",self.memory(2,3,2.0,2))
            before = a.read_bytes()
            output = Path(folder)/"out.json"
            command = [sys.executable,str(MODULE_PATH),str(a),str(b)]
            rejected = subprocess.run(command+["-o",str(a),"--force"], capture_output=True)
            self.assertNotEqual(rejected.returncode,0)
            self.assertEqual(a.read_bytes(),before)
            subprocess.run(command+["-o",str(output)],check=True,capture_output=True)
            rejected = subprocess.run(command+["-o",str(output)],capture_output=True)
            self.assertNotEqual(rejected.returncode,0)
            self.assertEqual(MERGER.load_memory(output)["matches"],5)

    def test_strict_json_rejects_duplicate_keys_and_bad_lineage(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder) / "duplicate.json"
            p.write_text('{"format":"FIGHT_CLASH_AI","version":2,"version":1}')
            with self.assertRaisesRegex(ValueError,"duplicada"):
                MERGER.load_memory(p)
            raw = self.memory(1,1,1.0,1)
            raw["imported_memories"] = {"not-a-sha": True}
            p.write_text(json.dumps(raw))
            with self.assertRaisesRegex(ValueError,"procedencia"):
                MERGER.load_memory(p)


if __name__ == "__main__":
    unittest.main()
