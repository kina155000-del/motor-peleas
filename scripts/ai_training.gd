extends Node
## Memoria compartida de aprendizaje para los dos controladores NPC.
## Aprende de resultados observados; no ejecuta código importado.
const FORMAT_VERSION := 1
const SAVE_PATH := "user://ai_training.json"
const MAX_OBSERVATIONS := 200000
var weights: Dictionary = {}
var observations := 0
var matches := 0
var wins_by_character: Dictionary = {}
var last_error := ""

func _ready() -> void:
	load_local()

func _key(character_id: String, opponent_id: String, slot: String) -> String:
	return "%s|%s|%s" % [character_id, opponent_id, slot]

func action_bias(character_id: String, opponent_id: String, slot: String) -> float:
	var exact := float(weights.get(_key(character_id, opponent_id, slot), 0.0))
	var general := float(weights.get(_key("*", "*", slot), 0.0))
	return clampf(exact * 0.7 + general * 0.3, -18.0, 18.0)

func observe_attack(attacker: Fighter, defender: Fighter, slot: String, damage: float, result: String) -> void:
	if attacker == null or defender == null or slot == "":
		return
	var reward := 0.0
	if result == "hit":
		reward = clampf(damage * 0.12, 0.5, 8.0)
	elif result == "block":
		reward = -1.2
	elif result == "parry":
		reward = -2.0
	var exact := _key(str(attacker.base_data.get("id", "")), str(defender.base_data.get("id", "")), slot)
	var general := _key("*", "*", slot)
	weights[exact] = clampf(float(weights.get(exact, 0.0)) * 0.985 + reward, -18.0, 18.0)
	weights[general] = clampf(float(weights.get(general, 0.0)) * 0.995 + reward * 0.18, -18.0, 18.0)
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
	var a: Dictionary = wins_by_character.get(key1, {"wins": 0, "losses": 0, "draws": 0})
	var b: Dictionary = wins_by_character.get(key2, {"wins": 0, "losses": 0, "draws": 0})
	if winner == 1:
		a.wins = int(a.wins) + 1
		b.losses = int(b.losses) + 1
	elif winner == 2:
		a.losses = int(a.losses) + 1
		b.wins = int(b.wins) + 1
	else:
		a.draws = int(a.draws) + 1
		b.draws = int(b.draws) + 1
	wins_by_character[key1] = a
	wins_by_character[key2] = b
	save_local()

func export_file(path: String) -> bool:
	var payload := {"format": "FIGHT_CLASH_AI", "version": FORMAT_VERSION, "observations": observations, "matches": matches, "weights": weights, "wins_by_character": wins_by_character}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		last_error = "No se pudo crear el archivo de entrenamiento."
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	last_error = ""
	return true

func import_file(path: String, merge: bool = true) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "No se pudo abrir el archivo."
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary or parsed.get("format", "") != "FIGHT_CLASH_AI" or int(parsed.get("version", 0)) != FORMAT_VERSION:
		last_error = "Archivo incompatible o dañado."
		return false
	var incoming: Dictionary = parsed.get("weights", {})
	var incoming_matches: Dictionary = parsed.get("wins_by_character", {})
	if merge:
		for key in incoming:
			weights[key] = clampf((float(weights.get(key, 0.0)) + float(incoming[key])) * 0.5, -18.0, 18.0)
		for key in incoming_matches:
			wins_by_character[key] = incoming_matches[key]
		observations += int(parsed.get("observations", 0))
		matches += int(parsed.get("matches", 0))
	else:
		weights = incoming.duplicate(true)
		wins_by_character = incoming_matches.duplicate(true)
		observations = int(parsed.get("observations", 0))
		matches = int(parsed.get("matches", 0))
	save_local()
	last_error = ""
	return true

func save_local() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"format":"FIGHT_CLASH_AI","version":FORMAT_VERSION,"observations":observations,"matches":matches,"weights":weights,"wins_by_character":wins_by_character}))
	file.close()

func load_local() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary and parsed.get("format", "") == "FIGHT_CLASH_AI" and int(parsed.get("version", 0)) == FORMAT_VERSION:
		weights = parsed.get("weights", {})
		wins_by_character = parsed.get("wins_by_character", {})
		observations = int(parsed.get("observations", 0))
		matches = int(parsed.get("matches", 0))
