extends Node
## Regression of presentation optimizations; no changes to gameplay/AI data quality.
var fails := 0
var stage_draws := 0
var fx_draws := 0
var guide_draws := 0

func check(label: String, ok: bool) -> void:
	print("  ", label, ": ", ok)
	if not ok:
		fails += 1

func old_score(model: Dictionary, x: Array) -> float:
	var hidden: Array = []
	for h in range(AITraining.NN_HIDDEN):
		var z := float(model.b1[h])
		for i in range(AITraining.NN_INPUTS):
			z += float(model.w1[h][i]) * float(x[i])
		hidden.append(tanh(z))
	var output := float(model.b2)
	for h in range(AITraining.NN_HIDDEN):
		output += float(model.w2[h]) * float(hidden[h])
	return clampf(tanh(output), -1.0, 1.0)

func old_train(model: Dictionary, x: Array, target: float) -> void:
	var hidden: Array = []
	for h in range(AITraining.NN_HIDDEN):
		var z := float(model.b1[h])
		for i in range(AITraining.NN_INPUTS):
			z += float(model.w1[h][i]) * float(x[i])
		hidden.append(tanh(z))
	var raw := float(model.b2)
	for h in range(AITraining.NN_HIDDEN):
		raw += float(model.w2[h]) * float(hidden[h])
	var prediction := tanh(raw)
	var delta := clampf(target - prediction, -1.5, 1.5) * (1.0 - prediction * prediction)
	var old_w2: Array = model.w2.duplicate()
	for h in range(AITraining.NN_HIDDEN):
		var grad_hidden := delta * float(old_w2[h]) * (1.0 - float(hidden[h]) * float(hidden[h]))
		model.w2[h] = clampf(float(model.w2[h]) + AITraining.NN_LEARNING_RATE * delta * float(hidden[h]), -2.5, 2.5)
		model.b1[h] = clampf(float(model.b1[h]) + AITraining.NN_LEARNING_RATE * grad_hidden, -2.5, 2.5)
		for i in range(AITraining.NN_INPUTS):
			model.w1[h][i] = clampf(float(model.w1[h][i]) + AITraining.NN_LEARNING_RATE * grad_hidden * float(x[i]), -2.5, 2.5)
	model.b2 = clampf(float(model.b2) + AITraining.NN_LEARNING_RATE * delta, -2.5, 2.5)

func old_order(parts: Array) -> Array:
	var ordered := []
	for z in range(-20, 21):
		for part in parts:
			if int(part.get("z_index", 0)) == z:
				ordered.append(part)
	return ordered

func _ai_and_parts() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 801
	var examples: Array = []
	for sample in range(64):
		var x: Array = []
		for i in range(AITraining.NN_INPUTS):
			x.append(random.randf_range(-1.0, 1.0))
		examples.append(x)
	var models: Array = [AITraining.neural_model]
	for expert in AITraining.neural_experts:
		models.append(expert.model)
	var exact := true
	for model in models:
		for x in examples:
			exact = exact and old_score(model, x) == AITraining._score_neural_model(model, x)
	check("Neural inference exact for all loaded models and 64 inputs", exact)
	var previous: Dictionary = AITraining.neural_model.duplicate(true)
	var optimized: Dictionary = previous.duplicate(true)
	var training_exact := true
	for i in range(256):
		var x: Array = examples[i % examples.size()]
		var target := random.randf_range(-1, 1)
		old_train(previous, x, target)
		AITraining._train_one_neural_model(optimized, x, target)
		training_exact = training_exact and previous == optimized
	check("256 learning updates produce the exact same weights", training_exact)
	var count := 10000
	var start := Time.get_ticks_usec()
	var sum_old := 0.0
	for i in range(count):
		sum_old += old_score(models[i % models.size()], examples[i % examples.size()])
	var old_usec := Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	var sum_new := 0.0
	for i in range(count):
		sum_new += AITraining._score_neural_model(models[i % models.size()], examples[i % examples.size()])
	var new_usec := Time.get_ticks_usec() - start
	check("Benchmark score checksum exact", sum_old == sum_new)
	print("BENCH AI ", count, " scores: old=", old_usec, " us optimized=", new_usec, " us")
	var parts := []
	for i in range(16):
		parts.append({"id": i, "z_index": (i * 17) % 12 - 5})
	parts.append({"id": 16, "z_index": 21})
	parts.append({"id": 17, "z_index": -21})
	var source_copy := parts.duplicate(true)
	check("Stable body-part ordering and out-of-range filtering", old_order(parts) == CharDB.body_parts_in_z_order(parts) and parts == source_copy)
	var sorted: Array = old_order(parts)
	start = Time.get_ticks_usec()
	for i in range(count):
		old_order(sorted)
	old_usec = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	for i in range(count):
		CharDB.body_parts_in_z_order(sorted)
	new_usec = Time.get_ticks_usec() - start
	print("BENCH sorted parts ", count, " calls: old=", old_usec, " us optimized=", new_usec, " us")
	start = Time.get_ticks_usec()
	for i in range(count):
		old_order(parts)
	old_usec = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	for i in range(count):
		CharDB.body_parts_in_z_order(parts)
	new_usec = Time.get_ticks_usec() - start
	print("BENCH unsorted parts ", count, " calls: old=", old_usec, " us optimized=", new_usec, " us")

func _display() -> void:
	var window: Window = get_window()
	var original_mode := window.content_scale_mode
	var original_size := window.content_scale_size
	var original_aspect := window.content_scale_aspect
	var previous_physics := Engine.physics_ticks_per_second
	Game.apply_optimized_display_profile(window, false)
	check("Desktop/normal Android profile unchanged", window.content_scale_mode == original_mode and window.content_scale_size == original_size)
	Game.apply_optimized_display_profile(window, true)
	check("TV/Lite use 1280x720 viewport, same aspect and physics ticks", window.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT and window.content_scale_size == Vector2i(1280, 720) and window.content_scale_aspect == original_aspect and Engine.physics_ticks_per_second == previous_physics)
	var stretch := window.get_stretch_transform()
	var logical := Vector2(640, 360)
	check("Viewport/input transform reversible at center and both corners", (stretch.affine_inverse() * (stretch * logical)).is_equal_approx(logical) and (stretch.affine_inverse() * (stretch * Vector2(1280, 720))).is_equal_approx(Vector2(1280,720)))
	window.content_scale_mode = original_mode
	window.content_scale_size = original_size

func _arena() -> void:
	Game.mode = "training"
	Game.p1_id = "arcano"
	Game.p2_id = "filo"
	Game.show_vs_intro = false
	Game.announcer = false
	Game.stage_id = "arena"
	Game.match_seed = 834
	var arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	arena.phase = "fight"
	arena.draw.connect(func(): stage_draws += 1)
	arena.fx.draw.connect(func(): fx_draws += 1)
	var guide: AimGuide
	for child in arena.get_children():
		if child is AimGuide:
			guide = child
	guide.draw.connect(func(): guide_draws += 1)
	# Initial draw then a frame of idle effects.
	await get_tree().process_frame
	await get_tree().process_frame
	var count_start := stage_draws
	var fx_start := fx_draws
	var guide_start := guide_draws
	var requests := 0
	for i in range(120):
		arena.tick_count = i
		arena.stage_tick_count = i
		if arena._stage_needs_redraw():
			requests += 1
			arena.queue_redraw()
		await get_tree().process_frame
	check("120 static arena ticks need at most one redraw", requests <= 1 and stage_draws - count_start <= 1)
	check("Empty FX and aim-guide skip redrawing", fx_draws == fx_start and guide_draws == guide_start)
	print("BENCH static arena 120 ticks: redraw requests=", requests, ", actual=", stage_draws-count_start, ", FX=", fx_draws-fx_start, ", aim=", guide_draws-guide_start)
	arena.set_stage_theme("sunset")
	check("Theme change invalidates arena", arena._stage_needs_redraw())
	check("Unchanged palette keeps cached commands", not arena._stage_needs_redraw())
	var old_stage: Dictionary = arena.stage
	arena.stage = old_stage.duplicate(true)
	arena.stage.platforms = [{"x": 300.0, "y": 300.0, "w": 120.0, "motion_x": 40.0}]
	check("Moving platform redraws every tick", arena._stage_needs_redraw() and arena._stage_needs_redraw())
	arena.stage = old_stage.duplicate(true)
	arena.stage.hazards = [{"period": 20}]
	check("Hazards always redraw", arena._stage_needs_redraw() and arena._stage_needs_redraw())
	arena.stage = old_stage
	arena.entities = [{"spec": {"domain": true}, "life": 10}]
	check("Animated domains always redraw", arena._stage_needs_redraw() and arena._stage_needs_redraw())
	arena.entities.clear()
	check("Last dynamic domain disappearance redraws once", arena._stage_needs_redraw() and not arena._stage_needs_redraw())
	arena.f1.state = Fighter.S.ATTACK
	arena.f1.attack = {"attack_backdrop": "impact"}
	check("Attack backdrop redraws every frame", arena._stage_needs_redraw() and arena._stage_needs_redraw())
	arena.f1.state = Fighter.S.IDLE
	arena.f1.attack = null
	check("Attack backdrop clears on its final frame", arena._stage_needs_redraw() and not arena._stage_needs_redraw())
	arena.f1.aim_guide = true
	guide._process(0)
	check("Active aim guide redraws", guide._had_guides)
	arena.f1.aim_guide = false
	guide._process(0)
	check("Inactive aim guide removes retained commands", not guide._had_guides)
	arena.sparks = [{"pos": Vector2.ZERO, "rad": 0.5, "t": 1, "dur": 2, "color": Color.WHITE, "text": ""}]
	check("Active particles/FX detected", arena.fx._has_effects())
	arena.sparks.clear()
	check("Cleared effects detected", not arena.fx._has_effects())
	arena.queue_free()
	await get_tree().process_frame

func _menu_cache() -> void:
	var menu = load("res://scripts/main.gd").new()
	add_child(menu)
	menu._swap_screen("fight")
	var old_ids := CharDB.ids()
	var skin := CharDB.get_skin_res("arcano", "default")
	var portrait := CharDB.get_portrait("arcano", "default")
	check("Battle skin cached", not CharDB._skin_cache.is_empty() and not skin.is_empty())
	menu._swap_screen("select")
	check("Leaving fight frees heavy skin/audio caches; roster and portrait retained", CharDB._skin_cache.is_empty() and CharDB._sound_cache.is_empty() and CharDB._music_cache.is_empty() and CharDB.ids() == old_ids and CharDB.get_portrait("arcano", "default") == portrait)
	var new_skin := CharDB.get_skin_res("arcano", "default")
	check("All animations reload intact after selection", skin.anims.keys() == new_skin.anims.keys() and skin.attacks.keys() == new_skin.attacks.keys())
	menu.queue_free()
	await get_tree().process_frame

func _ready() -> void:
	_ai_and_parts()
	_display()
	await _arena()
	await _menu_cache()
	print("MOBILE PERFORMANCE FAILS ", fails)
	get_tree().quit(fails)
