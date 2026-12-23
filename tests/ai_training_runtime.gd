extends Node
## Run only with a fresh isolated XDG_DATA_HOME and AI_RUNTIME_TEST=1.
var failures := 0


func expect(label: String, condition: bool) -> void:
	print("AI-RUNTIME ", label, ": ", condition)
	if not condition:
		failures += 1


func _ready() -> void:
	if OS.get_environment("AI_RUNTIME_TEST") != "1":
		push_error("Use isolated test data for AI runtime regression.")
		get_tree().quit(1)
		return
	var clean: Dictionary = AITraining._payload().duplicate(true)
	expect("fresh four real memories", clean.matches == 635 and clean.observations == 89056 and clean.neural_samples == 54059)
	expect("actual seed models retained", clean.neural_experts.size() == 4 and clean.neural_model_samples == 16790)
	var all_models: Array = []
	for expert in clean.neural_experts:
		all_models.append(expert.model)
	for path in AITraining.LEGACY_SEEDS:
		var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var present := false
		for model in all_models:
			if JSON.stringify(model) == JSON.stringify(source.neural_model):
				present = true
				break
		expect("source model and content identity " + path.get_file(), present and clean.imported_memories.has(FileAccess.get_sha256(path)))
	expect("bounded replay sampled", clean.replay_samples.size() > 11000 and clean.replay_samples.size() <= AITraining.MAX_REPLAY_SAMPLES)

	# Same bytes, new basename: zero inflation.
	var copy_path := "user://renamed-seed.json"
	var file := FileAccess.open(copy_path, FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes("res://memorias ia/Ia1.json"))
	file.close()
	expect("content duplicate under different path", AITraining.import_file(copy_path) and AITraining._payload() == clean)
	DirAccess.remove_absolute(copy_path)

	# Nested discovery includes future JSON, excludes other file types.
	var nested := "user://discovery-test/inner"
	DirAccess.make_dir_recursive_absolute(nested)
	file = FileAccess.open(nested.path_join("Extra.JSON"), FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	file = FileAccess.open(nested.path_join("ignore.txt"), FileAccess.WRITE)
	file.store_string("")
	file.close()
	var paths: Array[String] = []
	AITraining._collect_seed_paths("user://discovery-test", paths)
	expect("nested seed discovery", paths == [nested.path_join("Extra.JSON")])
	DirAccess.remove_absolute(nested.path_join("Extra.JSON"))
	DirAccess.remove_absolute(nested.path_join("ignore.txt"))
	DirAccess.remove_absolute(nested)
	DirAccess.remove_absolute("user://discovery-test")

	# Migrate the actual marker from old installs, without re-import.
	var old_format := clean.duplicate(true)
	old_format.erase("imported_memories")
	old_format.erase("neural_model_samples")
	# Simula la antigüedad: la red local y los expertos fueron adaptados,
	# y la memoria replay sólo retenía el último bloque.
	old_format.neural_model.b2 = clampf(float(old_format.neural_model.b2) + 0.2, -2.5, 2.5)
	for expert in old_format.neural_experts:
		expert.model.b2 = clampf(float(expert.model.b2) + 0.01, -2.5, 2.5)
	var last_source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://memorias ia/fight_clash_ai_training.json"))
	old_format.replay_samples = last_source.replay_samples
	var local_features: Array = []
	for i in range(AITraining.NN_INPUTS):
		local_features.append(-0.125)
	old_format.replay_samples.append({"x": local_features, "y": 0.1111})
	expect("legacy save fixture", AITraining._write_atomic(AITraining.SAVE_PATH, JSON.stringify(old_format), false))
	AITraining.load_local()
	AITraining._import_bundled_memories_once()
	expect("legacy marker migration avoids double count", AITraining.matches == clean.matches and AITraining.observations == clean.observations and AITraining.neural_samples == clean.neural_samples and AITraining.imported_memories.size() == 4)
	var refreshed := true
	for path in AITraining.LEGACY_SEEDS:
		var seed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var present := false
		for expert in AITraining.neural_experts:
			if JSON.stringify(expert.model) == JSON.stringify(seed.neural_model):
				present = true
		refreshed = refreshed and present
	var local_replay_found := false
	for sample in AITraining.replay_samples:
		if sample.x == local_features and is_equal_approx(float(sample.y), 0.1111):
			local_replay_found = true
			break
	expect("upgrade restores original frozen specialists and keeps local adaptive model", refreshed and AITraining.neural_model == old_format.neural_model and AITraining.neural_experts.size() <= AITraining.MAX_NEURAL_EXPERTS)
	expect("upgrade rebalances replay including a local observation", local_replay_found and AITraining.replay_samples.size() > 9000)

	# A combined export which includes known seeds gets new signals but cannot
	# blindly add counters from its already-incorporated history.
	# Deterministic repeated-pair learning: all outcomes change the estimate,
	# not just the last one. A different exact pair retains its own statistics.
	var exact := AITraining._key("arcano", "filo", "ataque_1")
	var unrelated := AITraining._key("arcano", "ingeniero", "ataque_1")
	var initial := AITraining._action_estimate(exact)
	var unrelated_before := AITraining._action_estimate(unrelated)
	for i in range(18):
		AITraining._observe_action(exact, "miss", -0.25)
		AITraining._observe_action(exact, "parry", -0.75)
	var after_errors := AITraining._action_estimate(exact)
	var prior_errors: Dictionary = AITraining.matchup_actions[exact].duplicate(true)
	for i in range(18):
		AITraining._observe_action(exact, "hit", 1.0)
	var after_success := AITraining._action_estimate(exact)
	expect("repeated mistakes reduce exact pair score and successes improve it", after_errors < initial and after_success > after_errors)
	expect("all old errors retained and unrelated pair unchanged", AITraining.matchup_actions[exact].misses == prior_errors.misses and AITraining.matchup_actions[exact].parries == prior_errors.parries and AITraining.matchup_actions[exact].hits == 18 and AITraining._action_estimate(unrelated) == unrelated_before)
	var pair_key := "arcano|filo"
	var saved_pair: Variant = AITraining.wins_by_character.get(pair_key, null)
	AITraining.wins_by_character[pair_key] = {"wins": 0, "losses": 40, "draws": 0}
	var new_move := AITraining.exploration_bonus("arcano", "filo", "ataque_2")
	var familiar := AITraining.exploration_bonus("arcano", "filo", "ataque_1")
	AITraining.wins_by_character[pair_key] = {"wins": 40, "losses": 0, "draws": 0}
	var winning_move := AITraining.exploration_bonus("arcano", "filo", "ataque_2")
	expect("loss history encourages viable unfamiliar choices, bounded", new_move > familiar and new_move > winning_move and new_move <= 3.0)
	if saved_pair == null:
		AITraining.wins_by_character.erase(pair_key)
	else:
		AITraining.wins_by_character[pair_key] = saved_pair
	var action_export := "user://cumulative-actions.json"
	expect("export cumulative matchup history", AITraining.export_file(action_export))
	var actions_before: Dictionary = AITraining.matchup_actions.duplicate(true)
	expect("replace retains exact matchup history", AITraining.import_file(action_export, false) and AITraining.matchup_actions == actions_before)
	AITraining.load_local()
	expect("reload retains same matchup action estimate", AITraining.matchup_actions == actions_before and is_equal_approx(AITraining._action_estimate(exact), after_success))
	DirAccess.remove_absolute(action_export)

	# Mirror rounds count both perspectives instead of overwriting one.
	Game.mode = "versus"
	Game.p1_id = "arcano"
	Game.p2_id = "arcano"
	var mirror = load("res://scripts/fight_screen.gd").new()
	add_child(mirror)
	mirror.set_physics_process(false)
	var mirror_key := "arcano|arcano"
	var prior: Dictionary = AITraining.wins_by_character.get(mirror_key, {"wins": 0, "losses": 0, "draws": 0}).duplicate(true)
	AITraining.record_round(mirror.f1, mirror.f2, 1)
	AITraining.record_round(mirror.f1, mirror.f2, 0)
	var mirror_after: Dictionary = AITraining.wins_by_character[mirror_key]
	expect("mirror round outcomes retain winner, loser and draws", int(mirror_after.wins) == int(prior.wins)+1 and int(mirror_after.losses) == int(prior.losses)+1 and int(mirror_after.draws) == int(prior.draws)+2)
	mirror.queue_free()
	await get_tree().process_frame

	var baseline: Dictionary = AITraining._payload().duplicate(true)
	var incoming := baseline.duplicate(true)
	incoming.matches += 10
	incoming.observations += 12
	incoming.neural_samples += 8
	incoming.neural_model_samples += 8
	incoming.neural_model.b2 = clampf(float(incoming.neural_model.b2) + 0.15, -2.5, 2.5)
	incoming.weights["__new__|filo|ataque_1"] = 4.0
	incoming.matchup_actions[exact].hits += 5
	incoming.matchup_actions[exact].hit_score_sum += 4.0
	var feature: Array = []
	for i in range(AITraining.NN_INPUTS):
		feature.append(-0.54321)
	incoming.replay_samples.append({"x": feature, "y": 0.123456})
	if incoming.replay_samples.size() > AITraining.MAX_REPLAY_SAMPLES:
		incoming.replay_samples.pop_front()
	var merge_path := "user://shared-history.json"
	expect("write overlapping export", AITraining._write_atomic(merge_path, JSON.stringify(incoming), false))
	var merged: bool = AITraining.import_file(merge_path)
	expect("overlap merges networks and novel signals without doubling counts", merged and AITraining.matches == incoming.matches and AITraining.observations == incoming.observations and AITraining.neural_samples == incoming.neural_samples and AITraining.weights.has("__new__|filo|ataque_1") and AITraining.matchup_actions[exact].hits == incoming.matchup_actions[exact].hits)
	var replay_found := false
	for sample in AITraining.replay_samples:
		if sample.x == feature and is_equal_approx(float(sample.y), 0.123456):
			replay_found = true
			break
	expect("new replay retained", replay_found)
	var merged_state: Dictionary = AITraining._payload().duplicate(true)
	expect("same merged export skipped", AITraining.import_file(merge_path) and AITraining._payload() == merged_state)

	# Saturation caps counters, not learning. Historical expert model remains
	# unchanged, adaptive model learns at and after the cap.
	var frozen := AITraining.neural_experts.duplicate(true)
	var adaptive := AITraining.neural_model.duplicate(true)
	AITraining.neural_samples = AITraining.MAX_NEURAL_SAMPLES
	AITraining.neural_model_samples = AITraining.MAX_NEURAL_SAMPLES
	AITraining.observations = AITraining.MAX_OBSERVATIONS
	AITraining._train_neural_features(feature, -1.0, true, true)
	expect("adaptive learning remains live at cap", AITraining.neural_model != adaptive and AITraining.neural_experts == frozen and AITraining.neural_samples == AITraining.MAX_NEURAL_SAMPLES and AITraining.neural_model_samples == AITraining.MAX_NEURAL_SAMPLES)
	expect("bounded replay after training", AITraining.replay_samples.size() <= AITraining.MAX_REPLAY_SAMPLES)
	var reservoir_state: Dictionary = AITraining._payload().duplicate(true)
	reservoir_state.replay_seen = 1000000
	# Ensure full buffer; duplicated samples are permitted in online reservoir.
	while reservoir_state.replay_samples.size() < AITraining.MAX_REPLAY_SAMPLES:
		reservoir_state.replay_samples.append(reservoir_state.replay_samples[0].duplicate(true))
	AITraining._apply_payload(reservoir_state)
	var oldest: Dictionary = AITraining.replay_samples[0].duplicate(true)
	AITraining._train_neural_features(feature, -0.5, true, true)
	var replay_after: Array = AITraining.replay_samples.duplicate(true)
	expect("reservoir does not always evict old observations", AITraining.replay_samples[0] == oldest and AITraining.replay_seen == 1000001)
	AITraining._apply_payload(reservoir_state)
	AITraining._train_neural_features(feature, -0.5, true, true)
	expect("reservoir deterministic after restore", AITraining.replay_samples == replay_after and AITraining.replay_seen == 1000001)

	# Save/restore snapshot, then force an atomic-write failure by making the
	# temporary path a directory. Both disk and in-memory payload must survive.
	AITraining._apply_payload(baseline)
	expect("restore baseline before failure test", AITraining.save_local())
	var previous_bytes := FileAccess.get_file_as_bytes(AITraining.SAVE_PATH)
	var previous: Dictionary = AITraining._payload().duplicate(true)
	var temp_path: String = AITraining.SAVE_PATH + ".fightclash.tmp"
	DirAccess.make_dir_absolute(temp_path)
	var rejected: bool = not AITraining.import_file(merge_path)
	expect("failed save rolls back RAM and disk", rejected and AITraining._payload() == previous and FileAccess.get_file_as_bytes(AITraining.SAVE_PATH) == previous_bytes)
	DirAccess.remove_absolute(temp_path)
	DirAccess.remove_absolute(merge_path)

	# The last good backup is retained when the primary is damaged.
	expect("create recovery copy", AITraining.save_local())
	file = FileAccess.open(AITraining.SAVE_PATH, FileAccess.WRITE)
	file.store_string('{"format":"bad"}')
	file.close()
	AITraining.load_local()
	expect("recover backup", AITraining._payload() == previous and not AITraining._local_save_blocked)
	expect("save after recovery", AITraining.save_local())
	var preserved := false
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with("ai_training.json.corrupt-"):
			preserved = true
			DirAccess.remove_absolute("user://".path_join(name))
	expect("damaged source preserved for diagnosis", preserved)

	# Counters and payload types in untrusted files are validated.
	var invalid := baseline.duplicate(true)
	invalid.matches = "123"
	expect("invalid string counter rejected", not AITraining._validated_payload(invalid))
	invalid.matches = 123
	invalid.imported_memories = {"abc": true}
	expect("invalid lineage rejected", not AITraining._validated_payload(invalid))
	print("AI RUNTIME OK" if failures == 0 else "AI RUNTIME FAIL " + str(failures))
	get_tree().quit(failures)
