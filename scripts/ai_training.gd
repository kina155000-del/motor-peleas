extends Node
## Memoria compartida de aprendizaje por resultados observados.
## Combina memoria heurística por enfrentamiento y una red neuronal ligera persistente.
const FORMAT_VERSION := 2
const SAVE_PATH := "user://ai_training.json"
const MAX_OBSERVATIONS := 200000
const MAX_NEURAL_SAMPLES := 2000000
const MAX_REPLAY_SAMPLES := 12000
const MAX_NEURAL_EXPERTS := 7
const MAX_WEIGHT := 18.0
var weights: Dictionary = {}
var observations := 0
var matches := 0
var wins_by_character: Dictionary = {}
var last_error := ""
var tournament: Dictionary = {"active": false, "champion_id": "", "opponent_id": "", "rounds": 0, "streak": 0}
const NN_INPUTS := 16
const NN_HIDDEN := 12
const NN_LEARNING_RATE := 0.012
var neural_model: Dictionary = {}
var neural_samples := 0
var neural_experts: Array = []
var replay_samples: Array = []
var _learning_dirty := false

# record_round ya guarda el modelo. Cubrir también salidas antes del fin de ronda
# y el paso de la aplicación a segundo plano en el móvil.
func flush_learning() -> void:
	if _learning_dirty and not save_local():
		push_warning(last_error)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush_learning()


func _ready() -> void:
	_ensure_neural_model()
	load_local()
	_import_bundled_memories_once()


## Incorpora las memorias distribuidas con el juego una sola vez por instalación.
## La memoria local del jugador siempre se conserva y recibe una fusión, nunca un reemplazo.
func _import_bundled_memories_once() -> void:
	const seed_paths := [
		"res://memorias ia/Ia1.json",
		"res://memorias ia/Ia2.json",
		"res://memorias ia/Ia3.json",
		"res://memorias ia/fight_clash_ai_training.json"
	]
	const marker_path := "user://ai_training_seed_imports.json"
	var imported: Dictionary = {}
	if FileAccess.file_exists(marker_path):
		var marker_file := FileAccess.open(marker_path, FileAccess.READ)
		if marker_file != null:
			var marker_data: Variant = JSON.parse_string(marker_file.get_as_text())
			marker_file.close()
			if marker_data is Dictionary:
				imported = marker_data
	for seed_path in seed_paths:
		if bool(imported.get(seed_path, false)):
			continue
		if not FileAccess.file_exists(seed_path):
			continue
		if not import_file(seed_path, true):
			push_warning("No se pudo incorporar la memoria inicial %s: %s" % [seed_path, last_error])
			continue
		imported[seed_path] = true
		var marker_file := FileAccess.open(marker_path, FileAccess.WRITE)
		if marker_file == null:
			push_warning("No se pudo registrar la importación de memorias iniciales.")
			return
		marker_file.store_string(JSON.stringify(imported, "\t"))
		marker_file.close()

func _ensure_neural_model() -> void:
	if not neural_model.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x4E455552
	var w1: Array = []
	var b1: Array = []
	var w2: Array = []
	for h in range(NN_HIDDEN):
		var row: Array = []
		for i in range(NN_INPUTS):
			row.append(rng.randf_range(-0.18, 0.18))
		w1.append(row)
		b1.append(0.0)
		w2.append(rng.randf_range(-0.12, 0.12))
	neural_model = {"w1": w1, "b1": b1, "w2": w2, "b2": 0.0}

func _neural_features(attacker: Fighter, defender: Fighter, slot: String) -> Array:
	var dx := defender.pos.x - attacker.pos.x
	var dy := defender.pos.y - attacker.pos.y
	var dist := Vector2(dx, dy).length()
	var slots := ["ataque_1", "ataque_2", "ataque_3", "ulti"]
	var features: Array = [
		clampf(dist / 1000.0, 0.0, 1.5),
		clampf(dy / 720.0, -1.0, 1.0),
		clampf((defender.vel.x - attacker.vel.x) / 24.0, -1.0, 1.0),
		clampf((defender.vel.y - attacker.vel.y) / 24.0, -1.0, 1.0),
		clampf(attacker.health / maxf(1.0, attacker.max_health), 0.0, 1.0),
		clampf(defender.health / maxf(1.0, defender.max_health), 0.0, 1.0),
		clampf(attacker.energy / maxf(1.0, attacker.energy_max), 0.0, 1.0),
		clampf(attacker.guard_meter / 100.0, 0.0, 1.0),
		1.0 if attacker.grounded() else 0.0,
		1.0 if defender.grounded() else 0.0,
		1.0 if attacker.state == Fighter.S.ATTACK else 0.0,
		1.0 if defender.state == Fighter.S.ATTACK else 0.0,
	]
	for candidate in slots:
		features.append(1.0 if slot == candidate else 0.0)
	return features

func _score_neural_model(model: Dictionary, x: Array) -> float:
	var hidden: Array = []
	for h in range(NN_HIDDEN):
		var z := float(model.b1[h])
		for i in range(NN_INPUTS):
			z += float(model.w1[h][i]) * float(x[i])
		hidden.append(tanh(z))
	var output := float(model.b2)
	for h in range(NN_HIDDEN):
		output += float(model.w2[h]) * float(hidden[h])
	return clampf(tanh(output), -1.0, 1.0)


func neural_score(attacker: Fighter, defender: Fighter, slot: String) -> float:
	if attacker == null or defender == null:
		return 0.0
	_ensure_neural_model()
	var x := _neural_features(attacker, defender, slot)
	# Cada red experta conserva su especialización; el promedio evita descartar
	# el conocimiento de una CPU al fusionar memorias independientes.
	var total := _score_neural_model(neural_model, x)
	var model_count := 1
	for expert in neural_experts:
		if expert is Dictionary and expert.get("model", {}) is Dictionary:
			total += _score_neural_model(expert.model, x)
			model_count += 1
	return clampf(total / float(model_count), -1.0, 1.0)

func _train_neural(attacker: Fighter, defender: Fighter, slot: String, target: float) -> void:
	if attacker == null or defender == null:
		return
	_train_neural_features(_neural_features(attacker, defender, slot), target, true, true)


## Entrena desde una observación serializable; permite fusionar experiencias de otras CPU.
func _train_neural_features(x: Array, target: float, count_sample: bool = true, remember: bool = false) -> void:
	if x.size() != NN_INPUTS:
		return
	_ensure_neural_model()
	_train_one_neural_model(neural_model, x, target)
	for expert in neural_experts:
		if expert is Dictionary and expert.get("model", {}) is Dictionary:
			_train_one_neural_model(expert.model, x, target)
			if count_sample:
				expert.samples = mini(MAX_NEURAL_SAMPLES, int(expert.get("samples", 0)) + 1)
	if count_sample:
		neural_samples += 1
	if remember:
		replay_samples.append({"x": x.duplicate(), "y": clampf(target, -1.0, 1.0)})
		if replay_samples.size() > MAX_REPLAY_SAMPLES:
			replay_samples.pop_front()


func _train_one_neural_model(model: Dictionary, x: Array, target: float) -> void:
	if x.size() != NN_INPUTS:
		return
	var hidden: Array = []
	for h in range(NN_HIDDEN):
		var z := float(model.b1[h])
		for i in range(NN_INPUTS):
			z += float(model.w1[h][i]) * float(x[i])
		hidden.append(tanh(z))
	var raw := float(model.b2)
	for h in range(NN_HIDDEN):
		raw += float(model.w2[h]) * float(hidden[h])
	var prediction := tanh(raw)
	var delta := clampf(target - prediction, -1.5, 1.5) * (1.0 - prediction * prediction)
	var old_w2: Array = model.w2.duplicate()
	for h in range(NN_HIDDEN):
		var grad_hidden := delta * float(old_w2[h]) * (1.0 - float(hidden[h]) * float(hidden[h]))
		model.w2[h] = clampf(float(model.w2[h]) + NN_LEARNING_RATE * delta * float(hidden[h]), -2.5, 2.5)
		model.b1[h] = clampf(float(model.b1[h]) + NN_LEARNING_RATE * grad_hidden, -2.5, 2.5)
		for i in range(NN_INPUTS):
			model.w1[h][i] = clampf(float(model.w1[h][i]) + NN_LEARNING_RATE * grad_hidden * float(x[i]), -2.5, 2.5)
	model.b2 = clampf(float(model.b2) + NN_LEARNING_RATE * delta, -2.5, 2.5)


func _key(character_id: String, opponent_id: String, slot: String) -> String:
	return "%s|%s|%s" % [character_id, opponent_id, slot]


## Inicia una escalera nueva con dos personajes distintos elegidos al azar.
func start_tournament(character_ids: Array) -> Dictionary:
	var available: Array = []
	for raw_id in character_ids:
		var character_id := str(raw_id)
		if character_id != "" and not available.has(character_id):
			available.append(character_id)
	if available.size() < 2:
		last_error = "El torneo necesita al menos dos personajes válidos."
		return {}
	available.shuffle()
	tournament = {
		"active": true,
		"champion_id": str(available[0]),
		"opponent_id": str(available[1]),
		"last_opponent_id": "",
		"rounds": 0,
		"streak": 0
	}
	last_error = ""
	if not save_local():
		return {}
	return {"p1_id": tournament.champion_id, "p2_id": tournament.opponent_id}


## Registra la ronda y prepara al azar el siguiente rival del campeón.
## En un empate, el campeón vigente conserva su puesto.
func record_tournament_round(f1: Fighter, f2: Fighter, winner: int, character_ids: Array) -> Dictionary:
	if not bool(tournament.get("active", false)) or f1 == null or f2 == null:
		return {}
	var id1 := str(f1.base_data.get("id", ""))
	var id2 := str(f2.base_data.get("id", ""))
	var previous_champion := str(tournament.get("champion_id", id1))
	var winner_id := previous_champion
	if winner == 1:
		winner_id = id1
	elif winner == 2:
		winner_id = id2
	var just_faced := id2 if winner_id == id1 else id1
	if winner_id == previous_champion:
		tournament.streak = int(tournament.get("streak", 0)) + 1
	else:
		tournament.streak = 1
	tournament.champion_id = winner_id
	tournament.last_opponent_id = just_faced
	tournament.rounds = int(tournament.get("rounds", 0)) + 1
	var candidates: Array = []
	for raw_id in character_ids:
		var candidate := str(raw_id)
		if candidate != "" and candidate != winner_id and not candidates.has(candidate):
			candidates.append(candidate)
	if candidates.is_empty():
		tournament.active = false
		tournament.opponent_id = ""
		save_local()
		return {}
	if candidates.size() > 1:
		candidates.erase(just_faced)
	var next_opponent := str(candidates[randi_range(0, candidates.size() - 1)])
	tournament.opponent_id = next_opponent
	last_error = ""
	save_local()
	return {"p1_id": winner_id, "p2_id": next_opponent}


func stop_tournament() -> void:
	tournament.active = false
	save_local()

func action_bias(character_id: String, opponent_id: String, slot: String) -> float:
	# Combina el emparejamiento exacto, patrones contra ese rival y memoria general.
	var exact := float(weights.get(_key(character_id, opponent_id, slot), 0.0))
	var vs_opponent := float(weights.get(_key("*", opponent_id, slot), 0.0))
	var general := float(weights.get(_key("*", "*", slot), 0.0))
	return clampf(exact * 0.60 + vs_opponent * 0.25 + general * 0.15, -MAX_WEIGHT, MAX_WEIGHT)


func neural_influence() -> float:
	# La red empieza con influencia pequeña y gana autoridad con datos reales.
	return clampf(float(neural_samples) / 160.0, 0.0, 1.0)

func defense_bias(character_id: String, opponent_id: String) -> float:
	var exact := float(weights.get(_key(character_id, opponent_id, "defense"), 0.0))
	var vs_opponent := float(weights.get(_key("*", opponent_id, "defense"), 0.0))
	var general := float(weights.get(_key("*", "*", "defense"), 0.0))
	return clampf((exact * 0.60 + vs_opponent * 0.25 + general * 0.15) / MAX_WEIGHT, -1.0, 1.0)


func observe_defense(defender: Fighter, attacker: Fighter, result: String) -> void:
	if defender == null or attacker == null:
		return
	var reward := 0.0
	match result:
		"parry": reward = 3.0
		"block": reward = 1.0
		_: return
	var defender_id := str(defender.base_data.get("id", ""))
	var attacker_id := str(attacker.base_data.get("id", ""))
	for entry in [
		[_key(defender_id, attacker_id, "defense"), reward],
		[_key("*", attacker_id, "defense"), reward * 0.30],
		[_key("*", "*", "defense"), reward * 0.12]
	]:
		var key: String = entry[0]
		weights[key] = clampf(float(weights.get(key, 0.0)) * 0.985 + float(entry[1]), -MAX_WEIGHT, MAX_WEIGHT)
	observations = mini(MAX_OBSERVATIONS, observations + 1)
	_learning_dirty = true

func observe_attack(attacker: Fighter, defender: Fighter, slot: String, damage: float, result: String) -> void:
	if attacker == null or defender == null or slot == "":
		return
	var reward := 0.0
	var neural_target := 0.0
	match result:
		"hit":
			reward = clampf(maxf(damage, 0.0) * 0.12, 0.5, 8.0)
			neural_target = clampf(0.25 + maxf(damage, 0.0) / 55.0, 0.25, 1.0)
		"block":
			reward = -1.2
			neural_target = -0.35
		"parry":
			reward = -2.0
			neural_target = -0.75
		"immune":
			reward = -1.5
			neural_target = -0.60
		"miss":
			reward = -0.9
			neural_target = -0.25
		_: return
	var trained := neural_samples < MAX_NEURAL_SAMPLES
	if trained:
		_train_neural(attacker, defender, slot, neural_target)
	if observations < MAX_OBSERVATIONS:
		var attacker_id := str(attacker.base_data.get("id", ""))
		var defender_id := str(defender.base_data.get("id", ""))
		var exact := _key(attacker_id, defender_id, slot)
		var vs_opponent := _key("*", defender_id, slot)
		var general := _key("*", "*", slot)
		weights[exact] = clampf(float(weights.get(exact, 0.0)) * 0.985 + reward, -MAX_WEIGHT, MAX_WEIGHT)
		weights[vs_opponent] = clampf(float(weights.get(vs_opponent, 0.0)) * 0.992 + reward * 0.30, -MAX_WEIGHT, MAX_WEIGHT)
		weights[general] = clampf(float(weights.get(general, 0.0)) * 0.995 + reward * 0.18, -MAX_WEIGHT, MAX_WEIGHT)
		observations += 1
		_learning_dirty = true
	if trained:
		_learning_dirty = true

func record_round(f1: Fighter, f2: Fighter, winner: int) -> void:
	if f1 == null or f2 == null:
		return
	matches += 1
	var id1 := str(f1.base_data.get("id", "unknown"))
	var id2 := str(f2.base_data.get("id", "unknown"))
	var key1 := "%s|%s" % [id1, id2]
	var key2 := "%s|%s" % [id2, id1]
	var a: Dictionary = wins_by_character.get(key1, {"wins": 0, "losses": 0, "draws": 0}).duplicate(true)
	var b: Dictionary = wins_by_character.get(key2, {"wins": 0, "losses": 0, "draws": 0}).duplicate(true)
	if winner == 1:
		a.wins = int(a.get("wins", 0)) + 1
		b.losses = int(b.get("losses", 0)) + 1
	elif winner == 2:
		a.losses = int(a.get("losses", 0)) + 1
		b.wins = int(b.get("wins", 0)) + 1
	else:
		a.draws = int(a.get("draws", 0)) + 1
		b.draws = int(b.get("draws", 0)) + 1
	wins_by_character[key1] = a
	wins_by_character[key2] = b
	save_local()

func _payload() -> Dictionary:
	return {"format": "FIGHT_CLASH_AI", "version": FORMAT_VERSION, "observations": observations, "matches": matches, "weights": weights, "wins_by_character": wins_by_character, "tournament": tournament, "neural_model": neural_model, "neural_samples": neural_samples, "neural_experts": neural_experts, "replay_samples": replay_samples}

func export_file(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		last_error = "No se pudo crear el archivo de entrenamiento."
		return false
	file.store_string(JSON.stringify(_payload(), "\t"))
	file.close()
	last_error = ""
	return true

func _valid_neural_model(model: Variant) -> bool:
	if not model is Dictionary or not model.has("w1") or not model.has("b1") or not model.has("w2") or not model.has("b2"):
		return false
	if not model.w1 is Array or model.w1.size() != NN_HIDDEN or not model.b1 is Array or model.b1.size() != NN_HIDDEN or not model.w2 is Array or model.w2.size() != NN_HIDDEN:
		return false
	for h in range(NN_HIDDEN):
		if not model.w1[h] is Array or model.w1[h].size() != NN_INPUTS:
			return false
		for value in model.w1[h]:
			if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value)) > 2.5:
				return false
	for value in model.b1 + model.w2:
		if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value)) > 2.5:
			return false
	if not (model.b2 is int or model.b2 is float) or not is_finite(float(model.b2)) or absf(float(model.b2)) > 2.5:
		return false
	return true


func _validated_payload(parsed: Variant) -> bool:
	if not parsed is Dictionary or parsed.get("format", "") != "FIGHT_CLASH_AI" or int(parsed.get("version", 0)) < 1 or int(parsed.get("version", 0)) > FORMAT_VERSION:
		print("AI payload validation rejected at check 1")
		return false
	if not (parsed.get("weights", {}) is Dictionary) or not (parsed.get("wins_by_character", {}) is Dictionary):
		print("AI payload validation rejected at check 2")
		return false
	if parsed.has("tournament") and not (parsed.tournament is Dictionary):
		print("AI payload validation rejected at check 3")
		return false
	if parsed.has("neural_model") and not _valid_neural_model(parsed.neural_model):
		print("AI payload validation rejected at check 4")
		return false
	var experts: Variant = parsed.get("neural_experts", [])
	if not experts is Array or experts.size() > MAX_NEURAL_EXPERTS or (not experts.is_empty() and not parsed.has("neural_model")):
		print("AI payload validation rejected at check 5")
		return false
	for expert in experts:
		if not expert is Dictionary or not expert.has("model") or not _valid_neural_model(expert.model):
			print("AI payload validation rejected at check 6")
		return false
		var expert_samples: Variant = expert.get("samples", 0)
		if not (expert_samples is int) or expert_samples < 0 or expert_samples > MAX_NEURAL_SAMPLES:
			print("AI payload validation rejected at check 7")
		return false
	if int(parsed.get("neural_samples", 0)) < 0 or int(parsed.get("neural_samples", 0)) > MAX_NEURAL_SAMPLES:
		print("AI payload validation rejected at check 8")
		return false
	if parsed.has("replay_samples"):
		var replay: Variant = parsed.replay_samples
		if not replay is Array or replay.size() > MAX_REPLAY_SAMPLES:
			print("AI payload validation rejected at check 9")
		return false
		for sample in replay:
			if not sample is Dictionary or not sample.has("x") or not sample.has("y"):
				print("AI payload validation rejected at check 10")
		return false
			if not sample.x is Array or sample.x.size() != NN_INPUTS:
				print("AI payload validation rejected at check 11")
		return false
			for feature in sample.x:
				if not (feature is int or feature is float) or not is_finite(float(feature)) or absf(float(feature)) > 2.0:
					print("AI payload validation rejected at check 12")
		return false
			if not (sample.y is int or sample.y is float) or not is_finite(float(sample.y)) or absf(float(sample.y)) > 1.0:
				print("AI payload validation rejected at check 13")
		return false
	if int(parsed.get("observations", -1)) < 0 or int(parsed.get("matches", -1)) < 0:
		print("AI payload validation rejected at check 14")
		return false
	for key in parsed.get("weights", {}):
		var value: Variant = parsed.weights[key]
		if not (value is int or value is float) or not is_finite(float(value)):
			print("AI payload validation rejected at check 15")
		return false
	for key in parsed.get("wins_by_character", {}):
		var record: Variant = parsed.wins_by_character[key]
		if not record is Dictionary:
			print("AI payload validation rejected at check 16")
		return false
		for field in ["wins", "losses", "draws"]:
			if int(record.get(field, -1)) < 0:
				print("AI payload validation rejected at check 17")
		return false
	return true

func _merge_neural_ensemble(parsed: Dictionary) -> bool:
	var before := JSON.stringify({"model": neural_model, "experts": neural_experts})
	var candidates: Array = [{"model": neural_model.duplicate(true), "samples": neural_samples}]
	for expert in neural_experts:
		candidates.append({"model": expert.model.duplicate(true), "samples": int(expert.get("samples", 0))})
	var incoming_samples := maxi(0, int(parsed.get("neural_samples", 0)))
	candidates.append({"model": parsed.neural_model.duplicate(true), "samples": incoming_samples})
	for expert in parsed.get("neural_experts", []):
		candidates.append({"model": expert.model.duplicate(true), "samples": int(expert.get("samples", 0))})
	var unique: Array = []
	var signatures: Dictionary = {}
	for candidate in candidates:
		var signature := JSON.stringify(candidate.model)
		if signatures.has(signature):
			var existing_index: int = int(signatures[signature])
			unique[existing_index].samples = maxi(int(unique[existing_index].samples), int(candidate.samples))
		else:
			signatures[signature] = unique.size()
			unique.append(candidate)
	var best_index := 0
	for i in range(1, unique.size()):
		if int(unique[i].samples) > int(unique[best_index].samples):
			best_index = i
	neural_model = unique[best_index].model.duplicate(true)
	neural_experts.clear()
	var selected: Dictionary = {best_index: true}
	for expert_index in range(mini(MAX_NEURAL_EXPERTS, unique.size() - 1)):
		var next_index := -1
		for i in range(unique.size()):
			if selected.has(i):
				continue
			if next_index < 0 or int(unique[i].samples) > int(unique[next_index].samples):
				next_index = i
		if next_index >= 0:
			selected[next_index] = true
			neural_experts.append({"model": unique[next_index].model.duplicate(true), "samples": int(unique[next_index].samples)})
	return before != JSON.stringify({"model": neural_model, "experts": neural_experts})


func import_file(path: String, merge: bool = true) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "No se pudo abrir el archivo."
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not _validated_payload(parsed):
		last_error = "Archivo incompatible, incompleto o dañado."
		return false
	var incoming: Dictionary = parsed.weights
	var incoming_matches: Dictionary = parsed.wins_by_character
	if merge:
		for key in incoming:
			weights[key] = clampf(float(weights.get(key, 0.0)) + float(incoming[key]), -MAX_WEIGHT, MAX_WEIGHT)
		for key in incoming_matches:
			var current: Dictionary = wins_by_character.get(key, {"wins": 0, "losses": 0, "draws": 0}).duplicate(true)
			var other: Dictionary = incoming_matches[key]
			for field in ["wins", "losses", "draws"]:
				current[field] = int(current.get(field, 0)) + int(other.get(field, 0))
			wins_by_character[key] = current
		observations = mini(MAX_OBSERVATIONS, observations + int(parsed.observations))
		matches += int(parsed.matches)
		if parsed.has("neural_model"):
			_ensure_neural_model()
			var incoming_samples := maxi(0, int(parsed.get("neural_samples", 0)))
			_merge_neural_ensemble(parsed)
			var incoming_replay: Array = parsed.get("replay_samples", []).duplicate(true)
			var combined_replay: Array = replay_samples.duplicate(true)
			var known: Dictionary = {}
			for sample in combined_replay:
				known[JSON.stringify(sample)] = true
			for sample in incoming_replay:
				var signature := JSON.stringify(sample)
				if not known.has(signature):
					known[signature] = true
					combined_replay.append(sample.duplicate(true))
			if combined_replay.size() > MAX_REPLAY_SAMPLES:
				combined_replay = combined_replay.slice(combined_replay.size() - MAX_REPLAY_SAMPLES, combined_replay.size())
			replay_samples = combined_replay
			# Los pesos ya representan el entrenamiento histórico. No se vuelve a
			# entrenar todo el buffer en cada importación: evita sesgar las redes y
			# multiplicar el tiempo de arranque al cargar varias memorias grandes.
			neural_samples = mini(MAX_NEURAL_SAMPLES, neural_samples + incoming_samples)

	else:
		weights = incoming.duplicate(true)
		wins_by_character = incoming_matches.duplicate(true)
		observations = mini(MAX_OBSERVATIONS, int(parsed.observations))
		matches = int(parsed.matches)
		tournament = parsed.get("tournament", {"active": false, "champion_id": "", "opponent_id": "", "rounds": 0, "streak": 0}).duplicate(true)
		neural_model = parsed.get("neural_model", {}).duplicate(true)
		neural_samples = int(parsed.get("neural_samples", 0))
		neural_experts = parsed.get("neural_experts", []).duplicate(true)
		replay_samples = parsed.get("replay_samples", []).duplicate(true)
		_ensure_neural_model()
	if not save_local():
		return false
	last_error = ""
	return true

func save_local() -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		last_error = "No se pudo guardar la memoria local de IA."
		return false
	file.store_string(JSON.stringify(_payload()))
	file.close()
	_learning_dirty = false
	last_error = ""
	return true

func load_local() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		last_error = "No se pudo abrir la memoria local de IA."
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not _validated_payload(parsed):
		last_error = "La memoria local de IA está dañada o es incompatible; se conserva sin cargar."
		return
	weights = parsed.weights.duplicate(true)
	wins_by_character = parsed.wins_by_character.duplicate(true)
	observations = mini(MAX_OBSERVATIONS, int(parsed.observations))
	matches = int(parsed.matches)
	tournament = parsed.get("tournament", {"active": false, "champion_id": "", "opponent_id": "", "rounds": 0, "streak": 0}).duplicate(true)
	neural_model = parsed.get("neural_model", {}).duplicate(true)
	neural_samples = int(parsed.get("neural_samples", 0))
	neural_experts = parsed.get("neural_experts", []).duplicate(true)
	replay_samples = parsed.get("replay_samples", []).duplicate(true)
	_ensure_neural_model()
	last_error = ""
