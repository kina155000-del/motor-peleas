extends Node
## Memoria compartida de aprendizaje por resultados observados.
## Es aprendizaje heurístico persistente, no entrenamiento de una red neuronal.
const FORMAT_VERSION := 1
const SAVE_PATH := "user://ai_training.json"
const MAX_OBSERVATIONS := 200000
const MAX_WEIGHT := 18.0
var weights: Dictionary = {}
var observations := 0
var matches := 0
var wins_by_character: Dictionary = {}
var last_error := ""
var tournament: Dictionary = {"active": false, "champion_id": "", "opponent_id": "", "rounds": 0, "streak": 0}

func _ready() -> void:
	load_local()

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
	var exact := float(weights.get(_key(character_id, opponent_id, slot), 0.0))
	var general := float(weights.get(_key("*", "*", slot), 0.0))
	return clampf(exact * 0.7 + general * 0.3, -MAX_WEIGHT, MAX_WEIGHT)

func observe_attack(attacker: Fighter, defender: Fighter, slot: String, damage: float, result: String) -> void:
	if attacker == null or defender == null or slot == "" or observations >= MAX_OBSERVATIONS:
		return
	var reward := 0.0
	match result:
		"hit": reward = clampf(maxf(damage, 0.0) * 0.12, 0.5, 8.0)
		"block": reward = -1.2
		"parry": reward = -2.0
		_: return
	var exact := _key(str(attacker.base_data.get("id", "")), str(defender.base_data.get("id", "")), slot)
	var general := _key("*", "*", slot)
	weights[exact] = clampf(float(weights.get(exact, 0.0)) * 0.985 + reward, -MAX_WEIGHT, MAX_WEIGHT)
	weights[general] = clampf(float(weights.get(general, 0.0)) * 0.995 + reward * 0.18, -MAX_WEIGHT, MAX_WEIGHT)
	observations += 1
	if observations % 8 == 0:
		save_local()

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
	return {"format": "FIGHT_CLASH_AI", "version": FORMAT_VERSION, "observations": observations, "matches": matches, "weights": weights, "wins_by_character": wins_by_character, "tournament": tournament}

func export_file(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		last_error = "No se pudo crear el archivo de entrenamiento."
		return false
	file.store_string(JSON.stringify(_payload(), "\t"))
	file.close()
	last_error = ""
	return true

func _validated_payload(parsed: Variant) -> bool:
	if not parsed is Dictionary or parsed.get("format", "") != "FIGHT_CLASH_AI" or int(parsed.get("version", 0)) != FORMAT_VERSION:
		return false
	if not (parsed.get("weights", {}) is Dictionary) or not (parsed.get("wins_by_character", {}) is Dictionary):
		return false
	if parsed.has("tournament") and not (parsed.tournament is Dictionary):
		return false
	if int(parsed.get("observations", -1)) < 0 or int(parsed.get("matches", -1)) < 0:
		return false
	for key in parsed.get("weights", {}):
		var value: Variant = parsed.weights[key]
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	for key in parsed.get("wins_by_character", {}):
		var record: Variant = parsed.wins_by_character[key]
		if not record is Dictionary:
			return false
		for field in ["wins", "losses", "draws"]:
			if int(record.get(field, -1)) < 0:
				return false
	return true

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
	else:
		weights = incoming.duplicate(true)
		wins_by_character = incoming_matches.duplicate(true)
		observations = mini(MAX_OBSERVATIONS, int(parsed.observations))
		matches = int(parsed.matches)
		tournament = parsed.get("tournament", {"active": false, "champion_id": "", "opponent_id": "", "rounds": 0, "streak": 0}).duplicate(true)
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
	last_error = ""
