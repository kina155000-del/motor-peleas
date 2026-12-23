extends Node
## Cross-language compatibility: import the actual Python merger output in Godot
## and verify it survives full export, local save, and reload without losing data.
var failures := 0
func check(label: String, passed: bool) -> void:
	print(("PASS " if passed else "FAIL ") + label)
	if not passed:
		failures += 1


func _ready() -> void:
	var path := OS.get_environment("AI_MERGED_FILE")
	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("Missing AI_MERGED_FILE: supply an actual fused JSON from the external tool.")
		get_tree().quit(1)
		return
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var valid := AITraining._validated_payload(payload)
	check("external merger output passes the engine validator", valid)
	if not valid:
		get_tree().quit(1)
		return
	# Replacement is deliberate only in the temporary user:// profile used by CI.
	var imported := AITraining.import_file(path, false)
	check("external JSON imports into Godot", imported)
	if not imported:
		print(AITraining.last_error)
		get_tree().quit(1)
		return
	check("observations and matches preserved", AITraining.observations == int(payload.observations) and AITraining.matches == int(payload.matches))
	check("neural sample count preserved", AITraining.neural_samples == int(payload.neural_samples))
	check("all stored experts and replay rows preserved", AITraining.neural_experts.size() == payload.neural_experts.size() and AITraining.replay_samples.size() == payload.replay_samples.size())
	check("stored replay is bounded", AITraining.replay_samples.size() <= AITraining.MAX_REPLAY_SAMPLES)
	check("full historical replay counter preserved", AITraining.replay_seen == int(payload.replay_seen))
	check("matchup history records preserved", AITraining.matchup_actions.size() == payload.matchup_actions.size())
	for key in payload.matchup_actions:
		var expected: Dictionary = payload.matchup_actions[key]
		var actual: Dictionary = AITraining.matchup_actions.get(key, {})
		for field in ["hits", "blocks", "parries", "immune", "misses"]:
			check("matchup outcome count: " + field, int(actual.get(field, -1)) == int(expected[field]))
		check("matchup hit score", is_equal_approx(float(actual.get("hit_score_sum", -1.0)), float(expected.hit_score_sum)))

	check("stored neural models are valid", AITraining._valid_neural_model(AITraining.neural_model))
	for expert in AITraining.neural_experts:
		check("expert model valid and count normalized", AITraining._valid_neural_model(expert.model) and expert.samples is int)
	var export_path := "user://merged_memory_roundtrip.json"
	check("engine can re-export the fused memory", AITraining.export_file(export_path))
	var roundtrip: Variant = JSON.parse_string(FileAccess.get_file_as_string(export_path))
	check("re-export passes validation", AITraining._validated_payload(roundtrip))
	var restored := AITraining.import_file(export_path, false)
	check("re-export imports again", restored)
	AITraining.load_local()
	check("local load preserves fused training", AITraining.matches == int(payload.matches) and AITraining.neural_samples == int(payload.neural_samples) and AITraining.neural_experts.size() == payload.neural_experts.size() and AITraining.replay_seen == int(payload.replay_seen))
	# Exercise the user-facing import route on a duplicate, not just the
	# validator. It should display the no-op clearly and keep the counters.
	var settings = load("res://scripts/settings_screen.gd").new()
	add_child(settings)
	settings.import_mode = true
	var before := AITraining.matches
	settings._on_file_selected(export_path)
	check("settings explains duplicate import", "ya estaba integrado" in settings.status_label.text)
	check("same import via Settings does not inflate match count", AITraining.matches == before)
	settings._on_file_selected("user://missing_merged_test.json")
	check("settings displays import failure", not settings.status_label.text.is_empty())
	settings.queue_free()
	print("MERGED MEMORY IMPORT OK" if failures == 0 else "MERGED MEMORY IMPORT FAIL (%d)" % failures)
	get_tree().quit(failures)
