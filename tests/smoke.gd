extends Node
## Prueba de humo automática (se ejecuta en CI): importa el .CHA de ejemplo,
## simula combates completos NPC vs NPC y construye todas las pantallas.

func _ready() -> void:
	Game.victory_cinematic = false   # las pruebas de resultado esperan el menú inmediato
	Game.show_vs_intro = false
	Game.announcer = false
	Game.random_events = false # los eventos tienen su propia prueba
	var fails := _android_pages_test()

	# Las cuatro memorias incluidas deben estar fusionadas al arrancar el autoload.
	# Totales calculados a partir de los cuatro JSON versionados en res://memorias ia.
	var bundled_ai_ok: bool = AITraining.matches >= 635
	bundled_ai_ok = bundled_ai_ok and AITraining.observations >= 89056
	bundled_ai_ok = bundled_ai_ok and AITraining.neural_samples >= 54059
	bundled_ai_ok = bundled_ai_ok and AITraining.neural_experts.size() >= 3
	bundled_ai_ok = bundled_ai_ok and AITraining.replay_samples.size() <= AITraining.MAX_REPLAY_SAMPLES
	bundled_ai_ok = bundled_ai_ok and FileAccess.file_exists("user://ai_training_seed_imports.json")
	for source in AITraining.LEGACY_SEEDS:
		var digest := FileAccess.get_sha256(source)
		bundled_ai_ok = bundled_ai_ok and AITraining.imported_memories.has(digest)
	var initial_counts := [AITraining.matches, AITraining.observations, AITraining.neural_samples]
	AITraining._import_bundled_memories_once()
	bundled_ai_ok = bundled_ai_ok and initial_counts == [AITraining.matches, AITraining.observations, AITraining.neural_samples]
	print("memorias IA integradas: matches=", AITraining.matches, " observations=", AITraining.observations, " neural_samples=", AITraining.neural_samples, " experts=", AITraining.neural_experts.size(), " replay=", AITraining.replay_samples.size())
	fails += _ok("memorias IA incluidas: las cuatro se cargan, fusionan y registran sin exceder límites", bundled_ai_ok)

	var r := CharDB.import_cha("res://samples/sombra.cha")
	print("import sombra: ", r.ok, " ", r.error)
	if not r.ok:
		fails += 1

	# Un paquete con ruta peligrosa debe rechazarse
	var bad := CharDB._safe_path("../fuera.json")
	print("ruta peligrosa permitida: ", bad)
	if bad:
		fails += 1

	var ids := CharDB.ids()
	print("personajes: ", ids)
	if ids.size() < 4:
		fails += 1

	var combos := [["arcano", "filo"], ["filo", "sombra"], ["sombra", "arcano"], ["arcano", "arcano"], ["ingeniero", "filo"], ["arcano", "ingeniero"], ["ingeniero", "ingeniero"], ["operador", "filo"], ["ingeniero", "operador"]]
	for c in combos:
		Game.mode = "versus"
		Game.p1_id = c[0]
		Game.p2_id = c[1]
		var fight = load("res://scripts/fight_screen.gd").new()
		add_child(fight)
		fight.phase = "fight"
		var b1 := NpcBrain.new(11)
		var b2 := NpcBrain.new(22)
		var ticks := 0
		var hits_seen := 0
		var clash_seen := false
		var ents_seen := 0
		for i in range(4000):
			var in1 := b1.think(fight.f1, fight.f2)
			var in2 := b2.think(fight.f2, fight.f1)
			fight.f1.record_input(in1)
			fight.f2.record_input(in2)
			fight._fight_tick(in1, in2)
			ticks += 1
			ents_seen = maxi(ents_seen, fight.entities.size())
			if fight.f1.combo_t > 0 or fight.f2.combo_t > 0:
				hits_seen += 1
			clash_seen = clash_seen or not fight.projectile_clash_bursts.is_empty()
			if fight.phase != "fight":
				break
		print("combate %s vs %s: ticks=%d hp1=%d hp2=%d frames_con_combo=%d fase=%s" % [c[0], c[1], ticks, int(fight.f1.health), int(fight.f2.health), hits_seen, fight.phase])
		# Un espejo puede acabar exclusivamente por daño ambiental de choques;
		# no genera combos, pero sí debe producir daño real a ambos.
		if hits_seen == 0 and not (clash_seen and fight.f1.health < fight.f1.max_health and fight.f2.health < fight.f2.max_health):
			fails += 1
		if (c[0] == "ingeniero" or c[1] == "ingeniero") and ents_seen == 0:
			print("  el Ingeniero no creó ninguna entidad")
			fails += 1
		for k in range(3):
			await get_tree().process_frame
		fight.queue_free()
		await get_tree().process_frame

	# Matriz de compatibilidad: todos los cruces del roster. Cada cruce ejecuta
	# una muestra determinista de 120 ticks; las pruebas de combate dedicadas
	# cubren aparte las secuencias largas. Agrupar la limpieza evita miles de
	# cambios de frame en CI cuando hay muchos personajes importados.
	var matchup_count := 0
	var matchup_ok := true
	for left_id in ids:
		for right_id in ids:
			Game.mode = "versus"
			Game.p1_id = str(left_id)
			Game.p2_id = str(right_id)
			var matchup = load("res://scripts/fight_screen.gd").new()
			add_child(matchup)
			matchup.phase = "fight"
			var ai_left := NpcBrain.new(100 + matchup_count)
			var ai_right := NpcBrain.new(200 + matchup_count)
			for tick in range(120):
				var input_left := ai_left.think(matchup.f1, matchup.f2)
				var input_right := ai_right.think(matchup.f2, matchup.f1)
				matchup.f1.record_input(input_left)
				matchup.f2.record_input(input_right)
				matchup._fight_tick(input_left, input_right)
				if matchup.phase != "fight":
					break
			matchup_ok = matchup_ok and is_finite(matchup.f1.health) and is_finite(matchup.f2.health)
			matchup_ok = matchup_ok and matchup.f1.health >= 0.0 and matchup.f2.health >= 0.0
			matchup_ok = matchup_ok and matchup.f1.health <= matchup.f1.max_health and matchup.f2.health <= matchup.f2.max_health
			matchup_count += 1
			matchup.queue_free()
			if matchup_count % 8 == 0:
				await get_tree().process_frame
	await get_tree().process_frame
	print("matriz IA: ", matchup_count, " enfrentamientos; estados válidos=", matchup_ok)
	fails += _ok("IA adaptable: todos los cruces del roster completan simulación sin valores inválidos", matchup_ok and matchup_count == ids.size() * ids.size())

	# Vuelo genérico: cualquier personaje con flight=true debe despegar y perseguir
	# a un rival aéreo sin depender del ID especial de Superman.
	Game.mode = "versus"
	Game.p1_id = "arcano"
	Game.p2_id = "filo"
	var flight_fight = load("res://scripts/fight_screen.gd").new()
	add_child(flight_fight)
	flight_fight.phase = "fight"
	flight_fight.f1.data["flight"] = true
	flight_fight.f1.base_data["flight"] = true
	flight_fight.f2.flying = true
	flight_fight.f2.pos = flight_fight.f1.pos + Vector2(360.0, -210.0)
	var flight_start_y: float = float(flight_fight.f1.pos.y)
	var flight_brain := NpcBrain.new(771)
	for flight_tick in range(36):
		var flight_input := flight_brain.think(flight_fight.f1, flight_fight.f2)
		flight_fight.f1.record_input(flight_input)
		flight_fight._fight_tick(flight_input, {})
	var generic_flight_ok: bool = bool(flight_fight.f1.flying) and float(flight_fight.f1.pos.y) < flight_start_y - 20.0
	fails += _ok("IA de personaje flight=true despega y persigue a un rival aéreo", generic_flight_ok)
	var landing_fighter: Fighter = flight_fight.f1
	landing_fighter.state = Fighter.S.GUARD
	landing_fighter.flying = true
	for landing_tap in range(3):
		landing_fighter._flight_input({"down": true, "vertical": 1.0})
		landing_fighter._flight_input({"down": false, "vertical": 0.0})
	var landing_ok: bool = not landing_fighter.flying and landing_fighter.state != Fighter.S.GUARD and landing_fighter._drive == Vector2.ZERO and landing_fighter.vel.y >= 4.0
	fails += _ok("vuelo: aterrizar limpia la guardia persistente y devuelve la física normal", landing_ok)
	# Defensa desde las entradas reales de combate: suspensión, movimiento,
	# parry/bloqueo normales, recursos, sellado, IA y aterrizaje.
	flight_fight._start_round()
	flight_fight.phase = "fight"
	landing_fighter.data = landing_fighter.data.duplicate(true)
	landing_fighter.data["flight"] = true
	landing_fighter.flying = true
	landing_fighter.state = Fighter.S.AIR
	landing_fighter.pos = Vector2(400, 320)
	flight_fight.f2.pos = Vector2(850, 320)
	flight_fight.f2.flying = true
	landing_fighter.buffer.clear()
	var guard_origin := landing_fighter.pos
	var guard_input := {"shield": true}
	for i in range(15):
		landing_fighter.record_input(guard_input)
		flight_fight._fight_tick(guard_input, {})
	fails += _ok("vuelo: escudo sostenido sin gravedad ni pérdida de vuelo", landing_fighter.state == Fighter.S.GUARD and landing_fighter.flying and landing_fighter.pos.is_equal_approx(guard_origin))
	for i in range(10):
		var dpad_guard := {"shield":true,"shield_from_down":true,"down":true,"vertical":1.0}
		landing_fighter.record_input(dpad_guard)
		flight_fight._fight_tick(dpad_guard, {})
	fails += _ok("vuelo: escudo por doble abajo no provoca descenso involuntario", landing_fighter.state == Fighter.S.GUARD and landing_fighter.pos.is_equal_approx(guard_origin))
	# Restablecer la secuencia de pulsaciones antes del ensayo de aterrizaje.
	landing_fighter._drop_taps = 0
	landing_fighter._tap_left = 0
	var moving_guard := {"shield":true, "move":1.0, "vertical":-0.5}
	for i in range(8):
		landing_fighter.record_input(moving_guard)
		flight_fight._fight_tick(moving_guard, {})
	fails += _ok("vuelo: escudo permite movimiento horizontal y vertical", landing_fighter.state == Fighter.S.GUARD and landing_fighter.pos.x > guard_origin.x and landing_fighter.pos.y < guard_origin.y)
	var air_guard_hit: Dictionary = flight_fight.f2.data.slots.ataque_1.duplicate(true)
	air_guard_hit.damage = [{"type":"blunt","amount":40.0}]
	var hp_guard := landing_fighter.health
	var meter_guard := landing_fighter.guard_meter
	var air_result: String = flight_fight._apply_hit(flight_fight.f2, landing_fighter, air_guard_hit, -landing_fighter.facing, false)
	fails += _ok("vuelo: daño frontal usa escudo real y consume medidor", air_result == "block" and landing_fighter.health <= hp_guard and landing_fighter.guard_meter < meter_guard and landing_fighter.flying)
	flight_fight.hitstop = 0
	landing_fighter.record_input({})
	flight_fight._fight_tick({}, {})
	fails += _ok("vuelo: soltar escudo vuelve a AIR sin caer", landing_fighter.state == Fighter.S.AIR and landing_fighter.flying)
	landing_fighter.guard_meter = float(landing_fighter.data.slots.escudo.meter)
	flight_fight._fight_tick(guard_input, {})
	var cpu_guard := NpcBrain.new(777)
	cpu_guard.focus_seq = -1
	cpu_guard.guard_t = 10
	fails += _ok("vuelo: IA mantiene defensa aérea", bool(cpu_guard.think(landing_fighter, flight_fight.f2).shield))
	landing_fighter.guard_meter = 0.0
	flight_fight._fight_tick(guard_input, {})
	fails += _ok("vuelo: medidor vacío desactiva escudo sin cancelar vuelo", landing_fighter.state == Fighter.S.AIR and landing_fighter.flying)
	landing_fighter.guard_meter = float(landing_fighter.data.slots.escudo.meter)
	flight_fight._fight_tick(guard_input, {})
	landing_fighter.add_status("seal", 60, 1.0)
	flight_fight._fight_tick(guard_input, {})
	fails += _ok("vuelo: sellado desactiva guardia", landing_fighter.state == Fighter.S.AIR and landing_fighter.flying)
	landing_fighter.status.erase("seal")
	landing_fighter.data.slots.escudo.anchor = true
	flight_fight._fight_tick(guard_input, {})
	guard_origin = landing_fighter.pos
	flight_fight._fight_tick(moving_guard, {})
	fails += _ok("vuelo: escudo anclado mantiene su inmovilidad", landing_fighter.guard_anchored() and landing_fighter.pos.is_equal_approx(guard_origin))
	for i in range(3):
		flight_fight._fight_tick({"shield":true,"down":true,"vertical":1.0}, {})
		flight_fight._fight_tick(guard_input, {})
	fails += _ok("vuelo: aterrizaje deliberado libera anclaje y guardia aérea", not landing_fighter.flying and not landing_fighter.guard_anchored() and landing_fighter.pos.y > guard_origin.y)
	landing_fighter.pos = Vector2(400, 300)
	landing_fighter.state = Fighter.S.AIR
	landing_fighter.vel = Vector2.ZERO
	flight_fight._fight_tick(guard_input, {})
	fails += _ok("salto y caída normales no habilitan guardia aérea", landing_fighter.state == Fighter.S.AIR and not landing_fighter.flying)

	flight_fight.queue_free()
	await get_tree().process_frame

	# Verifica el cableado real del modo de observación: dos cerebros independientes.
	Game.mode = "ai_vs_ai"
	Game.p1_id = str(ids[0])
	Game.p2_id = str(ids[ids.size() - 1])
	var spectator_fight = load("res://scripts/fight_screen.gd").new()
	add_child(spectator_fight)
	var ai_mode_ok: bool = spectator_fight.brain1 != null and spectator_fight.brain != null
	if ai_mode_ok:
		var left_input: Dictionary = spectator_fight.brain1.think(spectator_fight.f1, spectator_fight.f2)
		var right_input: Dictionary = spectator_fight.brain.think(spectator_fight.f2, spectator_fight.f1)
		ai_mode_ok = left_input.has("move") and right_input.has("move")
	fails += _ok("modo IA vs IA: ambos luchadores reciben cerebros independientes", ai_mode_ok)
	var neural_before := AITraining.neural_samples
	var neural_value := AITraining.neural_score(spectator_fight.f1, spectator_fight.f2, "ataque_1")
	AITraining.observe_attack(spectator_fight.f1, spectator_fight.f2, "ataque_1", 35.0, "hit")
	AITraining.observe_attack(spectator_fight.f1, spectator_fight.f2, "ataque_1", 0.0, "miss")
	var neural_after := AITraining.neural_score(spectator_fight.f1, spectator_fight.f2, "ataque_1")
	var neural_ok: bool = is_finite(neural_value) and is_finite(neural_after) and AITraining.neural_samples == neural_before + 2
	var neural_payload: Dictionary = AITraining._payload()
	neural_ok = neural_ok and neural_payload.has("neural_model") and neural_payload.has("neural_samples") and neural_payload.has("neural_experts") and neural_payload.has("replay_samples") and AITraining.replay_samples.size() > 0
	neural_ok = neural_ok and int(neural_payload.get("version", 0)) == 2 and AITraining._validated_payload(neural_payload)
	fails += _ok("red neuronal: predice acciones, aprende de impactos y conserva pesos persistentes", neural_ok)
	var capped_snapshot := _snapshot_ai_training()
	AITraining.observations = AITraining.MAX_OBSERVATIONS
	AITraining.neural_samples = AITraining.MAX_NEURAL_SAMPLES
	AITraining.neural_model_samples = AITraining.MAX_NEURAL_SAMPLES
	var adaptive_before := AITraining.neural_model.duplicate(true)
	var experts_before := AITraining.neural_experts.duplicate(true)
	var actions_before := AITraining.matchup_actions.duplicate(true)
	AITraining.observe_attack(spectator_fight.f1, spectator_fight.f2, "ataque_1", 0.0, "miss")
	var cap_ok: bool = AITraining.neural_model != adaptive_before and AITraining.neural_experts == experts_before and AITraining.matchup_actions != actions_before
	cap_ok = cap_ok and AITraining.neural_samples == AITraining.MAX_NEURAL_SAMPLES and AITraining.observations == AITraining.MAX_OBSERVATIONS
	_restore_ai_training(capped_snapshot)
	fails += _ok("memoria IA: el tope de contadores no detiene aprendizaje adaptativo ni destruye expertos", cap_ok)
	# Integral JSON numbers must round-trip without weakening validation.
	var count_payload: Dictionary = neural_payload.duplicate(true)
	count_payload["neural_experts"] = [{"model": neural_payload.neural_model.duplicate(true), "samples": 17}]
	count_payload["neural_samples"] = 17
	count_payload["neural_model_samples"] = 17
	var count_roundtrip: Variant = JSON.parse_string(JSON.stringify(count_payload))
	var count_ok: bool = AITraining._validated_payload(count_payload) and AITraining._validated_payload(count_roundtrip)
	for invalid_count in [-1, 1.5, AITraining.MAX_NEURAL_SAMPLES + 1, "17", true, NAN, INF]:
		var invalid_payload: Dictionary = count_payload.duplicate(true)
		invalid_payload.neural_experts[0].samples = invalid_count
		count_ok = count_ok and not AITraining._validated_payload(invalid_payload)
		invalid_payload.neural_experts[0].samples = 17
		invalid_payload.neural_samples = invalid_count
		count_ok = count_ok and not AITraining._validated_payload(invalid_payload)
		invalid_payload.neural_samples = 17
		invalid_payload.neural_model_samples = invalid_count
		count_ok = count_ok and not AITraining._validated_payload(invalid_payload)
	fails += _ok("memoria IA: conteos enteros sobreviven JSON; rechaza fracciones, tipos no numéricos y fuera de rango", count_ok)
	var fusion_snapshot := _snapshot_ai_training()
	var fusion_payload: Dictionary = AITraining._payload().duplicate(true)
	var fusion_features: Array = []
	for feature_index in range(AITraining.NN_INPUTS):
		fusion_features.append(0.35 if feature_index % 2 == 0 else -0.2)
	fusion_payload["neural_samples"] = mini(AITraining.MAX_NEURAL_SAMPLES, int(fusion_payload.neural_samples) + 1)
	fusion_payload["neural_model"]["b2"] = clampf(float(fusion_payload.neural_model.b2) + 0.1, -2.5, 2.5)
	# Mantener el límite del formato: las memorias iniciales ya pueden llenar el buffer.
	if fusion_payload["replay_samples"].size() >= AITraining.MAX_REPLAY_SAMPLES:
		fusion_payload["replay_samples"].pop_front()
	fusion_payload["replay_samples"].append({"x": fusion_features, "y": -0.4})
	fusion_payload["weights"]["__fusion_test__|filo|ataque_3"] = 2.0
	var fusion_path := "user://ai_memory_fusion_smoke.json"
	var fusion_file := FileAccess.open(fusion_path, FileAccess.WRITE)
	var fusion_written := fusion_file != null
	if fusion_written:
		fusion_file.store_string(JSON.stringify(fusion_payload))
		fusion_file.close()
	var fusion_roundtrip: Variant = JSON.parse_string(JSON.stringify(fusion_payload))
	print("fusión interna validación: payload=", AITraining._validated_payload(fusion_payload), " roundtrip=", AITraining._validated_payload(fusion_roundtrip), " replay=", fusion_payload["replay_samples"].size(), "/", AITraining.MAX_REPLAY_SAMPLES, " expertos=", fusion_payload["neural_experts"].size(), "/", AITraining.MAX_NEURAL_EXPERTS, " modelo=", AITraining._valid_neural_model(fusion_payload["neural_model"]))
	if fusion_roundtrip is Dictionary:
		var rt_experts: Array = fusion_roundtrip.get("neural_experts", [])
		var rt_replay: Array = fusion_roundtrip.get("replay_samples", [])
		var rt_bad_expert := ""
		for expert_index in range(rt_experts.size()):
			var rt_expert: Variant = rt_experts[expert_index]
			if not rt_expert is Dictionary or not AITraining._valid_neural_model(rt_expert.get("model", {})) or not AITraining._valid_sample_count(rt_expert.get("samples", 0)):
				rt_bad_expert = str(expert_index) + ":" + str(rt_expert)
				break
		var rt_bad_replay := ""
		for replay_index in range(rt_replay.size()):
			var rt_sample: Variant = rt_replay[replay_index]
			if not rt_sample is Dictionary or not rt_sample.get("x", null) is Array or rt_sample.get("x", []).size() != AITraining.NN_INPUTS:
				rt_bad_replay = str(replay_index) + ":" + str(rt_sample)
				break
			for rt_feature in rt_sample.x:
				if not (rt_feature is int or rt_feature is float) or not is_finite(float(rt_feature)) or absf(float(rt_feature)) > 2.0:
					rt_bad_replay = str(replay_index) + ":feature=" + str(rt_feature)
				break
			if not (rt_sample.get("y", null) is int or rt_sample.get("y", null) is float) or not is_finite(float(rt_sample.get("y", 0.0))) or absf(float(rt_sample.get("y", 0.0))) > 1.0:
				rt_bad_replay = str(replay_index) + ":target=" + str(rt_sample.get("y", null))
				break
		print("fusión roundtrip diagnóstico: format=", fusion_roundtrip.get("format", ""), " version=", fusion_roundtrip.get("version", 0), " model=", AITraining._valid_neural_model(fusion_roundtrip.get("neural_model", {})), " experts=", rt_experts.size(), " bad_expert=", rt_bad_expert, " replay=", rt_replay.size(), " bad_replay=", rt_bad_replay, " weights_type=", typeof(fusion_roundtrip.get("weights", null)), " wins_type=", typeof(fusion_roundtrip.get("wins_by_character", null)), " observations=", fusion_roundtrip.get("observations", null), " matches=", fusion_roundtrip.get("matches", null))
	var fusion_imported := fusion_written and AITraining.import_file(fusion_path, true)
	var imported_counts := [AITraining.matches, AITraining.observations, AITraining.neural_samples]
	var duplicate_ok := fusion_imported and AITraining.import_file(fusion_path, true) and imported_counts == [AITraining.matches, AITraining.observations, AITraining.neural_samples]
	fails += _ok("memoria IA: una importación exacta repetida conserva los contadores", duplicate_ok)
	var fusion_replay_found := false
	for imported_sample in AITraining.replay_samples:
		if imported_sample is Dictionary and imported_sample.get("y", 0.0) == -0.4 and imported_sample.get("x", []) == fusion_features:
			fusion_replay_found = true
			break
	var fusion_ok: bool = bool(fusion_imported) and AITraining.weights.has("__fusion_test__|filo|ataque_3") and fusion_replay_found and AITraining.neural_experts.size() >= 1
	print("fusión interna diagnóstico: importado=", fusion_imported, " peso=", AITraining.weights.has("__fusion_test__|filo|ataque_3"), " replay_nuevo=", fusion_replay_found, " expertos=", AITraining.neural_experts.size(), " error=", AITraining.last_error)
	_restore_ai_training(fusion_snapshot)
	if FileAccess.file_exists(fusion_path):
		DirAccess.remove_absolute(fusion_path)
	fails += _ok("fusión interna: importa experiencias neuronales y memoria táctica sin perder la memoria original", fusion_ok)
	var influence_ok: bool = AITraining.neural_influence() >= 0.0 and AITraining.neural_influence() <= 1.0
	var matchup_test_key := AITraining._key("*", "filo", "ataque_2")
	var old_matchup_value: Variant = AITraining.weights.get(matchup_test_key, null)
	var saved_matchup_actions := AITraining.matchup_actions.duplicate(true)
	AITraining.matchup_actions.erase(matchup_test_key)
	var other_keys := [AITraining._key("arcano", "filo", "ataque_2"), AITraining._key("*", "*", "ataque_2")]
	var other_values: Dictionary = {}
	for k in other_keys:
		AITraining.matchup_actions.erase(k)
		if AITraining.weights.has(k):
			other_values[k] = AITraining.weights[k]
			AITraining.weights.erase(k)
	AITraining.weights[matchup_test_key] = 8.0
	var matchup_bias: float = AITraining.action_bias("arcano", "filo", "ataque_2")
	influence_ok = influence_ok and matchup_bias > 0.0
	if old_matchup_value == null:
		AITraining.weights.erase(matchup_test_key)
	else:
		AITraining.weights[matchup_test_key] = old_matchup_value
	AITraining.weights.merge(other_values, true)
	AITraining.matchup_actions = saved_matchup_actions
	fails += _ok("IA combinada: la influencia neuronal está limitada y la memoria se adapta al rival", influence_ok)
	var defense_key := AITraining._key("arcano", "filo", "defense")
	var defense_opponent_key := AITraining._key("*", "filo", "defense")
	var defense_global_key := AITraining._key("*", "*", "defense")
	var old_defense_value: Variant = AITraining.weights.get(defense_key, null)
	var old_defense_opponent: Variant = AITraining.weights.get(defense_opponent_key, null)
	var old_defense_global: Variant = AITraining.weights.get(defense_global_key, null)
	var old_defense_observations := AITraining.observations
	var old_defense_actions := AITraining.matchup_actions.duplicate(true)
	AITraining.observe_defense(spectator_fight.f1, spectator_fight.f2, "parry")
	var defense_learning_ok := AITraining.defense_bias("arcano", "filo") > 0.0
	if old_defense_value == null:
		AITraining.weights.erase(defense_key)
	else:
		AITraining.weights[defense_key] = old_defense_value
	if old_defense_opponent == null:
		AITraining.weights.erase(defense_opponent_key)
	else:
		AITraining.weights[defense_opponent_key] = old_defense_opponent
	if old_defense_global == null:
		AITraining.weights.erase(defense_global_key)
	else:
		AITraining.weights[defense_global_key] = old_defense_global
	AITraining.observations = old_defense_observations
	AITraining.matchup_actions = old_defense_actions
	fails += _ok("memoria defensiva: aprende parries y conserva patrones por rival", defense_learning_ok)
	var enemy_id := str(spectator_fight.f2.base_data.get("id", ""))
	var defender_id := str(spectator_fight.f1.base_data.get("id", ""))
	var enemy_key := AITraining._key(enemy_id, defender_id, "ataque_1")
	var enemy_general_key := AITraining._key("*", defender_id, "ataque_1")
	var global_attack_key := AITraining._key("*", "*", "ataque_1")
	var old_enemy: Variant = AITraining.weights.get(enemy_key, null)
	var old_enemy_general: Variant = AITraining.weights.get(enemy_general_key, null)
	var old_global_attack: Variant = AITraining.weights.get(global_attack_key, null)
	AITraining.weights[enemy_key] = 18.0
	AITraining.weights[enemy_general_key] = 18.0
	AITraining.weights[global_attack_key] = 18.0
	var saved_attack_actions := AITraining.matchup_actions.duplicate(true)
	for key in [enemy_key, enemy_general_key, global_attack_key]:
		AITraining.matchup_actions.erase(key)
	spectator_fight.f2.state = Fighter.S.ATTACK
	spectator_fight.f2.slot_in_use = "ataque_1"
	var adaptive_brain := NpcBrain.new(909)
	adaptive_brain._update_read(spectator_fight.f1, spectator_fight.f2, 120.0)
	var adaptive_defense_ok: bool = adaptive_brain.opponent_pressure > 0.8
	# La misma decisión debe funcionar con historia nueva, no sólo pesos legado.
	for key in [enemy_key, enemy_general_key, global_attack_key]:
		AITraining.weights.erase(key)
		for i in range(32):
			AITraining._observe_action(key, "hit", 1.0)
	var learned_brain := NpcBrain.new(909)
	learned_brain._update_read(spectator_fight.f1, spectator_fight.f2, 120.0)
	adaptive_defense_ok = adaptive_defense_ok and learned_brain.opponent_pressure > 0.8
	AITraining.matchup_actions = saved_attack_actions
	if old_enemy == null:
		AITraining.weights.erase(enemy_key)
	else:
		AITraining.weights[enemy_key] = old_enemy
	if old_enemy_general == null:
		AITraining.weights.erase(enemy_general_key)
	else:
		AITraining.weights[enemy_general_key] = old_enemy_general
	if old_global_attack == null:
		AITraining.weights.erase(global_attack_key)
	else:
		AITraining.weights[global_attack_key] = old_global_attack
	spectator_fight.f2.state = Fighter.S.IDLE
	spectator_fight.f2.slot_in_use = ""
	fails += _ok("IA combinada: reconoce ataques eficaces del rival y adapta la defensa", adaptive_defense_ok)
	var tournament_pair: Dictionary = AITraining.start_tournament(ids)
	var tournament_start_ok: bool = not tournament_pair.is_empty() and tournament_pair.p1_id != tournament_pair.p2_id
	var tournament_result: Dictionary = AITraining.record_tournament_round(spectator_fight.f1, spectator_fight.f2, 1, ids)
	var tournament_save := FileAccess.open(AITraining.SAVE_PATH, FileAccess.READ)
	var tournament_payload: Variant = JSON.parse_string(tournament_save.get_as_text()) if tournament_save != null else {}
	if tournament_save != null:
		tournament_save.close()
	var tournament_flow_ok: bool = tournament_result.get("p1_id", "") == str(spectator_fight.f1.base_data.get("id", "")) and tournament_result.get("p2_id", "") != tournament_result.get("p1_id", "")
	var tournament_persist_ok: bool = tournament_payload is Dictionary and bool(tournament_payload.get("tournament", {}).get("active", false)) and int(tournament_payload.get("tournament", {}).get("rounds", 0)) == 1
	fails += _ok("torneo IA: elige dos personajes distintos y al azar", tournament_start_ok)
	fails += _ok("torneo IA: el ganador avanza y recibe un rival distinto", tournament_flow_ok)
	fails += _ok("torneo IA: guarda campeón, ronda y progreso tras cada combate", tournament_persist_ok)
	AITraining.stop_tournament()
	var tournament_pair_2: Dictionary = AITraining.start_tournament(ids)
	Game.mode = "ai_tournament"
	Game.p1_id = str(tournament_pair_2.get("p1_id", ""))
	Game.p2_id = str(tournament_pair_2.get("p2_id", ""))
	var tournament_fight = load("res://scripts/fight_screen.gd").new()
	add_child(tournament_fight)
	var tournament_mode_ok: bool = tournament_fight.brain1 != null and tournament_fight.brain != null
	tournament_mode_ok = tournament_mode_ok and Game.p1_id != Game.p2_id and Game.rounds_to_win == 1 and Game.stage_id == "random"
	fails += _ok("TORNEO IA: inicia dos cerebros, un solo round y escenario aleatorio", tournament_mode_ok)
	tournament_fight.queue_free()
	await get_tree().process_frame
	AITraining.stop_tournament()
	Game.mode = "ai_vs_ai"
	fails += _ok("modo IA vs IA: no muestra el panel de laboratorio que tapa el combate", spectator_fight.ai_lab_panel == null and spectator_fight.ai_lab_stats == null)
	var stage_before: String = spectator_fight.stage_theme
	spectator_fight._cycle_ai_stage()
	fails += _ok("laboratorio IA: selector de escenario cambia el fondo", spectator_fight.stage_theme != stage_before)
	# La velocidad acelerada se aplica a la simulación, no a los audios de entrada.
	spectator_fight._stop_intro_audio()
	spectator_fight._presentation_pending = false
	spectator_fight.phase = "fight"
	spectator_fight._set_ai_speed(2)
	fails += _ok("laboratorio IA: velocidad x2 aplicada durante combate", is_equal_approx(Engine.time_scale, 2.0))
	spectator_fight._toggle_ai_pause()
	var paused_ok: bool = get_tree().paused
	spectator_fight._toggle_ai_pause()
	fails += _ok("laboratorio IA: pausa y reanudación", paused_ok and not get_tree().paused)
	spectator_fight._set_ai_speed(1)
	spectator_fight.queue_free()
	await get_tree().process_frame


	# Metamorfo: cuatro fases con skins, siluetas, ataques y ultis de transición.
	var meta = CharDB.get_character("metamorfo")
	var meta_ok: bool = meta != null and meta.phases.size() == 3
	if meta_ok:
		Game.mode = "versus"
		Game.p1_id = "metamorfo"
		Game.p2_id = "filo"
		var mf = load("res://scripts/fight_screen.gd").new()
		add_child(mf)
		var base_attack_id: String = mf.f1.data.slots.ataque_1.id
		meta_ok = mf.f1.set_phase("ignicion") and mf.f1.data.slots.ataque_1.id == "garra_solar"
		meta_ok = meta_ok and mf.f1.skin.id == "ignicion" and mf.f1.skin.color == Color("#ff7048")
		meta_ok = meta_ok and mf.f1.set_phase("tempestad") and mf.f1.skin.id == "tempestad" and mf.f1.data.slots.ataque_1.id == "lanza_ciclon"
		meta_ok = meta_ok and mf.f1.set_phase("abismo") and mf.f1.skin.id == "abismo" and mf.f1.data.slots.ataque_1.id == "desgarro_vacio"
		meta_ok = meta_ok and mf.f1.set_phase("base") and mf.f1.data.slots.ataque_1.id == base_attack_id
		mf.queue_free()
		await get_tree().process_frame
	fails += _ok("Metamorfo: 4 fases, skin, silueta y arsenal distintos con ciclo completo", meta_ok)

	# La fase elegida desde selección debe aplicarse al comenzar y mantenerse tras cada ronda.
	Game.mode = "versus"
	Game.p1_id = "metamorfo"
	Game.p2_id = "filo"
	Game.p1_phase = "tempestad"
	Game.p2_phase = "base"
	var initial_phase_fight = load("res://scripts/fight_screen.gd").new()
	add_child(initial_phase_fight)
	var initial_phase_ok: bool = initial_phase_fight.f1.phase_id == "tempestad"
	initial_phase_ok = initial_phase_ok and initial_phase_fight.f1.data.slots.ataque_1.id == "lanza_ciclon"
	initial_phase_fight.round_no = 2
	initial_phase_fight._start_round()
	initial_phase_ok = initial_phase_ok and initial_phase_fight.f1.phase_id == "tempestad"
	fails += _ok("fase elegida al inicio se aplica y conserva en las rondas siguientes", initial_phase_ok)
	initial_phase_fight.queue_free()
	await get_tree().process_frame
	Game.p1_phase = "base"
	Game.p2_phase = "base"

	# Campo de entrenamiento: el muñeco no se mueve, no ataca y recupera toda su vida al recibir daño.
	Game.mode = "training"
	Game.p1_id = "metamorfo"
	Game.p2_id = "filo"
	var dummy_fight = load("res://scripts/fight_screen.gd").new()
	add_child(dummy_fight)
	var dummy_pos: Vector2 = dummy_fight.f2.pos
	dummy_fight.f2.health = 1.0
	dummy_fight.f2.tick({"move": 1.0, "a1": true, "ulti": true})
	var dummy_still: bool = dummy_fight.f2.training_dummy and dummy_fight.f2.pos == dummy_pos and dummy_fight.f2.state == Fighter.S.IDLE
	var dummy_hit: String = dummy_fight._apply_hit(dummy_fight.f1, dummy_fight.f2, dummy_fight.f1.data.slots.ataque_1, 1, false)
	var dummy_infinite: bool = dummy_hit == "hit" and is_equal_approx(dummy_fight.f2.health, dummy_fight.f2.max_health) and dummy_fight.f2.pos == dummy_pos
	fails += _ok("entrenamiento: NPC inmóvil, pasivo y con vida infinita", dummy_still and dummy_infinite)
	dummy_fight.queue_free()
	await get_tree().process_frame

	fails += await _entity_tests()
	fails += await _phase1_regression_tests()
	fails += await _visual_tests()
	fails += await _random_copy_tests()
	fails += await _complex_copy_tests()
	fails += await _mirror_stats_tests()
	fails += await _round_protection_tests()
	fails += await _absolute_phase_tests()
	fails += await _animated_rig_invulnerable_summons_tests()
	fails += await _attack_cycle_tests()
	fails += await _test_hazard_maps()
	fails += await _test_victory()
	fails += await _hover_slam_tests()
	fails += await _ultimate_special_tests()
	fails += await _meteor_storm_tests()
	fails += await _reflect_guard_tests()
	fails += await _asset_tests()
	fails += await _mod_tests()
	fails += await _stage_tests()
	fails += await _palito_tests()
	fails += await _claudius_tests()
	fails += _diagnose_tests()

	# Dos mandos: cada uno se une a un lado y mueve solo su selección.
	Game.mode = "versus"
	Controls.slot = {1: -1, 2: -1}
	var pads = load("res://scripts/select_screen.gd").new()
	add_child(pads)
	await get_tree().process_frame
	var send := func(dev: int, button: int, down: bool):
		var ev := InputEventJoypadButton.new()
		ev.device = dev
		ev.button_index = button
		ev.pressed = down
		pads._input(ev)
	# Un toque completo, como un mando real: pulsar y soltar.
	var press := func(dev: int, button: int):
		send.call(dev, button, true)
		send.call(dev, button, false)
	# En la CI no hay mandos físicos: se asignan los lados a mano.
	Controls.claim_pad(1, 0)
	Controls.claim_pad(2, 1)
	var i1: int = pads.idx[1]
	var i2: int = pads.idx[2]
	press.call(0, JOY_BUTTON_DPAD_RIGHT)
	fails += _ok("mandos: J1 mueve solo su lado", pads.idx[1] != i1 and pads.idx[2] == i2)
	i1 = pads.idx[1]
	press.call(1, JOY_BUTTON_DPAD_LEFT)
	fails += _ok("mandos: J2 mueve solo su lado", pads.idx[2] != i2 and pads.idx[1] == i1)
	press.call(0, JOY_BUTTON_A)
	press.call(1, JOY_BUTTON_A)
	fails += _ok("mandos: A marca listo a cada jugador", pads.ready_flag[1] and pads.ready_flag[2])
	press.call(1, JOY_BUTTON_B)
	fails += _ok("mandos: B cancela solo al que lo pulsa", pads.ready_flag[1] and not pads.ready_flag[2])
	# Palito: skin, color de la lista y color mezclado, todo con el mando.
	var shown: Array = pads._ids().map(func(id): return CharDB._menu_key(str(CharDB.get_character(id).name)))
	var sorted_names: Array = shown.duplicate()
	sorted_names.sort_custom(func(a, b): return str(a).naturalnocasecmp_to(str(b)) < 0)
	fails += _ok("selector: personajes en orden alfabético", shown == sorted_names)
	pads.idx[2] = CharDB.menu_ids().find("palito")
	pads.skin_i[2] = 0
	pads._refresh()
	press.call(1, JOY_BUTTON_Y)
	press.call(1, JOY_BUTTON_DPAD_RIGHT)
	fails += _ok("selección: se navega hasta la skin y se cambia", pads.row[2] == 1 and pads.skin_i[2] == 1)
	press.call(1, JOY_BUTTON_DPAD_DOWN)
	press.call(1, JOY_BUTTON_A)
	press.call(1, JOY_BUTTON_DPAD_RIGHT)
	press.call(1, JOY_BUTTON_DPAD_RIGHT)
	press.call(1, JOY_BUTTON_A)
	fails += _ok("color a tu gusto: se mezcla y se guarda (%s)" % pads.color_sel[2], Color.html_is_valid(pads.color_sel[2]) and pads.SWATCHES.find(pads.color_sel[2]) < 0 and pads.mixer[2].is_empty())
	press.call(1, JOY_BUTTON_DPAD_DOWN)
	press.call(1, JOY_BUTTON_A)
	press.call(1, JOY_BUTTON_DPAD_UP)
	fails += _ok("selección: desde listo se puede volver a los botones", not pads.ready_flag[2] and pads.row[2] == 2)
	press.call(1, JOY_BUTTON_B)
	press.call(1, JOY_BUTTON_B)
	fails += _ok("selección: B vuelve al luchador y luego abre el menú", pads.row[2] == 0 and pads.cursor[2] == 0)
	press.call(1, JOY_BUTTON_B)
	var before_hold: int = pads.idx[2]
	send.call(1, JOY_BUTTON_DPAD_RIGHT, true)
	pads._repeat(0.5)
	pads._repeat(0.2)
	send.call(1, JOY_BUTTON_DPAD_RIGHT, false)
	pads._repeat(1.0)
	fails += _ok("selección: mantener ← → pasa varios luchadores", posmod(pads.idx[2] - before_hold, CharDB.ids().size() + 1) == 3)
	press.call(1, JOY_BUTTON_START)
	press.call(1, JOY_BUTTON_DPAD_DOWN)
	fails += _ok("mandos: Start abre el menú central y se recorre", pads.cursor[2] == 1 and pads.cursor[1] == -1)
	var mode_before: String = Game.mode
	press.call(1, JOY_BUTTON_DPAD_RIGHT)
	fails += _ok("mandos: ← → cambia el modo desde el menú", Game.mode != mode_before)
	Controls.swap_pads()
	fails += _ok("mandos: cambiar J1/J2", Controls.device_for(1) == 1 and Controls.device_for(2) == 0)
	Controls.slot = {1: -1, 2: -1}
	pads.queue_free()
	await get_tree().process_frame

	# A (✕) debe activar el botón enfocado en los menús con botones.
	var hits := [0]
	var probe := Button.new()
	probe.pressed.connect(func(): hits[0] += 1)
	add_child(probe)
	probe.grab_focus()
	for down_now in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.device = 1
		ev.button_index = JOY_BUTTON_A
		ev.pressed = down_now
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame
	fails += _ok("mandos: A activa el botón enfocado", hits[0] == 1)
	probe.queue_free()

	fails += await _two_pads_tests()

	for s in ["select", "controls", "mods"]:
		Game.mode = "npc"
		var scr = load("res://scripts/%s_screen.gd" % s).new()
		add_child(scr)
		for k in range(3):
			await get_tree().process_frame
		scr.queue_free()
		await get_tree().process_frame
		print("pantalla ", s, " ok")

	fails += await _folder_import_test()
	fails += await _bulk_delete_test()
	fails += await _permission_prompt_tests()
	fails += await _initial_phase_selection_tests()
	fails += await _intro_sequence_tests()
	fails += await _attack_audio_tests()
	fails += await _ko_audio_edge_tests()
	fails += await _variant_audio_tests()
	fails += await _result_audio_tests()
	fails += await _final_round_audio_tests()
	fails += await _ai_music_lifecycle_tests()
	fails += await _custom_ko_visual_tests()

	fails += await _stage_events_test()

	print("SMOKE OK" if fails == 0 else "SMOKE FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)


func _stage_events_test() -> int:
	var fails := 0
	Game.mode = "versus"
	Game.stage_id = "arena"
	Game.match_seed = 4242
	Game.random_events = true
	Game.event_frequency = 2
	Game.disabled_events.clear()
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	await get_tree().process_frame
	fight.phase = "fight"
	var events: StageEvents = fight.stage_events
	events.reset(fight, 99)
	fails += _ok("eventos: todos los tipos activos", events.enabled.size() == StageEvents.KINDS.size())
	var first := events.next_in
	events.reset(fight, 99)
	fails += _ok("eventos: misma semilla, mismo calendario", events.next_in == first)
	for f in [fight.f1, fight.f2]:
		f.round_protection = 0
	for kind in ["meteors", "lightning", "quake", "geysers", "bombs"]:
		events.items.clear()
		events.enabled.clear()
		fight.f1.health = fight.f1.max_health
		fight.f2.health = fight.f2.max_health
		events.start(fight, kind)
		# Fuerza cada golpe sobre J1 para comprobar el daño.
		for item in events.items:
			if item.has("x"):
				item.x = fight.f1.pos.x
				item.floor = fight.stage_spawn_y(fight.f1.pos.x)
		for i in range(400):
			events.tick(fight)
		fails += _ok("eventos: %s daña y termina" % kind, fight.f1.health < fight.f1.max_health and events.items.is_empty())
	events.start(fight, "medkit")
	events.items[0].x = fight.f1.pos.x
	events.items[0].floor = fight.f1.pos.y
	fight.f1.health = fight.f1.max_health * 0.5
	for i in range(200):
		events.tick(fight)
	fails += _ok("eventos: botiquín cura", fight.f1.health > fight.f1.max_health * 0.5 and events.items.is_empty())
	for kind in ["tornado", "blizzard"]:
		events.items.clear()
		fight.f1.health = fight.f1.max_health
		fight.f1.status.erase("slow")
		events.start(fight, kind)
		var touched := false
		for i in range(600):
			if kind == "tornado" and not events.items.is_empty():
				fight.f1.pos.x = events.items[0].x
			events.tick(fight)
			touched = touched or fight.f1.health < fight.f1.max_health or fight.f1.status.has("slow")
		fails += _ok("eventos: %s afecta y termina" % kind, touched and events.items.is_empty())
	# Botiquines: ajuste propio, funcionan aunque los eventos estén apagados.
	Game.random_events = false
	Game.medkits = true
	events.reset(fight, 7)
	for i in range(StageEvents.MEDKIT_INTERVAL[1] + 1):
		events.tick(fight)
		if not events.items.is_empty():
			break
	fails += _ok("eventos: botiquines aparte de los eventos", events.enabled.is_empty() and not events.items.is_empty() and events.items[0].kind == "medkit")
	Game.medkits = false
	Game.random_events = true
	events.reset(fight, 7)
	fails += _ok("eventos: botiquines apagados", events.medkit_next == 0 and not StageEvents.KINDS.has("medkit"))
	# Volcán: la erupción avisa, lanza rocas y vuelve a la calma.
	events.enabled.clear()
	events.volcano = true
	var rocks := false
	var erupted := false
	for i in range(StageEvents.ERUPTION_PERIOD):
		events.next_in = 999999
		events.tick(fight)
		erupted = erupted or events.eruption_age >= StageEvents.ERUPTION_WARNING
		rocks = rocks or events.items.any(func(item): return item.kind == "meteor")
	fails += _ok("volcán: erupciona y lanza rocas", erupted and rocks and events.eruption_age < 0)
	events.volcano = false
	events.items.clear()
	# Modo sin ultis.
	fight.f1.energy = fight.f1.energy_max
	fight.f1.cooldowns.clear()
	var with_ulti: bool = fight.f1.can_use("ulti")
	Game.ultimates = false
	var without_ulti: bool = fight.f1.can_use("ulti")
	Game.ultimates = true
	fails += _ok("sin ultis: la ulti queda bloqueada", with_ulti and not without_ulti)
	var normal: float = fight.stage_gravity
	events.start(fight, "low_gravity")
	fails += _ok("eventos: gravedad baja", fight.stage_gravity < normal)
	for i in range(StageEvents.LOW_GRAVITY_LENGTH + 1):
		events.tick(fight)
	fails += _ok("eventos: gravedad restaurada", is_equal_approx(fight.stage_gravity, normal))
	Game.disabled_events.assign(["meteors", "quake"])
	events.reset(fight, 5)
	fails += _ok("eventos: tipos apagados no salen", events.enabled.size() == StageEvents.KINDS.size() - 2 and not events.enabled.has("meteors"))
	Game.save_settings()
	Game.disabled_events.clear()
	Game._load_settings()
	fails += _ok("eventos: ajustes persisten", Game.random_events and Game.event_frequency == 2 and Game.disabled_events.has("quake"))
	Game.random_events = false
	events.reset(fight, 5)
	for i in range(3000):
		events.tick(fight)
	fails += _ok("eventos: desactivados no ocurre nada", events.enabled.is_empty() and events.items.is_empty())
	Game.disabled_events.clear()
	Game.event_frequency = 1
	Game.match_seed = 0
	Game.save_settings()
	fight.queue_free()
	await get_tree().process_frame
	return fails


# ================================================================ dos mandos a la vez

func _pad_button(dev: int, button: int, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = dev
	ev.button_index = button
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _pad_axis(dev: int, axis: int, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = dev
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _two_pads_tests() -> int:
	var fails := 0
	Game.mode = "versus"
	Game.p1_id = "filo"
	Game.p2_id = "filo"
	# Ids de mando que no son 0 y 1, como puede pasar en Android.
	Controls.slot = {1: -1, 2: -1}
	Controls.two_players = true
	Controls.claim_pad(1, 3)
	Controls.claim_pad(2, 7)
	var pads := {1: 3, 2: 7}
	var buttons := {"jump": JOY_BUTTON_A, "a1": JOY_BUTTON_X, "a2": JOY_BUTTON_Y, "a3": JOY_BUTTON_B,
		"ulti": JOY_BUTTON_RIGHT_SHOULDER, "shield": JOY_BUTTON_LEFT_SHOULDER, "dash": JOY_BUTTON_LEFT_STICK}
	for p in [1, 2]:
		for act in buttons:
			await get_tree().process_frame
			_pad_button(pads[p], buttons[act], true)
			var mine: bool = bool(Controls.read(p)[act])
			var other: bool = bool(Controls.read(3 - p)[act])
			_pad_button(pads[p], buttons[act], false)
			fails += _ok("mando J%d: %s responde solo a su jugador" % [p, act], mine and not other)
	await get_tree().process_frame
	_pad_axis(3, JOY_AXIS_LEFT_X, -1.0)
	_pad_axis(7, JOY_AXIS_LEFT_X, 1.0)
	_pad_button(3, JOY_BUTTON_X, true)
	_pad_button(7, JOY_BUTTON_LEFT_SHOULDER, true)
	var r1 := Controls.read(1)
	var r2 := Controls.read(2)
	fails += _ok("dos mandos a la vez: sticks y botones no se mezclan", r1.move < -0.9 and r2.move > 0.9 and r1.a1 and not r2.a1 and r2.shield and not r1.shield)
	_pad_button(3, JOY_BUTTON_X, false)
	_pad_button(7, JOY_BUTTON_LEFT_SHOULDER, false)

	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.phase = "fight"
	var x1: float = fight.f1.pos.x
	var x2: float = fight.f2.pos.x
	for i in range(20):
		await get_tree().physics_frame
	fails += _ok("pelea: cada stick mueve a su luchador", fight.f1.pos.x < x1 - 5.0 and fight.f2.pos.x > x2 + 5.0)
	_pad_axis(3, JOY_AXIS_LEFT_X, 0.0)
	_pad_axis(7, JOY_AXIS_LEFT_X, 0.0)
	for p in [1, 2]:
		await get_tree().process_frame
		_pad_button(pads[p], JOY_BUTTON_START, true)
		_pad_button(pads[p], JOY_BUTTON_START, false)
		await get_tree().process_frame
		var paused := get_tree().paused
		_pad_button(pads[p], JOY_BUTTON_START, true)
		_pad_button(pads[p], JOY_BUTTON_START, false)
		await get_tree().process_frame
		fails += _ok("pelea: Start del mando J%d pausa y continúa" % p, paused and not get_tree().paused)

	# La pausa debe seguir la reasignación y no conservar Start como atajo oculto.
	Controls.bindings[1].pause.joy = JOY_BUTTON_BACK
	Controls.rebuild()
	_pad_button(3, JOY_BUTTON_START, true)
	_pad_button(3, JOY_BUTTON_START, false)
	await get_tree().process_frame
	var start_ignored_after_remap := not get_tree().paused
	_pad_button(3, JOY_BUTTON_BACK, true)
	_pad_button(3, JOY_BUTTON_BACK, false)
	await get_tree().process_frame
	var remapped_pause_works := get_tree().paused
	_pad_button(3, JOY_BUTTON_BACK, true)
	_pad_button(3, JOY_BUTTON_BACK, false)
	await get_tree().process_frame
	Controls.reset_player(1)
	Controls.rebuild()
	fails += _ok("pelea: pausa reasignada; Start deja de pausar y el nuevo botón funciona", start_ignored_after_remap and remapped_pause_works and not get_tree().paused)

	# Reasignar mandos con el stick inclinado no debe dejar a nadie caminando solo.
	Controls.slot = {1: -1, 2: -1}
	Controls.rebuild()
	_pad_axis(1, JOY_AXIS_LEFT_X, 1.0)         # el mando 1 aún figura como J2...
	Controls.claim_pad(1, 1)                   # ...y en ese momento se une como J1
	_pad_axis(1, JOY_AXIS_LEFT_X, 0.0)
	await get_tree().physics_frame
	fails += _ok("mando: al unirse moviendo el stick, J2 no se queda caminando", is_zero_approx(Controls.read(2).move) and is_zero_approx(Controls.read(1).move))
	Controls.claim_pad(1, 3)
	Controls.claim_pad(2, 7)

	# Toques dobles, doble salto, apuntado y gatillos.
	var tap := func(dev: int, button: int):
		_pad_button(dev, button, true)
		var first := Controls.read(1)
		await get_tree().physics_frame
		_pad_button(dev, button, false)
		Controls.read(1)
		await get_tree().physics_frame
		return first
	for i in range(25):
		await get_tree().physics_frame
	Controls.read(1)
	for gesture in [[JOY_BUTTON_DPAD_UP, "jump", "↑ salta"], [JOY_BUTTON_DPAD_LEFT, "dash", "← dash"], [JOY_BUTTON_DPAD_RIGHT, "dash", "→ dash"], [JOY_BUTTON_DPAD_DOWN, "shield", "↓ escudo"]]:
		var one: Dictionary = await tap.call(3, gesture[0])
		var two: Dictionary = await tap.call(3, gesture[0])
		fails += _ok("mando toque doble %s (uno solo no)" % gesture[2], not one[gesture[1]] and two[gesture[1]])
		if gesture[1] == "shield":
			fails += _ok("mando: escudo de cruceta se distingue del botón dedicado", not one.shield_from_down and two.shield_from_down)

		for i in range(25):
			await get_tree().physics_frame
		Controls.read(1)
	_pad_axis(3, JOY_AXIS_LEFT_Y, -1.0)
	var stick_one: bool = Controls.read(1).jump
	_pad_axis(3, JOY_AXIS_LEFT_Y, 0.0)
	Controls.read(1)
	await get_tree().physics_frame
	_pad_axis(3, JOY_AXIS_LEFT_Y, -1.0)
	var stick_two: bool = Controls.read(1).jump
	_pad_axis(3, JOY_AXIS_LEFT_Y, 0.0)
	Controls.read(1)
	fails += _ok("mando stick: dos toques arriba saltan", not stick_one and stick_two)
	_pad_axis(3, JOY_AXIS_RIGHT_Y, -1.0)
	var aimed: Vector2 = Controls.read(1).aim
	_pad_axis(3, JOY_AXIS_RIGHT_Y, 0.0)
	fails += _ok("mando: el stick derecho apunta y al soltar deja de apuntar", aimed.y < -0.9 and Controls.read(1).aim == Vector2.ZERO)
	await get_tree().process_frame
	_pad_axis(7, JOY_AXIS_TRIGGER_LEFT, 1.0)
	_pad_axis(7, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	var trig := Controls.read(2)
	fails += _ok("mando: L2 cubre y R2 lanza la ulti", trig.shield and trig.ulti and not trig.shield_from_down)
	_pad_axis(7, JOY_AXIS_TRIGGER_LEFT, 0.0)
	_pad_axis(7, JOY_AXIS_TRIGGER_RIGHT, 0.0)

	# Guía de apuntado: solo con el stick derecho y en personajes que disparan.
	Game.p1_id = "operador"
	Game.p2_id = "palito"
	var gun = load("res://scripts/fight_screen.gd").new()
	add_child(gun)
	gun.phase = "fight"
	var guide := AimGuide.new()
	guide.fight = gun
	add_child(guide)
	gun.f1.record_input({"aim": Vector2(1, -1).normalized(), "aim_stick": true})
	gun.f2.record_input({"aim": Vector2.UP, "aim_stick": true})
	var dots: PackedVector2Array = guide.points(gun.f1)
	var shot: Vector2 = gun._projectile_velocity(gun.f1, AimGuide.projectile_of(gun.f1))
	var same_dir: bool = dots.size() > 3 and (dots[1] - dots[0]).normalized().dot(gun.f1.aim_input) > 0.99
	gun.f1.attack_aim = gun.f1.aim_input
	shot = gun._projectile_velocity(gun.f1, AimGuide.projectile_of(gun.f1))
	same_dir = same_dir and shot.normalized().dot(gun.f1.aim_input) > 0.99
	fails += _ok("apuntado: la línea de puntos coincide con el disparo", same_dir)
	# La CPU debe calcular un vector de intercepción y entregarlo al mismo sistema
	# de apuntado que utiliza el jugador, incluyendo objetivos en otra altura.
	gun.f1.pos = Vector2(300.0, Game.GROUND_Y)
	gun.f2.pos = Vector2(560.0, Game.GROUND_Y - 150.0)
	gun.f2.vel = Vector2(1.5, 0.0)
	var cpu_aim := {}
	var cpu_brain := NpcBrain.new(77)
	cpu_brain._set_projectile_aim(cpu_aim, gun.f1, gun.f2, {"projectile": {"speed": 12.0, "lifetime": 90.0, "spawn_x": 30.0, "spawn_y": -40.0}})
	var cpu_aim_ok: bool = cpu_aim.get("aim_stick", false) and cpu_aim.get("aim", Vector2.ZERO).y < -0.1
	gun.f1.record_input(cpu_aim)
	cpu_aim_ok = cpu_aim_ok and gun.f1.aim_input.dot(cpu_aim.aim) > 0.99
	fails += _ok("IA: calcula y aplica apuntado predictivo de proyectiles a objetivos móviles y elevados", cpu_aim_ok)
	gun.f1.record_input({"aim": Vector2.RIGHT, "aim_stick": false})
	fails += _ok("apuntado: solo caminar o sin armas no muestra línea", guide.points(gun.f1).is_empty() and guide.points(gun.f2).is_empty())
	guide.queue_free()
	gun.queue_free()
	await get_tree().process_frame

	# Blindajes: deriva del stick, invocaciones apuntables, abismo y cajas grandes.
	var big_errors: Array = []
	var big: Array = CharDB._norm_hurtboxes([{"part": "torso", "x": -300, "y": -600, "w": 600, "h": 600}], 60.0, 120.0, "gigante", big_errors)
	fails += _ok("zonas de golpe: un personaje gigante cabe", big_errors.is_empty() and big.size() == 1 and big[0].w == 600.0)
	Game.p1_id = "ingeniero"
	Game.p2_id = "operador"
	var lab = load("res://scripts/fight_screen.gd").new()
	add_child(lab)
	lab.phase = "fight"
	lab.f1.record_input({"aim": Vector2(0.15, 0.0)})
	fails += _ok("apuntado: la deriva del stick se ignora", lab.f1.aim_input == Vector2.ZERO)
	var spawn_slot: Dictionary = {}
	for slot in lab.f1.data.slots:
		if str(lab.f1.data.slots[slot].get("kind", "")) == "spawn":
			spawn_slot = lab.f1.data.slots[slot]
	lab.f1.pos = Vector2(640, Game.GROUND_Y)
	lab.f1.facing = 1
	var front: float = lab.entity_spawn_x(lab.f1, spawn_slot.spawn, 0.0, Vector2.ZERO)
	var back: float = lab.entity_spawn_x(lab.f1, spawn_slot.spawn, 0.0, Vector2.LEFT)
	fails += _ok("apuntado: las invocaciones se colocan donde apunta el stick", front > 640.0 and back < 640.0)
	var normal_stage: Dictionary = lab.stage
	lab.stage = StageDB.get_stage("puente_aereo").duplicate(true)
	var grounded_ok := true
	for probe in [200.0, 420.0, 640.0, 900.0]:
		var at: Vector2 = lab.ground_point(probe, 570.0)
		var on_some := false
		for seg in lab.stage.ground_segments:
			on_some = on_some or (at.x >= float(seg.x) and at.x <= float(seg.x) + float(seg.w) and is_equal_approx(at.y, float(seg.y)))
		grounded_ok = grounded_ok and on_some
	fails += _ok("invocaciones: en mapas con tramos salen sobre el terreno, no en el hueco", grounded_ok)
	lab.stage = normal_stage
	var pit_stage: Dictionary = lab.stage.duplicate(true)
	pit_stage["pit_edges"] = true
	pit_stage["platforms"] = []
	lab.stage = pit_stage
	lab.f1.pos = Vector2(640, Game.GROUND_Y + 80.0)
	lab.f1.vel = Vector2.ZERO
	lab.f1._integrate()
	fails += _ok("abismo: quien ya cayó no reaparece arriba", lab.f1.pos.y > Game.GROUND_Y + 79.0 and not lab.f1.grounded())
	lab.queue_free()
	await get_tree().process_frame

	var jumper = fight.f1
	jumper.reset_round(Vector2(400.0, Game.GROUND_Y), 1)
	var step := func(press: bool):
		var inp := {"jump": press}
		jumper.record_input(inp)
		jumper.tick(inp)
	step.call(true)
	for i in range(8):
		step.call(false)
	step.call(true)
	var second: bool = jumper.air_jumps == 1 and jumper.vel.y < 0.0
	for i in range(6):
		step.call(false)
	var vy: float = jumper.vel.y
	step.call(true)
	fails += _ok("pelea: doble salto, sin triple", second and jumper.vel.y > vy)
	Input.add_joy_mapping("abc,Mando Android," + Controls.ANDROID_PAD_MAP, false)

	# Si un mando Bluetooth se desconecta y vuelve con otro id, recupera su lado.
	Controls._on_pad_changed(7, false)
	Controls._on_pad_changed(9, true)
	fails += _ok("mando reconectado: vuelve a ser J2", Controls.device_for(2) == 9 and Controls.device_for(1) == 3)

	# Al terminar, un A pulsado en pleno combate no debe lanzar la revancha.
	fight._match_end()
	await get_tree().process_frame
	fails += _ok("fin del combate: el menú espera antes de aceptar A", get_viewport().gui_get_focus_owner() == null)
	await get_tree().create_timer(1.3).timeout
	fails += _ok("fin del combate: después queda enfocada una opción", get_viewport().gui_get_focus_owner() is Button)
	get_tree().paused = false
	fight.queue_free()
	await get_tree().process_frame
	Controls.slot = {1: -1, 2: -1}
	Controls.lost.clear()
	Controls.rebuild()
	return fails


# ================================================================ entidades dinámicas

func _atk(d: Dictionary) -> Dictionary:
	var errors: Array = []
	CharDB._perms = ["spawn"]      # el validador exige el permiso para usar 'spawn'
	var a: Dictionary = CharDB._norm_attack(d, "ataque_1", errors)
	if errors.size() > 0:
		print("  ataque de prueba inválido: ", errors)
	return a


func _new_fight(left_id: String = "arcano"):
	Game.mode = "versus"
	Game.stage_id = "arena" # el torneo IA deja "random"; estas pruebas no deben depender del mapa
	Game.p1_id = left_id
	Game.p2_id = "filo"
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.phase = "fight"
	return fight

func _snapshot_ai_training() -> Dictionary:
	return {
		"weights": AITraining.weights.duplicate(true),
		"observations": AITraining.observations,
		"matches": AITraining.matches,
		"wins_by_character": AITraining.wins_by_character.duplicate(true),
		"tournament": AITraining.tournament.duplicate(true),
		"neural_model": AITraining.neural_model.duplicate(true),
		"neural_samples": AITraining.neural_samples,
		"neural_model_samples": AITraining.neural_model_samples,
		"imported_memories": AITraining.imported_memories.duplicate(true),
		"neural_experts": AITraining.neural_experts.duplicate(true),
		"replay_samples": AITraining.replay_samples.duplicate(true),
		"replay_seen": AITraining.replay_seen,
		"matchup_actions": AITraining.matchup_actions.duplicate(true),
	}


func _restore_ai_training(snapshot: Dictionary) -> void:
	AITraining.weights = snapshot.get("weights", {}).duplicate(true)
	AITraining.observations = int(snapshot.get("observations", 0))
	AITraining.matches = int(snapshot.get("matches", 0))
	AITraining.wins_by_character = snapshot.get("wins_by_character", {}).duplicate(true)
	AITraining.tournament = snapshot.get("tournament", {"active": false, "champion_id": "", "opponent_id": "", "rounds": 0, "streak": 0}).duplicate(true)
	AITraining.neural_model = snapshot.get("neural_model", {}).duplicate(true)
	AITraining.neural_samples = int(snapshot.get("neural_samples", 0))
	AITraining.neural_model_samples = int(snapshot.get("neural_model_samples", 0))
	AITraining.imported_memories = snapshot.get("imported_memories", {}).duplicate(true)
	AITraining.neural_experts = snapshot.get("neural_experts", []).duplicate(true)
	AITraining.replay_samples = snapshot.get("replay_samples", []).duplicate(true)
	AITraining.replay_seen = int(snapshot.get("replay_seen", 0))
	AITraining.matchup_actions = snapshot.get("matchup_actions", {}).duplicate(true)
	AITraining.save_local()




func _run(fight, n: int, in1: Dictionary, in2: Dictionary) -> void:
	for i in range(n):
		fight._fight_tick(in1, in2)



## Absorción opt-in: se prueba por la entrada normal de combate, no solo
## sustituyendo un diccionario directamente.
func _random_copy_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "arcano", 771)
	arena.set_physics_process(false)
	var k: Fighter = arena.f1
	var r: Fighter = arena.f2
	var original_skin: Dictionary = k.skin
	var original_data := k.base_data
	k.base_data = k.base_data.duplicate(true)
	k.base_data.permissions = ["phase", "visual", "movement", "spawn", "time", "heal"]
	k.data = k.base_data
	var original: Dictionary = k.data.slots.ulti.duplicate(true)
	original["copy_on_hit"] = {"duration": 1800, "head": true}
	original["cost"] = k.energy_max
	original["cooldown"] = 260
	k.data.slots.ulti = original
	var enemy_id: String = r.data.slots.ulti.id
	k.pos = Vector2(430, Game.GROUND_Y)
	r.pos = Vector2(500, Game.GROUND_Y)
	k.energy = k.energy_max
	k.start_attack("ulti")
	fails += _ok("absorción: no copia en lanzamiento sin impacto", not k.randomized_copy)
	r.state = Fighter.S.GUARD
	r.facing = -1
	r.guard_frames = r.data.slots.escudo.parry_window + 1
	arena._apply_hit(k, r, k.attack, 1, true)
	fails += _ok("absorción: bloqueo no concede copia", not k.randomized_copy)
	r.state = Fighter.S.IDLE
	r.last_cast_slot = ""
	arena._apply_hit(k, r, k.attack, 1, true)
	fails += _ok("absorción: impacto elige habilidad sin último ataque y dura 1800 ticks", k.randomized_copy and k.copied_slot_timer == 1800 and k.data.slots.ulti.id.begins_with("copied_arcano_") and r.data.slots.ulti.id == enemy_id)
	k._end_attack()
	fails += _ok("absorción: mismo botón sin esperar energía ni cooldown del bocado", k.can_use("ulti") and k.energy < k.energy_max)
	k.start_attack("ulti")
	fails += _ok("absorción: lanza copia manteniendo el cuerpo propio", k.attack.get("_random_copy", false) and k.skin == original_skin)
	k._end_attack()
	for i in range(1799):
		k.tick({})
	fails += _ok("absorción: se mantiene hasta el último tick", k.randomized_copy and k.copied_slot_timer == 1)
	k.tick({})
	fails += _ok("absorción: restaura ataque exacto y retira accesorio al caducar", not k.randomized_copy and k.data.slots.ulti == original and k.copy_head_art.is_empty() and not k.cooldowns.has("ulti"))
	var seen := {}
	for seed_value in range(30):
		arena.rng.seed = seed_value
		k.copy_random_from(r, "ulti", original.copy_on_hit)
		seen[k.data.slots.ulti.id] = true
		k.restore_copied_skill()
	fails += _ok("absorción: sortea todo el repertorio compatible con RNG del combate", seen.size() == 4)
	# Accesorio modular real; sin cambiar piel, geometría ni el rival.
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var tex := ImageTexture.create_from_image(img)
	var previous_skin: Dictionary = r.skin
	r.skin = r.skin.duplicate(false)
	r.skin["body_parts"] = [{"id": "helmet", "anims": {"idle": {"tex": tex, "fw": 24, "fh": 24}}}]
	k.copy_random_from(r, "ulti", original.copy_on_hit)
	fails += _ok("absorción: accesorio de la cabeza real, no disfraz completo", k.copy_head_art.get("tex") == tex and k.skin == original_skin and r.skin.body_parts[0].id == "helmet")
	k.reset_round(Vector2(430, Game.GROUND_Y), 1)
	fails += _ok("absorción: nueva ronda limpia la copia y el accesorio", not k.randomized_copy and k.copy_head_art.is_empty() and k.copied_slot == "")
	r.skin = previous_skin
	var saved_perms: Array = CharDB._perms
	CharDB._perms = []
	var errors: Array = []
	CharDB._norm_attack({"kind": "melee", "damage": [{"type": "physical", "amount": 10}], "hitbox": {"x": 0, "y": -60, "w": 100, "h": 60}, "copy_on_hit": {"head": true}}, "ulti", errors)
	CharDB._perms = saved_perms
	fails += _ok("absorción: rechaza capacidad no autorizada", not errors.is_empty())
	var restricted: Dictionary = r.data.slots.ulti.duplicate(true)
	restricted["phase"] = "forma"
	var recursive := restricted.duplicate(true)
	recursive["_random_copy"] = true
	fails += _ok("absorción: permite formas y bocado, rechaza copias recursivas", k._can_copy_random(restricted) and k._can_copy_random(original) and not k._can_copy_random(recursive))
	k.base_data = original_data
	k.data = original_data
	arena.queue_free()
	await get_tree().process_frame
	return fails


func _complex_copy_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "metamorfo", 5539)
	arena.set_physics_process(false)
	var k: Fighter = arena.f1
	var r: Fighter = arena.f2
	var k_orig := k.base_data
	var r_orig := r.base_data
	var k_skin := k.skin
	k.base_data = k.base_data.duplicate(true)
	k.base_data.permissions = ["phase", "visual", "time", "movement", "spawn", "heal"]
	k.data = k.base_data
	r.base_data = r.base_data.duplicate(true)
	r.data = r.base_data
	# Emula el contrato real de Optimus sin incluir archivos privados.
	var rush: Dictionary = r.data.slots.ulti.duplicate(true)
	rush.merge({"id": "truck", "kind": "melee", "startup": 39, "active": 54, "recovery": 39, "lunge": 20.0, "phase": "", "hitbox": Rect2(0, -158, 201, 158), "beam": false, "max_hits": 1}, true)
	rush.erase("arc_slam")
	r.data.slots.ulti = rush
	for slot in ["ataque_1", "ataque_2", "ataque_3"]:
		r.data.slots[slot]["phase"] = "inexistente"
	r.base_data["scripts"] = [{"on": "cast", "slot": "ulti", "cond": {}, "every": 1, "chance": 1.0, "cooldown": 0, "do": [{"act": "timestop", "frames": 132}]}, {"on": "cast", "slot": "ataque_1", "cond": {}, "every": 1, "chance": 1.0, "cooldown": 0, "do": [{"act": "energy", "amount": 88.0}]}]
	var spec := {"duration": 1800, "head": false}
	fails += _ok("copia compleja: ulti de embestida disponible", k.copy_random_from(r, "ulti", spec) and k.borrowed_source_slot == "ulti" and k.data.slots.ulti.get("_copy_motion") == "copy_truck" and k.data.slots.ulti.lunge == 20.0)
	k.pos = Vector2(430, Game.GROUND_Y)
	r.pos = Vector2(670, Game.GROUND_Y)
	k.start_attack("ulti")
	fails += _ok("copia compleja: script de cast se remapea y congela rival sin importar otras ranuras", arena.freeze_t == 132 and arena.freezer == k and k.phase_protection >= 132 and k.energy < 88.0)
	var old_pos: Vector2 = r.pos
	var old_x: float = k.pos.x
	for i in range(42):
		arena._physics_process(0.0)
	fails += _ok("copia compleja: movimiento de la embestida con rival congelado", r.pos == old_pos and k.pos.x > old_x)
	arena._stop_timestop()
	k.restore_copied_skill()
	k.attack = null
	k.state = Fighter.S.IDLE
	# Reutiliza fases reales del Metamorfo para validar las transformaciones
	# prestadas, y nombres de formas de Goku para la nueva paleta del aura.
	r.base_data.id = "goku"
	r.base_data["scripts"] = []
	r.phase_id = "ssj1"
	r.base_data.phases["god"] = r.base_data.phases.values()[0].duplicate(true)
	r.data.slots.ulti = rush.duplicate(true)
	r.data.slots.ulti["id"] = "form_change"
	r.data.slots.ulti["phase"] = "god"
	r.data.slots.ulti["lunge"] = 0.0
	fails += _ok("copia compleja: aura SSJ capturada con cuerpo propio", k.copy_random_from(r, "ulti", spec) and k.borrowed_aura == Color("#ffd54d") and k.data.slots.ulti.get("_copy_phase") == "god" and k.copy_head_art.is_empty())
	var base_speed: float = k.base_data.speed
	fails += _ok("copia compleja: fase God válida, aura roja y skin propia", k.apply_borrowed_phase("god") and k.borrowed_phase_id == "god" and k.borrowed_aura == Color("#ff4e6b") and k.skin == k_skin)
	k.restore_copied_skill()
	fails += _ok("copia compleja: caducidad restaura aura, velocidad y protección", k.borrowed_aura.a == 0 and is_equal_approx(k.data.speed, base_speed) and k.borrowed_runner == null and k.phase_protection == 0)
	k.base_data = k_orig
	k.data = k_orig
	r.base_data = r_orig
	r.data = r_orig
	arena.queue_free()
	await get_tree().process_frame
	return fails


## La imitación de Ditto debe recorrer la misma ejecución de la ulti
## del jugador y de la CPU; el personaje fuente sigue intacto.
func _mirror_stats_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "metamorfo", 1500)
	arena.set_physics_process(false)
	var d: Fighter = arena.f1
	var r: Fighter = arena.f2
	var original := d.base_data
	d.base_data = original.duplicate(true)
	d.base_data.health = 500.0
	d.base_data.permissions = ["phase", "visual", "movement", "time", "heal", "spawn", "damage", "status", "environment"]
	d.base_data.slots.ulti["mirror_stats"] = {"boost": 1.15}
	d.base_data.slots.ulti["cost"] = d.base_data.energy_max
	d.data = d.base_data
	d.reset_round(Vector2(430, Game.GROUND_Y), 1)
	r.set_phase("ignicion")
	var original_enemy_slots: Dictionary = r.data.slots.duplicate(true)
	var original_enemy_skin: Dictionary = r.skin
	fails += _ok("imitación: pequeño y 500 PV al iniciar", d.max_health == 500.0 and d.health == 500.0 and not d.mirror_active)
	d.energy = d.energy_max
	fails += _ok("imitación: IA elige transformación con barra llena", NpcBrain.new(16)._best_phase_transition(d, 500.0, 0.0) == "ulti")
	d.start_attack("ulti")
	d.atk_frame = d.attack.startup
	d._tick_attack()
	fails += _ok("imitación: ulti real copia fase, skin y conserva identidad", d.mirror_active and d.phase_id == "ignicion" and d.form_character_id() == "metamorfo" and d.skin == original_enemy_skin and d.data.id == original.id)
	fails += _ok("imitación: PV, velocidad, salto y energía +15%", is_equal_approx(d.max_health, r.max_health * 1.15) and is_equal_approx(d.health, d.max_health) and is_equal_approx(d.data.speed, r.data.speed * 1.15) and is_equal_approx(d.data.jump, r.data.jump * 1.15) and is_equal_approx(d.energy_max, r.energy_max * 1.15))
	fails += _ok("imitación: repertorio y defensa aumentados, enemigo intacto", is_equal_approx(float(d.data.slots.ataque_1.damage[0].amount), float(r.data.slots.ataque_1.damage[0].amount) * 1.15) and is_equal_approx(float(d.data.slots.escudo.meter), float(r.data.slots.escudo.meter) * 1.15) and r.data.slots == original_enemy_slots and d.data.slots.ulti.id == r.data.slots.ulti.id)
	d.energy = d.energy_max
	fails += _ok("imitación: IA también puede escoger fase siguiente", NpcBrain.new(16)._best_phase_transition(d, 500.0, 0.0) == "ulti")
	d.start_attack("ulti")
	d.atk_frame = d.attack.startup
	d._tick_attack()
	fails += _ok("imitación: transforma a fase Tempestad y mantiene +15% sin acumular", d.mirror_active and d.phase_id == "tempestad" and d.skin.id == "tempestad" and is_equal_approx(float(d.data.speed), float(r.base_data.phases.tempestad.speed)*1.15) and r.phase_id == "ignicion")
	d.reset_round(Vector2(430, Game.GROUND_Y), 1)
	fails += _ok("imitación: nueva ronda restaura 500 PV, skin, kit, energía y runner", not d.mirror_active and d.health == 500.0 and d.max_health == 500.0 and d.energy_max == d.base_data.energy_max and d.data.slots.ulti.has("mirror_stats") and d.skin == d.base_skin and d.mirror_source.is_empty())
	var perms: Array = CharDB._perms
	CharDB._perms = []
	var errors: Array = []
	CharDB._norm_attack({"kind":"melee","damage":[{"type":"physical","amount":0}],"hitbox":{"x":0,"y":-20,"w":4,"h":4},"mirror_stats":{"boost":1.15}}, "ulti", errors)
	CharDB._perms = perms
	fails += _ok("imitación: requiere permisos de fase y visual", not errors.is_empty())
	d.base_data = original
	d.data = original
	arena.queue_free()
	await get_tree().process_frame
	return fails


func _visual_tests() -> int:
	var fails := 0
	Game.mode = "versus"
	Game.p1_id = "arcano"
	Game.p2_id = "filo"
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.phase = "fight"
	var original_skin: Dictionary = fight.f2.skin
	fight.f1.last_cast_slot = "ataque_1"
	var copied_skill: bool = bool(fight.f2.copy_skill_from(fight.f1, "ulti", 60))
	var copy_ok: bool = copied_skill and fight.f2.data.slots.ulti.id == "copied_arcano_ataque_1"
	fight.f2.restore_copied_skill()
	var copy_restored: bool = fight.f2.data.slots.ulti.id != "copied_arcano_ataque_1"
	fight.f2.apply_corruption("digital", 3, 60)
	var corrupted: bool = fight.f2.visual_level == 3 and fight.f2.visual_style == "glitch"
	fight.f2.disguise_with(fight.f1, 30)
	var disguised: bool = fight.f2.skin == fight.f1.skin
	fight.add_afterimages(fight.f1, 4, 20, Color("#9fe8ff"))
	var trails: bool = fight.afterimages.size() == 4
	var old_x: float = fight.f1.pos.x
	fight.portal_teleport(fight.f1, fight.f1, "offset", 100.0)
	var teleported: bool = fight.f1.pos.x != old_x and fight.portal_fx.size() == 2
	fight.emit_visual_event(fight.f1.pos, "lightning", Color("#9fe8ff"), 72.0, 30)
	var event_fx_ok: bool = fight.visual_events.size() == 1 and fight.visual_events[0].kind == "lightning"
	for i in range(30):
		fight._tick_visual_events()
	var event_expired: bool = fight.visual_events.is_empty()
	var invalid_event_errors: Array = []
	CharDB._norm_action({"act":"visual_event","event":"execute_code"}, CharDB._perms, invalid_event_errors)
	var invalid_event_rejected: bool = not invalid_event_errors.is_empty()
	# Hurtboxes anatómicas: geometría por defecto, definición explícita y colisión por parte.
	var anatomy_errors: Array = []
	var anatomy_defaults: Array = CharDB._norm_hurtboxes(null, 60.0, 120.0, "legacy", anatomy_errors)
	var anatomy_custom_errors: Array = []
	var anatomy_custom: Array = CharDB._norm_hurtboxes([
		{"part":"head", "x":-10, "y":-120, "w":20, "h":25},
		{"part":"torso", "x":-20, "y":-80, "w":40, "h":50},
		{"part":"arm_l", "x":-30, "y":-70, "w":10, "h":20}
	], 60.0, 120.0, "custom", anatomy_custom_errors)
	var anatomy_too_many: Array = []
	for anatomy_index in range(17):
		anatomy_too_many.append({"part":"part_%d" % anatomy_index, "x":-5, "y":-20, "w":10, "h":10})
	var anatomy_limit_errors: Array = []
	CharDB._norm_hurtboxes(anatomy_too_many, 60.0, 120.0, "too_many", anatomy_limit_errors)
	fight.f1.data = fight.f1.data.duplicate(true)
	fight.f1.data["hurtboxes"] = anatomy_custom
	fight.f1.skin["hurtboxes_custom"] = false
	fight.f1.pos = Vector2(500, 500)
	fight.f1.facing = 1
	var head_contact: bool = fight.f1.hurtbox_intersects(Rect2(495, 385, 10, 10))
	var torso_contact: bool = fight.f1.hurtbox_intersects(Rect2(495, 430, 10, 10))
	var gap_not_contact: bool = not fight.f1.hurtbox_intersects(Rect2(495, 410, 10, 8))
	fight.f1.facing = -1
	var mirrored_arm_contact: bool = fight.f1.hurtbox_intersects(Rect2(522, 435, 4, 4))
	var all_roster_anatomy := true
	for anatomy_id in CharDB.ids():
		var anatomy_character: Dictionary = CharDB.get_character(str(anatomy_id))
		all_roster_anatomy = all_roster_anatomy and anatomy_character.get("hurtboxes", []).size() >= 7
	fails += _ok("hitboxes anatómicas: cabeza, torso, brazo, espejo y separación entre partes", anatomy_errors.is_empty() and anatomy_custom_errors.is_empty() and anatomy_defaults.size() == 9 and anatomy_custom.size() == 3 and head_contact and torso_contact and gap_not_contact and mirrored_arm_contact)
	fails += _ok("hitboxes anatómicas: límite de 16 y compatibilidad automática para todo el roster", anatomy_limit_errors.size() > 0 and all_roster_anatomy)
	var rig_errors: Array = []
	var rig_spec: Dictionary = CharDB._norm_rig({"bones":[{"name":"torso","parent":-1,"length":42,"width":12},{"name":"arm","parent":0,"attach":0.2,"length":28,"angle":-25}],"poses":{"idle":[0,0],"walk":[0,30],"attack":[0,-70]}}, "smoke", rig_errors)
	var rig_valid: bool = rig_errors.is_empty() and rig_spec.bones.size() == 2 and rig_spec.poses.walk.size() == 2
	var bad_rig_errors: Array = []
	var bad_rig: Dictionary = CharDB._norm_rig({"bones":[{"parent":0,"length":3000},{"parent":0,"length":20}]}, "smoke", bad_rig_errors)
	var bad_rig_rejected: bool = not bad_rig_errors.is_empty() and bad_rig.bones.is_empty()
	fight.f1.skin["rig"] = rig_spec
	fight.f1._reset_rig_pose()
	fight.f1.state = Fighter.S.WALK
	fight.f1._begin_rig_transition()
	for i in range(8):
		fight.f1._tick_rig_transition()
	var rig_transition_ok: bool = fight.f1._rig_angles.size() == 2 and is_equal_approx(fight.f1._rig_angles[1], deg_to_rad(30.0))
	fails += _ok("esqueleto 2D: validación, límites y transición interpolada de poses", rig_valid and bad_rig_rejected and rig_transition_ok)
	var modular_part_errors: Array = []
	var modular_parts: Array = CharDB._norm_body_parts([
		{"id":"head","bone":0,"attach":0.8,"w":28,"h":28,"sprites":{}},
		{"id":"arm_l","bone":1,"attach":0.9,"x":-4,"y":0,"w":18,"h":34,"z_index":-1,"sprites":{}},
		{"id":"weapon","bone":1,"attach":1.0,"w":36,"h":8,"rotation":-15,"sprites":{}}
	], null, "smoke", modular_part_errors)
	var modular_part_ok: bool = modular_part_errors.is_empty() and modular_parts.size() == 3 and modular_parts[0].id == "head" and modular_parts[1].bone == 1 and modular_parts[2].z_index == 0
	var invalid_modular_errors: Array = []
	CharDB._norm_body_parts([{"id":"bad","bone":24,"w":12,"h":12}], null, "smoke_bad", invalid_modular_errors)
	fails += _ok("piezas modulares: partes independientes, unión a huesos, capas y validación", modular_part_ok and not invalid_modular_errors.is_empty())
	var shockwave_action_errors: Array = []
	var shockwave_action: Dictionary = CharDB._norm_action({"act":"shockwave","radius":180,"duration":30,"thickness":10,"color":"#9fe8ff"}, ["visual"], shockwave_action_errors)
	var shockwave_action_ok: bool = shockwave_action_errors.is_empty() and shockwave_action.radius == 180.0 and shockwave_action.duration == 30
	var shockwave_created: bool = fight.emit_shockwave(Vector2(500, 400), Color("#9fe8ff"), 180.0, 30, 10.0)
	var shockwave_bounded: bool = true
	for i in range(31):
		shockwave_bounded = shockwave_bounded and fight.emit_shockwave(Vector2(500, 400), Color.WHITE, 180.0, 30)
	var shockwave_cap_rejected: bool = not fight.emit_shockwave(Vector2.ZERO, Color.WHITE, 180.0, 30) and fight.shockwaves.size() == 32
	shockwave_bounded = shockwave_bounded and shockwave_cap_rejected
	fight._tick_shockwaves()
	var shockwave_tick_ok: bool = fight.shockwaves.size() == 32 and fight.shockwaves[0].life == 29
	fails += _ok("ondas de choque declarativas: validación, límite global, expansión temporal", shockwave_action_ok and shockwave_created and shockwave_bounded and shockwave_tick_ok)
	var emitted_particles: int = fight.emit_particles(Vector2(500, 400), Color("#9fe8ff"), 100, 30, 4.0, 0.1, 3.0)
	var bounded_particles: int = fight.emit_particles(Vector2(500, 400), Color.WHITE, 5000, 300, 100.0, 20.0, 40.0)
	var particle_bounds_ok: bool = emitted_particles == 64 and bounded_particles <= 64 and fight.particles.size() <= 128
	var particle_snapshot: Array = fight.particles.duplicate(true)
	fight._tick_particles()
	var particle_motion_ok: bool = fight.particles.size() == particle_snapshot.size() and fight.particles[0].pos != particle_snapshot[0].pos
	var particle_array_ref: Array = fight.particles
	fight.particles[0].life = 1
	fight._tick_particles()
	var particle_compaction_ok: bool = particle_array_ref.size() == fight.particles.size() and fight.particles.size() == particle_snapshot.size() - 1
	var particle_global_ok := true
	for i in range(30):
		fight.emit_particles(Vector2(500, 400), Color.WHITE, 64, 180)
	particle_global_ok = fight.particles.size() == fight.MAX_PARTICLES
	fight.particles.clear()
	var aura_added: bool = fight.add_aura(fight.f1, Color("#a78bfa"), 70.0, 0.6, 120, 0.1)
	var aura_follows: bool = aura_added and fight.auras.size() == 1
	var aura_pos_before: Vector2 = fight.auras[0].pos if aura_follows else Vector2.ZERO
	fight.f1.pos.x += 30.0
	fight._tick_auras()
	aura_follows = aura_follows and fight.auras[0].pos != aura_pos_before
	var aura_limit_ok := true
	for i in range(4):
		aura_limit_ok = aura_limit_ok and fight.add_aura(fight.f2, Color.WHITE, 40.0, 0.3, 90)
	aura_limit_ok = aura_limit_ok and not fight.add_aura(fight.f2, Color.WHITE, 40.0, 0.3, 90)
	var aura_action_errors: Array = []
	CharDB._norm_action({"act":"aura","radius":80,"intensity":0.7,"duration":300,"pulse":0.2,"color":"#bb88ff"}, ["visual"], aura_action_errors)
	var aura_action_ok := aura_action_errors.is_empty()
	var particle_action_errors: Array = []
	CharDB._norm_action({"act":"particles","count":64,"life":90,"speed":5,"gravity":0.1,"size":4,"spread":6.28,"color":"#80ddff"}, ["visual"], particle_action_errors)
	var particle_action_ok := particle_action_errors.is_empty()
	var particle_bad_errors: Array = []
	CharDB._norm_action({"act":"particles","count":999,"color":"javascript:alert(1)"}, ["visual"], particle_bad_errors)
	var particle_bad_ok := not particle_bad_errors.is_empty()
	var particle_lifetime_ok := true
	for i in range(190):
		fight._tick_particles()
	particle_lifetime_ok = particle_lifetime_ok and fight.particles.is_empty()
	fight.start_cinematic(60, "FORMA DESATADA")
	var cinematic: bool = fight.cinematic_t == 60
	particle_bounds_ok = particle_bounds_ok and emitted_particles == 64 and bounded_particles == 64
	var particle_tests_ok: bool = particle_bounds_ok and particle_motion_ok and particle_compaction_ok and particle_lifetime_ok and particle_global_ok and particle_action_ok and particle_bad_ok and aura_follows and aura_limit_ok and aura_action_ok
	fight.f2.restore_visual()
	var restored: bool = fight.f2.skin == original_skin and fight.f2.visual_level == 0
	var action_errors: Array = []
	CharDB._perms = ["visual", "movement"]
	CharDB._norm_action({"act":"corrupt","target":"enemy","style":"digital","level":3,"duration":60}, CharDB._perms, action_errors)
	CharDB._norm_action({"act":"set_skin","skin":"eclipse","duration":60}, CharDB._perms, action_errors)
	CharDB._norm_action({"act":"portal","mode":"behind_enemy"}, CharDB._perms, action_errors)
	CharDB._norm_action({"act":"visual_event","event":"lightning","color":"#9fe8ff","size":72,"duration":30}, CharDB._perms, action_errors)
	CharDB._perms = []
	print("visuales: corrupción=", corrupted, " disfraz=", disguised, " estelas=", trails, " portal=", teleported, " cinemática=", cinematic, " restauración=", restored, " copia habilidad=", copy_ok and copy_restored, " FX=", event_fx_ok, " caducidad=", event_expired, " evento hostil rechazado=", invalid_event_rejected, " partículas=", particle_tests_ok, " acción .CHA=", particle_action_ok, " saturación=", particle_global_ok, " aura=", aura_follows and aura_limit_ok and aura_action_ok, " acciones válidas=", action_errors.is_empty())
	if not (corrupted and disguised and trails and teleported and cinematic and restored and copy_ok and copy_restored and event_fx_ok and event_expired and invalid_event_rejected and particle_tests_ok and action_errors.is_empty()):
		fails += 1
	fight.queue_free()
	await get_tree().process_frame
	return fails


func _entity_tests() -> int:
	var fails := 0
	var base := {"kind": "spawn", "startup": 5, "active": 2, "recovery": 10, "damage": [{"type": "physical", "amount": 40}],
		"knockback": {"x": 2, "y": -2}, "hitstun": 10}

	# Zona cuadrada y captura a distancia.
	var lab = _new_fight()
	var field := base.duplicate(true)
	field.spawn = {"entity":"zone", "hex":true, "arm":0, "w":460, "x":0}
	lab.f1.skin = lab.f1.skin.duplicate(true)
	var fixture_sheet: Dictionary = CharDB.get_skin_res("cronos").anims.idle
	lab.f1.skin.entities["ataque_1"] = fixture_sheet
	lab.spawn_entity(lab.f1, _atk(field))
	fails += _ok("Hex: conserva hoja personalizada y rectángulo físico", lab.entities.back().anim == fixture_sheet and lab.entity_rect(lab.entities.back()).size == Vector2(460, 460))
	lab.f2.pos = lab.f1.pos + Vector2(150, 0)
	fails += _ok("Hex cuadrado enemigo", lab.entities.back().h == 460 and lab.hex_power(lab.f1) == 1.0 and lab.hex_power(lab.f2) == 0.7)
	lab.f2.pos.x += 200
	fails += _ok("Salir del Hex restaura potencia", lab.hex_power(lab.f2) == 1.0)
	var hold := base.duplicate(true)
	hold.kind = "melee"
	hold.hitbox = {"x":0, "y":-200, "w":400, "h":200}
	hold.telekinesis = true
	CharDB._perms = ["movement"]
	var hold_errors := []
	var grab := CharDB._norm_attack(hold, "ataque_3", hold_errors)
	lab._apply_hit(lab.f1, lab.f2, grab, 1, true)
	var before_lift: float = lab.f2.pos.y
	for frame in range(Fighter.LIFT_TIME):
		lab.f2._integrate()
	fails += _ok("Captura eleva y suelta", hold_errors.is_empty() and lab.f2.pos.y < before_lift and lab.f2.vel.x > 0 and lab.f2.lift_ticks == 0)
	lab.queue_free()
	# Ambos lados eligen objetivos enemigos.
	var meter_errors := []
	var meter := CharDB._norm_script_meter({"variable":"rage", "maximum":8}, meter_errors)
	fails += _ok("Medidor opcional de script", meter_errors.is_empty() and meter.maximum == 8 and CharDB._norm_script_meter(null, meter_errors).is_empty())
	CharDB._norm_script_meter({"variable":"rage", "maximum":0}, meter_errors)
	fails += _ok("Medidor rechaza divisor cero", not meter_errors.is_empty())
	var focus_lab = _new_fight()
	var pet := base.duplicate(true)
	pet["spawn"] = {"entity":"summon", "w":70, "h":100, "hp":200, "max_alive":2, "speed":1}
	var summon := _atk(pet)
	for actor in [focus_lab.f1, focus_lab.f2]:
		focus_lab._start_round()
		focus_lab.phase = "fight"
		var rival: Fighter = actor.opp
		var side := 1 if actor == focus_lab.f1 else -1
		actor.pos = Vector2(640, Game.GROUND_Y)
		rival.pos = actor.pos + Vector2(side * 440, 0)
		focus_lab.spawn_entity(actor, summon)
		focus_lab.entities.back().pos = actor.pos + Vector2(30, 0)
		focus_lab.spawn_entity(rival, summon)
		var npc: Dictionary = focus_lab.entities.back()
		npc.pos = actor.pos - Vector2(side * 160, 0)
		focus_lab._fight_tick({}, {})
		fails += _ok("foco J%d: solo NPC rival" % actor.index, actor.facing == -side and actor.npc_focus.get("seq") == npc.seq and actor.opp == rival)
		var shot := _atk({"kind":"projectile", "damage":base.damage, "projectile":{"speed":15, "spawn_y":-130, "spawn_x":40}})
		actor.attack_aim = Vector2(side, 0)
		fails += _ok("stick manual prevalece", focus_lab._projectile_velocity(actor, shot.projectile).x * side > 0)
		actor.attack_aim = Vector2.ZERO
		focus_lab.spawn_projectile(actor, shot)
		for i in range(14):
			focus_lab._tick_projectiles()
		fails += _ok("disparo sigue altura del NPC", npc.hp < 200)
		npc.pos = actor.pos - Vector2(side * 320, 0)
		focus_lab._fight_tick({}, {})
		fails += _ok("salir del radio devuelve el foco al jugador", actor.npc_focus.is_empty() and actor.facing == side)
		npc.pos = actor.pos - Vector2(side * 170, 0)
		rival.pos = actor.pos + Vector2(side * 90, 0)
		focus_lab.update_focus(actor)
		fails += _ok("rival más próximo conserva prioridad", actor.npc_focus.is_empty())
		rival.pos = actor.pos + Vector2(side * 440, 0)
		var cpu := NpcBrain.new(20)
		cpu.think(actor, rival)
		fails += _ok("CPU adquiere NPC", cpu.focus_seq == npc.seq)
		npc.hp = 0
		focus_lab._fight_tick({}, {})
		fails += _ok("sin foco sobre NPC derrotado", actor.npc_focus.is_empty())
	focus_lab.free()

	var team = _new_fight()
	var ally := base.duplicate(true)
	ally["spawn"] = {"entity": "summon", "fighter_ai": true, "persistent": true,
		"max_alive": 4, "duration": 20, "speed": 5, "hp": 200, "w": 68, "h": 120}
	var call_ally := _atk(ally)
	for i in range(3):
		team.spawn_entity(team.f1, call_ally)
	var target_hp: float = team.f2.health
	_run(team, 300, {}, {})
	fails += _ok("dos aliados persistentes con NpcBrain atacan", team.entities.size() == 2 and team.entities[0].get("brain") is NpcBrain and team.f2.health < target_hp)
	if not team.entities.is_empty():
		var unit = team.entities[0].get("pilot")
		team._damage_entity(team.entities[0], 1000)
		team._tick_entities()
		fails += _ok("retirar piloto derrotado", team.entities.size() == 1 and unit != null and unit.is_queued_for_deletion())
	team._start_round()
	fails += _ok("ronda limpia de aliados", team.entities.is_empty())
	team.f1.pos = Vector2(320, Game.GROUND_Y)
	team.f2.pos = Vector2(920, Game.GROUND_Y)
	team.f1.facing = 1
	var obstacle := _atk({"id": "stone", "kind": "spawn", "damage": base.damage,
		"spawn": {"entity": "barrier", "persistent": true, "max_alive": 3, "w": 80, "h": 80, "x": 120}})
	team.spawn_entity(team.f1, obstacle)
	team.spawn_entity(team.f1, call_ally)
	fails += _ok("el aliado aparece encima del bloque sólido", team.entities.size() == 2 and team.entities[1].pos.y == Game.GROUND_Y - 80)
	team.spawn_entity(team.f1, obstacle)
	fails += _ok("no se construye dentro de un aliado", team.entities.size() == 2)
	team.free()

	# Invocaciones persistentes del mismo NpcBrain: solo una por equipo.
	var summon_duel = _new_fight()
	var timed := base.duplicate(true)
	timed["spawn"] = {"entity": "summon", "fighter_ai": true, "persistent": true,
		"max_alive": 1, "duration": 1200, "speed": 5, "hp": 350, "w": 68, "h": 120}
	var call_timed := _atk(timed)
	summon_duel.f1.pos = Vector2(240, Game.GROUND_Y)
	summon_duel.f2.pos = Vector2(1040, Game.GROUND_Y)
	summon_duel.f1.facing = 1
	summon_duel.f2.facing = -1
	summon_duel.spawn_entity(summon_duel.f1, call_timed)
	summon_duel.spawn_entity(summon_duel.f2, call_timed)
	var first_summon: Dictionary = summon_duel.entities[0]
	var second_summon: Dictionary = summon_duel.entities[1]
	first_summon.pos = Vector2(590, Game.GROUND_Y)
	first_summon.pilot.pos = first_summon.pos
	second_summon.pos = Vector2(690, Game.GROUND_Y)
	second_summon.pilot.pos = second_summon.pos
	summon_duel.update_focus(first_summon.pilot)
	summon_duel.update_focus(second_summon.pilot)
	fails += _ok("pilotos persistentes seleccionan solo invocaciones enemigas", first_summon.pilot.npc_focus.get("seq") == second_summon.seq and second_summon.pilot.npc_focus.get("seq") == first_summon.seq)
	var owner_life := Vector2(summon_duel.f1.health, summon_duel.f2.health)
	for i in range(150):
		summon_duel._tick_entities()
	fails += _ok("invocaciones IA combaten entre sí sin dañar al dueño", first_summon.hp + second_summon.hp < 700.0 and owner_life == Vector2(summon_duel.f1.health, summon_duel.f2.health))
	summon_duel._start_round()
	summon_duel.f1.pos = Vector2(240, Game.GROUND_Y)
	summon_duel.f2.pos = Vector2(1040, Game.GROUND_Y)
	summon_duel.f2.invuln = 100000
	summon_duel.spawn_entity(summon_duel.f1, call_timed)
	var timer_ally: Dictionary = summon_duel.entities[0]
	for i in range(1199):
		summon_duel._tick_entities()
	fails += _ok("invocación IA persistente sigue viva antes de 20 segundos", timer_ally.life > 0 and summon_duel.entities.size() == 1 and not timer_ally.pilot.is_queued_for_deletion())
	summon_duel._tick_entities()
	summon_duel.spawn_entity(summon_duel.f1, call_timed)
	fails += _ok("gólem persistente no expira a los 20s y nunca reemplaza al vivo", summon_duel.entities.size() == 1 and summon_duel.entities[0].seq == timer_ally.seq and timer_ally.life > 0)
	summon_duel._damage_entity(timer_ally, 100000)
	summon_duel._tick_entities()
	fails += _ok("gólem persistente desaparece al morir", summon_duel.entities.is_empty() and timer_ally.pilot.is_queued_for_deletion())
	summon_duel._start_round()
	summon_duel.f1.pos = Vector2(300, Game.GROUND_Y)
	summon_duel.f2.pos = Vector2(1050, Game.GROUND_Y)
	summon_duel.f1.facing = 1
	summon_duel.f2.facing = -1
	var basic := timed.duplicate(true)
	basic.spawn = {"entity": "clone", "fighter_ai": false, "invulnerable": true,
		"duration": 300, "hp": 100, "w": 68, "h": 120, "interval": 12}
	basic["id"] = "test_clone"
	var call_clone := _atk(basic)
	summon_duel.spawn_entity(summon_duel.f1, call_clone)
	summon_duel.spawn_entity(summon_duel.f2, call_timed)
	var basic_clone: Dictionary = summon_duel.entities[0]
	var golem_defender: Dictionary = summon_duel.entities[1]
	basic_clone.pos = Vector2(590, Game.GROUND_Y)
	golem_defender.pos = Vector2(660, Game.GROUND_Y)
	golem_defender.pilot.pos = golem_defender.pos
	var rival_life: float = summon_duel.f2.health
	basic_clone.spec.target_summons = false
	summon_duel._tick_entities()
	fails += _ok("invocación opt-out sigue al luchador principal", basic_clone.get("target_seq", -1) == -1 and golem_defender.hp == 350.0)
	basic_clone.spec.target_summons = true
	basic_clone.pos = Vector2(440, Game.GROUND_Y)
	basic_clone.cd = 0
	summon_duel._tick_entities()
	fails += _ok("invocación todavía fuera de alcance no consume el ataque", basic_clone.get("target_seq", -1) == golem_defender.seq and basic_clone.cd <= 0 and golem_defender.hp == 350.0)
	basic_clone.pos = golem_defender.pos - Vector2(65,0)
	summon_duel._tick_entities()
	fails += _ok("clon básico prioriza y daña al gólem rival, no al luchador", basic_clone.get("target_seq", -1) == golem_defender.seq and golem_defender.hp < 350.0 and summon_duel.f2.health == rival_life)
	summon_duel.update_focus(golem_defender.pilot)
	fails += _ok("piloto evita una invocación explícitamente invulnerable", golem_defender.pilot.npc_focus.is_empty())
	golem_defender.hp = 0
	summon_duel._tick_entities()
	fails += _ok("clon sin invocación enemiga vuelve al luchador principal", basic_clone.get("target_seq", -1) == -1)
	summon_duel.free()

	# Una lanza atraviesa muros y guardia. Pierce por sí solo conserva las reglas anteriores.
	var duel = _new_fight()
	var spear := _atk({"kind": "projectile", "ignore_guard": true, "damage": base.damage,
		"projectile": {"pierce": true, "speed": 20, "spawn_y": -50}})
	var regular := spear.duplicate(true)
	regular.ignore_guard = false
	duel.f1.pos = Vector2(300, Game.GROUND_Y)
	duel.f2.pos = Vector2(550, Game.GROUND_Y)
	duel.f1.facing = 1
	duel.f2.facing = -1
	duel.spawn_entity(duel.f2, obstacle)
	duel.spawn_projectile(duel.f1, regular)
	for i in range(16):
		duel._tick_projectiles()
	fails += _ok("pierce normal se detiene ante obsidiana", duel.f2.health == duel.f2.max_health and duel.projectiles.is_empty())
	duel.f2.state = Fighter.S.GUARD
	duel.f2.guard_frames = 1
	duel.spawn_projectile(duel.f1, spear)
	for i in range(16):
		duel._tick_projectiles()
	fails += _ok("ignore_guard atraviesa muro y parry", duel.f2.health < duel.f2.max_health and duel.entities[0].hp > 0)
	duel.f2.invuln = 5
	fails += _ok("ignore_guard respeta invulnerabilidad", duel._apply_hit(duel.f1, duel.f2, spear, 1, false) == "skip")
	duel.free()

	# Sin topes de balance: el daño repetido solo se rechaza si es absurdo (>1e7).
	CharDB._perms = ["spawn"]
	var repeat_ok_errors: Array = []
	var repeat_ok := {"kind": "spawn", "damage": [{"type": "fire", "amount": 5000}], "spawn": {"entity": "zone"}}
	CharDB._norm_attack(repeat_ok, "ataque_1", repeat_ok_errors)
	var repeat_bad_errors: Array = []
	var repeat_bad := {"kind": "spawn", "damage": [{"type": "fire", "amount": 1.0e8}], "spawn": {"entity": "zone"}}
	CharDB._norm_attack(repeat_bad, "ataque_1", repeat_bad_errors)
	fails += _ok("daño repetido: 5000 permitido y 1e8 rechazado", repeat_ok_errors.is_empty() and not repeat_bad_errors.is_empty())

	# --- Validador
	CharDB._perms = ["spawn"]
	var errs: Array = []
	var bad := base.duplicate(true)
	bad["spawn"] = {"entity": "volcan"}
	CharDB._norm_attack(bad, "ataque_1", errs)
	var rejects_entity := errs.size() > 0
	errs = []
	var heavy := base.duplicate(true)
	heavy["damage"] = [{"type": "fire", "amount": 1.0e8}]   # absurdo: fuera incluso del rango sin topes
	heavy["spawn"] = {"entity": "zone"}
	CharDB._norm_attack(heavy, "ataque_1", errs)
	var rejects_heavy := errs.size() > 0
	errs = []
	var wall := base.duplicate(true)
	wall["damage"] = []
	wall["spawn"] = {"entity": "barrier"}
	CharDB._norm_attack(wall, "ataque_1", errs)
	var wall_ok := errs.size() == 0
	print("validador spawn: entidad desconocida rechazada=", rejects_entity, " daño excesivo rechazado=", rejects_heavy, " muro sin daño ok=", wall_ok)
	if not (rejects_entity and rejects_heavy and wall_ok):
		fails += 1

	# Prueba de importación .CHA independiente de personajes de terceros.
	var phase_pack := _import_variant("t_phase_revive", func(files):
		var manifest: Dictionary = JSON.parse_string(files["manifest.json"].get_string_from_utf8())
		manifest.permissions = ["phase", "movement", "heal", "spawn"]
		files["manifest.json"] = JSON.stringify(manifest).to_utf8_buffer()
		_edit_cj(files, func(cj):
			cj["revive"] = {"chance": 0.35, "fraction": 0.4, "grace": 60}
			cj["phases"] = [{"id":"trial", "duration":3600, "protection_ticks":360, "flight":true,
				"slots":{"ataque_1":"attacks/persistent.json"}}]
			cj.sounds["revive"] = cj.sounds.hurt
			cj.skins[0]["effects"] = {"revive": cj.skins[0].sprites.hit})
		files["attacks/persistent.json"] = JSON.stringify({"id":"test_wall", "name":"Muro",
			"kind":"spawn", "damage":[], "spawn":{"entity":"barrier", "persistent":true, "duration":20}}).to_utf8_buffer())
	fails += _ok("importación de fase temporal, tótem y barrera persistente", phase_pack.ok)
	if phase_pack.ok:
		var normalized: Dictionary = phase_pack.character
		fails += _ok("campos y recursos revive normalizados", normalized.revive.chance == 0.35 and normalized.revive.grace == 60 and normalized.phases.trial.flight and normalized.phases.trial.duration == 3600 and normalized.phases.trial.protection_ticks == 360 and normalized.phases.trial.slots.ataque_1.spawn.persistent and CharDB.get_skin_res("t_phase_revive", "default").effects.has("revive") and CharDB.get_sounds("t_phase_revive").has("revive"))
		var reports := CharDB.diagnose("t_phase_revive")
		fails += _ok("diagnóstico reconoce revive, vuelo y spawn por fase", not reports.any(func(e): return e.level == "warn" or e.text.contains("'movement'") or e.text.contains("'spawn'") or e.text.contains("'heal'")))
		CharDB.remove_user("t_phase_revive")

	# Construcción sólida para ambos jugadores: tres bloques sobre el mismo punto.
	var build = _new_fight()
	var builder: Fighter = build.f1
	var target: Fighter = build.f2
	builder.pos = Vector2(350, Game.GROUND_Y)
	target.pos = Vector2(950, Game.GROUND_Y)
	builder.facing = 1
	var construction := wall.duplicate(true)
	construction["id"] = "blocks"
	construction["spawn"] = {"entity":"barrier", "persistent":true, "solid":true, "stackable":true,
		"w":80, "h":80, "x":160, "hp":300, "duration":20, "max_alive":4}
	var block_attack := _atk(construction)
	for i in range(3):
		build.spawn_entity(builder, block_attack)
	fails += _ok("construcción: apila tres bloques sin superposición", build.entities.size() == 3 and build.entities[0].pos == Vector2(510, Game.GROUND_Y) and build.entities[1].pos == Vector2(510, Game.GROUND_Y - 80) and build.entities[2].pos == Vector2(510, Game.GROUND_Y - 160))
	if build.entities.size() == 3:
		var left := 470.0
		var right := 550.0
		var top := Game.GROUND_Y - 240.0
		var begin := builder.pos
		builder.pos.x = 750
		build.resolve_solid_motion(builder, begin)
		fails += _ok("bloques detienen al dueño incluso con desplazamiento rápido", is_equal_approx(builder.pos.x + builder.data.w * 0.5, left))
		begin = target.pos
		target.pos.x = 350
		build.resolve_solid_motion(target, begin)
		fails += _ok("bloques detienen al rival incluso con desplazamiento rápido", is_equal_approx(target.pos.x - target.data.w * 0.5, right))
		builder.pos = Vector2(350, Game.GROUND_Y)
		build.portal_teleport(builder, builder, "offset", 450.0)
		fails += _ok("portal no coloca luchador dentro ni al otro lado del muro", is_equal_approx(builder.pos.x + builder.data.w * 0.5, left))
		builder.pos = Vector2(350, Game.GROUND_Y)
		var blocker_script := ScriptRunner.new(build, builder, [], "test")
		blocker_script._do({"act":"teleport","mode":"offset","x":450,"target":"self"})
		fails += _ok("teletransporte de script respeta también los bloques", is_equal_approx(builder.pos.x + builder.data.w * 0.5, left))
		target.pos = Vector2(510, top - 60)
		target.state = Fighter.S.AIR
		target.vel = Vector2(0, 100)
		target._integrate()
		fails += _ok("bloque superior sirve de plataforma sólida", is_equal_approx(target.pos.y, top) and target.grounded() and target.vel.y == 0)
		target.state = Fighter.S.AIR
		target.vel = Vector2(0, -14)
		target._integrate()
		fails += _ok("se puede saltar desde el bloque", target.pos.y < top)
		builder.pos = Vector2(350, top + 120)
		builder.flying = true
		builder.state = Fighter.S.AIR
		builder._drive = Vector2(1, 0)
		var passes := true
		for i in range(100):
			builder._integrate()
			passes = passes and builder.pos.x + builder.data.w * 0.5 <= left + 0.01
		fails += _ok("bloques detienen el vuelo del propio constructor", passes)
		# Al destruir el inferior, los bloques superiores permanecen y bloquean la subida.
		build._damage_entity(build.entities[0], 999)
		build._tick_entities()
		builder.flying = false
		builder.pos = Vector2(510, Game.GROUND_Y + builder.data.h)
		begin = builder.pos
		builder.pos.y = top - 100
		build.resolve_solid_motion(builder, begin)
		fails += _ok("bloques restantes flotan y no se atraviesan por debajo", build.entities.size() == 2 and is_equal_approx(builder.pos.y - builder.data.h, Game.GROUND_Y - 80))
		build.entities.clear()
		begin = builder.pos
		builder.pos.x += 300
		build.resolve_solid_motion(builder, begin)
		fails += _ok("al destruir bloques se libera el paso", is_equal_approx(builder.pos.x, begin.x + 300))
	build.queue_free()
	await get_tree().process_frame

	# Las poses de vuelo son opcionales y no ocultan animaciones de daño ni ataques.
	var fly_lab = _new_fight("cronos")
	var flyer: Fighter = fly_lab.f1
	flyer.skin = flyer.skin.duplicate(true)
	flyer.skin.anims["fly"] = flyer.skin.anims.idle
	flyer.skin.anims["fly_move"] = flyer.skin.anims.walk
	flyer.state = Fighter.S.AIR
	fails += _ok("salto mantiene animación anterior", flyer._current_anim() == flyer.skin.anims.air)
	flyer.flying = true
	flyer.vel = Vector2.ZERO
	fails += _ok("vuelo suspendido usa pose independiente", flyer._current_anim() == flyer.skin.anims.fly)
	flyer.vel = Vector2(5, 0)
	fails += _ok("vuelo en movimiento usa pose independiente", flyer._current_anim() == flyer.skin.anims.fly_move)
	flyer.state = Fighter.S.HIT
	fails += _ok("recibir daño conserva animación propia en vuelo", flyer._current_anim() == flyer.skin.anims.hit)
	fly_lab.queue_free()
	await get_tree().process_frame

	# Fase temporal, barreras sin caducidad y una segunda oportunidad por ronda.
	var arena = _new_fight()
	var hero = arena.f1
	hero.base_data = hero.base_data.duplicate(true)
	hero.base_data["flight"] = false
	hero.base_data.phases["trial"] = {"name": "Trial", "speed": 5.0, "jump": 16.0,
		"w": hero.data.w, "h": hero.data.h, "color": Color.WHITE, "slots": {}, "duration": 60, "flight": true}
	hero.set_phase("trial")
	for i in range(6):
		arena._fight_tick({"jump": i % 2 == 0}, {})
	fails += _ok("vuelo en fase temporal", hero.flying and hero.phase_remaining == 54)
	var permanent := wall.duplicate(true)
	permanent["id"] = "permanent"
	permanent.spawn = {"entity": "barrier", "persistent": true, "duration": 20, "max_alive": 1, "x": 160}
	arena.spawn_entity(hero, _atk(permanent))
	var first: int = arena.entities[0].seq
	for i in range(54):
		arena._fight_tick({}, {})
	arena.spawn_entity(hero, _atk(permanent))
	fails += _ok("fin de fase desactiva vuelo", not hero.flying and hero.phase_id == "base")
	fails += _ok("barrera persiste al terminar fase y al llegar al límite", arena.entities.size() == 1 and arena.entities[0].seq == first)
	arena._damage_entity(arena.entities[0], 3000.0)
	arena._tick_entities()
	fails += _ok("barrera persistente destructible", arena.entities.is_empty())
	hero.base_data.phases.trial["duration"] = 3600
	hero.base_data.phases.trial["protection_ticks"] = 360
	hero.add_status("poison", 500, 10.0)
	hero.set_phase("trial")
	var saved_hp: float = hero.health
	var attack: Dictionary = arena.f2.data.slots.ataque_1
	var safe: bool = not hero.status.has("poison")
	for i in range(360):
		safe = safe and arena._apply_hit(arena.f2, hero, attack, -1, true) == "immune"
		arena.dot_damage(hero, 10.0, "burn")
		arena.damage_direct(arena.f2, hero, [{"type": "blunt", "amount": 10.0}], [], false)
		hero.start_hit(20, Vector2(8, -4))
		safe = safe and not hero.add_status("poison", 60, 10.0) and hero.health == saved_hp and hero.state != Fighter.S.HIT
		arena._fight_tick({}, {})
	fails += _ok("protección de fase durante 360 ticks", safe)
	arena._apply_hit(arena.f2, hero, attack, -1, true)
	fails += _ok("al expirar se recibe daño sin perder vuelo", hero.health < saved_hp and hero.data.flight and hero.phase_remaining == 3240)
	hero.set_phase("base")
	hero.base_data["revive"] = {"chance": 1.0, "fraction": 0.4, "grace": 30}
	hero.health = 1.0
	arena.dot_damage(hero, 100.0, "burn")
	fails += _ok("resurrección ante daño periódico", is_equal_approx(hero.health, hero.max_health * 0.4) and hero.invuln == 30)
	var restored_hp: float = hero.health
	arena.damage_direct(null, hero, [{"type": "blunt", "amount": 99999.0}], [], false)
	arena.dot_damage(hero, 99999.0, "burn")
	fails += _ok("gracia del tótem protege de daño directo y periódico", hero.health == restored_hp and not hero.add_status("poison", 60, 10.0))
	for i in range(30):
		hero.tick({})
	fails += _ok("gracia del tótem expira", hero.revive_grace == 0)
	hero.invuln = 0
	arena.damage_direct(null, hero, [{"type": "blunt", "amount": 99999.0}], [], false)
	fails += _ok("solo una resurrección por ronda", hero.state == Fighter.S.KO)
	hero.reset_round(Vector2(430, Game.GROUND_Y), 1)
	fails += _ok("al reiniciar se recupera el intento", not hero.revive_used)
	arena.queue_free()
	await get_tree().process_frame

	# --- Muro: bloquea al rival y absorbe proyectiles
	var fight = _new_fight()
	var barrier := base.duplicate(true)
	barrier["id"] = "muro"
	barrier["damage"] = []
	barrier["spawn"] = {"entity": "barrier", "x": 200, "w": 40, "h": 130, "hp": 150, "duration": 600}
	fight.spawn_entity(fight.f1, _atk(barrier))
	_run(fight, 220, {}, {"move": -1.0})
	var passed: bool = fight.f2.pos.x < fight.f1.pos.x + 200.0
	var shot := {"id": "bala", "kind": "projectile", "startup": 5, "active": 2, "recovery": 10,
		"damage": [{"type": "physical", "amount": 30}], "projectile": {"speed": 12, "lifetime": 90, "w": 20, "h": 20}}
	var hp_before: float = float(fight.entities[0].hp) if not fight.entities.is_empty() else 0.0
	var f1_hp: float = fight.f1.health
	fight.f2.facing = -1
	fight.f2.attack_aim = Vector2(1.0, -1.0).normalized()
	fight.spawn_projectile(fight.f2, _atk(shot))
	var aimed_velocity: Vector2 = fight.projectiles[0].vel
	var aimed_ok: bool = aimed_velocity.x > 0.0 and aimed_velocity.y < 0.0 and absf(aimed_velocity.length() - 12.0) < 0.01
	fight.projectiles.clear()
	fight.f2.attack_aim = Vector2.ZERO
	fight.spawn_projectile(fight.f2, _atk(shot))
	var auto_ok: bool = absf(fight.projectiles[0].vel.y) < 0.01
	_run(fight, 40, {}, {})
	var absorbed: bool = fight.entities.size() == 0 or fight.entities[0].hp < hp_before
	print("muro: rival atravesó=", passed, " proyectil absorbido=", absorbed, " apuntado diagonal=", aimed_ok, " automático=", auto_ok, " dueño intacto=", fight.f1.health == f1_hp)
	if passed or not absorbed or not aimed_ok or not auto_ok or fight.f1.health != f1_hp:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Trampa: se arma, golpea una vez y desaparece
	fight = _new_fight()
	var trap := base.duplicate(true)
	trap["id"] = "mina"
	trap["spawn"] = {"entity": "trap", "x": 420, "w": 80, "h": 16, "arm": 10, "duration": 600}
	fight.spawn_entity(fight.f1, _atk(trap))
	_run(fight, 60, {}, {})
	var trap_ok: bool = fight.f2.health < fight.f2.max_health and fight.entities.size() == 0
	print("trampa: daño=", fight.f2.max_health - fight.f2.health, " consumida=", fight.entities.size() == 0)
	if not trap_ok:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Zona: golpea repetidamente y caduca
	fight = _new_fight()
	var zone := base.duplicate(true)
	zone["id"] = "charco"
	zone["spawn"] = {"entity": "zone", "x": (fight.f2.pos.x - fight.f1.pos.x) * fight.f1.facing, "w": 160, "h": 100, "interval": 20, "arm": 0, "duration": 120}
	fight.spawn_entity(fight.f1, _atk(zone))
	_run(fight, 100, {}, {})
	var dmg_zone: float = fight.f2.max_health - fight.f2.health
	_run(fight, 300, {}, {})      # el hitstop congela entidades unos frames: margen de sobra
	var zone_ok: bool = dmg_zone >= 80.0 and fight.entities.size() == 0
	print("zona: daño en 100 ticks=", dmg_zone, " caducó=", fight.entities.size() == 0)
	if not zone_ok:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Torreta: dispara al rival dentro de su alcance
	fight = _new_fight()
	var turret := base.duplicate(true)
	turret["id"] = "torre"
	turret["damage"] = [{"type": "pierce", "amount": 25}]
	turret["spawn"] = {"entity": "turret", "x": 80, "w": 46, "h": 70, "hp": 100, "interval": 30, "arm": 5, "range": 700, "duration": 400,
		"projectile": {"speed": 10, "lifetime": 80, "w": 20, "h": 10}}
	fight.spawn_entity(fight.f1, _atk(turret))
	var shots_seen := false
	for i in range(220):
		fight._fight_tick({}, {})
		if fight.projectiles.size() > 0:
			shots_seen = true
	print("torreta: disparó=", shots_seen, " daño=", fight.f2.max_health - fight.f2.health)
	if not shots_seen or fight.f2.health >= fight.f2.max_health:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Clones: varios a la vez, caminan y golpean
	fight = _new_fight()
	var cl := base.duplicate(true)
	cl["id"] = "eco"
	cl["spawn"] = {"entity": "clone", "x": -60, "count": 2, "spread": 120, "w": 56, "h": 120, "hp": 100, "speed": 5, "interval": 25, "duration": 400, "max_alive": 2}
	fight.spawn_entity(fight.f1, _atk(cl))
	var n_clones: int = fight.entities.size()
	_run(fight, 200, {}, {})
	print("clones: creados=", n_clones, " daño=", fight.f2.max_health - fight.f2.health)
	if n_clones != 2 or fight.f2.health >= fight.f2.max_health:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Tiempo detenido: el rival no se mueve ni corre el reloj; luego se reanuda
	Game.stage_id = "arena" # el test de timestop no debe depender del mapa aleatorio ni de sus caídas
	fight = _new_fight()
	fight.phase = "fight"
	fight.start_timestop(fight.f1, 60)
	var x2: float = fight.f2.pos.x
	var t0: int = fight.timer_frames
	for i in range(30):
		fight._fight_tick({"move": 1.0}, {"move": -1.0})
	var held: bool = absf(fight.f2.pos.x - x2) < 0.01 and fight.timer_frames == t0 and fight.f1.pos.x > 430.0
	for i in range(40):
		fight._fight_tick({}, {"move": -1.0})
	var resumed: bool = fight.freeze_t == 0 and fight.f2.pos.x < x2
	fight.start_timestop(fight.f1, 60)
	var no_chain: bool = fight.freeze_t == 60      # sin enfriamiento global: se puede volver a lanzar
	print("timestop: congelado=", held, " reanudado=", resumed, " reencadenable=", no_chain)
	if not held or not resumed or not no_chain:
		fails += 1
	var tsp := base.duplicate(true)
	tsp["timestop"] = 60
	CharDB._perms = []
	var terr: Array = []
	CharDB._norm_attack(tsp, "ataque_1", terr)
	print("timestop sin permiso rechazado=", terr.size() > 0)
	if terr.is_empty():
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Sin topes de balance: entidades repetitivas aceptan daño alto
	var big := base.duplicate(true)
	big["id"] = "enorme"
	big["damage"] = [{"type": "physical", "amount": 5000.0}]
	big["startup"] = 5000
	big["active"] = 2000
	big["knockback"] = {"x": 500, "y": -500}
	big["hitstun"] = 9999
	big["timestop"] = 100000
	big["spawn"] = {"entity": "zone", "x": 100, "w": 5000, "h": 3000, "hp": 1000000, "duration": 99999, "interval": 5, "max_alive": 30, "count": 10}
	var berr: Array = []
	CharDB._perms = ["spawn", "time"]
	var ba: Dictionary = CharDB._norm_attack(big, "ataque_1", berr)
	print("tope de daño repetitivo: errores=", berr, " daño=", ba.damage[0].amount)
	if berr.size() > 0 or not is_equal_approx(ba.damage[0].amount, 5000.0):
		fails += 1

	# --- Fases: Titán cambia de habilidades y estadísticas
	Game.mode = "versus"
	Game.p1_id = "titan"
	Game.p2_id = "filo"
	fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.phase = "fight"
	var tf: Fighter = fight.f1
	var a1_base: String = tf.data.slots.ataque_1.id
	var spd_base: float = tf.data.speed
	var ok_phase := tf.set_phase("coloso")
	var changed: bool = tf.phase_id == "coloso" and tf.data.slots.ataque_1.id != a1_base and tf.data.speed < spd_base
	var locked: bool = tf.set_phase("base")                 # sin enfriamiento: cambio libre
	fight.f1.health = fight.f1.max_health * 0.2
	tf.phase_lock = 0
	tf.set_phase("base")
	tf.phase_lock = 0
	fight.fire(tf, "hurt", {})                              # regla: poca vida => despierta solo
	var auto: bool = tf.phase_id == "coloso"
	tf.reset_round(Vector2(430, 600), 1)
	var restored: bool = tf.phase_id == "base" and tf.data.slots.ataque_1.id == a1_base
	print("fases: cambio=", ok_phase and changed, " cambio_libre=", locked, " auto=", auto, " reinicio=", restored)
	if not (ok_phase and changed and locked and auto and restored):
		fails += 1
	var pa := base.duplicate(true)
	pa["phase"] = "coloso"
	CharDB._perms = []
	var perr: Array = []
	CharDB._norm_attack(pa, "ataque_1", perr)
	print("phase sin permiso rechazado=", perr.size() > 0)
	if perr.is_empty():
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Invocación: camina hacia el rival y lo golpea
	fight = _new_fight()
	var minion := base.duplicate(true)
	minion["id"] = "dron"
	minion["spawn"] = {"entity": "summon", "x": 80, "w": 44, "h": 60, "hp": 100, "speed": 5, "interval": 25, "duration": 400}
	fight.spawn_entity(fight.f1, _atk(minion))
	var x0: float = fight.entities[0].pos.x
	_run(fight, 200, {}, {})
	var moved: bool = fight.entities.size() == 0 or fight.entities[0].pos.x > x0 + 100.0
	print("invocación: avanzó=", moved, " daño=", fight.f2.max_health - fight.f2.health)
	if not moved or fight.f2.health >= fight.f2.max_health:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame

	# --- Dibujo: las cinco entidades presentes durante varios frames reales
	fight = _new_fight()
	for kind in CharDB.ENTITY_TYPES:
		var d := base.duplicate(true)
		d["id"] = "draw_" + kind
		d["damage"] = [{"type": "physical", "amount": 20}]
		d["spawn"] = {"entity": kind, "x": 60 + 70 * CharDB.ENTITY_TYPES.find(kind), "w": 50, "h": 60, "duration": 300,
			"projectile": {"speed": 8, "lifetime": 60, "w": 14, "h": 8}}
		fight.spawn_entity(fight.f1, _atk(d))
	fight.debug = true
	for k in range(4):
		await get_tree().process_frame
	print("dibujo de entidades: ", fight.entities.size(), " entidades dibujadas sin errores")
	fight.queue_free()
	await get_tree().process_frame

	# --- Límites: max_alive por habilidad y tope global
	fight = _new_fight()
	var capped := base.duplicate(true)
	capped["id"] = "unica"
	capped["spawn"] = {"entity": "zone", "x": 100, "max_alive": 1, "duration": 600}
	var capped_atk := _atk(capped)
	for i in range(5):
		fight.spawn_entity(fight.f1, capped_atk)
	var one_only: bool = fight.alive_count(fight.f1, "unica") == 1
	for i in range(40):
		var spam := capped.duplicate(true)
		spam["id"] = "spam%d" % i
		spam["spawn"] = {"entity": "zone", "x": 100 + i, "max_alive": 4, "duration": 600}
		fight.spawn_entity(fight.f1 if i % 2 == 0 else fight.f2, _atk(spam))
	var capped_ok: bool = fight.entities.size() <= fight.MAX_ENTITIES
	print("límites: max_alive respetado=", one_only, " tope global respetado=", capped_ok, " (", fight.entities.size(), ")")
	if not one_only or not capped_ok:
		fails += 1
	fight.queue_free()
	await get_tree().process_frame
	return fails


func _phase1_regression_tests() -> int:
	var fails := 0
	print("--- Fase 1: regresiones de estabilidad")

	# Dos hitboxes activas en el mismo tick deben resolver ambos impactos no letales.
	var fight = _new_fight()
	var atk := {
		"kind": "melee", "startup": 0, "active": 4, "max_hits": 1, "rehit": 8,
		"hitbox": Rect2(0, -100, 100, 100),
		"damage": [{"type": "physical", "amount": 10.0}],
		"knockback": Vector2(2, -1), "hitstun": 12, "effects": [],
		"hitstop": 6, "gain": 0.0, "color": Color.WHITE, "slot": "ataque_1"
	}
	fight.f1.pos = Vector2(600, Game.GROUND_Y)
	fight.f2.pos = Vector2(640, Game.GROUND_Y)
	fight.f1.facing = 1
	fight.f2.facing = -1
	for fighter in [fight.f1, fight.f2]:
		fighter.attack = atk.duplicate(true)
		fighter.state = Fighter.S.ATTACK
		fighter.atk_frame = 1
		fighter.atk_hits = 0
	var hit_1 = fight._melee_check(fight.f1, fight.f2)
	var hit_2 = fight._melee_check(fight.f2, fight.f1)
	if hit_1 != null:
		fight._apply_hit(fight.f1, fight.f2, hit_1, 1, true)
	if hit_2 != null:
		fight._apply_hit(fight.f2, fight.f1, hit_2, -1, true)
	var trade_ok: bool = hit_1 != null and hit_2 != null and fight.f1.health < fight.f1.max_health and fight.f2.health < fight.f2.max_health
	fails += _ok("impactos simultáneos no letales se resuelven para ambos", trade_ok)
	fails += _ok("impactos simultáneos comparten un solo cuadro de pausa", fight.hitstop == 1)
	fight._fight_tick({}, {})
	fight._impact_pause(30)
	fails += _ok("la ráfaga no encadena pausas", fight.hitstop == 0)
	fight.tick_count += 10
	fight._impact_pause(0)
	fails += _ok("se respeta la pausa desactivada", fight.hitstop == 0)
	fight._impact_pause(30)
	fails += _ok("máximo dos cuadros de impacto", fight.hitstop == 2)
	var sample := AudioStreamWAV.new()
	var player := Sfx.new()
	fails += _ok("el sonido sin bucle se reutiliza", player.prepare_one_shot(sample) == sample)
	sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var once := player.prepare_one_shot(sample) as AudioStreamWAV
	fails += _ok("un efecto con bucle se aísla sin alterar la fuente", once != sample and once.loop_mode == AudioStreamWAV.LOOP_DISABLED and sample.loop_mode == AudioStreamWAV.LOOP_FORWARD)
	player.free()
	fight.queue_free()
	await get_tree().process_frame

	# El guard break debe vaciar el medidor y sacar al defensor del estado de guardia.
	fight = _new_fight()
	fight.f2.state = Fighter.S.GUARD
	fight.f2.facing = -1
	fight.f2.guard_frames = 120
	fight.f2.guard_meter = 1.0
	var guard_result: String = fight._apply_hit(fight.f1, fight.f2, atk, 1, true)
	var guard_break_ok: bool = guard_result == "block" and fight.f2.guard_meter == 0.0 and fight.f2.guard_break_t > 0 and fight.f2.state == Fighter.S.HIT
	fails += _ok("guard break: medidor agotado y estado recuperable", guard_break_ok)
	fight.queue_free()
	await get_tree().process_frame

	# Un KO durante hitstop conserva el estado y no avanza la simulación hasta reanudar.
	fight = _new_fight()
	fight.f2.health = 1.0
	var ko_result: String = fight._apply_hit(fight.f1, fight.f2, atk, 1, false)
	var frozen_tick: int = fight.tick_count
	var frozen_frames: int = fight.hitstop
	for i in range(frozen_frames):
		fight._fight_tick({}, {})
	var ko_hitstop_ok: bool = ko_result == "hit" and fight.f2.state == Fighter.S.KO and fight.f2.health == 0.0 and fight.tick_count == frozen_tick and fight.hitstop == 0
	fails += _ok("KO durante hitstop no adelanta ticks de combate", ko_hitstop_ok)
	fight.queue_free()
	await get_tree().process_frame

	# Proyectiles normales y de torreta pasan por el mismo límite global y por dueño.
	fight = _new_fight()
	var projectile_attack := {
		"slot": "ataque_1",
		"projectile": {"burst_count": 1, "spread_degrees": 0.0, "speed": 8.0, "vy": 0.0,
			"spawn_x": 20.0, "spawn_y": -40.0, "lifetime": 120, "w": 12.0, "h": 12.0,
			"color": Color.WHITE, "pierce": false, "steerable": false, "turn_rate": 0.08}
	}
	for i in range(1600):
		fight.spawn_projectile(fight.f1 if i % 2 == 0 else fight.f2, projectile_attack)
	var p1_count := 0
	var p2_count := 0
	for p in fight.projectiles:
		if p.owner == fight.f1:
			p1_count += 1
		elif p.owner == fight.f2:
			p2_count += 1
	var projectile_caps_ok: bool = fight.projectiles.size() == fight.MAX_PROJECTILES and p1_count <= fight.MAX_PROJECTILES_PER_OWNER and p2_count <= fight.MAX_PROJECTILES_PER_OWNER
	fails += _ok("proyectiles: límites global y por luchador", projectile_caps_ok)
	fight.queue_free()
	await get_tree().process_frame

	# El tope por propietario también se aplica a entidades y estructuras ambientales.
	fight = _new_fight()
	var spawn_spec := {"entity": "barrier", "x": 0.0, "w": 20.0, "h": 30.0, "hp": 10.0,
		"duration": 600, "interval": 30, "max_alive": 50, "color": Color.WHITE}
	for i in range(250):
		fight._spawn_one(fight.f1, {"id": "p1_%d" % i, "slot": "ataque_1", "spawn": spawn_spec}, 0.0)
	for i in range(250):
		fight._spawn_one(fight.f2, {"id": "p2_%d" % i, "slot": "ataque_1", "spawn": spawn_spec}, 0.0)
	var owner1 := 0
	var owner2 := 0
	for e in fight.entities:
		if e.owner == fight.f1:
			owner1 += 1
		elif e.owner == fight.f2:
			owner2 += 1
	var entity_caps_ok: bool = fight.entities.size() == fight.MAX_ENTITIES and owner1 == fight.MAX_PER_OWNER and owner2 == fight.MAX_PER_OWNER
	fight.entities.clear()
	for i in range(fight.MAX_PER_OWNER + 20):
		fight.spawn_structure(fight.f1, 20.0, 30.0, 10.0, 600)
	var structure_cap_ok: bool = fight.entities.size() == fight.MAX_PER_OWNER
	fails += _ok("entidades y estructuras: límites global y por propietario", entity_caps_ok and structure_cap_ok)
	fight.queue_free()
	await get_tree().process_frame

	# Al iniciar la ronda siguiente se limpia el estado transitorio y se conserva la energía.
	fight = _new_fight()
	fight.round_no = 2
	fight.f1.energy = 42.0
	fight.f2.energy = 57.0
	fight.f1.health = 1.0
	fight.f1.add_status("burn", 60, 1.0)
	fight.spawn_projectile(fight.f1, projectile_attack)
	fight._spawn_one(fight.f1, {"id": "round_entity", "slot": "ataque_1", "spawn": spawn_spec}, 0.0)
	fight.add_afterimages(fight.f1, 2, 60, Color.WHITE)
	fight.portal_fx.append({"pos": Vector2.ZERO, "life": 10, "max": 10, "color": Color.WHITE})
	fight.visual_events.append({"kind": "ring", "pos": Vector2.ZERO, "life": 10, "max": 10, "color": Color.WHITE, "size": 20.0})
	fight.zone_shakes.append({"center": Vector2.ZERO, "radius": 100.0, "strength": 2.0, "life": 10, "max": 10})
	fight.cinematic_t = 60
	fight.cinematic_label = "PRUEBA"
	fight._start_round()
	var round_reset_ok := is_equal_approx(fight.f1.energy, 42.0) and is_equal_approx(fight.f2.energy, 57.0)
	round_reset_ok = round_reset_ok and fight.f1.health == fight.f1.max_health and fight.f1.status.is_empty()
	round_reset_ok = round_reset_ok and fight.projectiles.is_empty() and fight.entities.is_empty()
	round_reset_ok = round_reset_ok and fight.afterimages.is_empty() and fight.portal_fx.is_empty() and fight.visual_events.is_empty()
	round_reset_ok = round_reset_ok and fight.zone_shakes.is_empty() and fight.cinematic_t == 0 and fight.cinematic_label == ""
	fails += _ok("reinicio de ronda limpia estados/FX y conserva energía", round_reset_ok)
	fight.queue_free()
	await get_tree().process_frame

	# Cierre de ronda: cancelar acciones incompletas, evitar doble conteo y anunciar ganador.
	fight = _new_fight()
	fight.phase = "fight"
	fight.f1.health = fight.f1.max_health
	fight.f2.health = 0.0
	fight.f1.start_attack("ataque_1")
	fight.f1.buffer["ataque_2"] = true
	fight.spawn_projectile(fight.f1, projectile_attack)
	# Inyecta dos voces de prueba asociadas a cada luchador para verificar que
	# las voces inactivas se limpian al cerrar el asalto (sin depender del hardware).
	AudioManager.stop_all_custom_audio()
	var voice_1 := AudioStreamPlayer.new()
	var voice_2 := AudioStreamPlayer.new()
	AudioManager.add_child(voice_1)
	AudioManager.add_child(voice_2)
	AudioManager._protected_voices.append(voice_1)
	AudioManager._protected_voices.append(voice_2)
	AudioManager._voice_owners[voice_1.get_instance_id()] = fight.f1.get_instance_id()
	AudioManager._voice_owners[voice_2.get_instance_id()] = fight.f2.get_instance_id()
	Engine.time_scale = 0.4
	fight.hitstop = 9
	fight._end_round()
	var round_end_ok: bool = fight.phase == "round_end" and fight.wins[0] == 1
	round_end_ok = round_end_ok and fight.msg.contains(str(fight.f1.data.get("name", "")).to_upper())
	round_end_ok = round_end_ok and fight.msg_t == 75 and fight.phase_t == 75
	round_end_ok = round_end_ok and is_equal_approx(Engine.time_scale, 1.0) and fight.hitstop == 0
	round_end_ok = round_end_ok and fight.f1.attack == null and fight.f1.buffer.is_empty() and fight.projectiles.is_empty()
	round_end_ok = round_end_ok and AudioManager.active_custom_voice_count() == 0
	fight._end_round()
	round_end_ok = round_end_ok and fight.wins[0] == 1
	fails += _ok("fin de ronda: limpia acciones y voces inactivas, anuncia ganador y no cuenta dos veces", round_end_ok)
	fight.queue_free()
	await get_tree().process_frame
	fails += _ok("salir del combate no deja voces de audio huérfanas", AudioManager.active_custom_voice_count() == 0)

	# Preflight: un luchador válido puede usar recursos propios o respaldos; un id
	# inexistente se detecta antes de iniciar una pelea.
	var preflight_valid: Dictionary = CharDB.preflight_character_resources("arcano", "default")
	var preflight_missing: Dictionary = CharDB.preflight_character_resources("__personaje_inexistente__", "")
	fails += _ok("preflight acepta personaje válido y registra advertencias opcionales", preflight_valid.get("ok", false) and preflight_valid.has("warnings"))
	fails += _ok("preflight bloquea personaje inexistente antes del combate", not preflight_missing.get("ok", true) and not preflight_missing.get("errors", []).is_empty())

	# La caché de recursos debe conservar solo los personajes activos tras el combate.
	CharDB.get_portrait("filo", "default")
	CharDB.get_skin_res("filo", "default")
	CharDB.get_sounds("filo")
	CharDB.get_music("filo")
	CharDB._audio_load_warnings["filo"] = ["diagnóstico de prueba"]
	CharDB.trim_cache(["arcano"])
	var cache_trim_ok: bool = not CharDB._portrait_cache.has("filo/default")
	cache_trim_ok = cache_trim_ok and not CharDB._skin_cache.has("filo/default")
	cache_trim_ok = cache_trim_ok and not CharDB._sound_cache.has("filo")
	cache_trim_ok = cache_trim_ok and not CharDB._music_cache.has("filo")
	cache_trim_ok = cache_trim_ok and not CharDB._audio_load_warnings.has("filo")
	fails += _ok("caché: libera texturas, sonidos, música y diagnósticos de luchadores inactivos", cache_trim_ok)
	CharDB.clear_cache()

	fails += _ok("presupuesto de scripts acotado para cada luchador", ScriptRunner.MAX_ACTIONS_PER_TICK == 1000)
	return fails


# ================================================================ assets por personaje (skins, sprites, sonido)

func _ok(label: String, cond: bool) -> int:
	print("  %s: %s" % [label, cond])
	return 0 if cond else 1


## Crea un .CHA a partir de samples/sombra.cha con otro id y una función que modifica sus archivos.
func _make_cha(path: String, new_id: String, mutate: Callable) -> void:
	var z := ZIPReader.new()
	z.open("res://samples/sombra.cha")
	var files := {}
	for n in z.get_files():
		if not n.ends_with("/"):
			files[n] = z.read_file(n)
	z.close()
	var man = JSON.parse_string(files["manifest.json"].get_string_from_utf8())
	man["id"] = new_id
	files["manifest.json"] = JSON.stringify(man).to_utf8_buffer()
	mutate.call(files)
	var zp := ZIPPacker.new()
	zp.open(path)
	for n in files.keys():
		zp.start_file(n)
		zp.write_file(files[n])
		zp.close_file()
	zp.close()


func _edit_cj(files: Dictionary, edit: Callable) -> void:
	var cj = JSON.parse_string(files["character.json"].get_string_from_utf8())
	edit.call(cj)
	files["character.json"] = JSON.stringify(cj).to_utf8_buffer()


func _import_variant(id: String, mutate: Callable) -> Dictionary:
	var path := "user://test_%s.cha" % id
	_make_cha(path, id, mutate)
	var r := CharDB.import_cha(path)
	DirAccess.remove_absolute(path)
	return r


func _has_warning(r: Dictionary, needle: String) -> bool:
	for w in r.warnings:
		if str(w).contains(needle):
			return true
	return false


func _asset_tests() -> int:
	var fails := 0
	print("--- assets por personaje")

	# Cronos y Titán: validar recursos propios generados, sin alterar sus mecánicas.
	for cid in ["cronos", "titan"]:
		var visual := CharDB.get_skin_res(cid, "default")
		fails += _ok("%s: sprites de estados y ataques cargados" % cid, visual.has_sprites and ["idle", "walk", "air", "hit", "guard", "ko"].all(func(k): return visual.anims.has(k)) and visual.attacks.size() == 4)
		fails += _ok("%s: retrato cargado" % cid, CharDB.get_portrait(cid, "default") != null)
		var audio := CharDB.get_sounds(cid)
		fails += _ok("%s: sonidos decodificados" % cid, audio.has("jump") and audio.jump.size() > 0 and audio.jump[0] is AudioStream)

	# Anulación de poderes: silencio, sellado, disipar, limpiar, ward e inmunidad.
	fails += _ok("Sellador cargado sin errores", CharDB.get_character("sellador") != null)
	var nf = _mk_fight("sellador", "arcano", 1)
	var na: Fighter = nf.f1
	var nb: Fighter = nf.f2
	nb.add_status("silence", 60, 1.0)
	fails += _ok("silencio bloquea habilidades ofensivas pero no el escudo", not nb.can_use("ataque_1") and not nb.can_use("ulti"))
	nb.add_status("seal", 60, 1.0)
	fails += _ok("sellado bloquea el escudo", not nb.can_use("escudo"))
	nb.add_status("cleanse", 1, 1.0)
	fails += _ok("limpiar quita estados negativos", not nb.status.has("silence") and not nb.status.has("seal"))
	nb.add_status("haste", 300, 1.0)
	nb.add_status("slow", 300, 0.3)
	nb.add_status("dispel", 1, 0.0)
	fails += _ok("disipar (buffs) quita bonificaciones y respeta negativos", not nb.status.has("haste") and nb.status.has("slow"))
	nb.add_status("dispel", 1, 2.0)
	fails += _ok("disipar (todo) vacía los estados", nb.status.is_empty())
	nb.add_status("ward", 300, 1.0)
	var blocked := not nb.add_status("silence", 60, 1.0)
	nb.add_status("haste", 300, 1.0)
	nb.add_status("dispel", 1, 2.0)
	fails += _ok("ward bloquea silencio y disipar", blocked and not nb.status.has("silence") and nb.status.has("haste"))
	nb.status.clear()
	nb.add_status("immune", 300, 1.0)
	fails += _ok("immune bloquea estados negativos", not nb.add_status("burn", 60, 5.0) and not nb.status.has("burn"))
	nb.status.clear()
	nb.add_status("ward", 300, 1.0)
	nf.start_timestop(na, 60)
	fails += _ok("ward bloquea el tiempo detenido", nf.freeze_t == 0)
	nb.status.clear()
	nb.attack = nb.data.slots.ataque_1
	nb.slot_in_use = "ataque_1"
	nb.state = Fighter.S.ATTACK
	nb.atk_frame = 2
	nb.add_status("silence", 60, 1.0)
	fails += _ok("silenciar interrumpe un ataque en carga", nb.attack == null)
	var sa: Dictionary = CharDB.get_character("sellador").slots.ulti
	fails += _ok("self_effects del ulti (ward, immune) normalizados", sa.self_effects.size() == 2)
	nf.queue_free()
	await get_tree().process_frame

	# Las rutas de recursos deben tener longitud acotada incluso antes de abrir el ZIP.
	fails += _ok("rutas .CHA: rechaza rutas vacías o mayores de 1024 caracteres", not CharDB._safe_path("x".repeat(1025)) and not CharDB._safe_path(""))

	# El límite del paquete comprimido se aplica antes de copiarlo a la ubicación temporal.
	var old_cha_limit: int = CharDB.MAX_CHA_BYTES
	var size_probe_path := "user://phase1_size_limit.cha"
	var size_probe := FileAccess.open(size_probe_path, FileAccess.WRITE)
	if size_probe != null:
		size_probe.store_buffer(PackedByteArray([0x50, 0x4b, 0x03, 0x04, 0x00, 0x00, 0x00, 0x00]))
		size_probe.close()
	CharDB.MAX_CHA_BYTES = 4
	var oversized_pack: Dictionary = CharDB.import_cha(size_probe_path)
	CharDB.MAX_CHA_BYTES = old_cha_limit
	DirAccess.remove_absolute(size_probe_path)
	fails += _ok(".CHA: rechaza el tamaño comprimido antes de copiar el archivo", not oversized_pack.ok and str(oversized_pack.error).contains("Tamaño inválido"))
	var bad_signature_path := "user://phase1_bad_signature.cha"
	var bad_signature_file := FileAccess.open(bad_signature_path, FileAccess.WRITE)
	if bad_signature_file != null:
		bad_signature_file.store_buffer("NOPE".to_utf8_buffer())
		bad_signature_file.close()
	var bad_signature_result: Dictionary = CharDB.import_cha(bad_signature_path)
	DirAccess.remove_absolute(bad_signature_path)
	fails += _ok(".CHA: rechaza archivos que no tienen cabecera ZIP", not bad_signature_result.ok and str(bad_signature_result.error).contains("no es un paquete"))

	# 1) Paquete integrado (carpeta): skins, herencia, retrato por skin
	# Arcano cambió a gráficos procedurales; Cronos mantiene las hojas reales.
	var arcano = CharDB.get_character("arcano")
	# El árbol versionado tiene un Arcano procedural, mientras que el
	# generador de assets de CI produce la variante clásica con hojas.
	# Comprobar el renderer realmente declarado; nunca exigir que ambos
	# formatos tengan las mismas claves.
	var arcano_visual_ok := false
	if arcano != null and arcano.visual_mode == "code":
		arcano_visual_ok = arcano.code_visual.has("idle") and arcano.code_visual.has("walk") and not arcano.code_visual.idle.frames.is_empty() and not arcano.code_visual.walk.frames.is_empty()
	elif arcano != null and arcano.visual_mode in ["assets", "hybrid"]:
		var arcano_skin := CharDB.get_skin_res("arcano", "default")
		arcano_visual_ok = arcano_skin.has_sprites and arcano_skin.anims.has("idle") and arcano_skin.anims.has("walk") and arcano_skin.attacks.has("ataque_1") and arcano_skin.anims.idle.frames > 0 and arcano_skin.anims.walk.frames > 0
	fails += _ok("arcano: renderer declarado y poses de reposo/caminata válidas", arcano_visual_ok)
	var sk := CharDB.get_skin_res("cronos", "default")
	fails += _ok("cronos: sprites idle/walk/air/hit/guard/ko cargados", sk.has_sprites and ["idle", "walk", "air", "hit", "guard", "ko"].all(func(k): return sk.anims.has(k)))
	fails += _ok("cronos: hoja de ataque, proyectil y cuadros", sk.attacks.has("ataque_1") and sk.projectiles.has("ataque_3") and sk.anims.idle.frames == 4 and sk.anims.idle.fw == 128)
	var sk2 := CharDB.get_skin_res("cronos", "paradoja")
	fails += _ok("skin 'paradoja' hereda hojas y cambia tinte", sk2.anims.has("idle") and sk2.tint != sk.tint and sk2.anims.idle.tex == sk.anims.idle.tex)
	fails += _ok("retrato propio por skin", CharDB.get_portrait("cronos", "paradoja") != CharDB.get_portrait("cronos", "default"))
	fails += _ok("skin desconocida cae a la primera", CharDB.get_skin_res("arcano", "no_existe").id == "default")
	var ing := CharDB.get_skin_res("ingeniero", "default")
	fails += _ok("ingeniero: sprites de entidades por ranura", ing.entities.size() > 0)
	var fl := CharDB.get_skin_res("filo", "default")
	fails += _ok("filo (sin música) también carga", fl.has_sprites and CharDB.get_music("filo") == null)
	var op = CharDB.get_character("operador")
	fails += _ok("Operador: retrato y visual táctico", op != null and CharDB.get_portrait("operador", "default") != null and op.id == "operador")
	fails += _ok("Operador: pistola, escopeta, lanzamisiles y escudo blindado", op != null and op.slots.ataque_1.id == "pistola_rapida" and op.slots.ataque_2.id == "escopeta" and op.slots.ataque_3.id == "lanzamisiles" and op.slots.escudo.name == "Escudo antidisturbios blindado")
	fails += _ok("Operador: ulti con 16 balas dirigibles", op != null and op.slots.ulti.projectile.burst_count == 16 and op.slots.ulti.projectile.steerable)
	var op_fight = load("res://scripts/fight_screen.gd").new()
	Game.mode = "versus"
	Game.p1_id = "operador"
	Game.p2_id = "filo"
	add_child(op_fight)
	op_fight.phase = "fight"
	op_fight.f1.state = Fighter.S.ATTACK
	op_fight.f1.slot_in_use = "ulti"
	op_fight.f1.aim_input = Vector2.RIGHT
	op_fight.f1.attack_aim = Vector2.RIGHT
	op_fight.spawn_projectile(op_fight.f1, op_fight.f1.data.slots.ulti)
	var volley_ok: bool = op_fight.projectiles.size() == 16
	var before_aim: Vector2 = op_fight.projectiles[0].vel
	op_fight.f1.aim_input = Vector2.UP
	op_fight._tick_projectiles()
	var steering_ok: bool = op_fight.projectiles.size() == 16 and op_fight.projectiles[0].vel.y < before_aim.y
	fails += _ok("Operador: cambia el rumbo de la ráfaga en vuelo", volley_ok and steering_ok)
	op_fight.queue_free()
	await get_tree().process_frame
	var snd := CharDB.get_sounds("arcano")
	var all_ok: bool = snd.has("hit") and snd.hit.size() == 2 and snd.has("ataque_2_hit") and snd.has("ulti")
	for ev in snd.keys():
		for st in snd[ev]:
			all_ok = all_ok and st is AudioStream and st.get_length() > 0.0
	fails += _ok("arcano: sonidos .ogg (con variantes) decodificados", all_ok)
	fails += _ok("arcano: música .ogg", CharDB.get_music("arcano") != null and CharDB.get_music("arcano").get_length() > 5.0)

	# 2) Paquete .CHA (ZIP): wav + ogg + mp3, carga diferida desde el ZIP
	var ss := CharDB.get_skin_res("sombra", "default")
	fails += _ok("sombra.cha: sprites cargados desde el ZIP", ss.has_sprites and ss.attacks.size() == 4 and ss.projectiles.has("ataque_1"))
	var sn := CharDB.get_sounds("sombra")
	var wav_ok: bool = sn.has("jump") and sn.jump[0] is AudioStreamWAV and sn.jump[0].get_length() > 0.1
	var ogg_ok: bool = sn.has("ko") and sn.ko[0] is AudioStreamOggVorbis and sn.ko[0].get_length() > 0.3
	fails += _ok("sombra.cha: WAV (parser propio) y OGG", wav_ok and ogg_ok and sn.hit.size() == 2)
	var mus := CharDB.get_music("sombra")
	fails += _ok("sombra.cha: música MP3", mus is AudioStreamMP3 and mus.get_length() > 5.0)
	var skin_ids: Array = CharDB.get_character("sombra").skins.map(func(s): return s.id)
	fails += _ok("sombra.cha: skins declaradas", skin_ids == ["default", "carmesi"])

	# 2b) Compatibilidad con ZIP dentro de carpeta y alias habituales de nombres.
	var r := _import_variant("t_nested", func(f):
		var moved := {}
		for path in f.keys():
			moved["paquete_personaje/" + str(path)] = f[path]
		f.clear()
		f.merge(moved)	
	)
	var nested_skin := CharDB.get_skin_res("t_nested", "default") if r.ok else {}
	fails += _ok(".CHA con carpeta raíz: carga skins y ataques desde rutas internas", r.ok and nested_skin.has_sprites and nested_skin.attacks.has("ataque_1"))
	r = _import_variant("t_alias", func(f):
		_edit_cj(f, func(cj):
			var sprites = cj.skins[0].sprites
			sprites["shield"] = sprites["guard"]
			sprites.erase("guard")
			var attacks = cj.skins[0].attacks
			attacks["attack_1"] = attacks["ataque_1"]
			attacks.erase("ataque_1")
		)
	)
	var alias_skin := CharDB.get_skin_res("t_alias", "default") if r.ok else {}
	fails += _ok("alias shield/attack_1: se conectan a guard/ataque_1", r.ok and alias_skin.anims.has("guard") and alias_skin.attacks.has("ataque_1"))
	r = _import_variant("t_effects", func(f):
		_edit_cj(f, func(cj):
			cj.skins[0]["effects"] = {"shield": {"file": "assets/skins/base/idle.png", "frames": 4, "fps": 8}, "dash": {"file": "assets/skins/base/walk.png", "frames": 6, "fps": 12}}
		)
	)
	var effect_skin := CharDB.get_skin_res("t_effects", "default") if r.ok else {}
	fails += _ok(".CHA: carga efectos visuales propios de escudo y dash", r.ok and effect_skin.effects.has("shield") and effect_skin.effects.has("dash"))
	r = _import_variant("t_codevisual", func(f):
		_edit_cj(f, func(cj):
			cj.visual_mode = "code"
			cj.code_visual = {
				"idle": {"fps": 8, "loop": true, "frames": [[{"type": "circle", "x": 0, "y": -80, "r": 10, "color": "#ffffff"}]]},
				"walk": {"fps": 12, "loop": true, "frames": [[{"type": "rect", "x": -8, "y": -30, "w": 16, "h": 30, "scale_x": 1.4, "scale_y": 0.8, "rotation": 25, "pivot_x": 0, "pivot_y": -30, "color": "#ffffff"}]]},
				"ataque_1": {"fps": 12, "loop": false, "frames": [[{"type": "line", "x": 0, "y": -20, "x2": 20, "y2": -20, "w": 4, "color": "#ffffff"}]]}
			}
			cj.skins = []
		)
	)
	var transformed_part: Dictionary = r.character.code_visual.walk.frames[0][0] if r.ok else {}
	fails += _ok(".CHA: modo code, frames y transformación por pieza se normalizan", r.ok and r.character.visual_mode == "code" and r.character.code_visual.idle.frames.size() == 1 and r.character.code_visual.has("walk") and r.character.code_visual.has("ataque_1") and is_equal_approx(float(transformed_part.get("scale_x", 0.0)), 1.4) and is_equal_approx(float(transformed_part.get("rotation", 0.0)), 25.0) and is_equal_approx(float(transformed_part.get("pivot_y", 0.0)), -30.0))
	r = _import_variant("t_badvisual", func(f):
		_edit_cj(f, func(cj):
			cj.visual_mode = "invalid"
			cj.code_visual = {"idle": {"frames": [[{"type": "script", "code": "malicioso"}]]}}
		)
	)
	fails += _ok("modo visual desconocido se rechaza", not r.ok)
	CharDB.remove_user("t_nested")
	CharDB.remove_user("t_alias")
	CharDB.remove_user("t_effects")

	# 3) Mods hostiles o defectuosos: avisos, nunca cierres; el personaje sigue siendo jugable
	#    (se usan límites pequeños para probar el mecanismo; los reales son enormes)
	var old_lim := [CharDB.MAX_AUDIO_BYTES, CharDB.MAX_SHEET_W, CharDB.MAX_ENTRY_BYTES, CharDB.MAX_SKINS]
	CharDB.MAX_AUDIO_BYTES = 2 * 1024 * 1024
	CharDB.MAX_SHEET_W = 4096
	CharDB.MAX_ENTRY_BYTES = 16 * 1024 * 1024
	CharDB.MAX_SKINS = 8
	r = _import_variant("t_traversal", func(f): _edit_cj(f, func(cj): cj.sounds["hit"] = "../../etc/passwd.ogg"))
	fails += _ok("ruta peligrosa en un sonido: aviso y se ignora", r.ok and _has_warning(r, "ruta no permitida") and not r.character.sounds.has("hit"))
	r = _import_variant("t_big", func(f):
		f["audio/big.ogg"] = PackedByteArray(); f["audio/big.ogg"].resize(3 * 1024 * 1024)
		_edit_cj(f, func(cj): cj.sounds["parry"] = "audio/big.ogg"))
	fails += _ok("audio de 3 MB: rechazado por tamaño", r.ok and _has_warning(r, "pesa demasiado") and not r.character.sounds.has("parry"))
	r = _import_variant("t_fmt", func(f): _edit_cj(f, func(cj): cj.sounds["block"] = "audio/x.flac"; cj.sounds["explosion"] = "audio/y.ogg"))
	fails += _ok("formato no admitido y evento desconocido", r.ok and _has_warning(r, "formato no admitido") and _has_warning(r, "evento desconocido"))
	r = _import_variant("t_missing", func(f): _edit_cj(f, func(cj): cj.skins[0].sprites.idle.file = "assets/no_existe.png"))
	fails += _ok("sprite inexistente: aviso", r.ok and _has_warning(r, "no existe"))
	var bad_png := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8])
	r = _import_variant("t_badimg", func(f): f["assets/skins/base/idle.png"] = bad_png; f["audio/hit.wav"] = bad_png)
	var bs := CharDB.get_skin_res("t_badimg", "default")
	var bsn := CharDB.get_sounds("t_badimg")
	fails += _ok("imagen y WAV corruptos: se omiten sin romper", r.ok and not bs.anims.has("idle") and bs.warnings.size() > 0 and bsn.hit.size() == 1)
	var huge := Image.create(5000, 10, false, Image.FORMAT_RGBA8)
	r = _import_variant("t_dims", func(f): f["assets/skins/base/idle.png"] = huge.save_png_to_buffer())
	fails += _ok("hoja de 5000 px de ancho: rechazada", r.ok and not CharDB.get_skin_res("t_dims", "default").anims.has("idle"))
	r = _import_variant("t_skins", func(f): _edit_cj(f, func(cj):
		cj.skins = []
		for i in range(12):
			cj.skins.append({"id": "s%d" % i, "name": "S%d" % i, "tint": "#ffffff"})))
	fails += _ok("más de 8 skins: se recorta", r.ok and r.character.skins.size() == CharDB.MAX_SKINS and _has_warning(r, "Máximo"))
	r = _import_variant("t_bomb", func(f): f["audio/bomba.ogg"] = PackedByteArray(); f["audio/bomba.ogg"].resize(20 * 1024 * 1024))
	fails += _ok("zip-bomb (20 MB descomprimidos de una entrada): rechazado", not r.ok and r.error.contains("demasiado grande"))
	CharDB.MAX_AUDIO_BYTES = old_lim[0]
	CharDB.MAX_SHEET_W = old_lim[1]
	CharDB.MAX_ENTRY_BYTES = old_lim[2]
	CharDB.MAX_SKINS = old_lim[3]
	r = _import_variant("t_big2", func(f):
		f["audio/big.ogg"] = PackedByteArray(); f["audio/big.ogg"].resize(3 * 1024 * 1024)
		_edit_cj(f, func(cj): cj.sounds["parry"] = "audio/big.ogg"))
	fails += _ok("sin topes: un audio de 3 MB se acepta", r.ok and not _has_warning(r, "pesa demasiado"))
	r = _import_variant("t_ok_noassets", func(f):
		for k in f.keys():
			if k.begins_with("audio/") or k.begins_with("assets/skins"):
				f.erase(k)
		_edit_cj(f, func(cj): cj.erase("skins"); cj.erase("sounds"); cj.erase("music")))
	fails += _ok("personaje sin assets sigue siendo válido (skin 'default' implícita)", r.ok and r.character.skins.size() == 1 and r.character.sounds.is_empty())
	for id in ["t_traversal", "t_big", "t_fmt", "t_missing", "t_badimg", "t_dims", "t_skins", "t_ok_noassets"]:
		CharDB.remove_user(id)

	# 4) Combate con skins distintas: animación, sonidos y simulación idéntica.
	# La memoria compartida de IA se restaura entre muestras: su aprendizaje cambia
	# deliberadamente las decisiones y no debe contaminar una comparación visual.
	var results := []
	var ai_snapshot := _snapshot_ai_training()
	var previous_seed: int = Game.match_seed
	var previous_stage: String = Game.stage_id
	for skins in [["default", "default"], ["paradoja", "default"]]:
		_restore_ai_training(ai_snapshot)
		Game.mode = "versus"
		Game.p1_id = "cronos"
		Game.p2_id = "filo"
		Game.match_seed = 7654321
		Game.stage_id = "arena"
		Game.p1_skin = skins[0]
		Game.p2_skin = "default"
		var fight = load("res://scripts/fight_screen.gd").new()
		add_child(fight)
		fight.phase = "fight"
		var b1 := NpcBrain.new(5)
		var b2 := NpcBrain.new(6)
		var frame_ok := true
		var saw_attack_anim := false
		for i in range(700):
			var in1 := b1.think(fight.f1, fight.f2)
			var in2 := b2.think(fight.f2, fight.f1)
			fight.f1.record_input(in1)
			fight.f2.record_input(in2)
			fight._fight_tick(in1, in2)
			for f in [fight.f1, fight.f2]:
				var a = f._current_anim()
				if a == null:
					frame_ok = false
				else:
					var fr: int = f._anim_frame(a)
					frame_ok = frame_ok and fr >= 0 and fr < a.frames
					saw_attack_anim = saw_attack_anim or f._attack_anim
			if fight.phase != "fight":
				break
		# (sin awaits dentro del bucle: el motor también simula en _physics_process y falsearía la comparación)
		results.append([int(fight.f1.health), int(fight.f2.health), fight.f1.state, fight.f2.state])
		fight.debug = true
		for k in range(4):
			await get_tree().process_frame      # dibuja sprites, proyectiles y entidades de verdad
		fails += _ok("skin %s: cuadros dentro de rango y animación de ataque usada" % skins[0], frame_ok and saw_attack_anim)
		fails += _ok("skin %s: luchador usa la skin elegida" % skins[0], fight.f1.skin.id == skins[0])
		fails += _ok("skin %s: sonidos reproducidos (%d)" % [skins[0], fight.sfx.played], fight.sfx.played > 0)
		fails += _ok("caché liberada salvo los 2 personajes en combate", CharDB._skin_cache.keys().all(func(k): return k.begins_with("cronos/") or k.begins_with("filo/")))
		fight.queue_free()
		await get_tree().process_frame
	fails += _ok("la skin NO altera la simulación: mismos resultados %s == %s" % [str(results[0]), str(results[1])], results[0] == results[1])
	_restore_ai_training(ai_snapshot)
	Game.match_seed = previous_seed
	Game.stage_id = previous_stage
	Game.p1_skin = ""
	Game.p2_skin = ""

	# Dash: dirección de entrada, desplazamiento y enfriamiento.
	var dash_fight = _new_fight()
	var dash_start_x: float = dash_fight.f1.pos.x
	dash_fight.f1.tick({"move": 1.0, "dash": true})
	var dash_started: bool = dash_fight.f1.dash_t > 0 and dash_fight.f1.dash_cd > 0
	dash_fight.f1.tick({"move": 1.0})
	fails += _ok("dash: activa, se desplaza y aplica enfriamiento", dash_started and dash_fight.f1.pos.x > dash_start_x)
	dash_fight.queue_free()
	await get_tree().process_frame
	# 4b) Enlace explícito de animaciones de guardia, ulti, proyectil y entidad.
	var anim_fight = _new_fight("cronos")
	anim_fight.f1.state = Fighter.S.GUARD
	anim_fight.f1.sync_node()
	var guard_anim = anim_fight.f1._current_anim()
	fails += _ok("guardia: usa la hoja guard al activar escudo", guard_anim != null and guard_anim == anim_fight.f1.skin.anims.get("guard"))
	anim_fight.f1.start_attack("ulti")
	var ulti_anim = anim_fight.f1._current_anim()
	fails += _ok("ulti: usa la hoja de animación de la ranura definitiva", ulti_anim != null and ulti_anim == anim_fight.f1.skin.attacks.get("ulti"))
	anim_fight.spawn_projectile(anim_fight.f1, anim_fight.f1.data.slots.ataque_3)
	var projectile_anim_ok: bool = anim_fight.projectiles.size() == 1 and anim_fight.projectiles[0].anim != null
	anim_fight._tick_projectiles()
	projectile_anim_ok = projectile_anim_ok and int(anim_fight.projectiles[0].anim_t) == 1
	fails += _ok("proyectil: hoja asignada y reloj de animación avanza", projectile_anim_ok)
	anim_fight.queue_free()
	await get_tree().process_frame
	Game.p1_id = "ingeniero"
	Game.p2_id = "filo"
	var entity_fight = load("res://scripts/fight_screen.gd").new()
	add_child(entity_fight)
	entity_fight.spawn_entity(entity_fight.f1, entity_fight.f1.data.slots.ataque_1)
	fails += _ok("entidad: hoja de skin asignada al objeto invocado", entity_fight.entities.size() == 1 and entity_fight.entities[0].anim != null)
	entity_fight.queue_free()
	await get_tree().process_frame
	Game.p1_id = "arcano"
	Game.p2_id = "filo"

	# 5) Pantalla de selección: cambiar de skin
	Game.mode = "versus"
	var sel = load("res://scripts/select_screen.gd").new()
	add_child(sel)
	await get_tree().process_frame
	sel.idx[1] = 0
	sel._refresh()
	var before: String = sel.views[1].skin.text
	sel._next_skin(1, 1)
	var after: String = sel.views[1].skin.text
	fails += _ok("selección: el botón de skin cambia la skin ('%s' -> '%s')" % [before, after], before != after and sel.skin_i[1] == 1)
	# Ambos lados deben poder abrir y guardar su propio selector de color para Palito.
	var palito_index: int = sel._ids().find("palito")
	if palito_index >= 0:
		sel.idx[1] = palito_index
		sel.idx[2] = palito_index
		sel.color_sel[1] = ""
		sel.color_sel[2] = ""
		sel._open_mixer(1)
		var p1_color_open: bool = not sel.mixer[1].is_empty()
		sel._mixer_command(1, "back")
		sel._open_mixer(2)
		var p2_color_open: bool = not sel.mixer[2].is_empty()
		sel._mixer_command(2, "back")
		fails += _ok("Palito: ambos jugadores abren su personalizador de color independiente", p1_color_open and p2_color_open)
	# El botón central PELEAR confirma a los dos jugadores, no solo al que lo pulsa.
	sel.ready_flag[1] = false
	sel.ready_flag[2] = false
	sel._press_item("fight", 1)
	fails += _ok("selección: PELEAR deja listos a J1 y J2", sel.ready_flag[1] and sel.ready_flag[2])
	sel.ready_flag[1] = true
	sel.ready_flag[2] = true
	# Restaurar la selección original de J1: la prueba de color usa Palito temporalmente.
	sel.idx[1] = 0
	sel._start_fight()
	fails += _ok("selección: la skin elegida pasa al combate (Game.p1_skin=%s)" % Game.p1_skin, Game.p1_skin == "hielo")
	sel.queue_free()
	Game.p1_skin = ""
	await get_tree().process_frame
	return fails


# ================================================================ permisos, scripts y determinismo

func _mk_fight(p1: String, p2: String, seed_value: int):
	Game.mode = "versus"
	Game.p1_id = p1
	Game.p2_id = p2
	Game.match_seed = seed_value
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	fight.phase = "fight"
	return fight


func _sim_fight(fight, ticks: int) -> void:
	var b1 := NpcBrain.new(11)
	var b2 := NpcBrain.new(22)
	for i in range(ticks):
		var in1 := b1.think(fight.f1, fight.f2)
		var in2 := b2.think(fight.f2, fight.f1)
		fight.f1.record_input(in1)
		fight.f2.record_input(in2)
		fight._fight_tick(in1, in2)
		if fight.phase != "fight":
			break


func _read_json_dir(base: String, rel: String, out: Dictionary) -> void:
	var d := DirAccess.open(base.path_join(rel))
	if d == null:
		return
	for f in d.get_files():
		if f.get_extension() == "json":
			out[rel.path_join(f) if rel != "" else f] = FileAccess.get_file_as_bytes(base.path_join(rel).path_join(f))
	for sub in d.get_directories():
		if sub != "assets" and sub != "audio":
			_read_json_dir(base, rel.path_join(sub) if rel != "" else sub, out)


func _zip_dict(path: String, files: Dictionary) -> void:
	var zp := ZIPPacker.new()
	zp.open(path)
	for n in files.keys():
		zp.start_file(n)
		zp.write_file(files[n])
		zp.close_file()
	zp.close()


func _diagnose_tests() -> int:
	var fails := 0
	print("--- diagnóstico")
	for cid in CharDB.ids():
		var rep := CharDB.diagnose(cid)
		var errs := 0
		for d in rep:
			if d.level == "error":
				errs += 1
				print("  ", cid, " ERROR: ", d.text)
		fails += _ok("diagnóstico de '%s' sin errores" % cid, errs == 0 and not rep.is_empty())
	fails += _ok("diagnóstico de un id inexistente informa error", CharDB.diagnose("__no_existe__")[0].level == "error")
	# Una ulti inalcanzable y un permiso sin declarar deben detectarse
	var ch = CharDB.get_character("arcano").duplicate(true)
	ch.slots.ulti.cost = ch.energy_max + 50.0
	CharDB.characters["__t_diag"] = ch
	var rep2 := CharDB.diagnose("__t_diag")
	var found := false
	for d in rep2:
		if d.level == "error" and "no se podrá usar" in d.text:
			found = true
	CharDB.characters.erase("__t_diag")
	fails += _ok("detecta una ulti con coste mayor que la energía máxima", found)
	return fails


func _palito_tests() -> int:
	var fails := 0
	print("--- palito")
	var pc = CharDB.get_character("palito")
	fails += _ok("Palito cargado como stickman con color personalizable", pc != null and pc.visual_mode == "stickman" and pc.customizable_color and pc.skins.size() >= 4)
	for kind in ["idle", "walk", "air", "hit", "guard", "ko"]:
		var pz: Dictionary = StickmanDraw.pose({"kind": kind, "t": 10, "state_t": 20, "af": 0, "slot": "", "vy": -3.0})
		var jz: Dictionary = StickmanDraw.joints(pz, 120.0)
		fails += _ok("pose '%s' válida" % kind, is_finite(jz.head.x) and is_finite(jz.fl_f.y))
	var jid: Dictionary = StickmanDraw.joints(StickmanDraw.pose({"kind": "idle", "t": 0, "state_t": 0, "af": 0, "slot": ""}), 120.0)
	fails += _ok("en reposo los pies tocan el suelo", absf(maxf(jid.fl_f.y, jid.bl_f.y)) < 0.01)
	var hit_early: Dictionary = StickmanDraw.joints(StickmanDraw.pose({"kind": "hit", "t": 4, "state_t": 0, "af": 0, "slot": ""}), 120.0)
	var hit_recovered: Dictionary = StickmanDraw.joints(StickmanDraw.pose({"kind": "hit", "t": 4, "state_t": 12, "af": 0, "slot": ""}), 120.0)
	fails += _ok("el retroceso al recibir golpes se recupera con animación", hit_early.head.distance_to(hit_recovered.head) > 0.1)
	var guard_a: Dictionary = StickmanDraw.pose({"kind": "guard", "t": 5, "state_t": 5, "af": 0, "slot": ""})
	var guard_b: Dictionary = StickmanDraw.pose({"kind": "guard", "t": 18, "state_t": 18, "af": 0, "slot": ""})
	fails += _ok("la defensa mantiene movimiento sutil", not is_equal_approx(guard_a.hip_y, guard_b.hip_y))
	var guard_joints: Dictionary = StickmanDraw.joints(guard_a, 120.0)
	var guard_hands_ok: bool = guard_joints.fa_w.y < guard_joints.sh.y - 10.0 and guard_joints.ba_w.y < guard_joints.sh.y - 10.0
	guard_hands_ok = guard_hands_ok and absf(guard_joints.fa_w.x - guard_joints.ba_w.x) < 24.0
	fails += _ok("Palito bloquea con ambas manos delante del rostro y torso, sin escudo esférico", guard_hands_ok)
	var glow := 0.0
	for af in range(16, 72):
		var pu: Dictionary = StickmanDraw.pose({"kind": "attack", "t": af, "state_t": af, "af": af, "slot": "ulti", "startup": 16, "active": 56, "recovery": 26})
		glow = maxf(glow, maxf(pu.glow_fa, pu.glow_ba))
	fails += _ok("la ulti brilla en los puños durante la fase activa", glow > 0.9)
	Game.p1_color = "#ff00aa"
	Game.p2_color = "#00d9ff"
	var pf = _mk_fight("palito", "palito", 31)
	await get_tree().process_frame
	fails += _ok("cada Palito conserva su color personalizado independiente", pf.f1.has_custom_color and pf.f1.custom_color.is_equal_approx(Color("#ff00aa")) and pf.f2.has_custom_color and pf.f2.custom_color.is_equal_approx(Color("#00d9ff")))
	Game.p1_color = ""
	Game.p2_color = ""
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		pf.f1.energy = 100.0
		pf.f1.cooldowns.clear()
		pf.f1.pos = Vector2(600, Game.GROUND_Y)
		pf.f2.pos = Vector2(670, Game.GROUND_Y)
		pf.f2.health = pf.f2.max_health
		pf.f2.combo_taken = 0
		pf.f1.start_attack(slot)
		var max_combo_hits := 0
		var health_before: float = pf.f2.health
		for i in range(130):
			pf._fight_tick({}, {})
			# combo_taken pertenece al defensor y se reinicia al terminar el stun;
			# atk_hits cuenta los impactos de esta ejecución del ataque.
			max_combo_hits = maxi(max_combo_hits, pf.f1.atk_hits)
			pf.f1.queue_redraw()
		var need: int = {"ataque_1": 1, "ataque_2": 1, "ataque_3": 2, "ulti": 8}[slot]
		var damage_done: bool = pf.f2.health < health_before
		print("  palito ", slot, ": max_golpes=", max_combo_hits, " vida=", pf.f2.health)
		fails += _ok("Palito %s conecta (>= %d golpes)" % [slot, need], max_combo_hits >= need and damage_done)
	var mirror_bonus: float = pf.f1.palito_damage_bonus
	for i in range(120):
		pf._sync_palito_adaptation()
	fails += _ok("Palito vs Palito: adaptación simétrica sin recursión", pf.f1.data.h == pc.h and pf.f2.data.h == pc.h and pf.f1.max_health == pc.health and pf.f2.max_health == pc.health and is_equal_approx(mirror_bonus, pf.f2.palito_damage_bonus) and is_equal_approx(mirror_bonus, pf.f1.palito_damage_bonus))
	pf.queue_free()
	await get_tree().process_frame
	fails += await _palito_adaptation_tests()
	return fails


func _palito_adaptation_tests() -> int:
	var fails := 0
	var old_phase1 := Game.p1_phase
	var old_phase2 := Game.p2_phase
	var old_mode := Game.mode
	Game.p1_phase = "base"
	Game.p2_phase = "base"
	var canonical: Dictionary = CharDB.get_character("palito")
	var original := canonical.duplicate(true)
	var duel = _mk_fight("palito", "metamorfo", 3121)
	duel.set_physics_process(false)
	var p: Fighter = duel.f1
	var rival: Fighter = duel.f2
	fails += _ok("Palito adaptativo: altura y vida máxima iniciales del rival real", p.palito_adaptive and not rival.palito_adaptive and is_equal_approx(p.data.h, rival.data.h) and p.max_health == rival.max_health and p.health == p.max_health and p.data.visual_mode == "stickman")
	# Known example: four attacks inflict 100 + 200 + 300 + 400 = 1000.
	# (1000/2)/4 = +125 raw damage per complete ability.
	rival.data = rival.data.duplicate(true)
	rival.data.h = 275.0
	rival.data.health = 3000.0
	rival.max_health = 3000.0
	rival.health = 1700.0
	for i in range(CharDB.ATTACK_SLOTS.size()):
		var slot: String = CharDB.ATTACK_SLOTS[i]
		rival.data.slots[slot] = {"kind":"melee","damage":[{"type":"physical","amount":100.0 * (i + 1)}],"max_hits":1}
	p.health = p.max_health * 0.4
	duel._sync_palito_adaptation()
	var scale_ratio := 275.0 / float(canonical.h)
	fails += _ok("Palito adaptativo: fórmula exacta 1000/2/4 = 125", is_equal_approx(p.palito_damage_bonus, 125.0))
	fails += _ok("Palito adaptativo: gigante proporcional, hurtbox y hitbox escaladas", is_equal_approx(p.data.h, 275.0) and is_equal_approx(p.data.w, canonical.w * scale_ratio) and is_equal_approx(p.hurtbox().size.y, 275.0) and p.data.slots.ataque_1.hitbox.is_equal_approx(Rect2(canonical.slots.ataque_1.hitbox.position * scale_ratio, canonical.slots.ataque_1.hitbox.size * scale_ratio)))
	fails += _ok("Palito adaptativo: vida conserva 40% propio, no copia vida actual ajena", p.max_health == 3000.0 and is_equal_approx(p.health, 1200.0) and rival.health == 1700.0 and p.data.speed == canonical.speed and p.data.jump == canonical.jump)
	var all_attacks := true
	for slot in CharDB.ATTACK_SLOTS:
		all_attacks = all_attacks and is_equal_approx(Fighter.adaptive_move_damage(p.data.slots[slot]) - Fighter.adaptive_move_damage(canonical.slots[slot]), 125.0)
	fails += _ok("Palito adaptativo: los cuatro ataques reciben +125 por uso completo, no por impacto", all_attacks)
	var snap: Dictionary = p.data.slots.duplicate(true)
	for i in range(120):
		duel._sync_palito_adaptation()
	fails += _ok("Palito adaptativo: no acumula daño, mantiene catálogo intacto", p.data.slots == snap and canonical == original and is_same(canonical, CharDB.get_character("palito")))
	# Shrink and adjust the damage while a combo is underway.
	p.start_attack("ataque_3")
	p.atk_frame = 9
	rival.data.h = 94.0
	rival.max_health = 500.0
	rival.data.health = 500.0
	rival.data.slots.ataque_1.damage[0].amount = 180.0
	duel._sync_palito_adaptation()
	fails += _ok("Palito adaptativo: cambia a rival pequeño en combate y conserva fracción", is_equal_approx(p.data.h, 94.0) and p.max_health == 500.0 and is_equal_approx(p.health, 200.0) and is_equal_approx(p.palito_damage_bonus, 135.0))
	fails += _ok("Palito adaptativo: combo en curso no se reinicia ni pierde impactos", p.attack != null and p.atk_frame == 9 and p.slot_in_use == "ataque_3" and is_equal_approx(Fighter.adaptive_move_damage(p.attack) - Fighter.adaptive_move_damage(canonical.slots.ataque_3), 135.0))
	p.health = 0.0
	p.state = Fighter.S.KO
	rival.max_health = 4000.0
	duel._sync_palito_adaptation()
	fails += _ok("Palito adaptativo: cambio del rival no resucita un KO", p.health == 0.0)
	duel.queue_free()
	await get_tree().process_frame
	# Both directions and real transformation during a round, plus initial
	# selection of a phase. Native skill/cosmetics on Palito remain original.
	Game.p1_phase = "tempestad"
	Game.p2_phase = "base"
	var reverse = _mk_fight("metamorfo", "palito", 3122)
	reverse.set_physics_process(false)
	var a: Fighter = reverse.f2
	var b: Fighter = reverse.f1
	fails += _ok("Palito adaptativo: J2 nace igual a la fase inicial seleccionada de J1", a.palito_adaptive and b.phase_id == "tempestad" and a.data.h == b.data.h and a.max_health == b.max_health)
	var old_bonus: float = a.palito_damage_bonus
	b.set_phase("abismo")
	reverse._fight_tick({}, {})
	fails += _ok("Palito adaptativo: cambia al tamaño y arsenal de la nueva fase en el mismo tick", b.phase_id == "abismo" and a.data.h == b.data.h and is_equal_approx(a.palito_damage_bonus, Fighter.adaptive_damage_addition(b.data.slots)) and not is_equal_approx(old_bonus, a.palito_damage_bonus))
	Game.p1_phase = "base"
	reverse._start_round()
	fails += _ok("Palito adaptativo: ronda nueva reinicia adaptación y recupera vida máxima", a.data.h == b.data.h and a.max_health == b.max_health and a.health == a.max_health)
	reverse.queue_free()
	await get_tree().process_frame
	var multi := {"kind":"melee","damage":[{"type":"physical","amount":40.0},{"type":"fire","amount":10.0}],"max_hits":3}
	var burst := {"kind":"projectile","damage":[{"type":"energy","amount":25.0}],"projectile":{"burst_count":4},"max_hits":1}
	var cycle := {"cycle":[multi,burst],"cycle_mode":"random","cycle_weights":[1,3]}
	fails += _ok("Palito adaptativo: suma componentes, ráfagas, multigolpes y promedio ponderado de variantes", Fighter.adaptive_move_damage(multi) == 150.0 and Fighter.adaptive_move_damage(burst) == 100.0 and Fighter.adaptive_slot_damage(cycle) == 112.5)
	Game.p1_phase = old_phase1
	Game.p2_phase = old_phase2
	Game.mode = old_mode
	return fails


func _claudius_tests() -> int:
	var fails := 0
	print("--- contraataque, revisión y reglas (paquete de prueba, no es un personaje integrado)")
	var cfiles := {}
	_read_json_dir("res://tests/fixtures/claudius", "", cfiles)
	_zip_dict("user://t_claudius.cha", cfiles)
	var cimp := CharDB.import_cha("user://t_claudius.cha")
	fails += _ok("paquete gladiador con counter/rewind se importa sin errores", cimp.ok)
	var cc = CharDB.get_character("claudius")
	if cc == null:
		return fails
	fails += _ok("contraataque y revisión normalizados", int(cc.slots.ataque_3.counter) == 30 and absf(float(cc.slots.ataque_3.counter_mult) - 2.4) < 0.01 and absf(float(cc.slots.ulti.rewind) - 4.0) < 0.01)
	var diag := CharDB.diagnose("claudius", "default")
	var diag_errors := 0
	for dgn in diag:
		if str(dgn.level) == "error":
			diag_errors += 1
	fails += _ok("paquete gladiador: diagnóstico sin errores", diag_errors == 0)
	var nowrite := cfiles.duplicate()
	var nman: Dictionary = JSON.parse_string(nowrite["manifest.json"].get_string_from_utf8())
	nman["id"] = "t_sin_heal"
	nman["permissions"] = ["status", "visual"]
	nowrite["manifest.json"] = JSON.stringify(nman).to_utf8_buffer()
	_zip_dict("user://t_sin_heal.cha", nowrite)
	fails += _ok("'rewind' sin permiso 'heal' se rechaza", not CharDB.import_cha("user://t_sin_heal.cha").ok)

	# Contraataque: el golpe recibido en la postura se anula y se responde con daño multiplicado.
	var cf = _mk_fight("claudius", "palito", 41)
	await get_tree().process_frame
	var c1: Fighter = cf.f1
	var c2: Fighter = cf.f2
	c1.pos = Vector2(600, Game.GROUND_Y)
	c2.pos = Vector2(670, Game.GROUND_Y)
	c1.facing = 1
	c2.facing = -1
	c1.start_attack("ataque_3")
	for i in range(5):
		cf._fight_tick({}, {})
	fails += _ok("en la ventana de preparación Claudius está en postura de contraataque", c1.is_countering())
	var hp_before: float = c1.health
	var foe_before: float = c2.health
	var res: String = cf._apply_hit(c2, c1, c2.data.slots.ataque_1, -1, true)
	fails += _ok("el golpe recibido se anula (sin daño) y activa la réplica", res == "parry" and is_equal_approx(c1.health, hp_before) and c1.counter_riposte and c2.state == Fighter.S.HIT)
	# El impacto congela la simulación. La réplica sale en el primer tick posterior.
	var pause_frames: int = cf.hitstop
	fails += _ok("pausa del contraataque acotada", pause_frames == 2)
	for i in range(clampi(pause_frames, 0, 60)):
		cf._fight_tick({}, {})
	fails += _ok("sin daño durante la pausa del contraataque", is_equal_approx(c2.health, foe_before))
	cf._fight_tick({}, {})
	var counter_damage := foe_before - c2.health
	print("  contraataque: daño=", counter_damage)
	fails += _ok("la réplica del contraataque pega con daño multiplicado", counter_damage > 58.0 * 1.8)
	c1.state = Fighter.S.IDLE
	c1.attack = null
	c1.counter_riposte = false
	# Caso independiente: iniciar sin la pausa ni el enfriamiento de la réplica previa.
	cf.hitstop = 0
	c1.cooldowns.clear()
	c1.start_attack("ataque_3")
	fails += _ok("se inicia una segunda ventana de contraataque", c1.is_countering())
	for i in range(32):
		cf._fight_tick({}, {})
	fails += _ok("pasada la ventana ya no contraataca", not c1.is_countering())

	# Revisión Final: recupera la vida de hace 4 s (hasta el 30 %) y protege con ward.
	c1.state = Fighter.S.IDLE
	c1.attack = null
	c1.pos = Vector2(250, Game.GROUND_Y)
	c2.pos = Vector2(1000, Game.GROUND_Y)
	c1.hp_history.assign([c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health, c1.max_health])
	c1.health = 600.0
	c1.add_status("burn", 200, 1.0)
	c1.energy = 100.0
	c1.cooldowns.clear()
	c1.start_attack("ulti")
	for i in range(36):
		cf._fight_tick({}, {})
	print("  revisión: vida=", c1.health)
	fails += _ok("Revisión Final devuelve vida (+30 % máx.) y limpia estados negativos", c1.health > 930.0 and c1.health < 960.0 and not c1.status.has("burn"))
	fails += _ok("Revisión Final concede ward tras lanzarse", c1.status.has("ward"))

	# Pasiva "Curiosidad": cinco golpes dan might y devuelven el contador a cero.
	c1.status.clear()
	for i in range(5):
		c1.runner.fire("hit", {})
	for i in range(14):
		cf._fight_tick({}, {})
	fails += _ok("cinco aciertos activan la Curiosidad (might)", c1.status.has("might"))
	cf.queue_free()
	await get_tree().process_frame
	CharDB.remove_user("claudius")
	return fails


func _stage_tests() -> int:
	var fails := 0
	print("--- escenarios")
	StageDB.rebuild()
	var sids := StageDB.ids()
	for need in ["arena", "volcan", "hielo", "vacio", "bosque", "pozo", "tormenta", "atardecer", "plataformas", "laboratorio_cinetico", "puente_aereo", "isla_flotante", "distrito_plataformas", "estacion_espacial", "fabrica_lava", "templo_ruinas", "trampa_mortal", "azoteas_neon", "dojo_cerezos", "dunas_coloso", "fondo_abisal", "glaciar_roto", "torre_reloj", "tren_expreso", "coliseo_dorado", "islas_cielo", "ring_boxeo", "luna"]:
		fails += _ok("escenario integrado '%s' cargado" % need, sids.has(need))
	for sid in sids:
		var raw = StageDB._read_file("res://stages/%s.json" % sid)
		if raw == null:
			continue
		var stage_errs: Array = []
		StageDB.normalize(raw, sid, stage_errs)
		var bg := str(raw.get("background", ""))
		fails += _ok("escenario '%s' sin errores y con fondo" % sid, stage_errs.is_empty() and ResourceLoader.exists(bg))
	var island_stage: Dictionary = StageDB.get_stage("isla_flotante")
	var bridge_stage: Dictionary = StageDB.get_stage("puente_aereo")
	fails += _ok("isla flotante: escenario real usa suelo propio y vacío", bool(island_stage.get("custom_ground", false)) and island_stage.ground_segments.size() == 1 and island_stage.pit_edges)
	fails += _ok("puente aéreo: varios tramos de suelo separados", bool(bridge_stage.get("custom_ground", false)) and bridge_stage.ground_segments.size() == 3 and bridge_stage.pit_edges)
	var errs: Array = []
	fails += _ok("escenario con id inválido se rechaza", StageDB.normalize({"id": "Mal Id!"}, "t", errs).is_empty())
	errs = []
	StageDB.normalize({"id": "angosto", "bounds": {"left": 500, "right": 600}}, "t", errs)
	fails += _ok("campo demasiado estrecho se rechaza", errs.size() > 0)
	errs = []
	StageDB.normalize({"id": "hz", "hazards": [{"kind": "nuclear"}]}, "t", errs)
	fails += _ok("peligro con kind desconocido se rechaza", errs.size() > 0)
	errs = []
	var many: Array = []
	for i in range(StageDB.MAX_HAZARDS + 5):
		many.append({"kind": "damage", "x": 10})
	StageDB.normalize({"id": "muchos", "hazards": many}, "t", errs)
	fails += _ok("máximo de peligros por escenario", errs.size() > 0)
	var sol: Dictionary = StageDB.get_stage("volcan")
	fails += _ok("volcán: límites, peligros y fuego", sol.left == 90.0 and sol.right == 1190.0 and sol.hazards.size() == 2)

	errs = []
	var varied := StageDB.normalize({
		"id": "variedad",
		"theme": {"floor": "hex"},
		"platforms": [{"x": 200, "y": 400, "w": 180, "motion_x": 90, "motion_speed": 0.05, "thickness": 20}],
		"hazards": [{"kind": "damage", "x": 400, "y": 280, "w": 120, "height": 90, "every": 12}],
		"decorations": [
			{"shape": "circle", "x": 300, "y": 120, "r": 44, "color": "#66ddff"},
			{"shape": "polygon", "points": [[0,500],[80,420],[150,500]], "layer": "front", "color": "#ffcc66"}
		]
	}, "variedad", errs)
	fails += _ok("mapas: suelo hexagonal, plataformas móviles, peligros aéreos y decoraciones vectoriales", errs.is_empty() and varied.floor == "hex" and varied.platforms.size() == 1 and varied.hazards[0].y == 280.0 and varied.decorations.size() == 2)
	errs = []
	var segmented := StageDB.normalize({
		"id": "terreno_segmentado", "custom_ground": true,
		"ground_segments": [
			{"x": 160, "y": 540, "w": 280, "thickness": 18},
			{"x": 720, "y": 480, "w": 300, "thickness": 22}
		],
		"hazards": [{"kind": "damage", "x": 250, "w": 100, "height": 50, "every": 4, "amount": 5}]
	}, "terreno segmentado", errs)
	fails += _ok("mapas: terreno segmentado valida alturas y activa caída por huecos", errs.is_empty() and bool(segmented.get("custom_ground", false)) and bool(segmented.get("pit_edges", false)) and segmented.get("ground_segments", []).size() == 2 and is_equal_approx(float(segmented.ground_segments[1].get("y", -1.0)), 480.0))
	errs = []
	StageDB.normalize({"id": "terreno_vacio", "custom_ground": true}, "terreno vacío", errs)
	fails += _ok("mapas: terreno segmentado sin superficies se rechaza", errs.size() > 0)
	var too_many_platforms: Array = []
	for i in range(65):
		too_many_platforms.append({"x": 10, "y": 400, "w": 80})
	errs = []
	StageDB.normalize({"id": "plataformas_demasiadas", "platforms": too_many_platforms}, "t", errs)
	fails += _ok("mapas: límite de 64 plataformas validado", errs.size() > 0)

	Game.stage_id = "volcan"
	var sf = _mk_fight("arcano", "filo", 7)
	await get_tree().process_frame
	fails += _ok("el escenario fija los límites del campo", Game.STAGE_LEFT == 90.0 and Game.STAGE_RIGHT == 1190.0)
	var fa: Fighter = sf.f1
	fa.pos = Vector2(380.0, Game.GROUND_Y)
	var hp0 := fa.health
	sf.tick_count = 20
	sf._tick_hazards()
	fails += _ok("la lava daña y quema a quien la pisa", fa.health < hp0 and fa.status.has("burn"))
	var fb: Fighter = sf.f2
	var hp1 := fb.health
	fb.pos = Vector2(600.0, Game.GROUND_Y)
	sf.tick_count = 40
	sf._tick_hazards()
	fails += _ok("fuera de la lava no hay daño", is_equal_approx(fb.health, hp1))
	fb.pos = Vector2(380.0, Game.GROUND_Y - 300.0)
	sf._tick_hazards()
	fails += _ok("saltando por encima de la lava no hay daño", is_equal_approx(fb.health, hp1))
	sf.queue_free()
	await get_tree().process_frame
	fails += _ok("al salir del combate se restauran los límites", Game.STAGE_LEFT == Game.DEFAULT_STAGE_LEFT and Game.STAGE_RIGHT == Game.DEFAULT_STAGE_RIGHT)

	Game.stage_id = "hielo"
	var si = _mk_fight("arcano", "filo", 8)
	await get_tree().process_frame
	fails += _ok("hielo: fricción alta", is_equal_approx(si.stage_friction, 0.95))
	si.queue_free()
	await get_tree().process_frame
	Game.stage_id = "vacio"
	var sv = _mk_fight("arcano", "filo", 9)
	await get_tree().process_frame
	var vy0: float = sv.f1.vel.y
	sv.f1.pos.y = Game.GROUND_Y - 200.0
	sv.f1._integrate()
	fails += _ok("vacío: gravedad reducida", is_equal_approx(sv.f1.vel.y - vy0, Fighter.GRAVITY * 0.55))
	sv.queue_free()
	await get_tree().process_frame
	Game.stage_id = "bosque"
	var sb = _mk_fight("arcano", "filo", 10)
	await get_tree().process_frame
	sb.f1.health = 100.0
	sb.f1.pos = Vector2(640.0, Game.GROUND_Y)
	sb.tick_count = 45
	sb._tick_hazards()
	fails += _ok("el manantial cura", sb.f1.health > 100.0)
	sb.queue_free()
	await get_tree().process_frame
	errs = []
	var windy := StageDB.normalize({"id": "ventoso", "weather": {"type": "snow"}, "wind": {"force": 2, "period": 200, "alternate": true}}, "ventoso", errs)
	fails += _ok("clima y viento: se validan", errs.is_empty() and windy.weather.type == "snow" and windy.wind.force == 2.0)
	errs = []
	StageDB.normalize({"id": "raro", "weather": {"type": "meteoros"}}, "raro", errs)
	fails += _ok("clima desconocido se rechaza", errs.size() > 0)
	Game.stage_id = "arena"
	var wf = _mk_fight("arcano", "filo", 11)
	await get_tree().process_frame
	wf.stage = windy
	wf.stage_tick_count = 50
	var gust: float = wf.wind_velocity()
	wf.stage_tick_count = 150
	var calm: float = wf.wind_velocity()
	wf.stage_tick_count = 250
	fails += _ok("viento: ráfaga, calma y cambio de lado", is_equal_approx(gust, 2.0) and calm == 0.0 and is_equal_approx(wf.wind_velocity(), -2.0))
	wf.stage_tick_count = 50
	wf.f1.pos = Vector2(600.0, Game.GROUND_Y - 200.0)
	wf._apply_wind(wf.f1)
	fails += _ok("viento: empuja en el aire", is_equal_approx(wf.f1.pos.x, 602.0))
	wf.queue_free()
	await get_tree().process_frame
	Game.stage_id = "random"
	var sr: Dictionary = StageDB.resolve("random", 12345)
	fails += _ok("escenario aleatorio reproducible", sr.id == StageDB.resolve("random", 12345).id)
	Game.stage_id = "plataformas"
	var pfight = _mk_fight("arcano", "filo", 12)
	await get_tree().process_frame
	var platform_fighter: Fighter = pfight.f1
	platform_fighter.pos = Vector2(320.0, 490.0)
	platform_fighter.vel = Vector2(0.0, 12.0)
	platform_fighter._integrate()
	fails += _ok("plataformas: aterriza al caer desde arriba", is_equal_approx(platform_fighter.pos.y, 500.0) and platform_fighter.grounded())
	platform_fighter.record_input({"jump": true})
	platform_fighter.tick({"down": true, "jump": true})
	fails += _ok("plataformas: abajo + salto permite atravesar hacia abajo", platform_fighter.pos.y > 500.0 and platform_fighter.drop_through_t > 0)

	pfight.stage = pfight.stage.duplicate(true)
	var moving_platform: Dictionary = pfight.stage.platforms[0]
	moving_platform.motion_x = 80.0
	moving_platform.motion_speed = 0.05
	var platform_previous: Vector2 = pfight.platform_position(moving_platform, 10)
	pfight.stage_tick_count = 11
	platform_fighter.pos = Vector2(platform_previous.x + 100.0, platform_previous.y)
	platform_fighter.vel = Vector2.ZERO
	var expected_platform_delta: Vector2 = pfight.platform_position(moving_platform, 11) - platform_previous
	pfight._carry_stage_platform(platform_fighter)
	fails += _ok("plataformas móviles: transportan al luchador apoyado", platform_fighter.pos.distance_to(Vector2(platform_previous.x + 100.0, platform_previous.y) + expected_platform_delta) < 0.01)
	pfight.stage = bridge_stage
	fails += _ok("puente aéreo: aparición segura en secciones separadas", pfight.stage_spawn_x(430.0) < 410.0 and pfight.stage_spawn_x(850.0) > 890.0 and pfight.stage_spawn_y(pfight.stage_spawn_x(430.0)) == 570.0 and pfight.stage_spawn_y(640.0) == 535.0 and pfight.stage_spawn_y(pfight.stage_spawn_x(850.0)) == 570.0)
	var terrain_brain := NpcBrain.new(77)
	platform_fighter.pos = Vector2(380.0, 570.0)
	fails += _ok("IA: detecta un hueco cercano que puede saltar", terrain_brain._stage_gap_ahead(platform_fighter, 1.0))
	platform_fighter.pos = Vector2(300.0, 570.0)
	fails += _ok("IA: no salta innecesariamente lejos del borde", not terrain_brain._stage_gap_ahead(platform_fighter, 1.0))
	pfight.stage = segmented
	platform_fighter.drop_through_t = 0
	platform_fighter.pos = Vector2(300.0, 530.0)
	fails += _ok("terreno segmentado: detecta aterrizaje en superficie elevada", pfight.ground_segment_landing_y(platform_fighter, 530.0, 550.0) == 540.0)
	platform_fighter.pos = Vector2(600.0, 530.0)
	fails += _ok("terreno segmentado: el hueco no tiene colisión", pfight.ground_segment_landing_y(platform_fighter, 530.0, 550.0) < 0.0)
	platform_fighter.pos = Vector2(300.0, 540.0)
	platform_fighter.vel = Vector2.ZERO
	platform_fighter.state = Fighter.S.IDLE
	platform_fighter.invuln = 0
	pfight.tick_count = 4
	var segmented_hp := platform_fighter.health
	pfight._tick_hazards()
	fails += _ok("terreno segmentado: los peligros de suelo siguen la altura del tramo", platform_fighter.health < segmented_hp)
	platform_fighter.record_input({"jump": true})
	platform_fighter.tick({"down": true, "jump": true})
	fails += _ok("terreno segmentado: abajo + salto permite descender por el tramo", platform_fighter.drop_through_t > 0 and platform_fighter.pos.y > 540.0)
	pfight.queue_free()
	await get_tree().process_frame
	Game.stage_id = "arena"

	# Pantalla de presentación VS
	Game.show_vs_intro = true
	Game.mode = "versus"
	var sx0 = _mk_fight("arcano", "filo", 21)
	await get_tree().process_frame
	sx0._start_round()
	var x1_0: float = sx0.vs_x1
	fails += _ok("el combate empieza con la presentación VS", sx0.phase == "versus")
	var shown_attack := false
	for i in range(1200):
		if sx0.phase != "versus":
			break
		sx0._physics_process(0.0)
		if sx0.f1.state == Fighter.S.ATTACK or sx0.f2.state == Fighter.S.ATTACK:
			shown_attack = true
	fails += _ok("la presentación muestra animaciones de ataque", shown_attack)
	fails += _ok("tras la presentación empieza la ronda con posiciones y estado limpios", sx0.phase == "intro" and is_equal_approx(sx0.f1.pos.x, x1_0) and sx0.f1.state == Fighter.S.IDLE and sx0.f1.attack == null)
	sx0.queue_free()
	await get_tree().process_frame

	# La misma presentación debe mostrarse en el modo CPU contra CPU.
	Game.mode = "ai_vs_ai"
	Game.p1_id = "arcano"
	Game.p2_id = "filo"
	Game.match_seed = 22
	var ai_intro_fight = load("res://scripts/fight_screen.gd").new()
	add_child(ai_intro_fight)
	await get_tree().process_frame
	ai_intro_fight._start_round()
	fails += _ok("CPU vs CPU: comienza con la presentación VS", ai_intro_fight.phase == "versus" and ai_intro_fight.versus_overlay != null)
	var ai_intro_attack := false
	for i in range(1200):
		if ai_intro_fight.phase != "versus":
			break
		ai_intro_fight._physics_process(0.0)
		if ai_intro_fight.f1.state == Fighter.S.ATTACK or ai_intro_fight.f2.state == Fighter.S.ATTACK:
			ai_intro_attack = true
	fails += _ok("CPU vs CPU: la presentación incluye movimiento y ataques", ai_intro_attack)
	fails += _ok("CPU vs CPU: termina la presentación y comienza la cuenta previa", ai_intro_fight.phase == "intro")
	ai_intro_fight.queue_free()
	await get_tree().process_frame
	Game.show_vs_intro = false
	Game.mode = "npc"
	Game.mode = "npc"

	# Escenario dentro de un paquete .CHA
	var pf := {}
	_read_json_dir("res://characters/sellador", "", pf)
	var pman: Dictionary = JSON.parse_string(pf["manifest.json"].get_string_from_utf8())
	pman["id"] = "t_mapa"
	pf["manifest.json"] = JSON.stringify(pman).to_utf8_buffer()
	var pch: Dictionary = JSON.parse_string(pf["character.json"].get_string_from_utf8())
	pch["stages"] = ["stages/cueva.json"]
	pf["character.json"] = JSON.stringify(pch).to_utf8_buffer()
	pf["stages/cueva.json"] = JSON.stringify({"id": "cueva", "name": "Cueva", "gravity": 1.2, "hazards": [{"kind": "heal", "x": 100, "w": 50}]}).to_utf8_buffer()
	_zip_dict("user://t_mapa.cha", pf)
	var pr := CharDB.import_cha("user://t_mapa.cha")
	fails += _ok("importa paquete con escenario propio", pr.ok)
	StageDB.rebuild()
	fails += _ok("escenario del paquete registrado como personaje/id", StageDB.ids().has("t_mapa/cueva") and is_equal_approx(StageDB.get_stage("t_mapa/cueva").gravity, 1.2))
	var bad := pf.duplicate()
	bad["stages/cueva.json"] = JSON.stringify({"id": "BAD ID"}).to_utf8_buffer()
	pman["id"] = "t_mapa2"
	bad["manifest.json"] = JSON.stringify(pman).to_utf8_buffer()
	_zip_dict("user://t_mapa2.cha", bad)
	fails += _ok("paquete con escenario inválido se rechaza", not CharDB.import_cha("user://t_mapa2.cha").ok)
	CharDB.remove_user("t_mapa")
	StageDB.rebuild()
	return fails


func _mod_tests() -> int:
	var fails := 0
	print("--- permisos, scripts y determinismo")

	# El cerebro reconoce la visión de calor de Superman aunque el ataque
	# use el tipo projectile y no declare beam=true en el archivo de habilidad.
	var krypton_fight = _mk_fight("arcano", "filo", 741)
	krypton_fight.f1.pos = Vector2(450.0, 420.0)
	krypton_fight.f2.pos = Vector2(600.0, 500.0)
	krypton_fight.f2.data = krypton_fight.f2.data.duplicate(true)
	krypton_fight.f2.data["id"] = "superman"
	krypton_fight.f2.state = Fighter.S.ATTACK
	krypton_fight.f2.slot_in_use = "ataque_2"
	krypton_fight.f2.attack = {"kind":"projectile", "startup": 0, "active": 999, "recovery": 0}
	krypton_fight.f2.aim_input = Vector2(-1.0, 0.0)
	var krypton_brain := NpcBrain.new(742)
	var heat_ray_detected: bool = krypton_brain._foe_is_threatening(krypton_fight.f1, krypton_fight.f2, 150.0)
	fails += _ok("IA: identifica y considera amenaza el rayo de visión calorífica de Superman", heat_ray_detected)
	krypton_fight.f2.flying = true
	krypton_fight.f2.pos = Vector2(500.0, 560.0)
	krypton_fight.f1.pos = Vector2(600.0, 560.0)
	krypton_brain.land_gap = 0
	var krypton_land_input: Dictionary = krypton_brain.think(krypton_fight.f2, krypton_fight.f1)
	# La IA aérea ya no aterriza en cuanto se acerca al rival ni abandona
	# una emisión de calor que está usando. Conserva el botón real y apunta.
	fails += _ok("IA: conserva el vuelo cercano y el rayo activo", not bool(krypton_land_input.get("down", false)) and bool(krypton_land_input.get("a2_hold", false)) and krypton_land_input.aim.length() > 0.9 and krypton_brain.land_taps == 0)
	# Una salida aérea prolongada ya puede terminar sobre suelo válido.
	# Ejecutar las tres pulsaciones por el bucle normal, no poner flying=false.
	krypton_fight.f2.state = Fighter.S.AIR
	krypton_fight.f2.attack = null
	krypton_fight.f1.state = Fighter.S.IDLE
	krypton_fight.f1.pos = Vector2(900.0, Game.GROUND_Y)
	krypton_fight.f1.vel = Vector2.ZERO
	krypton_fight.f1.sync_node()
	krypton_fight.f2.pos = Vector2(500.0, Game.GROUND_Y - 40.0)
	krypton_fight.f2.vel = Vector2.ZERO
	krypton_fight.f2.sync_node()
	krypton_brain.air_age = NpcBrain.AIR_MAX_SORTIE
	var taps_seen := 0
	for i in range(32):
		var landing_input: Dictionary = krypton_brain.think(krypton_fight.f2, krypton_fight.f1)
		if bool(landing_input.get("down", false)):
			taps_seen += 1
		krypton_fight.f2.record_input(landing_input)
		krypton_fight._fight_tick({}, landing_input)
	fails += _ok("IA: termina salida prolongada mediante tres pulsos y aterrizaje real", taps_seen == 3 and not krypton_fight.f2.flying and krypton_fight.f2.grounded())
	krypton_fight.queue_free()
	await get_tree().process_frame

	# Determinismo: misma semilla, entradas y memoria inicial de IA => mismo estado.
	# AITraining aprende durante el combate; cada repetición debe partir del mismo snapshot.
	var hashes: Array = []
	var deterministic_ai_snapshot := _snapshot_ai_training()
	var deterministic_previous_stage: String = Game.stage_id
	var deterministic_previous_seed: int = Game.match_seed
	for k in range(2):
		_restore_ai_training(deterministic_ai_snapshot)
		Game.stage_id = "arena"
		var f = _mk_fight("ingeniero", "filo", 1234)
		_sim_fight(f, 900)
		hashes.append(f.state_hash())
		f.queue_free()
		await get_tree().process_frame
	print("hashes: ", hashes)
	fails += _ok("determinismo: misma semilla, entradas y memoria inicial => mismo hash", hashes[0] == hashes[1])
	_restore_ai_training(deterministic_ai_snapshot)
	Game.stage_id = deterministic_previous_stage
	Game.match_seed = deterministic_previous_seed

	# Sandbox: un script que excede el presupuesto de acciones se desactiva
	var fight = _mk_fight("filo", "arcano", 5)
	var acts: Array = []
	for q in range(2500):
		acts.append({"act": "heal", "target": "self", "amount": 1.0})
	var rule := {"on": "tick", "slot": "", "every": 5, "chance": 1.0, "cooldown": 0, "cond": {}, "do": acts}
	fight.f1.runner = ScriptRunner.new(fight, fight.f1, [rule], "abusivo")
	_sim_fight(fight, 400)
	fails += _ok("sandbox: script abusivo desactivado", fight.f1.runner.disabled)
	fight.queue_free()
	await get_tree().process_frame

	# Un script válido con permisos funciona (cura al golpear)
	var good := {"on": "round_start", "slot": "", "every": 30, "chance": 1.0, "cooldown": 0, "cond": {},
		"do": [{"act": "status", "target": "self", "type": "armor", "duration": 120, "strength": 0.5}]}
	var f3 = _mk_fight("filo", "arcano", 6)
	f3.f1.runner = ScriptRunner.new(f3, f3.f1, [good], "ok")
	f3.fire(f3.f1, "round_start", {})
	fails += _ok("script válido aplica el estado armor", f3.f1.status.has("armor") and absf(f3.f1.in_mult() - 0.5) < 0.01)
	f3.queue_free()
	await get_tree().process_frame

	# Validación de paquetes: spawn sin permiso, permiso desconocido, script sin permiso
	var files := {}
	_read_json_dir("res://characters/ingeniero", "", files)
	fails += _ok("leer archivos del Ingeniero", files.has("manifest.json"))
	var man: Dictionary = JSON.parse_string(files["manifest.json"].get_string_from_utf8())

	var nop := files.duplicate()
	man["id"] = "t_sinperm"
	man["permissions"] = []
	nop["manifest.json"] = JSON.stringify(man).to_utf8_buffer()
	_zip_dict("user://t_sinperm.cha", nop)
	var r1 := CharDB.import_cha("user://t_sinperm.cha")
	print("  spawn sin permiso: ", r1.error)
	fails += _ok("rechaza spawn sin permiso 'spawn'", not r1.ok)

	var bad := files.duplicate()
	man["id"] = "t_permmalo"
	man["permissions"] = ["spawn", "root"]
	bad["manifest.json"] = JSON.stringify(man).to_utf8_buffer()
	_zip_dict("user://t_permmalo.cha", bad)
	var r2 := CharDB.import_cha("user://t_permmalo.cha")
	fails += _ok("rechaza permiso desconocido", not r2.ok)

	var scr := files.duplicate()
	man["id"] = "t_script"
	man["permissions"] = ["spawn"]
	scr["manifest.json"] = JSON.stringify(man).to_utf8_buffer()
	var cj: Dictionary = JSON.parse_string(files["character.json"].get_string_from_utf8())
	cj["scripts"] = ["scripts/reglas.json"]
	scr["character.json"] = JSON.stringify(cj).to_utf8_buffer()
	scr["scripts/reglas.json"] = JSON.stringify({"rules": [{"on": "hit", "do": [{"act": "heal", "amount": 5}]}]}).to_utf8_buffer()
	_zip_dict("user://t_script.cha", scr)
	var r3 := CharDB.import_cha("user://t_script.cha")
	print("  script sin permiso: ", r3.error)
	fails += _ok("rechaza acción de script sin permiso 'heal'", not r3.ok)

	# Con permiso y sin confirmar: pide confirmación y no instala
	man["permissions"] = ["spawn", "heal"]
	man["id"] = "t_conperm"
	scr["manifest.json"] = JSON.stringify(man).to_utf8_buffer()
	_zip_dict("user://t_conperm.cha", scr)
	var r4 := CharDB.import_cha("user://t_conperm.cha", false)
	fails += _ok("pide confirmación de permisos", r4.get("needs_permissions", false) and CharDB.get_character("t_conperm") == null)
	var r5 := CharDB.import_cha("user://t_conperm.cha", true)
	fails += _ok("instala tras confirmar y conserva reglas", r5.ok and r5.character.scripts.size() == 1 and r5.character.permissions.has("heal"))
	CharDB.remove_user("t_conperm")
	for n in ["t_sinperm", "t_permmalo", "t_script", "t_conperm"]:
		DirAccess.remove_absolute("user://%s.cha" % n)
	return fails


func _android_pages_test() -> int:
	# Hoja de 18 cuadros de 554 px. La última página no se rellena.
	var img := Image.create(9972, 286, false, Image.FORMAT_RGBA8)
	var path := "user://test_android_pages.cha"
	_zip_dict(path, {"wide.png": img.save_png_to_buffer()})
	var reader := ZIPReader.new()
	if reader.open(path) != OK:
		return _ok("Android: apertura del paquete de prueba", false)
	var pack := CharDB.ZipPack.new(reader, reader.get_files())
	var spec := {"frames": 18, "file": "wide.png", "fps": 24, "loop": false}
	var loaded := {}
	var budget := [9972 * 286 * 4]
	var pages = CharDB._load_anim(pack, spec, loaded, budget, "android", [], true)
	var cached = CharDB._load_anim(pack, spec, loaded, budget, "android", [], true)
	pack.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if pages == null or cached == null or cached.tex != pages.tex or budget[0] != 0:
		return _ok("Android: carga y reutilización de páginas", false)
	var ok: bool = pages.get("stride", 0) == 7 and pages.get("pages", []).size() == 3
	if ok:
		for i in range(18):
			var tex: Texture2D = pages.pages[i / pages.stride]
			ok = ok and tex.get_width() <= 4096 and tex.get_height() == 286 and (i % pages.stride + 1) * 554 <= tex.get_width()
		ok = ok and pages.pages[2].get_width() == 2216
	var fails := _ok("Android: 18 cuadros completos y última página parcial", ok)
	var tiles := CharDB._sheet_pages(Image.create(22, 9, false, Image.FORMAT_RGBA8), 11, 8)
	fails += _ok("Android: cuadros mayores que la página conservan sus bordes", tiles.get("pages", []).size() == 8 and tiles.pages[7].get_size() == Vector2(3, 1))
	return fails


# Entrada real del gestor de mods: selección recursiva, validación y confirmación conjunta.
func _folder_import_test() -> int:
	var fails := 0
	var root := "user://folder_import_smoke"
	var inner := root.path_join("a/b")
	DirAccess.make_dir_recursive_absolute(inner)
	var first := root.path_join("first.CHA")
	var newer := inner.path_join("newer.zip")
	var second := inner.path_join("other.ZIP")
	var third := inner.path_join("permission.CHA")
	var bad := inner.path_join("corrupt.cha")
	var bad_zip := root.path_join("not_character.zip")
	var malformed := inner.path_join("malformed.cha")
	var ignored := inner.path_join("notes.txt")
	_make_cha(first, "test_folder_a", func(files):
		var man: Dictionary = JSON.parse_string(files["manifest.json"].get_string_from_utf8())
		man.version = "1.1"
		files["manifest.json"] = JSON.stringify(man).to_utf8_buffer())
	_make_cha(newer, "test_folder_a", func(files):
		var man: Dictionary = JSON.parse_string(files["manifest.json"].get_string_from_utf8())
		man.version = "1.10"
		files["manifest.json"] = JSON.stringify(man).to_utf8_buffer())
	_make_cha(second, "test_folder_b", func(files):
		var moved := {}
		for key in files:
			moved["personaje/" + str(key)] = files[key]
		files.clear()
		files.merge(moved))
	_make_cha(third, "test_folder_c", func(files):
		var man: Dictionary = JSON.parse_string(files["manifest.json"].get_string_from_utf8())
		man.permissions = ["heal"]
		files["manifest.json"] = JSON.stringify(man).to_utf8_buffer())
	_make_cha(malformed, "test_folder_bad", func(files):
		_edit_cj(files, func(cj): cj.stats = []))
	_zip_dict(bad_zip, {"README.txt":"no es un personaje".to_utf8_buffer()})
	for path in [bad, ignored]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string("no es un personaje")
		f.close()
	var scan := CharDB.scan_character_folder(root)
	fails += _ok("carpeta: encuentra CHA/ZIP y mayúsculas recursivamente, ignora otros archivos", scan.paths.size() == 7 and scan.paths.has(second) and scan.paths.has(newer) and not scan.paths.has(ignored) and scan.unreadable.is_empty())
	fails += _ok("carpeta: prevalidación acepta ZIP con carpeta contenedora", CharDB.inspect_cha(second).ok)
	fails += _ok("carpeta: archivos corruptos/incompatibles son rechazados sin instalar", not CharDB.inspect_cha(bad).ok and not CharDB.inspect_cha(bad_zip).ok and not CharDB.inspect_cha(malformed).ok and CharDB.get_character("test_folder_a") == null)
	fails += _ok("carpeta: rechaza permisos o ID que cambian tras comprobación", not CharDB.import_cha(third, true, false, "test_folder_c", []).ok and not CharDB.import_cha(first, true, false, "otro", []).ok)
	var screen = load("res://scripts/mods_screen.gd").new()
	add_child(screen)
	fails += _ok("gestor: botón importar carpeta disponible", screen.folder_btn.text == "Importar carpeta")
	screen._import_folder(root)
	for i in range(120):
		await get_tree().process_frame
		if is_instance_valid(screen._batch_confirm) or not screen._batch_active:
			break
	var showed: bool = is_instance_valid(screen._batch_confirm)
	fails += _ok("carpeta: una confirmación de permisos tras inspección", showed and screen._batch_active)
	if showed:
		var permission_popup: PermissionPrompt = screen._batch_confirm
		fails += _ok("carpeta: permisos plegados y botones accesibles", not permission_popup.permissions_list.visible and permission_popup.approve_button.visible and permission_popup.cancel_button.visible)
		permission_popup.toggle_button.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		fails += _ok("carpeta: desplegar permisos mantiene Aprobar dentro de la pantalla", permission_popup.permissions_list.visible and _permission_buttons_fit(permission_popup, screen.get_viewport_rect().size))
		permission_popup.approve_button.pressed.emit()
	for i in range(120):
		await get_tree().process_frame
		if not screen._batch_active:
			break
	var ca = CharDB.get_character("test_folder_a")
	var cb = CharDB.get_character("test_folder_b")
	var cc = CharDB.get_character("test_folder_c")
	fails += _ok("carpeta: instala tres personajes; conserva la versión más reciente por ID", ca != null and ca.version == "1.10" and cb != null and cc != null and screen._batch_ok == 3)
	fails += _ok("carpeta: lista todos los incompatibles y duplicados sin detener el lote", screen._batch_failed.size() == 4 and screen._batch_failed.any(func(t): return t.contains("corrupt.cha: archivo no compatible")) and screen._batch_failed.any(func(t): return t.contains("not_character.zip: archivo no compatible")) and screen._batch_failed.any(func(t): return t.contains("malformed.cha: archivo no compatible")) and is_instance_valid(screen._batch_report))
	fails += _ok("carpeta: controles recuperan disponibilidad", not screen.import_btn.disabled and not screen.folder_btn.disabled and not screen._batch_active)
	if is_instance_valid(screen._batch_report):
		screen.go_back()
	# Otra selección: omitir los paquetes que piden permiso, sin detener los libres.
	CharDB.remove_user("test_folder_b")
	CharDB.remove_user("test_folder_c")
	screen._import_folder(root)
	for i in range(120):
		await get_tree().process_frame
		if is_instance_valid(screen._batch_confirm) or not screen._batch_active:
			break
	if is_instance_valid(screen._batch_confirm):
		screen._batch_confirm.canceled.emit()
	for i in range(120):
		await get_tree().process_frame
		if not screen._batch_active:
			break
	fails += _ok("carpeta: al denegar permisos instala los demás y no baja de versión", CharDB.get_character("test_folder_b") != null and CharDB.get_character("test_folder_c") == null and CharDB.get_character("test_folder_a").version == "1.10" and not screen._batch_active)
	if is_instance_valid(screen._batch_report):
		screen.go_back()
	screen.queue_free()
	await get_tree().process_frame
	for id in ["test_folder_a", "test_folder_b", "test_folder_c"]:
		CharDB.remove_user(id)
	for path in [first, newer, second, third, bad, bad_zip, malformed, ignored]:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(inner)
	DirAccess.remove_absolute(root.path_join("a"))
	DirAccess.remove_absolute(root)
	return fails

func _permission_buttons_fit(prompt: PermissionPrompt, bounds: Vector2) -> bool:
	for button in [prompt.approve_button, prompt.cancel_button]:
		var rect: Rect2 = button.get_global_rect()
		if not button.is_visible_in_tree() or rect.position.x < -0.5 or rect.position.y < -0.5 or rect.end.x > bounds.x + 0.5 or rect.end.y > bounds.y + 0.5:
			print("botón fuera de pantalla ", button.text, " ", rect, " pantalla ", bounds)
			return false
	return true


func _permission_prompt_tests() -> int:
	var fails := 0
	# Todas las capacidades y un aviso largo en varias resoluciones.
	for viewport_size in [Vector2i(1280, 720), Vector2i(640, 360), Vector2i(480, 270), Vector2i(360, 240)]:
		var sub := SubViewport.new()
		sub.size = viewport_size
		add_child(sub)
		var holder := Control.new()
		sub.add_child(holder)
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var popup := PermissionPrompt.new()
		popup.configure("Permisos de los personajes",
			"12 de 15 personajes compatibles solicitan permisos. Puedes aprobarlos juntos u omitir los que los piden.",
			CharDB.PERMISSIONS.keys(), "Aviso: " + "Revisa esta información. ".repeat(10), "Omitir permisos", "Permitir e instalar")
		holder.add_child(popup)
		for i in range(3):
			await get_tree().process_frame
		fails += _ok("permisos %s: lista plegada y pie visible" % str(viewport_size), not popup.permissions_list.visible and _permission_buttons_fit(popup, Vector2(viewport_size)))
		popup.toggle_button.pressed.emit()
		for i in range(3):
			await get_tree().process_frame
		fails += _ok("permisos %s: lista desplegada y desplazable; pie visible" % str(viewport_size), popup.permissions_list.visible and popup.content_scroll.get_v_scroll_bar().max_value > popup.content_scroll.get_v_scroll_bar().page and _permission_buttons_fit(popup, Vector2(viewport_size)))
		var scroll_end: float = popup.content_scroll.get_global_rect().end.y
		fails += _ok("permisos %s: botones quedan fuera del desplazamiento" % str(viewport_size), popup.approve_button.get_global_rect().position.y >= scroll_end)
		popup.toggle_button.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		fails += _ok("permisos %s: volver a plegar no oculta botones" % str(viewport_size), not popup.permissions_list.visible and _permission_buttons_fit(popup, Vector2(viewport_size)))
		if viewport_size == Vector2i(1280, 720):
			popup.toggle_button.pressed.emit()
			sub.size = Vector2i(360, 240)
			for i in range(4):
				await get_tree().process_frame
			fails += _ok("permisos: cambiar tamaño con la lista abierta conserva ambos botones", popup.permissions_list.visible and _permission_buttons_fit(popup, Vector2(sub.size)))
		sub.queue_free()
		await get_tree().process_frame
	# Flujo real de un solo .CHA: cancelar no instala; aprobar sí.
	var path := "user://permissions_prompt_test.cha"
	_make_cha(path, "test_permission_popup", func(files):
		var man: Dictionary = JSON.parse_string(files["manifest.json"].get_string_from_utf8())
		man.permissions = CharDB.PERMISSIONS.keys()
		files["manifest.json"] = JSON.stringify(man).to_utf8_buffer())
	var host := Control.new()
	add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var outcomes: Array = []
	ModImport.begin(host, path, func(r): outcomes.append(r))
	await get_tree().process_frame
	var single: PermissionPrompt
	for child in host.get_children():
		if child is PermissionPrompt:
			single = child
	fails += _ok("personaje individual: mismo diálogo plegable", is_instance_valid(single) and single.permission_count == CharDB.PERMISSIONS.size() and not single.permissions_list.visible)
	if is_instance_valid(single):
		single.toggle_button.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		fails += _ok("personaje individual: aprobar visible con todos los permisos", _permission_buttons_fit(single, get_viewport().get_visible_rect().size))
		single.cancel_button.pressed.emit()
	await get_tree().process_frame
	fails += _ok("personaje individual: cancelar conserva el rechazo de permisos", outcomes.size() == 1 and outcomes[0].get("cancel", false) and CharDB.get_character("test_permission_popup") == null)
	ModImport.begin(host, path, func(r): outcomes.append(r))
	await get_tree().process_frame
	for child in host.get_children():
		if child is PermissionPrompt:
			single = child
	if is_instance_valid(single):
		single.approve_button.pressed.emit()
	await get_tree().process_frame
	fails += _ok("personaje individual: aprobación explícita instala el paquete", outcomes.size() == 2 and outcomes[1].get("ok", false) and CharDB.get_character("test_permission_popup") != null)
	CharDB.remove_user("test_permission_popup")
	DirAccess.remove_absolute(path)
	host.queue_free()
	await get_tree().process_frame
	return fails

func _intro_wav(seconds: float, looping: bool = false) -> AudioStreamWAV:
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_8_BITS
	audio.mix_rate = 8000
	var samples := PackedByteArray()
	samples.resize(roundi(seconds * audio.mix_rate))
	audio.data = samples
	if looping:
		audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
		audio.loop_end = samples.size()
	return audio


## Ejercita los botones reales de selección y la transición real a la arena.
func _initial_phase_selection_tests() -> int:
	var fails := 0
	var old_main = Game.main
	var old_mode := Game.mode
	var old_ids := [Game.p1_id, Game.p2_id]
	var old_skins := [Game.p1_skin, Game.p2_skin]
	var old_phases := [Game.p1_phase, Game.p2_phase]
	var old_colors := [Game.p1_color, Game.p2_color]
	var old_intro := Game.show_vs_intro
	Game.mode = "npc"
	Game.p1_id = "metamorfo"
	Game.p2_id = "metamorfo"
	Game.p1_skin = ""
	Game.p2_skin = ""
	Game.p1_phase = "base"
	Game.p2_phase = "base"
	Game.show_vs_intro = true
	var scene = load("res://scripts/main.gd").new()
	add_child(scene)
	var sel = scene.current
	sel.set_process(false)
	sel.views[1].phase.pressed.emit() # BASE -> ABISMO
	sel.views[1].phase.pressed.emit() # ABISMO -> IGNICIÓN
	sel.cursor[1] = sel._menu_ids().find("rival")
	sel._command(1, "lb") # BASE -> TEMPESTAD para la CPU desde el mando
	var ch: Dictionary = CharDB.get_character("metamorfo")
	fails += _ok("fase: selección independiente con clic y mando, retratos correctos", sel.phase_sel[1] == "ignicion" and sel.phase_sel[2] == "tempestad" and sel.views[1].portrait.color == CharDB.skin_spec(ch, "ignicion").color and sel.views[2].portrait.color == CharDB.skin_spec(ch, "tempestad").color)
	sel._store_selection()
	fails += _ok("fase: ambas elecciones guardadas", Game.p1_phase == "ignicion" and Game.p2_phase == "tempestad")
	sel._press_item("fight", 1)
	for i in range(45):
		sel._process(0.0)
	# Esperar la transición mediante frames del árbol, incluidos los tweens
	# en ejecución headless, no el reloj de pared.
	for i in range(600):
		if scene.current_name == "fight" and scene.current.f1 != null and scene.current.f2 != null:
			break
		await get_tree().process_frame
	var arena = scene.current
	if scene.current_name != "fight" or arena.f1 == null or arena.f2 == null:
		fails += _ok("fase: transición real de selección a arena", false)
	else:
		arena.set_physics_process(false)
		fails += _ok("fase: ambos nacen en la forma elegida antes del combate", arena.f1.phase_id == "ignicion" and arena.f2.phase_id == "tempestad" and arena.f1.skin.id == "ignicion" and arena.f2.skin.id == "tempestad" and arena.f1.data.slots.ataque_1.id == "garra_solar" and arena.f2.data.slots.ataque_1.id == "lanza_ciclon")
		fails += _ok("fase: vida y escudo máximos propios, sin transformación al aparecer", arena.f1.health == arena.f1.data.health and arena.f2.health == arena.f2.data.health and arena.f1.guard_meter == arena.f1.data.slots.escudo.meter and arena.f2.guard_meter == arena.f2.data.slots.escudo.meter and arena.f1.flash == 0 and arena.f2.flash == 0)
		# El prefab ya no dibuja retratos: encuadra los luchadores reales con su skin activa.
		var actual_colors := [arena.f1.skin.color, arena.f2.skin.color]
		var has_portrait := false
		for card in arena.versus_cards:
			for child in card.get_children():
				if child is PortraitView:
					has_portrait = true
		fails += _ok("fase: entrada cinematográfica muestra las formas reales sin retratos", not has_portrait and arena.phase == "versus" and actual_colors == [CharDB.skin_spec(ch, "ignicion").color, CharDB.skin_spec(ch, "tempestad").color])
		var rule := {"on": "round_start", "slot": "", "every": 1, "chance": 1.0, "cooldown": 0, "cond": {}, "do": [{"act": "phase", "to": "base"}, {"act": "energy", "amount": 15.0}]}
		arena.f1.runner = ScriptRunner.new(arena, arena.f1, [rule], "fase_prueba")
		arena.f1.phase_remaining = 45
		arena.f2.phase_remaining = 80
		arena.f1.sounds = {}
		arena.f2.sounds = {}
		for i in range(600):
			if arena.phase == "fight":
				break
			arena._physics_process(0.0)
		fails += _ok("fase: presentación y cuenta no consumen duración ni reinician la forma; scripts conservan otras acciones", arena.phase == "fight" and arena.f1.phase_id == "ignicion" and arena.f2.phase_id == "tempestad" and arena.f1.phase_remaining == 45 and arena.f2.phase_remaining == 80 and arena.f1.energy == 15.0)
		fails += _ok("fase: transformación normal sigue permitida después de empezar", arena.f1.set_phase("base") and arena.f1.phase_id == "base")
		arena.round_no = 2
		arena._start_round()
		fails += _ok("fase: siguiente ronda restaura las dos formas seleccionadas", arena.f1.phase_id == "ignicion" and arena.f2.phase_id == "tempestad")
	scene.queue_free()
	await get_tree().process_frame
	Game.main = old_main
	Game.mode = old_mode
	Game.p1_id = old_ids[0]
	Game.p2_id = old_ids[1]
	Game.p1_skin = old_skins[0]
	Game.p2_skin = old_skins[1]
	Game.p1_phase = old_phases[0]
	Game.p2_phase = old_phases[1]
	Game.p1_color = old_colors[0]
	Game.p2_color = old_colors[1]
	Game.show_vs_intro = old_intro
	return fails


func _intro_sequence_tests() -> int:
	var fails := 0
	var saved_volume := Game.voice_volume
	var saved_intro := Game.show_vs_intro
	var saved_p1_phase := Game.p1_phase
	var saved_mode := Game.mode
	Game.voice_volume = 0.85
	Game.show_vs_intro = true
	Game.p1_phase = "base"
	Game.stage_id = "arena"
	var arena = _mk_fight("arcano", "filo", 221)
	arena.set_physics_process(false)
	var first := _intro_wav(6.0, true)
	var second := _intro_wav(4.0)
	arena.f1.sounds = {"intro": [first]}
	arena.f2.sounds = {"intro": [second]}
	arena._start_round()
	var initial_timer: int = arena.timer_frames
	var initial_health: float = arena.f1.health
	arena._physics_process(0.0)
	fails += _ok("presentación: J1 empieza solo y conserva seis segundos de audio", arena._presentation_index == 1 and arena.f1.visible and not arena.f2.visible and arena.versus_cards[0].visible and not arena.versus_cards[1].visible and arena._intro_audio_ticks == 360 and is_equal_approx(arena._intro_audio_length, 6.0))
	fails += _ok("presentación: los clips se reproducen una vez sin modificar el recurso original", first.loop_mode == AudioStreamWAV.LOOP_FORWARD and AudioManager.choose_intro_audio({"intro": [first]}).loop_mode == AudioStreamWAV.LOOP_DISABLED)
	for i in range(359):
		arena._physics_process(0.0)
	# Una pulsación no salta la voz ni la siguiente presentación.
	var tap := InputEventKey.new()
	tap.keycode = KEY_SPACE
	tap.pressed = true
	arena._unhandled_input(tap)
	fails += _ok("presentación: el audio largo no se recorta ni se adelanta con una tecla", arena.phase == "versus" and arena._presentation_index == 1 and arena._intro_audio_ticks == 1 and not arena.f2.visible)
	arena._physics_process(0.0)
	fails += _ok("presentación: J2 inicia al completar el audio de J1, con sus cuatro segundos", arena._presentation_index == 2 and arena.f2.visible and arena.versus_cards[1].visible and arena._intro_audio_ticks == 240 and is_equal_approx(arena._intro_audio_length, 4.0))
	for i in range(239):
		arena._physics_process(0.0)
	fails += _ok("presentación: no empieza combate mientras suena J2", arena._presentation_index == 2 and arena._intro_audio_ticks == 1 and arena.phase == "versus")
	fails += _ok("presentación: combate, vida y tiempo siguen intactos", arena.tick_count == 0 and arena.timer_frames == initial_timer and arena.f1.health == initial_health)
	arena._physics_process(0.0)
	fails += _ok("presentación: muestra VS final solo tras ambos audios", arena._presentation_index == 3 and arena._intro_audio_done and arena.versus_badge.visible)
	for i in range(arena.VS_END_FRAMES):
		arena._physics_process(0.0)
	fails += _ok("presentación: cuenta previa comienza sin audios pendientes", arena.phase == "intro" and not arena._presentation_pending and arena.phase_t == arena.ROUND_INTRO_FRAMES and arena.f1.attack == null and arena.f2.attack == null)
	for i in range(arena.ROUND_INTRO_FRAMES - 1):
		arena._physics_process(0.0)
	fails += _ok("presentación: cuenta previa no ejecuta combate", arena.phase == "intro" and arena.tick_count == 0)
	arena._physics_process(0.0)
	fails += _ok("presentación: empieza la pelea después de los dos audios y la cuenta", arena.phase == "fight" and arena.timer_frames == initial_timer)
	arena.round_no = 2
	arena._start_round()
	fails += _ok("presentación: no repite audios de entrada en la segunda ronda", arena.phase == "intro" and not arena._presentation_pending and arena._intro_audio_done)
	arena.queue_free()
	await get_tree().process_frame

	# La opción sin pantalla VS conserva la voz y no bloquea por un personaje mudo.
	Game.show_vs_intro = false
	var no_vs = _mk_fight("arcano", "filo", 222)
	no_vs.set_physics_process(false)
	no_vs.f1.sounds = {}
	no_vs.f2.sounds = {"intro": [_intro_wav(2.5)]}
	no_vs._start_round()
	no_vs._physics_process(0.0)
	no_vs._physics_process(0.0)
	fails += _ok("presentación sin VS: omite el audio ausente y reproduce el siguiente completo", no_vs.phase == "intro" and no_vs._presentation_index == 2 and no_vs._intro_audio_ticks == 150)
	for i in range(149):
		no_vs._physics_process(0.0)
	fails += _ok("presentación sin VS: duración real del audio antes de cuenta previa", no_vs._presentation_pending and no_vs._intro_audio_ticks == 1 and no_vs.phase_t == no_vs.ROUND_INTRO_FRAMES)
	no_vs._physics_process(0.0)
	fails += _ok("presentación sin VS: termina al acabar la voz", not no_vs._presentation_pending and no_vs._intro_audio_done)
	# Silencio no produce bloqueo ni sonido residual; mantiene la duración.
	Game.voice_volume = 0.0
	no_vs.f1.sounds = {"intro": [_intro_wav(1.0)]}
	no_vs.f2.sounds = {}
	no_vs._start_round()
	no_vs._physics_process(0.0)
	fails += _ok("presentación: modo silencio mantiene duración sin reproducir señal audible", no_vs._intro_clock_only and no_vs._intro_audio_ticks == 60 and no_vs._intro_audio_player == null)
	for i in range(61):
		no_vs._physics_process(0.0)
	fails += _ok("presentación: modo silencio y audio ausente nunca bloquean pelea", not no_vs._presentation_pending and no_vs.phase == "intro")
	no_vs.queue_free()
	await get_tree().process_frame

	# La velocidad de entrenamiento no puede acortar las voces, incluso al
	# cambiar desde la interfaz durante la entrada de una fase inicial.
	Game.show_vs_intro = true
	Game.voice_volume = 0.85
	Game.mode = "ai_vs_ai"
	Game.p1_id = "metamorfo"
	Game.p2_id = "filo"
	Game.p1_phase = "ignicion"
	var cpu = load("res://scripts/fight_screen.gd").new()
	add_child(cpu)
	cpu.set_physics_process(false)
	cpu.f1.sounds = {"intro": [_intro_wav(1.0)], "ignicion/intro": [_intro_wav(3.0)]}
	cpu.f2.sounds = {}
	cpu._start_round()
	cpu._physics_process(0.0)
	cpu._set_ai_speed(4)
	fails += _ok("presentación: respeta audio de la fase inicial y velocidad real", cpu.f1.phase_id == "ignicion" and cpu._intro_audio_ticks == 180 and Engine.time_scale == 1.0)
	for i in range(600):
		if cpu.phase == "fight":
			break
		cpu._physics_process(0.0)
	fails += _ok("presentación: fase inicial se conserva y velocidad IA se aplica al iniciar pelea", cpu.phase == "fight" and cpu.f1.phase_id == "ignicion" and Engine.time_scale == 4.0 and cpu._intro_audio_player == null)
	cpu.queue_free()
	await get_tree().process_frame
	Engine.time_scale = 1.0
	# Real modular import, custom body sheet and declared motion.
	var custom := _import_variant("t_entrance", func(files):
		_edit_cj(files, func(cj):
			cj["presentation"] = {"preset":"portal", "duration":120, "title":"ENTRADA PROPIA", "timeline":[
				{"at":0,"x":-120,"y":-30,"pose":"intro","zoom":1.5,"fx":"aura"},
				{"at":60,"x":0,"y":0,"pose":"intro","zoom":2.0,"fx":"ring"},
				{"at":120,"x":0,"y":0,"pose":"idle"}]}
			cj.skins[0].sprites["intro"] = cj.skins[0].attacks.ulti.duplicate()
		)
	)
	fails += _ok("entrada personalizada: importación del .CHA y línea temporal", custom.ok and custom.character.presentation.timeline.size() == 3)
	if custom.ok:
		Game.show_vs_intro = true
		Game.p1_phase = "base"
		Game.mode = "versus"
		var e = _mk_fight("t_entrance", "palito", 232)
		e.set_physics_process(false)
		e.f1.sounds = {}
		e.f2.sounds = {}
		e._start_round()
		e._physics_process(0.0)
		var h: float = e.f1.health
		fails += _ok("entrada: escenario completo y rótulo inferior, no pantalla dividida", e.versus_cards[0].size.y < 100 and not e.hud.visible and e.transform.x.length() > 1.05)
		fails += _ok("entrada: posición, hoja específica y orientación", e.f1.pos.x < e.vs_x1 - 90.0 and e.f1.entrance_frame == 0 and e.f1._current_anim() == e.f1.skin.anims.intro)
		for i in range(75):
			e._physics_process(0.0)
		fails += _ok("entrada: continuidad de sprites entre puntos y cero daño", e.f1.entrance_frame == 75 and e.f1.health == h and e.tick_count == 0 and is_equal_approx(e.f1.pos.x, e.vs_x1))
		for i in range(400):
			if e.phase != "versus":
				break
			e._physics_process(0.0)
		fails += _ok("entrada: cámara, HUD, poses y efectos se restauran", e.phase == "intro" and e.transform == Transform2D.IDENTITY and e.hud.visible and e.f1.entrance_frame == -1 and e.f1.attack == null and e.auras.is_empty() and e.particles.is_empty())
		e.queue_free()
		await get_tree().process_frame
		CharDB.remove_user("t_entrance")
	var intro_warnings: Array = []
	var invalid := CharDB._norm_presentation({"duration":999999, "zoom":9999, "timeline":[{"at":3}]}, intro_warnings)
	fails += _ok("entrada: datos inválidos y duraciones acotadas", invalid.duration == 600 and invalid.zoom == 3.5 and invalid.timeline.is_empty() and not intro_warnings.is_empty())
	Game.voice_volume = saved_volume
	Game.show_vs_intro = saved_intro
	Game.p1_phase = saved_p1_phase
	Game.mode = saved_mode
	return fails

func _attack_audio_tests() -> int:
	var fails := 0
	var old_mode := Game.mode
	var old_intro := Game.show_vs_intro
	var old_rounds := Game.rounds_to_win
	var old_sfx := Game.sfx_volume
	var old_voice := Game.voice_volume
	Game.show_vs_intro = false
	Game.sfx_volume = 0.8
	Game.voice_volume = 0.8
	Game.rounds_to_win = 2
	Game.stage_id = "arena"
	AudioManager.stop_all_custom_audio()
	var arena = _mk_fight("arcano", "filo", 241)
	arena.set_physics_process(false)
	var owner1: int = arena.f1.get_instance_id()
	var owner2: int = arena.f2.get_instance_id()
	var clip := _intro_wav(8.0, true)
	# Reproductores reales con el backend headless Dummy. La simulación no
	# necesita esperar ocho segundos para comprobar propiedad y sustitución.
	arena.f1.energy = 100.0
	arena.f1.start_attack("ulti")
	var ulti := AudioManager._create_custom_voice(clip, 0.0, 1.0, owner1, 0.1, true)
	var charge := AudioManager._create_custom_voice(clip, 0.0, 1.0, owner1, 0.1, true)
	var hurt := AudioManager._create_custom_voice(clip, 0.0, 1.0, owner1, 0.1, false)
	var rival := AudioManager._create_custom_voice(clip, 0.0, 1.0, owner2, 0.1, true)
	fails += _ok("audio de ataques: ulti, carga, daño y rival tienen reproductores propios", AudioManager.active_attack_voice_count(owner1) == 2 and AudioManager.active_attack_voice_count(owner2) == 1 and AudioManager.active_custom_voice_count() == 4 and ulti.playing and charge.playing and rival.playing and hurt.playing)
	var played_stream := ulti.stream as AudioStreamWAV
	fails += _ok("audio de ataques: usa toda la duración y no repite el bucle", played_stream != clip and played_stream.loop_mode == AudioStreamWAV.LOOP_DISABLED and is_equal_approx(played_stream.get_length(), 8.0) and ulti.pitch_scale == 1.0)
	arena.f1._end_attack()
	fails += _ok("audio de ataques: acabar la animación de la ulti no corta los clips", ulti.playing and charge.playing and AudioManager.active_attack_voice_count(owner1) == 2)
	arena.f1.start_hit(20, Vector2(3, -1))
	fails += _ok("audio de ataques: recibir un golpe no corta el sonido del ataque", ulti.playing and charge.playing and rival.playing and hurt.playing)
	# Otro proceso/otro dueño no detiene los dos sonidos del primero.
	arena.f2.start_attack("ataque_1")
	fails += _ok("audio de ataques: el ataque del rival no interrumpe los propios", ulti.playing and charge.playing and AudioManager.active_attack_voice_count(owner1) == 2 and AudioManager.active_attack_voice_count(owner2) == 0)
	rival = AudioManager._create_custom_voice(clip, 0.0, 1.0, owner2, 0.1, true)
	arena.f1.sounds = {}
	arena.f1.start_attack("ataque_2")
	fails += _ok("audio de ataques: lanzar otro ataque sustituye solo los clips del mismo luchador", not ulti.playing and not charge.playing and rival.playing and hurt.playing and AudioManager.active_attack_voice_count(owner1) == 0 and AudioManager.active_attack_voice_count(owner2) == 1)
	var next := AudioManager._create_custom_voice(clip, 0.0, 1.0, owner1, 0.1, true)
	var next_release := AudioManager._create_custom_voice(clip, 0.0, 1.0, owner1, 0.1, true)
	fails += _ok("audio de ataques: carga y liberación del nuevo ataque no se cortan entre sí", next.playing and next_release.playing and AudioManager.active_attack_voice_count(owner1) == 2)
	# Señal natural de fin: libera exclusivamente el reproductor que termina.
	next_release.finished.emit()
	fails += _ok("audio de ataques: señal de fin libera solo su propia voz", AudioManager.active_attack_voice_count(owner1) == 1 and next.playing and rival.playing)
	AudioManager._last_ms.clear()
	var count := AudioManager.played
	var effects := {"ataque_1":[clip], "hurt":[clip]}
	AudioManager.play(effects, "ataque_1", 1.0, owner1)
	AudioManager.play(effects, "ataque_1", 1.0, owner2)
	AudioManager.play(effects, "ataque_1", 1.0, owner1)
	fails += _ok("audio de ataques: no suprime un lanzamiento rápido ni el del otro jugador", AudioManager.played == count + 3)
	count = AudioManager.played
	AudioManager.play(effects, "hurt", 1.0, owner1)
	AudioManager.play(effects, "hurt", 1.0, owner2)
	fails += _ok("audio de ataques: enfriamiento de efectos es independiente por luchador", AudioManager.played == count + 2)
	# KO real: detener inmediatamente ataque, daño y cualquier voz del
	# derrotado, antes de _end_round. El vencedor sigue sonando.
	var rival_hurt := AudioManager._create_custom_voice(clip, 0.0, 1.0, owner2, 0.1, false)
	arena.f2.sounds = {"ataque_1":[clip],"hurt":[clip],"ulti_hit":[clip]}
	arena.f2.health = 0.0
	arena.f2.revive_used = true
	arena.f2.ko(-1)
	fails += _ok("audio de KO: corta la frase y todos los efectos del derrotado en el mismo tick", not rival.playing and not rival_hurt.playing and AudioManager.active_attack_voice_count(owner2) == 0 and next.playing and hurt.playing)
	var after_ko := AudioManager.played
	arena.play_sound(arena.f2, "hurt")
	arena.play_sound(arena.f2, "ulti_hit")
	fails += _ok("audio de KO: callbacks tardíos no reinician la voz del derrotado", AudioManager.played == after_ko)
	arena.f2.sounds = {}
	arena._end_round()
	fails += _ok("audio de KO: conserva solo las voces activas del ganador", arena.phase == "round_end" and arena.f2.state == Fighter.S.KO and next.playing and not rival.playing and hurt.playing and AudioManager.has_active_combat_audio())
	arena.phase_t = 1
	arena._physics_process(0.0)
	fails += _ok("audio de ataques: el fin automático de ronda espera el audio real", arena.phase == "round_end" and arena.phase_t == 0 and arena.round_no == 1)
	next.finished.emit()
	hurt.finished.emit()
	arena._physics_process(0.0)
	fails += _ok("audio de ataques: siguiente ronda comienza cuando finalizan las voces", arena.round_no == 2 and arena.phase == "intro" and not AudioManager.has_active_combat_audio())
	arena.f2.sounds = {"ataque_1":[clip]}
	var new_round_plays := AudioManager.played
	arena.play_sound(arena.f2, "ataque_1")
	fails += _ok("audio de KO: siguiente ronda restaura el audio del luchador", AudioManager.played == new_round_plays + 1)
	# Un cambio explícito de escena sí limpia todo; no se arrastran voces.
	AudioManager._create_custom_voice(clip, 0.0, 1.0, owner1, 0.1, true)
	arena.queue_free()
	await get_tree().process_frame
	fails += _ok("audio de ataques: al salir del combate se limpian todos los reproductores", AudioManager.active_custom_voice_count() == 0 and AudioManager.active_attack_voice_count() == 0)
	Game.mode = old_mode
	Game.show_vs_intro = old_intro
	Game.rounds_to_win = old_rounds
	Game.sfx_volume = old_sfx
	Game.voice_volume = old_voice
	return fails

func _result_audio_tests() -> int:
	var fails := 0
	var old_mode := Game.mode
	var old_rounds := Game.rounds_to_win
	var old_volume := Game.voice_volume
	var old_music := Game.music_volume
	var old_intro := Game.show_vs_intro
	Game.show_vs_intro = false
	Game.rounds_to_win = 1
	Game.voice_volume = 0.8
	Game.music_volume = 0.5
	var arena = _mk_fight("arcano", "metamorfo", 243)
	arena.set_physics_process(false)
	await get_tree().process_frame
	AudioManager.stop_all_custom_audio()
	var win_clip := _intro_wav(3.0, true)
	var ko_clip := _intro_wav(4.0, true)
	arena.f1.sounds = {"win": [win_clip], "ko": [_intro_wav(1.0)]}
	arena.f2.phase_id = "ignicion"
	arena.f2.sounds = {"ko": [_intro_wav(1.0)], "ignicion/ko": [ko_clip]}
	var music := _intro_wav(40.0)
	AudioManager.play_music(music)
	var music_stream: AudioStream = AudioManager._music.stream
	fails += _ok("música: bucle completo sin modificar el recurso del personaje", music_stream != music and music_stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and music_stream.loop_end == music.data.size() and music.loop_mode == AudioStreamWAV.LOOP_DISABLED)
	var played_before: int = AudioManager.played
	arena.f2.health = 0.0
	arena.f2.revive_used = true
	arena.f2.ko(-1)
	fails += _ok("resultado: KO no reproduce antes de la voz ganadora", AudioManager.played == played_before and arena.f2.state == Fighter.S.KO)
	var previous := AudioManager._create_custom_voice(_intro_wav(8.0), 0.0, 1.0, arena.f1.get_instance_id(), 0.1, true)
	arena._end_round()
	fails += _ok("resultado: nombre y primera voz empiezan en el mismo tick del KO", arena._result_audio_started and arena._result_audio_ticks == 180 and arena.msg.contains(str(arena.f1.data.name).to_upper()) and arena.msg_t == 75 and arena.overlay == null and previous.playing)
	fails += _ok("resultado: el orden usa ganador y KO de la fase del perdedor, sin bucles", arena._result_audio_queue.size() == 1 and is_equal_approx(arena._result_audio_length, 3.0) and is_equal_approx(arena._result_audio_queue[0].get_length(), 4.0) and arena._result_audio_queue[0].loop_mode == AudioStreamWAV.LOOP_DISABLED)
	arena.phase_t = 1
	arena._physics_process(0.0)
	fails += _ok("resultado: no espera al ataque anterior para avanzar los diálogos ni lo corta", arena._result_audio_ticks == 179 and arena.overlay == null and previous.playing)
	var frame_1: int = arena.f1.anim_t
	var frame_2: int = arena.f2.anim_t
	arena._toggle_pause()
	arena.go_back()
	fails += _ok("resultado: no permite abrir menú ni saltar audio con pausa/atrás", not get_tree().paused and arena.overlay == null)
	for i in range(178):
		arena._physics_process(0.0)
	fails += _ok("resultado: durante toda la victoria el perdedor espera", arena._result_audio_ticks == 1 and arena._result_audio_queue.size() == 1 and arena.overlay == null)
	arena._physics_process(0.0)
	fails += _ok("resultado: exclusivamente al acabar victoria comienza derrota", arena._result_audio_ticks == 240 and arena._result_audio_queue.is_empty() and arena.overlay == null)
	for i in range(239):
		arena._physics_process(0.0)
	fails += _ok("resultado: derrota completa sin avance de animaciones", arena._result_audio_ticks == 1 and arena.f1.anim_t == frame_1 and arena.f2.anim_t == frame_2 and arena.overlay == null and AudioManager._music.playing)
	arena._physics_process(0.0)
	fails += _ok("resultado: diálogos completos aunque siga el ataque anterior; menú aún oculto", arena._result_audio_ticks == 0 and arena.phase == "round_end" and arena.overlay == null and previous.playing)
	previous.finished.emit()
	arena._physics_process(0.0)
	fails += _ok("resultado: menú aparece solo después de ambos audios y música continúa", arena.phase == "match_end" and arena.overlay != null and AudioManager._music.playing and AudioManager._music.stream == music_stream and AudioManager.played == played_before + 3)
	arena.queue_free()
	await get_tree().process_frame
	fails += _ok("resultado: salir de escena de combate libera la música", not AudioManager.has_battle_music())

	# Segundo caso: temporizador, victoria de J2 y señales reales de un backend
	# headless Dummy. Se fuerza el camino de reproducción en vez del reloj.
	var actual = _mk_fight("arcano", "filo", 244)
	actual.set_physics_process(false)
	await get_tree().process_frame
	actual.f1.sounds = {"ko": [_intro_wav(0.45)], "win": [_intro_wav(1.5)]}
	actual.f2.sounds = {"win": [_intro_wav(0.35)], "ko": [_intro_wav(1.5)]}
	actual.f1.health = actual.f1.max_health * 0.2
	actual.f2.health = actual.f2.max_health * 0.8
	actual.timer_frames = 0
	var timeout_voice := AudioManager._create_custom_voice(_intro_wav(5.0), 0.0, 1.0, actual.f1.get_instance_id(), 0.1, true)
	actual._end_round()
	fails += _ok("resultado: derrota por tiempo corta la voz anterior del perdedor", not timeout_voice.playing and AudioManager.active_attack_voice_count(actual.f1.get_instance_id()) == 0)
	# En headless el primer clip se simuló; reiniciar únicamente este caso
	# para validar el camino real del reproductor y sus señales finished.
	actual._prepare_result_audio(2)
	actual._result_audio_clock_only = false
	actual.phase_t = 0
	actual._tick_result_audio()
	var first: AudioStreamPlayer = actual._result_audio_player
	var first_id := first.get_instance_id()
	var started := Time.get_ticks_msec()
	var saw_second := false
	var premature_menu := false
	while actual.phase != "match_end" and Time.get_ticks_msec() - started < 3500:
		await get_tree().create_timer(0.01).timeout
		actual._physics_process(0.0)
		if is_instance_valid(actual._result_audio_player) and actual._result_audio_player.get_instance_id() != first_id:
			saw_second = true
			premature_menu = premature_menu or actual.overlay != null
	var elapsed := Time.get_ticks_msec() - started
	fails += _ok("resultado: señales finished reales y derrota por tiempo de J1", actual.wins == [0, 1] and saw_second and not premature_menu and actual.phase == "match_end" and actual.overlay != null and elapsed >= 700)
	actual.queue_free()
	await get_tree().process_frame

	# Clip inexistente: no hay bloqueo ni audio de derrota inventado.
	var silent = _mk_fight("arcano", "filo", 245)
	silent.set_physics_process(false)
	silent.f1.sounds = {}
	silent.f2.sounds = {"ko": [_intro_wav(1.0)]}
	silent.f2.health = 0.0
	silent._end_round()
	silent.phase_t = 0
	fails += _ok("resultado: si falta victoria se reproduce solo la derrota", silent._result_audio_ticks == 60 and silent._result_audio_queue.is_empty() and silent.overlay == null)
	for i in range(60):
		silent._physics_process(0.0)
	fails += _ok("resultado: un evento ausente no bloquea el menú", silent.phase == "match_end" and silent.overlay != null)
	silent.queue_free()
	await get_tree().process_frame

	# Empate por doble KO: todavía no hay resultado de la partida.
	Game.rounds_to_win = 2
	var draw = _mk_fight("arcano", "filo", 246)
	draw.set_physics_process(false)
	await get_tree().process_frame
	AudioManager.play_music(_intro_wav(30.0))
	var draw_music: AudioStream = AudioManager._music.stream
	draw.f1.sounds = {"ko": [_intro_wav(0.2)], "win": [_intro_wav(5.0)]}
	draw.f2.sounds = {"ko": [_intro_wav(0.3)], "win": [_intro_wav(5.0)]}
	draw.f1.health = 0.0
	draw.f2.health = 0.0
	draw._end_round()
	draw.phase_t = 0
	fails += _ok("resultado: doble KO intermedio no reproduce ninguna frase", draw.wins == [0, 0] and draw._result_audio_queue.is_empty() and draw._result_audio_ticks==0)
	draw._physics_process(0.0)
	fails += _ok("resultado: siguiente ronda conserva música sin esperar frases intermedias", draw.phase == "intro" and draw.round_no == 2 and draw.wins == [0, 0] and AudioManager.has_battle_music() and AudioManager._music.stream == draw_music)
	draw.queue_free()
	await get_tree().process_frame
	Game.rounds_to_win = 1

	# Prueba de música en el gestor real de pantallas: pausa, revancha y menú.
	var old_main = Game.main
	var manager = load("res://scripts/main.gd").new()
	add_child(manager)
	manager._swap_screen("fight")
	manager.current.set_physics_process(false)
	await get_tree().process_frame
	AudioManager.play_music(_intro_wav(30.0))
	var track: AudioStream = AudioManager._music.stream
	get_tree().paused = true
	fails += _ok("música: permanece activa durante pausa", AudioManager.has_battle_music() and AudioManager._music.can_process())
	get_tree().paused = false
	manager._swap_screen("fight")
	manager.current.set_physics_process(false)
	await get_tree().process_frame
	fails += _ok("música: revancha conserva el mismo reproductor y pista", AudioManager.has_battle_music() and AudioManager._music.stream == track)
	manager._swap_screen("select")
	fails += _ok("música: se detiene al regresar al menú de selección", not AudioManager.has_battle_music())
	manager.queue_free()
	await get_tree().process_frame
	Game.main = old_main
	Game.mode = old_mode
	Game.rounds_to_win = old_rounds
	Game.voice_volume = old_volume
	Game.music_volume = old_music
	Game.show_vs_intro = old_intro
	return fails

func _ai_music_lifecycle_tests() -> int:
	var fails := 0
	var old_main = Game.main
	var old_mode := Game.mode
	var old_rounds := Game.rounds_to_win
	var old_music := Game.music_volume
	var old_voice := Game.voice_volume
	var old_intro := Game.show_vs_intro
	var old_id1 := Game.p1_id
	var old_id2 := Game.p2_id
	var old_phase1 := Game.p1_phase
	var old_phase2 := Game.p2_phase
	var old_stage := Game.stage_id
	var old_seed := Game.match_seed
	var old_unlimited := Game.unlimited_time
	var old_tournament: Dictionary = AITraining.tournament.duplicate(true)
	var old_cache: Dictionary = CharDB._music_cache.duplicate()
	var old_global: Array[AudioStream] = CharDB._global_music_cache.duplicate()
	var old_global_loaded: bool = CharDB._global_music_loaded
	Game.show_vs_intro = false
	Game.music_volume = 0.5
	Game.voice_volume = 0.8
	Game.p1_phase = "base"
	Game.p2_phase = "base"
	Game.stage_id = "arena"
	Game.mode = "ai_vs_ai"
	Game.rounds_to_win = 2
	Game.p1_id = "arcano"
	Game.p2_id = "filo"
	CharDB._music_cache["arcano"] = _intro_wav(6.0)
	CharDB._music_cache["filo"] = _intro_wav(6.0)
	var manager = load("res://scripts/main.gd").new()
	add_child(manager)
	manager._swap_screen("fight")
	var first = manager.current
	first.set_physics_process(false)
	await get_tree().process_frame
	var first_track: AudioStream = AudioManager._music.stream
	fails += _ok("música IA: el laboratorio inicia la pista de sus luchadores", first._ai_music_lifecycle and AudioManager.has_battle_music() and is_equal_approx(first_track.get_length(), 6.0))
	first.f1.sounds = {"win": [_intro_wav(0.25)]}
	first.f2.sounds = {"ko": [_intro_wav(0.25)]}
	first.phase = "fight"
	first.f2.health = 0.0
	first.f2.revive_used = true
	var active := AudioManager._create_custom_voice(_intro_wav(5.0), 0.0, 1.0, first.f1.get_instance_id(), 0.1, true)
	first._end_round()
	fails += _ok("música IA: KO intermedio mantiene la canción sin frases de resultado", AudioManager.has_battle_music() and AudioManager._music.stream == first_track and active.playing and first._result_audio_queue.is_empty() and first._result_audio_started and first._result_audio_ticks == 0 and first.phase == "round_end")
	first._begin_battle_music(first._battle_music_stream, 1)
	fails += _ok("música IA: una llamada diferida tras el KO no reinicia la pista", AudioManager._music.stream == first_track)
	active.finished.emit()
	first.phase_t = 0
	for i in range(31):
		first._physics_process(0.0)
	await get_tree().process_frame
	var second_track: AudioStream = AudioManager._music.stream
	fails += _ok("música IA: la nueva ronda conserva la misma pista", first.round_no == 2 and first.phase == "intro" and AudioManager.has_battle_music() and second_track == first_track and is_equal_approx(second_track.get_length(), 6.0))
	first._begin_battle_music(_intro_wav(99.0), 1)
	fails += _ok("música IA: una llamada atrasada de otro asalto se descarta", AudioManager._music.stream == second_track)

	# Simular el cambio de enfrentamiento sin pasar por el menú ni un KO.
	Game.p1_id = "ingeniero"
	Game.p2_id = "titan"
	CharDB._music_cache["ingeniero"] = _intro_wav(9.0)
	CharDB._music_cache["titan"] = _intro_wav(9.0)
	manager._swap_screen("fight")
	var other = manager.current
	other.set_physics_process(false)
	await get_tree().process_frame
	fails += _ok("música IA: al salir de arena se libera la pista vieja y suena el nuevo cruce", AudioManager.has_battle_music() and AudioManager._music.stream != second_track and is_equal_approx(AudioManager._music.stream.get_length(), 9.0))
	other.phase = "fight"
	other.f1.health = other.f1.max_health * 0.5
	other.f2.health = other.f2.max_health * 0.8
	other.timer_frames = 0
	other._end_round()
	fails += _ok("música IA: un asalto por tiempo sin ganador final no corta la canción", other.wins[1] == 1 and AudioManager.has_battle_music())
	other.phase = "fight"
	other.timer_frames = 0
	other._end_round()
	fails += _ok("música IA: la canción termina al haber ganador", other.wins[1] == 2 and not AudioManager.has_battle_music() and AudioManager._music.stream == null)

	# Torneo real: AITraining elige el siguiente rival y el gestor de pantallas
	# realiza la transición sin pasar por el menú.
	Game.mode = "ai_tournament"
	AITraining.start_tournament(["arcano", "filo"])
	CharDB._music_cache["arcano"] = _intro_wav(7.0)
	CharDB._music_cache["filo"] = _intro_wav(7.0)
	manager._swap_screen("fight")
	var tournament = manager.current
	tournament.set_physics_process(false)
	await get_tree().process_frame
	var tournament_track: AudioStream = AudioManager._music.stream
	fails += _ok("música IA: comienza torneo con canción inicial propia", AudioManager.has_battle_music() and is_equal_approx(tournament_track.get_length(), 7.0))
	tournament.f1.sounds = {}
	tournament.f2.sounds = {}
	tournament.phase = "fight"
	tournament.f2.revive_used = true
	tournament.f2.health = 0.0
	tournament._end_round()
	var next_ids: Dictionary = tournament.tournament_next.duplicate()
	fails += _ok("música IA: ganador del torneo se registra y la música termina", not AudioManager.has_battle_music() and not next_ids.is_empty())
	for id in [next_ids.get("p1_id", ""), next_ids.get("p2_id", "")]:
		CharDB._music_cache[id] = _intro_wav(11.0)
	tournament.phase_t = 0
	tournament._physics_process(0.0)
	await get_tree().create_timer(0.6).timeout
	var next_fight = manager.current
	next_fight.set_physics_process(false)
	fails += _ok("música IA: transición real de torneo elige canción del siguiente cruce", next_fight != tournament and next_fight.f1.data.id == next_ids.p1_id and next_fight.f2.data.id == next_ids.p2_id and AudioManager.has_battle_music() and AudioManager._music.stream != tournament_track and is_equal_approx(AudioManager._music.stream.get_length(), 11.0))
	# Cuando no hay música en ambos paquetes ni en la compilación global,
	# nunca debe continuar el tema que sonaba en el enfrentamiento anterior.
	Game.mode = "ai_vs_ai"
	Game.p1_id = "arcano"
	Game.p2_id = "filo"
	CharDB._music_cache["arcano"] = null
	CharDB._music_cache["filo"] = null
	CharDB._global_music_cache.clear()
	CharDB._global_music_loaded = true
	manager._swap_screen("fight")
	var silent = manager.current
	silent.set_physics_process(false)
	await get_tree().process_frame
	fails += _ok("música IA: sin pista compatible permanece en silencio", not AudioManager.has_battle_music() and AudioManager._music.stream == null)
	# Salida mientras la música suena, incluso si Game.mode ya cambió.
	AudioManager.play_music(_intro_wav(20.0))
	Game.mode = "versus"
	manager._swap_screen("select")
	fails += _ok("música IA: salir al menú detiene y libera la canción aun si cambia el modo", not AudioManager.has_battle_music() and AudioManager._music.stream == null)
	manager.queue_free()
	await get_tree().process_frame
	AITraining.tournament = old_tournament
	CharDB._music_cache = old_cache
	CharDB._global_music_cache = old_global
	CharDB._global_music_loaded = old_global_loaded
	Game.main = old_main
	Game.mode = old_mode
	Game.rounds_to_win = old_rounds
	Game.music_volume = old_music
	Game.voice_volume = old_voice
	Game.show_vs_intro = old_intro
	Game.p1_id = old_id1
	Game.p2_id = old_id2
	Game.p1_phase = old_phase1
	Game.p2_phase = old_phase2
	Game.stage_id = old_stage
	Game.match_seed = old_seed
	Game.unlimited_time = old_unlimited
	return fails

func _custom_ko_visual_tests() -> int:
	var fails := 0
	var old_rounds := Game.rounds_to_win
	Game.rounds_to_win = 1
	var arena = _new_fight()
	arena.set_physics_process(false)
	arena.f1.sounds = {}
	arena.f2.sounds = {}
	arena.f2.skin = arena.f2.skin.duplicate(true)
	arena.f2.skin["ko_result_animation"] = true
	arena.f2.health = 0.0
	arena._end_round()
	var initial_pos: Vector2 = arena.f2.pos
	var winner_frame: int = arena.f1.anim_t
	var initial_energy: float = arena.f2.energy
	for i in range(15):
		arena._physics_process(0.0)
	fails += _ok("KO universal: avanza caída sin alterar lógica ni ganador", arena.f2._defeat_elapsed > 0 and arena.f1.anim_t == winner_frame and arena.f2.pos == initial_pos and arena.f2.energy == initial_energy and arena.f2.health == 0.0 and arena.phase == "round_end")
	for i in range(500):
		arena.f2.advance_result_ko_visual()
	var final_transform: Transform2D = arena.f2.transform
	arena.f2.advance_result_ko_visual()
	var horizontal: bool = arena.f2._defeat_native or absf(final_transform.y.normalized().dot(Vector2.RIGHT))>0.99
	fails += _ok("KO universal: pose horizontal fija, conserva KO nativo si procede", final_transform==arena.f2.transform and horizontal)
	arena.phase_t = 1
	arena._physics_process(0.0)
	fails += _ok("KO universal: no añade espera al menú de resultado", arena.phase == "match_end" and arena.overlay != null)
	arena.queue_free()
	await get_tree().process_frame
	var falling = _mk_fight("filo","arcano",984)
	falling.set_physics_process(false)
	var loser: Fighter = falling.f2
	loser.skin=loser.skin.duplicate(true)
	loser.skin.ko_result_animation=false
	loser.pos=Vector2(800,250)
	loser.flying=true
	loser.health=0.0
	loser.revive_used=true
	falling.f1.sounds={}
	loser.sounds={}
	var winning: Transform2D = falling.f1.transform
	falling._end_round()
	for i in range(24):loser.advance_result_ko_visual()
	var bottom := -INF
	var bounds := loser._defeat_bounds
	for point in [bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)]:
		var global_point: Vector2=loser.transform*point
		bottom=maxf(bottom,global_point.y)
	fails += _ok("KO universal: personaje aéreo sin KO propio cae y toca el suelo",loser._defeat_active and not loser._defeat_native and absf(loser.transform.y.normalized().dot(Vector2.RIGHT))>0.99 and absf(bottom-loser._defeat_floor.y)<0.05 and falling.f1.transform==winning)
	falling._start_round()
	fails += _ok("KO universal: nueva ronda recupera verticalidad",not loser._defeat_active and absf(loser.transform.y.normalized().dot(Vector2.DOWN))>0.99)
	falling.phase="fight"
	falling.f1.health=falling.f1.max_health*.25
	falling.f2.health=falling.f2.max_health*.8
	var alive_hp: float=falling.f1.health
	falling._end_round()
	for i in range(24):falling.f1.advance_result_ko_visual()
	fails += _ok("KO universal: derrotado por tiempo también se tumba sin cambiar su salud",falling.f1._defeat_active and falling.f1.health==alive_hp and not falling.f2._defeat_active)
	falling.queue_free()
	await get_tree().process_frame
	Game.rounds_to_win = old_rounds
	return fails


func _round_protection_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "metamorfo", 1717)
	arena.set_physics_process(false)
	var d: Fighter = arena.f1
	var r: Fighter = arena.f2
	var base := d.base_data
	d.base_data = base.duplicate(true)
	d.base_data["round_protection_ticks"] = 1200
	d.base_data.permissions = ["phase", "visual", "status", "movement", "time"]
	d.base_data.slots.escudo.mitigation = 0.8
	d.reset_round(Vector2(430, Game.GROUND_Y), 1)
	var hit: Dictionary = r.data.slots.ataque_1.duplicate(true)
	hit.damage = [{"type": "physical", "amount": 100.0}]
	hit["ignore_guard"] = true
	var hp := d.health
	fails += _ok("protección inicial: 1200 ticks, sin afectar al rival", d.round_protection == 1200 and r.round_protection == 0)
	fails += _ok("protección inicial: ignora golpe penetrante y no interrumpe", arena._apply_hit(r, d, hit, -1, false) == "immune" and d.health == hp and d.state == Fighter.S.IDLE)
	fails += _ok("protección inicial: daño indirecto y estados negativos bloqueados", arena.damage_direct(r, d, hit.damage, [], false) == 0.0 and not d.add_status("silence", 99, 1.0))
	arena.dot_damage(d, 100, "poison")
	d.start_hit(50, Vector2(15, -8))
	arena.start_timestop(r, 200)
	var hostile := ScriptRunner.new(arena, r, [], "hostile_test")
	var original_pos := d.pos
	hostile._do({"act":"portal", "target":"enemy", "mode":"offset", "x":100.0})
	fails += _ok("protección inicial: KO indirecto, empujón, portal y congelación bloqueados", d.health == hp and d.state == Fighter.S.IDLE and arena.freeze_t == 0 and d.pos == original_pos)
	# Reproducir el combate ausente de ataques: el contador no corre en la intro ni el hitstop.
	arena.phase = "intro"
	arena.phase_t = 300
	arena._physics_process(0.0)
	fails += _ok("protección inicial: no se gasta durante presentación", d.round_protection == 1200)
	arena.phase = "fight"
	arena.hitstop = 0
	for i in range(600):
		arena._fight_tick({}, {})
	fails += _ok("protección inicial: 10 segundos de combate consumen 600 ticks", d.round_protection == 600)
	fails += _ok("protección inicial: persiste al imitar rival", d.begin_mirror(r, 1.15) and d.round_protection == 600)
	d.phase_protection = 0
	for i in range(599):
		arena._fight_tick({}, {})
	fails += _ok("protección inicial: último frame protegido", d.round_protection == 1 and arena._apply_hit(r, d, hit, -1, false) == "immune")
	arena._fight_tick({}, {})
	var pre_hit := d.health
	fails += _ok("protección inicial: termina exactamente a 20 s y daño vuelve", d.round_protection == 0 and arena._apply_hit(r, d, hit, -1, false) == "hit" and d.health < pre_hit)
	d.reset_round(Vector2(430, Game.GROUND_Y), 1)
	fails += _ok("protección inicial: se reinicia cada ronda, recupera escudo al 80%", d.round_protection == 1200 and is_equal_approx(d.data.slots.escudo.mitigation, 0.8))
	d.base_data = base
	d.data = base
	arena.queue_free()
	await get_tree().process_frame
	return fails

func _animated_rig_invulnerable_summons_tests() -> int:
	var fails := 0
	var arena = _mk_fight("ingeniero", "filo", 303)
	arena.set_physics_process(false)
	var p: Fighter = arena.f1
	var enemy: Fighter = arena.f2
	var warnings: Array = []
	var rig := CharDB._norm_rig({"bones":[{"name":"root","parent":-1,"length":44,"width":8},{"name":"arm","parent":0,"length":24,"width":5}],"clips":{"ataque_1":{"ticks":30,"keys":[{"at":0,"angles":[0,0]},{"at":0.5,"angles":[0,-90],"x":5},{"at":1,"angles":[0,0]}]},"ko":{"ticks":20,"keys":[{"at":0,"angles":[0,0]},{"at":1,"angles":[90,45],"y":30}]}}}, "test", warnings)
	fails += _ok("rig animado: normaliza clips por ranura", warnings.is_empty() and rig.clips.size() == 2)
	p.skin = p.skin.duplicate(true)
	p.skin["rig"] = rig
	p.skin["ko_result_animation"] = true
	p.start_attack("ataque_1")
	p.atk_frame = int((p.attack.startup + p.attack.active + p.attack.recovery) * 0.5)
	p.sync_node()
	fails += _ok("rig animado: interpola articulaciones y raíz según progreso del ataque", p._rig_angles.size() == 2 and absf(p._rig_angles[1] + PI / 2.0) < 0.1 and p._rig_offset.x > 4.5)
	p.state = Fighter.S.KO
	p.sync_node()
	for i in range(20):
		p.advance_result_ko_visual()
	fails += _ok("rig animado: KO declarativo avanza hasta último cuadro", p.state_t == 20 and is_equal_approx(p._rig_offset.y, 30.0))
	p.state = Fighter.S.IDLE
	var attack: Dictionary = p.data.slots.ataque_1.duplicate(true)
	var errors: Array = []
	attack.id = "horde_test"
	attack["spawn"] = CharDB._norm_spawn({"entity":"summon","count":8,"max_alive":8,"duration":600,"invulnerable":true,"w":38,"h":42,"hp":100,"interval":42,"arm":0,"speed":3,"x":100,"spread":38},attack,"test",errors)
	arena.spawn_entity(p, attack)
	fails += _ok("invocaciones inmunes: ocho entidades temporales válidas", errors.is_empty() and arena.entities.size() == 8 and attack.spawn.invulnerable)
	var protected := true
	for e in arena.entities:
		arena._damage_entity(e, 1000000)
		protected = protected and e.hp == 100 and not arena._targetable(e)
	fails += _ok("invocaciones inmunes: no reciben daño ni se seleccionan como objetivo", protected)
	enemy.pos = arena.entities[0].pos
	enemy.sync_node()
	arena.update_focus(enemy)
	fails += _ok("invocaciones inmunes: el rival conserva el objetivo de combate", enemy.npc_focus.is_empty())
	for i in range(599):
		arena._tick_entities()
	fails += _ok("invocaciones inmunes: sobreviven 599 ticks aun atacando", arena.entities.size() == 8)
	arena._tick_entities()
	fails += _ok("invocaciones inmunes: desaparecen en tick 600", arena.entities.is_empty())
	arena.queue_free()
	await get_tree().process_frame
	return fails

func _attack_cycle_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "titan", 407)
	arena.set_physics_process(false)
	var d: Fighter = arena.f1
	var r: Fighter = arena.f2
	var raw := {"id":"cycle_a", "kind":"melee", "damage":[{"type":"physical","amount":30}], "hitbox":{"x":0,"y":-90,"w":60,"h":45}, "visual_key":"ataque_1_puno", "cycle":[{"id":"cycle_b","kind":"melee","damage":[{"type":"physical","amount":60}],"hitbox":{"x":0,"y":-90,"w":95,"h":45},"visual_key":"ataque_1_patada"}]}
	var errors: Array = []
	var normalized := CharDB._norm_attack(raw, "ataque_1", errors)
	fails += _ok("ciclos: variantes válidas con ranura y arte propio", errors.is_empty() and normalized.cycle.size() == 2 and normalized.cycle[1].slot == "ataque_1")
	var original := d.base_data
	d.base_data = original.duplicate(true)
	d.base_data.slots.ataque_1 = normalized
	d.reset_round(Vector2(430, Game.GROUND_Y), 1)
	d.start_attack("ataque_1")
	fails += _ok("ciclos: primer ataque no cambia al avanzar la próxima ranura", d.attack.id == "cycle_a" and d.data.slots.ataque_1.id == "cycle_b" and d.attack.damage[0].amount == 30)
	d.state = Fighter.S.IDLE
	d.start_attack("ataque_1")
	fails += _ok("ciclos: segundo ataque y vuelta al primero", d.attack.id == "cycle_b" and d.data.slots.ataque_1.id == "cycle_a" and d.attack.damage[0].amount == 60 and d.last_cycle_attack.id == "cycle_b")
	fails += _ok("ciclos: no se modifica la definición original", d.base_data.slots.ataque_1.id == "cycle_a" and d.base_data.slots.ataque_1.cycle[1].damage[0].amount == 60)
	d.reset_round(Vector2(430, Game.GROUND_Y), 1)
	fails += _ok("ciclos: restablece el orden por ronda", d.data.slots.ataque_1.id == "cycle_a")
	r.base_data = r.base_data.duplicate(true)
	r.base_data.permissions = ["phase", "visual", "movement", "spawn", "time", "heal"]
	r.reset_round(Vector2(850, Game.GROUND_Y), -1)
	fails += _ok("ciclos: copia completa puede imitar el repertorio", r.begin_mirror(d, 1.15) and r.data.slots.ataque_1.has("cycle"))
	r.start_attack("ataque_1")
	r.state = Fighter.S.IDLE
	r.start_attack("ataque_1")
	fails += _ok("ciclos: Ditto aplica factor también a la segunda variante", is_equal_approx(float(r.attack.damage[0].amount),69.0) and is_equal_approx(float(d.data.slots.ataque_1.cycle[1].damage[0].amount),60.0))
	var invalid := raw.duplicate(true)
	invalid.cycle[0]["cycle"] = [raw.cycle[0].duplicate(true)]
	var invalid_errors: Array = []
	CharDB._norm_attack(invalid, "ataque_1", invalid_errors)
	fails += _ok("ciclos: rechaza ciclos anidados", not invalid_errors.is_empty())
	# Random mode selects from the first cast, including after a round reset.
	var random_raw := raw.duplicate(true)
	random_raw["cycle_mode"] = "random"
	for i in range(2, 6):
		var variant: Dictionary = raw.cycle[0].duplicate(true)
		variant.id = "gem_%d" % i
		random_raw.cycle.append(variant)
	var random_errors: Array = []
	var random_attack := CharDB._norm_attack(random_raw, "ulti", random_errors)
	fails += _ok("gemas: modo aleatorio normaliza seis variantes", random_errors.is_empty() and random_attack.cycle.size() == 6 and random_attack.cycle_mode == "random")
	d.base_data.slots.ulti = random_attack
	arena.rng.seed = 1854
	var first_casts := {}
	for i in range(60):
		d.reset_round(Vector2(430, Game.GROUND_Y), 1)
		first_casts[d.data.slots.ulti.id] = true
	fails += _ok("gemas: aparecen las seis desde el primer uso tras reiniciar", first_casts.size() == 6)
	var counts := {}
	var repeated := false
	var previous := ""
	var locked := true
	for i in range(120):
		var expected: String = d.data.slots.ulti.id
		d.state = Fighter.S.IDLE
		d.energy = 100
		d.start_attack("ulti")
		locked = locked and d.attack.id == expected and d.last_cycle_attack.id == expected
		counts[d.attack.id] = int(counts.get(d.attack.id, 0)) + 1
		repeated = repeated or previous == d.attack.id
		previous = d.attack.id
	fails += _ok("gemas: sorteo independiente con repetición y ataque actual estable", counts.size() == 6 and repeated and locked)
	fails += _ok("gemas: no altera las variantes base", d.base_data.slots.ulti.id == "cycle_a" and d.base_data.slots.ulti.cycle.size() == 6)
	r.reset_round(Vector2(850, Game.GROUND_Y), -1)
	fails += _ok("gemas: imitación conserva modo aleatorio", r.begin_mirror(d, 1.15) and r.data.slots.ulti.get("cycle_mode", "") == "random")
	var mirror_expected: float = float(r.data.slots.ulti.damage[0].amount)
	r.start_attack("ulti")
	fails += _ok("gemas: imitación conserva daño de la variante sorteada", is_equal_approx(float(r.attack.damage[0].amount), mirror_expected))
	random_raw["cycle_mode"] = "bad"
	var mode_errors: Array = []
	CharDB._norm_attack(random_raw, "ulti", mode_errors)
	fails += _ok("gemas: rechaza modo desconocido", not mode_errors.is_empty())
	d.base_data = original
	d.data = original
	arena.queue_free()
	await get_tree().process_frame
	return fails

func _ultimate_special_tests() -> int:
	var fails := 0
	var previous_rounds := Game.rounds_to_win
	Game.rounds_to_win = 1
	var arena = _mk_fight("filo", "titan", 8862)
	arena.set_physics_process(false)
	var x: Fighter = arena.f1
	var y: Fighter = arena.f2
	var old_perms := CharDB._perms
	CharDB._perms = ["damage", "visual", "time", "spawn", "status", "heal"]
	var raw := {"id":"special_blast","kind":"melee","damage":[{"type":"energy","amount":320}],"hitbox":{"x":-20,"y":-100,"w":100,"h":100},"ultimate_special":"planetary_blast","ignore_guard":true,"cost":100,"cycle_mode":"random","cycle_weights":[99,1],"cycle":[{"id":"special_snap","kind":"melee","damage":[{"type":"energy","amount":0}],"hitbox":{"x":-20,"y":-100,"w":100,"h":100},"ultimate_special":"snap","cost":100}]}
	var errors: Array = []
	var a := CharDB._norm_attack(raw, "ulti", errors)
	fails += _ok("definitivas especiales: selector ponderado y permisos válidos", errors.is_empty() and a.cycle_weights == [99,1] and a.cycle[1].ultimate_special == "snap")
	var roll_count := 0
	arena.rng.seed = 23942
	for i in range(10000):
		if x._roll_cycle(a) == 1:
			roll_count += 1
	fails += _ok("definitivas especiales: variante excepcional 1% (10.000 sorteos)", roll_count >= 70 and roll_count <= 130)
	var invalid := raw.duplicate(true)
	invalid.cycle_weights = [99, -1]
	var invalid_errors: Array = []
	CharDB._norm_attack(invalid, "ulti", invalid_errors)
	fails += _ok("definitivas especiales: rechaza pesos no positivos", not invalid_errors.is_empty())
	CharDB._perms = []
	var perm_errors: Array = []
	CharDB._norm_attack(raw, "ulti", perm_errors)
	fails += _ok("definitivas especiales: rechaza sin permiso damage/visual", not perm_errors.is_empty())
	CharDB._perms = old_perms
	# Detener el tiempo también anula bloqueo y posición del rival.
	x.pos = Vector2(500, Game.GROUND_Y)
	y.pos = Vector2(650, Game.GROUND_Y)
	y.state = Fighter.S.GUARD
	y.guard_frames = 0
	arena.release_ultimate_special(x, {"ultimate_special":"chronoprison"})
	var fixed := y.pos
	fails += _ok("prisión cronológica: 240 cuadros exactos y rompe guardia", arena.freeze_t == 240 and arena.chrono_prison and y.state == Fighter.S.HIT)
	for i in range(240):
		arena.hitstop = 0
		arena._fight_tick({}, {"move":1.0, "shield":true})
	fails += _ok("prisión cronológica: inmóvil durante los cuatro segundos", y.pos.distance_to(fixed) < 0.01 and arena.freeze_t == 0 and not arena.chrono_prison)
	# Chasquido: no revive, no diálogo KO, pero sí se mantiene la voz de victoria.
	x.sounds = {"win":[_intro_wav(0.5)]}
	y.sounds = {"ko":[_intro_wav(1.5)]}
	arena.release_ultimate_special(x, a.cycle[1])
	arena._end_round()
	fails += _ok("chasquido: KO instantáneo con destello y victoria sin derrota", arena.snap_defeated == 2 and arena.snap_flash == 24 and y.health == 0.0 and y.revive_used and arena.phase == "round_end" and arena._result_audio_queue.is_empty() and is_equal_approx(arena._result_audio_length, 0.5))
	arena._start_round()
	fails += _ok("chasquido: limpia destello y supresión para próxima ronda", arena.snap_flash == 0 and arena.snap_defeated == 0 and arena.ultimate_fields.is_empty())
	arena.queue_free()
	await get_tree().process_frame
	Game.rounds_to_win = previous_rounds
	return fails

func _meteor_storm_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "titan", 512)
	arena.set_physics_process(false)
	var x: Fighter = arena.f1
	var y: Fighter = arena.f2
	var old_perms := CharDB._perms
	CharDB._perms = ["spawn","visual"]
	var errors: Array = []
	var meteor := CharDB._norm_attack({"id":"storm_test","ultimate_special":"meteor_rain","kind":"projectile","damage":[{"type":"energy","amount":132}],"projectile":{"w":72,"h":70,"speed":15,"lifetime":55}}, "ulti", errors)
	CharDB._perms = old_perms
	fails += _ok("tormenta: definición válida de meteoritos", errors.is_empty())
	x.pos = Vector2(200, Game.GROUND_Y)
	y.pos = Vector2(640, Game.GROUND_Y)
	y.round_protection = 1000
	arena.release_ultimate_special(x, meteor)
	var field: Dictionary = arena.ultimate_fields[0]
	var lanes := {}
	var peak := 0
	var max_impact := 0
	var before := 0
	var first_wave := 0
	for i in range(170):
		arena.tick_count += 1
		arena._tick_ultimate_fields()
		if i == 0: first_wave = arena.projectiles.size()
		for p in arena.projectiles:
			if bool(p.get("meteor", false)):
				var fraction: float = (p.pos.x - Game.STAGE_LEFT) / (Game.STAGE_RIGHT - Game.STAGE_LEFT)
				lanes[clampi(int(fraction * 10.0), 0, 9)] = true
		peak = maxi(peak, arena.projectiles.size())
		arena._tick_projectiles()
		max_impact = maxi(max_impact, arena.meteor_impacts.size())
		arena._tick_visual_fx()
		before = int(field.launched)
	fails += _ok("tormenta: cien meteoritos; diez simultáneos desde primera salva", first_wave == 10 and before == 100)
	fails += _ok("tormenta: diez columnas de cobertura y al menos 25 rocas simultáneas", lanes.size() == 10 and peak >= 25)
	fails += _ok("tormenta: impactos reales también en el suelo", max_impact >= 12 and arena.projectiles.is_empty())
	fails += _ok("tormenta: activa limpieza natural y límite de efectos", arena.ultimate_fields.is_empty() and max_impact <= arena.MAX_METEOR_IMPACTS)
	# Coexistencia de varios meteoritos no multiplica todos los daños de un
	# mismo tick. Una esquiva/guardia/paro siguen usando el impacto normal.
	y.round_protection = 0
	y.invuln = 0
	y.state = Fighter.S.IDLE
	y.health = y.max_health
	arena.release_ultimate_special(x, meteor)
	arena._tick_ultimate_fields()
	var contact: Dictionary = arena.ultimate_fields[0].contact
	for p in arena.projectiles:
		p.pos = y.hurtbox().get_center() - p.vel
	for p in arena.projectiles:
		p["storm_contact"] = contact
	var initial_health := y.health
	arena._tick_projectiles()
	fails += _ok("tormenta: una sola colisión dañina por intervalo; no daño instantáneo apilado", y.health < initial_health and initial_health-y.health <= 132.1 and contact.last_tick == arena.tick_count)
	arena._start_round()
	fails += _ok("tormenta: nueva ronda elimina meteoritos, portal e impactos", arena.ultimate_fields.is_empty() and arena.projectiles.is_empty() and arena.meteor_impacts.is_empty())
	arena.queue_free()
	await get_tree().process_frame
	return fails

func _reflect_guard_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "titan", 5190)
	arena.set_physics_process(false)
	var x: Fighter = arena.f1
	var y: Fighter = arena.f2
	x.pos = Vector2(350, Game.GROUND_Y)
	y.pos = Vector2(650, Game.GROUND_Y)
	x.facing = 1
	y.facing = -1
	y.data = y.data.duplicate(true)
	y.data.slots.escudo = CharDB._norm_guard({"reflect_energy":true,"meter":145,"mitigation":0.85},"escudo",[])
	y.guard_meter = 145.0
	y.state = Fighter.S.GUARD
	y.guard_frames = 20
	var energy := CharDB._norm_attack({"kind":"projectile","id":"bolt","damage":[{"type":"energy","amount":80}],"projectile":{"w":40,"h":40,"speed":16,"lifetime":60}}, "ataque_2", [])
	var physical := CharDB._norm_attack({"kind":"projectile","id":"bullet","damage":[{"type":"pierce","amount":80}],"projectile":{"w":20,"h":20,"speed":16,"lifetime":60}}, "ataque_2", [])
	var p := {"owner":x,"atk":energy,"pos":y.hurtbox().get_center()-Vector2(16,0),"vel":Vector2(16,0),"dir":1,"w":40.0,"h":40.0,"life":60,"max_life":60,"pierce":false,"hit":false,"ents":{},"color":Color.CYAN,"anim":null,"anim_t":0}
	var y_hp := y.health
	var x_hp := x.health
	arena.projectiles.append(p)
	arena._tick_projectiles()
	fails += _ok("guardia reflectante: cambia dueño y dirección sin daño a quien bloquea", arena.projectiles.size() == 1 and p.owner == y and p.vel.x < 0 and p.atk._reflected and p.atk.damage[0].amount==80 and y.health == y_hp and y.guard_meter < 145.0)
	for i in range(30):
		arena._tick_projectiles()
	fails += _ok("guardia reflectante: proyectil devuelto daña al atacante", x.health < x_hp and arena.projectiles.is_empty())
	y.state = Fighter.S.GUARD
	y.guard_meter = 145.0
	fails += _ok("guardia reflectante: no refleja munición física ni rebotes previos", not arena._can_reflect(y, physical, 1) and not arena._can_reflect(y, p.atk, 1))
	var unstoppable := energy.duplicate(true)
	unstoppable.ignore_guard = true
	fails += _ok("guardia reflectante: no rompe ataques inbloqueables ni meteoritos", not arena._can_reflect(y, unstoppable, 1) and not arena._reflect_projectile({"meteor":true,"atk":energy}, y))
	x.state = Fighter.S.IDLE
	y.state = Fighter.S.GUARD
	y.guard_meter = 145.0
	var from := x.hurtbox().get_center()
	var end := from + Vector2(1500,0)
	var intersection: Vector2 = arena.beam_guard_intersection(x,y,energy,from,end)
	var before := x.health
	fails += _ok("guardia reflectante: intersección de rayo real", intersection.is_finite() and intersection.x < y.pos.x)
	if intersection.is_finite():
		arena.reflect_beam(x,y,energy,from,intersection)
	fails += _ok("guardia reflectante: rayo devuelto con trayectoria y daño", arena.reflected_beams.size()==1 and x.health<before and y.health==y_hp)
	# Configuración débil: el proyectil conserva su fuente original y
	# únicamente la copia que vuelve lleva una cuarta parte del daño.
	x.state = Fighter.S.IDLE
	x.combo_taken = 0
	x.invuln = 0
	x.data = x.data.duplicate(true)
	x.data.resist = {}
	x.data.immune = []
	y.state = Fighter.S.GUARD
	y.guard_meter = 145.0
	y.data.slots.escudo = CharDB._norm_guard({"reflect_energy":true,"reflect_damage_mult":0.25,"meter":145},"escudo",[])
	var mixed := energy.duplicate(true)
	mixed.damage = [{"type":"energy","amount":80},{"type":"magic","amount":40}]
	var reflected: Dictionary = arena._reflected_attack(mixed,y)
	fails += _ok("reflejo 25%: escala cada componente sin modificar la fuente", reflected.damage[0].amount==20 and reflected.damage[1].amount==10 and mixed.damage[0].amount==80 and mixed.damage[1].amount==40)
	var q := {"owner":x,"atk":energy,"pos":y.hurtbox().get_center()-Vector2(16,0),"vel":Vector2(16,0),"dir":1,"w":40.0,"h":40.0,"life":60,"max_life":60,"pierce":false,"hit":false,"ents":{},"color":Color.CYAN,"anim":null,"anim_t":0}
	arena.projectiles.append(q)
	arena._tick_projectiles()
	fails += _ok("reflejo 25%: proyectil real vuelve a 20 de daño", q.owner==y and q.atk.damage[0].amount==20 and energy.damage[0].amount==80)
	for i in range(30): arena._tick_projectiles()
	x.state = Fighter.S.IDLE
	x.combo_taken = 0
	x.invuln = 0
	y.state = Fighter.S.GUARD
	y.guard_meter = 145.0
	var hp_beam := x.health
	arena.reflect_beam(x,y,energy,from,intersection)
	fails += _ok("reflejo 25%: rayo real retorna una cuarta parte", is_equal_approx(hp_beam-x.health,20.0))
	x.state = Fighter.S.IDLE
	x.combo_taken = 0
	x.invuln = 0
	y.state = Fighter.S.GUARD
	y.guard_meter = 145.0
	y.data.slots.escudo.reflect_delay_ticks = 6
	var held := {"owner":x,"atk":energy,"pos":y.hurtbox().get_center()-Vector2(16,0),"vel":Vector2(16,0),"dir":1,"w":40.0,"h":40.0,"life":60,"max_life":60,"pierce":false,"hit":false,"ents":{},"color":Color.CYAN,"anim":null,"anim_t":0}
	arena.projectiles.append(held)
	arena._tick_projectiles()
	var hold_pos: Vector2 = held.pos
	var hold_health := x.health
	fails += _ok("reflejo demorado: retención de seis ticks sin daño", held.owner==y and held.reflect_hold==6 and held.atk.damage[0].amount==20)
	var stationary := true
	for i in range(5):
		arena.tick_count += 1
		arena._tick_projectiles()
		stationary = stationary and held.pos==hold_pos and x.health==hold_health
	fails += _ok("reflejo demorado: proyectil inmóvil durante los primeros cinco ticks", stationary and held.reflect_hold==1)
	arena.tick_count += 1
	arena._tick_projectiles()
	fails += _ok("reflejo demorado: proyectil regresa exactamente al sexto tick", held.reflect_hold==0 and held.pos!=hold_pos)
	arena.projectiles.clear()
	x.state = Fighter.S.IDLE
	x.combo_taken = 0
	x.invuln = 0
	y.state = Fighter.S.GUARD
	y.guard_meter = 145.0
	var beam_hp := x.health
	arena.reflect_beam(x,y,energy,from,intersection)
	var still: bool = x.health == beam_hp and arena.pending_reflected_beams.size()==1
	for i in range(5):
		arena.tick_count += 1
		arena._tick_projectiles()
		still = still and x.health == beam_hp
	fails += _ok("reflejo demorado: rayo espera los primeros cinco ticks", still and arena.pending_reflected_beams.size()==1)
	arena.tick_count += 1
	arena._tick_projectiles()
	fails += _ok("reflejo demorado: rayo retorna 25% exactamente al sexto tick", is_equal_approx(beam_hp-x.health,20.0) and arena.pending_reflected_beams.is_empty())
	# Desvío configurado: con una separación grande el rayo rebota fuera
	# de las cajas del atacante y no le inflige daño invisible.
	x.pos = Vector2(230,Game.GROUND_Y)
	y.pos = Vector2(1030,Game.GROUND_Y)
	x.state = Fighter.S.IDLE
	x.combo_taken = 0
	x.invuln = 0
	y.state = Fighter.S.GUARD
	y.guard_meter = 145.0
	y.data.slots.escudo.reflect_angle_degrees = 24.0
	y.data.slots.escudo.reflect_delay_ticks = 6
	var origin: Vector2 = y.hurtbox().get_center()
	var source: Vector2 = x.hurtbox().get_center()
	var angled_p := {"owner":x,"atk":energy,"pos":origin,"vel":Vector2(16,0),"dir":1,"w":40.0,"h":40.0,"life":60,"max_life":60,"pierce":false,"hit":false,"ents":{},"color":Color.CYAN,"anim":null,"anim_t":0}
	var reflected_ok: bool = arena._reflect_projectile(angled_p,y)
	var offset := absf(rad_to_deg((source-origin).angle_to(angled_p.vel)))
	fails += _ok("reflejo angular: proyectil desviado entre 12 y 24 grados sin autoapuntar", reflected_ok and offset>=11.99 and offset<=24.01 and angled_p.reflect_hold==6 and not angled_p.homing)
	var angular_hp := x.health
	arena.reflect_beam(x,y,energy,source,origin)
	var bounce: Dictionary = arena.pending_reflected_beams[0]
	var beam_offset := absf(rad_to_deg((source-origin).angle_to(bounce.start-origin)))
	for i in range(6):
		arena.tick_count += 1
		arena._tick_projectiles()
	fails += _ok("reflejo angular: rayo visible en otra dirección y puede fallar", beam_offset>=11.99 and beam_offset<=24.01 and x.health==angular_hp and arena.reflected_beams.back().finish==bounce.start)
	arena.reflect_beam(x,y,energy,source,origin)
	y.guard_meter = 1.0
	fails += _ok("guardia reflectante: exige medidor suficiente", not arena._can_reflect(y,energy,1))
	arena._start_round()
	fails += _ok("guardia reflectante: sin rastros tras cambiar ronda",arena.reflected_beams.is_empty() and arena.pending_reflected_beams.is_empty())
	arena.queue_free()
	await get_tree().process_frame
	return fails


func _variant_audio_tests() -> int:
	var fails := 0
	var imported := _import_variant("t_variant_audio", func(files):
		_edit_cj(files, func(cj):
			for key in CharDB.ATTACK_VARIANT_KEYS:
				cj.sounds[key] = "audio/hit.wav"
		)
	)
	fails += _ok("audio de variantes: importación de todas las claves sin aviso", imported.ok and not _has_warning(imported, "evento desconocido") and imported.character.sounds.has("ulti_7"))
	var arena = _mk_fight("t_variant_audio", "filo", 409)
	arena.set_physics_process(false)
	var f: Fighter = arena.f1
	var original_volume := Game.sfx_volume
	Game.sfx_volume = 0.8
	var normal := _intro_wav(2.0, false)
	var special := _intro_wav(3.0, false)
	var phase_clip := _intro_wav(4.0, false)
	var variants: Array = []
	for i in range(1, 8):
		var raw := {"id":"gem_%d" % i,"kind":"melee","damage":[{"type":"energy","amount":30}],"visual_key":"ulti_%d" % i}
		var errs: Array = []
		variants.append(CharDB._norm_attack(raw, "ulti", errs))
	var attack := variants[0].duplicate(true) as Dictionary
	attack.cycle = variants
	attack.cycle_mode = "random"
	attack.cycle_weights = [99,99,99,99,99,99,6]
	attack._cycle_index = 0
	f.base_data = f.base_data.duplicate(true)
	f.base_data.slots.ulti = attack
	f.reset_round(Vector2(450, Game.GROUND_Y), 1)
	f.sounds = {"ulti":[normal], "ulti_1":[special], "phase_test/ulti_1":[phase_clip]}
	var distinct := true
	for i in range(7):
		var key := "ulti_%d" % (i+1)
		var clip := _intro_wav(5.0+i, false)
		f.sounds[key] = [clip]
		f._set_cycle_variant("ulti", attack, i)
		f.energy = 100
		f.state = Fighter.S.IDLE
		var before := AudioManager.played
		f.start_attack("ulti")
		var actual: Dictionary = arena._event_sounds(f, "ulti", str(f.attack.visual_key))
		distinct = distinct and f.attack.visual_key == key and actual.ulti[0] == clip and AudioManager.played == before + 1
	fails += _ok("audio de variantes: cada lanzamiento aleatorio usa su propio clip y no el de la próxima gema", distinct)
	f.phase_id = "phase_test"
	fails += _ok("audio de variantes: override específico de fase", arena._event_sounds(f, "ulti", "ulti_1").ulti[0] == phase_clip)
	f.sounds.erase("phase_test/ulti_1")
	fails += _ok("audio de variantes: la base específica se hereda", arena._event_sounds(f, "ulti", "ulti_1").ulti[0] == f.sounds.ulti_1[0])
	f.sounds.erase("ulti_1")
	f.sounds["phase_test/ulti"] = [phase_clip]
	fails += _ok("audio de variantes: sin clip específico usa el general de fase", arena._event_sounds(f, "ulti", "ulti_1").ulti[0] == phase_clip)
	f.sounds.erase("phase_test/ulti")
	fails += _ok("audio de variantes: sin fase usa el general base", arena._event_sounds(f, "ulti", "ulti_1").ulti[0] == normal)
	fails += _ok("audio de variantes: copia aleatoria conserva evento genérico", arena._event_sounds(f, "ulti").ulti[0] == normal)
	arena.queue_free()
	await get_tree().process_frame
	CharDB.remove_user("t_variant_audio")
	Game.sfx_volume = original_volume
	return fails


func _ko_audio_edge_tests() -> int:
	var fails := 0
	var arena = _mk_fight("filo", "arcano", 850)
	arena.set_physics_process(false)
	var x: Fighter = arena.f1
	var y: Fighter = arena.f2
	var clip := _intro_wav(8.0, false)
	AudioManager.stop_all_custom_audio()
	var xvoice := AudioManager._create_custom_voice(clip, 0.0, 1.0, x.get_instance_id(), 0.1, true)
	var yvoice := AudioManager._create_custom_voice(clip, 0.0, 1.0, y.get_instance_id(), 0.1, true)
	# Muerte real por impacto, sin renacer.
	y.health = 1.0
	y.revive_used = true
	var hit := x.data.slots.ataque_1.duplicate(true) as Dictionary
	hit.damage = [{"type":"physical", "amount":1000.0}]
	hit.ignore_guard = true
	fails += _ok("audio KO: golpe letal corta voz sin esperar resultado", arena._apply_hit(x,y,hit,1,false)=="hit" and y.state==Fighter.S.KO and not yvoice.playing and xvoice.playing)
	x.health = 0.0
	x.revive_used = true
	x.ko(-1)
	fails += _ok("audio KO: doble muerte silencia ambos", not xvoice.playing and AudioManager.active_custom_voice_count()==0)
	arena._end_round()
	arena.queue_free()
	await get_tree().process_frame
	var revive_arena = _mk_fight("filo", "arcano", 851)
	revive_arena.set_physics_process(false)
	var r: Fighter = revive_arena.f1
	r.base_data = r.base_data.duplicate(true)
	r.base_data.revive = {"chance":1.0,"fraction":0.5,"grace":30}
	var revive_voice := AudioManager._create_custom_voice(clip, 0.0, 1.0, r.get_instance_id(), 0.1, true)
	r.health = 0.0
	r.ko(1)
	fails += _ok("audio KO: resurrección exitosa no silencia al luchador vivo", r.state!=Fighter.S.KO and r.health>0.0 and revive_voice.playing)
	revive_arena.queue_free()
	await get_tree().process_frame
	return fails


func _absolute_phase_tests() -> int:
	var fails := 0
	var rr := _import_variant("t_absolute_phase", func(files):
		var m: Dictionary = JSON.parse_string(files["manifest.json"].get_string_from_utf8())
		if not m.permissions.has("phase"): m.permissions.append("phase")
		files["manifest.json"] = JSON.stringify(m).to_utf8_buffer()
		_edit_cj(files, func(cj):
			cj.phases = [{"id":"creative","duration":3600,"protection_ticks":3600,"absolute_immunity":true}]
		)
	)
	fails += _ok("inmunidad absoluta: se importa como fase declarativa", rr.ok and rr.character.phases.creative.absolute_immunity and rr.character.phases.creative.protection_ticks==3600)
	var arena = _mk_fight("t_absolute_phase","filo",863)
	arena.set_physics_process(false)
	var d: Fighter = arena.f1
	var r: Fighter = arena.f2
	d.set_phase("creative")
	var hp := d.health
	var hit: Dictionary = r.data.slots.ataque_1.duplicate(true)
	hit.damage = [{"type":"physical","amount":1000.0}]
	hit.ignore_guard = true
	var protected := d.has_absolute_immunity() and d.phase_remaining==3600 and d.phase_protection==3600
	protected = protected and arena._apply_hit(r,d,hit,-1,false)=="immune" and arena.damage_direct(r,d,hit.damage,[],false)==0.0
	arena.dot_damage(d,1000,"poison")
	arena.release_ultimate_special(r,{"ultimate_special":"snap"})
	arena.start_timestop(r,240)
	fails += _ok("inmunidad absoluta: golpes, daño directo, veneno, chasquido y tiempo no dañan", protected and d.health==hp and arena.snap_defeated==0 and d.state!=Fighter.S.KO and arena.freeze_t==0)
	var old_stage: Dictionary = arena.stage
	arena.stage = old_stage.duplicate(true)
	arena.stage["pit_edges"] = true
	arena.stage["fall_y"] = 850.0
	d.pos = Vector2(Game.STAGE_LEFT - 30.0, 900.0)
	d.flying = false
	d._integrate()
	fails += _ok("inmunidad absoluta: caída fuera de arena recoloca sin perder vida", d.health==hp and d.state!=Fighter.S.KO and d.pos.y<850.0)
	arena.stage = old_stage
	for i in range(3599):
		d.tick({})
	fails += _ok("inmunidad absoluta: último tick de Creativo intacto", d.phase_id=="creative" and d.phase_remaining==1 and d.has_absolute_immunity() and arena._apply_hit(r,d,hit,-1,false)=="immune" and d.health==hp)
	d.tick({})
	fails += _ok("inmunidad absoluta: al salir vuelve a recibir daño", d.phase_id=="base" and not d.has_absolute_immunity() and d.phase_protection==0 and arena._apply_hit(r,d,hit,-1,false)=="hit" and d.health<hp)
	arena.queue_free()
	await get_tree().process_frame
	CharDB.remove_user("t_absolute_phase")
	return fails


func _final_round_audio_tests() -> int:
	var fails := 0
	var old_rounds := Game.rounds_to_win
	Game.rounds_to_win = 2
	var arena = _mk_fight("filo","arcano",864)
	arena.set_physics_process(false)
	arena.f1.sounds = {"win":[_intro_wav(1.0)],"ko":[_intro_wav(1.5)]}
	arena.f2.sounds = {"win":[_intro_wav(2.0)],"ko":[_intro_wav(2.5)]}
	var before := AudioManager.played
	arena.f2.health=0.0
	arena.f2.revive_used=true
	arena._end_round()
	fails += _ok("solo final: primera victoria sin frases",arena.wins==[1,0] and arena._result_audio_queue.is_empty() and arena._result_audio_ticks==0 and AudioManager.played==before)
	arena.phase_t=0
	arena._physics_process(0.0)
	arena.phase="fight"
	arena.f1.health=0.0
	arena.f1.revive_used=true
	arena._end_round()
	fails += _ok("solo final: empate de rondas sin frases",arena.wins==[1,1] and arena._result_audio_queue.is_empty() and arena._result_audio_ticks==0 and AudioManager.played==before)
	arena.phase_t=0
	arena._physics_process(0.0)
	arena.phase="fight"
	arena.f1.health=0.0
	arena.f1.revive_used=true
	arena._end_round()
	fails += _ok("solo final: ronda decisiva inicia victoria de J2 y luego derrota de J1", arena.wins==[1,2] and arena._result_audio_ticks==120 and arena._result_audio_queue.size()==1 and is_equal_approx(arena._result_audio_queue[0].get_length(),1.5) and AudioManager.played==before+1)
	arena.phase_t=0
	for i in range(120):arena._physics_process(0.0)
	fails += _ok("solo final: espera toda la victoria e inicia derrota", arena._result_audio_ticks==90 and arena.overlay==null and AudioManager.played==before+2)
	for i in range(90):arena._physics_process(0.0)
	fails += _ok("solo final: menú después de ambas voces",arena.phase=="match_end" and arena.overlay!=null)
	arena.queue_free()
	await get_tree().process_frame
	Game.rounds_to_win=old_rounds
	return fails


func _bulk_delete_test() -> int:
	var fails := 0
	var original_a := "user://bulk_original_a.CHA"
	var original_b := "user://bulk_original_b.CHA"
	_make_cha(original_a,"t_bulk_del_a",func(_files): pass)
	_make_cha(original_b,"t_bulk_del_b",func(_files): pass)
	var a := CharDB.import_cha(original_a)
	var b := CharDB.import_cha(original_b)
	var broken := CharDB.USER_DIR.path_join("t_bulk_bad.cha")
	var handle := FileAccess.open(broken,FileAccess.WRITE)
	if handle != null:
		handle.store_string("not a character")
		handle.close()
	var before := CharDB.user_package_files()
	var builtins := CharDB.ids().filter(func(id):return CharDB.get_character(id).source=="builtin")
	fails += _ok("borrado masivo: encuentra todas las copias internas incluso defectuosas", a.ok and b.ok and before.has("t_bulk_del_a.cha") and before.has("t_bulk_del_b.cha") and before.has("t_bulk_bad.cha"))
	var screen = load("res://scripts/mods_screen.gd").new()
	add_child(screen)
	await get_tree().process_frame
	fails += _ok("borrado masivo: botón visible y disponible", screen.delete_all_btn.visible and not screen.delete_all_btn.disabled and screen.delete_all_btn.text.contains(str(before.size())))
	screen.delete_all_btn.pressed.emit()
	await get_tree().process_frame
	fails += _ok("borrado masivo: abrir confirmación no elimina nada", is_instance_valid(screen.confirm_box) and CharDB.user_package_files()==before)
	var cancel: Button = screen.confirm_box.find_child("CancelDelete",true,false)
	fails += _ok("borrado masivo: cancelar está enfocado por defecto", cancel != null and cancel.has_focus())
	if cancel != null:cancel.pressed.emit()
	await get_tree().process_frame
	fails += _ok("borrado masivo: cancelar conserva las copias", screen.confirm_box==null and CharDB.user_package_files()==before)
	# Prueba solo sobre nuestras tres copias, sin tocar otros paquetes del
	# perfil en que se ejecute la suite. El botón envía la lista completa.
	var result := CharDB.remove_user_packages(PackedStringArray(["t_bulk_del_a.cha","t_bulk_del_b.cha","t_bulk_bad.cha","../bulk_original_a.CHA"]))
	var after := CharDB.user_package_files()
	var all_others := true
	for f in before:
		if f not in ["t_bulk_del_a.cha","t_bulk_del_b.cha","t_bulk_bad.cha"]:
			all_others = all_others and after.has(f)
	fails += _ok("borrado masivo: quita las copias confirmadas y rechaza rutas externas",result.removed==3 and result.failed.size()==1 and CharDB.get_character("t_bulk_del_a")==null and CharDB.get_character("t_bulk_del_b")==null and not after.has("t_bulk_bad.cha") and all_others)
	fails += _ok("borrado masivo: originales e integrados intactos", FileAccess.file_exists(original_a) and FileAccess.file_exists(original_b) and builtins.all(func(id):return CharDB.get_character(id)!=null and CharDB.get_character(id).source=="builtin"))
	screen._rebuild()
	fails += _ok("borrado masivo: contador y página se actualizan", screen.delete_all_btn.text.contains(str(after.size())) and screen.delete_all_btn.disabled==after.is_empty())
	screen.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(original_a)
	DirAccess.remove_absolute(original_b)
	return fails


func _hover_slam_tests() -> int:
	var fails := 0
	var prior := CharDB._perms
	CharDB._perms = ["movement"]
	var errors: Array = []
	var raw := {"kind":"melee","damage":[{"type":"blunt","amount":120}],"startup":6,"active":7,"recovery":17,"hitbox":{"x":0,"y":-150,"w":110,"h":140},"arc_slam":{"frames":300,"height":300,"distance":300,"speed":20,"hover_end":true,"drop_frames":18}}
	var skill := CharDB._norm_attack(raw,"ataque_3",errors)
	fails += _ok("agarre de vuelo: admite 300 ticks solo en modo hover_end",errors.is_empty() and skill.arc_slam.frames==300 and skill.arc_slam.hover_end)
	var legacy := raw.duplicate(true)
	legacy.arc_slam.erase("hover_end")
	var invalid: Array = []
	CharDB._norm_attack(legacy,"ataque_3",invalid)
	fails += _ok("agarre clásico: preserva límite de 90 ticks",not invalid.is_empty())
	CharDB._perms = prior
	var arena = _mk_fight("filo","arcano",924)
	arena.set_physics_process(false)
	for dir in [-1,1]:
		arena._start_round()
		arena.phase="fight"
		arena.hitstop=0
		var x: Fighter = arena.f1 if dir==1 else arena.f2
		var y: Fighter = x.opp
		x.data=x.data.duplicate(true)
		x.data.flight=true
		x.data.slots.ataque_3=skill
		x.pos=Vector2(640-50*dir,Game.GROUND_Y)
		y.pos=Vector2(640+35*dir,Game.GROUND_Y)
		x.facing=dir
		y.facing=-dir
		x.start_attack("ataque_3")
		for i in range(20):
			arena.hitstop=0
			arena._fight_tick({},{})
			if x.carrying_arc():break
		var hp:=y.health
		var hold:=x.carrying_arc() and x._carry==1
		for i in range(300):
			arena.hitstop=0
			arena._fight_tick({},{})
			hold=hold and y.health==hp and x.carrying_arc()
		fails += _ok("agarre de vuelo: sostiene cinco segundos sin daño "+str(dir),hold and x._carry==301 and x.pos.y<Game.GROUND_Y-100)
		var release:=x.pos
		for i in range(18):
			arena.hitstop=0
			arena._fight_tick({},{})
		fails += _ok("agarre de vuelo: daño al caer y atacante queda en aire "+str(dir),not x.carrying_arc() and y.health<hp and x.flying and x.pos.distance_to(release)<0.2)
		for i in range(10):
			arena.hitstop=0
			arena._fight_tick({},{})
		fails += _ok("agarre de vuelo: suspensión permanece tras recuperación "+str(dir),x.flying and x.pos.distance_to(release)<0.2)
	arena.queue_free()
	await get_tree().process_frame
	return fails

# ================================================================ mapas con suelo roto y mar
func _test_hazard_maps() -> int:
	var fails := 0
	var previous := [Game.stage_id, Game.mode, Game.random_events]
	Game.mode = "versus"
	Game.random_events = false
	for id in ["falla_sismica", "isla_oceano"]:
		Game.stage_id = id
		var fight = load("res://scripts/fight_screen.gd").new()
		add_child(fight)
		await get_tree().process_frame
		fight.phase = "fight"
		var events: StageEvents = fight.stage_events
		events.reset(fight, 11)
		var f: Fighter = fight.f1
		f.round_protection = 0
		fight.f2.round_protection = 0
		if id == "falla_sismica":
			events.open_crack(fight, 640.0)
			f.pos = Vector2(640, 590)
			for i in range(StageEvents.CRACK_WARNING + StageEvents.CRACK_OPEN + 5):
				events.tick(fight)
			fails += _ok("falla: el suelo se abre en dos", fight.stage.ground_segments.size() == 2 and not fight.is_on_ground_segment(f))
			for i in range(120):
				f.tick({})
			fails += _ok("falla: caer en la grieta es KO", f.state == Fighter.S.KO)
			for i in range(600):
				events.tick(fight)
				if events.crack.is_empty():
					break
			fails += _ok("falla: el suelo se vuelve a cerrar", events.crack.is_empty() and fight.stage.ground_segments.size() == 1)
			fails += _ok("falla: el mapa guardado no se modifica", StageDB.get_stage(id).ground_segments.size() == 1 and not StageDB.get_stage(id).has("base_ground"))
		else:
			events.start_wave(fight, "tsunami")
			events.sea.dir = 1.0
			f.pos = Vector2(640, 560)
			fight.f2.pos = Vector2(890, 420)
			var health: float = fight.f2.health
			var from := f.pos.x
			for i in range(500):
				events.tick(fight)
			fails += _ok("isla: el tsunami arrastra a quien está abajo", f.pos.x > from + 100.0 and f.health < f.max_health)
			fails += _ok("isla: en la pasarela te salvas y la ola termina", fight.f2.health == health and events.sea.is_empty())
			f.pos = Vector2(150, 600)
			f.vel = Vector2.ZERO
			f.state = Fighter.S.AIR
			for i in range(120):
				f.tick({})
			fails += _ok("isla: caer al agua es KO", f.state == Fighter.S.KO)
		fight.queue_free()
		await get_tree().process_frame
	Game.stage_id = previous[0]
	Game.mode = previous[1]
	Game.random_events = previous[2]
	return fails


func _test_victory() -> int:
	var fails := 0
	var previous := [Game.stage_id, Game.mode, Game.rounds_to_win]
	Game.stage_id = "dojo"
	Game.mode = "versus"
	Game.victory_cinematic = true
	var fight = load("res://scripts/fight_screen.gd").new()
	add_child(fight)
	await get_tree().process_frame
	fight.wins = [2, 1]
	fight._start_victory()
	var floor_y: float = fight.f1.pos.y
	for i in range(100):
		fight._tick_victory()
	fight._update_presentation_transform()
	fails += _ok("victoria: cámara al ganador y menú en espera", fight.phase == "victory" and fight.overlay == null and fight.transform.get_scale().x > 1.5 and not fight.hud.visible)
	fight._pause_or_return()
	fight._tick_victory()
	fails += _ok("victoria: se salta y aparece el resultado", fight.phase == "match_end" and fight.overlay != null and fight.victory == null and fight.hud.visible and fight.transform == Transform2D.IDENTITY and fight.f1.pos.y == floor_y)
	fight.queue_free()
	await get_tree().process_frame
	Game.victory_cinematic = false
	Game.stage_id = previous[0]
	Game.mode = previous[1]
	Game.rounds_to_win = previous[2]
	return fails
