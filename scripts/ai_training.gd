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
const MAX_MEMORY_BYTES := 64 * 1024 * 1024
const MAX_IMPORT_HASHES := 4096
const MAX_MATCHUP_ACTIONS := 32768
const OUTCOME_FIELDS := ["hits", "blocks", "parries", "immune", "misses"]
const TACTIC_PRIOR_COUNT := 8.0
const MAX_HISTORY_COUNT := 9007199254740991
const SEED_PATHS := ["res://memorias ia", "res://entrenamiento IA", "res://entrenamiento IAM"]
const LEGACY_SEEDS := {
	"res://memorias ia/Ia1.json": "121f9ead98f002bcd46be3058ab25b920c886366abba8dd3687a531cc1145cff",
	"res://memorias ia/Ia2.json": "d1448c31a891efdba137d0e5b9322c8a3caa7c6242d9fbbacc7b237334f9e19b",
	"res://memorias ia/Ia3.json": "74c7c3c6309cd828ff677892e59110f9e5a3719010389b1809fe964a67c1234b",
	"res://memorias ia/fight_clash_ai_training.json": "3ad153b8b589e82ec82465cbd6db0d8c025d16778459f38524d0e946b57bfe34",
}
const LEGACY_MARKER := "user://ai_training_seed_imports.json"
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
# El total describe el conjunto; la cuenta de la red principal es independiente.
var neural_model_samples := 0
# Identidades SHA-256 de los archivos exactos ya incorporados. Vive en el mismo
# guardado atómico que pesos y contadores, no en un marcador separado.
var imported_memories: Dictionary = {}
var last_import_status := ""
var _local_save_blocked := false
var _migrate_legacy_marker := false
var neural_experts: Array = []
var replay_samples: Array = []
# Contadores acumulados por atacante, defensor y ranura. Las experiencias
# recientes NO reemplazan a las antiguas. El peso legado actúa como prior.
var matchup_actions: Dictionary = {}
var replay_seen := 0
var _learning_dirty := false
var startup_ready := false
var _startup_loading := false
signal startup_finished

# record_round ya guarda el modelo. Cubrir también salidas antes del fin de ronda
# y el paso de la aplicación a segundo plano en el móvil.
func flush_learning() -> void:
	if _learning_dirty and not _local_save_blocked and not save_local():
		push_warning(last_error)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush_learning()


func _ready() -> void:
	_ensure_neural_model()
	if not Game.deferred_startup():
		load_local()
		_import_bundled_memories_once()
		_start_checkpoint()
		startup_ready = true


func initialize_for_startup(progress: Callable) -> void:
	if startup_ready:
		return
	if _startup_loading:
		await startup_finished
		return
	_startup_loading = true
	progress.call("Leyendo memoria de inteligencia artificial", 0, 0)
	await get_tree().process_frame
	load_local()
	await get_tree().process_frame
	await _import_bundled_memories_once(true, progress)
	_start_checkpoint()
	startup_ready = true
	_startup_loading = false
	startup_finished.emit()


func _start_checkpoint() -> void:
	# Limita la ventana de datos perdidos si el SO mata el juego sin notificación.
	var checkpoint := Timer.new()
	checkpoint.wait_time = 45.0
	checkpoint.autostart = true
	checkpoint.timeout.connect(flush_learning)
	checkpoint.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(checkpoint)


## Busca recursivamente, en orden estable. Los .json se incluyen en los
## export presets: los nuevos bloques dentro de estas carpetas no requieren código.
func _collect_seed_paths(directory: String, result: Array[String]) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	for name in dir.get_files():
		if name.get_extension().to_lower() == "json":
			result.append(directory.path_join(name))
	for child in dir.get_directories():
		if not child.begins_with("."):
			_collect_seed_paths(directory.path_join(child), result)


## Incorpora cada archivo exacto una sola vez, incluso si cambia de nombre.
func _import_bundled_memories_once(incremental: bool = false, progress: Callable = Callable()) -> void:
	if _local_save_blocked:
		push_warning(last_error)
		return
	var fresh_install := neural_samples == 0 and imported_memories.is_empty() and not _migrate_legacy_marker
	# Los guardados anteriores al ledger usaban cuatro rutas fijas. Migrar
	# únicamente sus hashes históricos; no marcar por ruta un archivo nuevo.
	if _migrate_legacy_marker:
		var before := _payload().duplicate(true)
		var old: Variant = _read_memory_json(LEGACY_MARKER)
		var historical_paths: Array[String] = []
		if old is Dictionary:
			for path in LEGACY_SEEDS:
				if old.get(path, false) == true:
					imported_memories[LEGACY_SEEDS[path]] = true
					if FileAccess.get_sha256(path) == LEGACY_SEEDS[path]:
						historical_paths.append(path)
		_refresh_legacy_specialists(historical_paths)
		if not save_local():
			var save_error := last_error
			_apply_payload(before)
			last_error = save_error
			push_warning(last_error)
			return
		_migrate_legacy_marker = false
	var paths: Array[String] = []
	for directory in SEED_PATHS:
		_collect_seed_paths(directory, paths)
	paths.sort()
	var marker: Dictionary = {}
	var pending_hashes: Dictionary = {}
	var digests: Dictionary = {}
	for path in paths:
		if incremental:
			progress.call("Comprobando memorias IA", digests.size() + 1, paths.size())
			await get_tree().process_frame
		var digest := FileAccess.get_sha256(path)
		digests[path] = digest
		if _valid_digest(digest) and not imported_memories.has(digest):
			pending_hashes[digest] = true
	# En una instalación nueva los bloques independientes reciben espacio
	# comparable de replay, sin cargar todos los JSON a la vez.
	var groups := pending_hashes.size() + (1 if not replay_samples.is_empty() else 0)
	var replay_quota := MAX_REPLAY_SAMPLES / maxi(1, groups)
	for path in paths:
		if incremental:
			progress.call("Preparando aprendizaje IA", paths.find(path) + 1, paths.size())
			await get_tree().process_frame
		var digest: String = digests[path]
		if _valid_digest(digest) and imported_memories.has(digest):
			marker[path] = true
			continue
		if import_file(path, true, replay_quota):
			marker[path] = true
		else:
			push_warning("No se pudo incorporar la memoria inicial %s: %s" % [path, last_error])
	# En una instalación nueva, congelar también la red seleccionada como
	# principal y conservar una copia adaptable independiente. Esto permite
	# que todas las fuentes originales sigan vivas durante el entrenamiento.
	if fresh_install and neural_model_samples > 0 and neural_experts.size() < MAX_NEURAL_EXPERTS:
		var already_frozen := false
		for expert in neural_experts:
			if JSON.stringify(expert.model) == JSON.stringify(neural_model):
				already_frozen = true
				break
		if not already_frozen:
			neural_experts.append({"model": neural_model.duplicate(true), "samples": neural_model_samples})
			if not save_local():
				neural_experts.pop_back()
				push_warning(last_error)
	# Compatibilidad de diagnóstico. Este marcador ya no controla la fusión.
	_write_atomic(LEGACY_MARKER, JSON.stringify(marker), false)


## La versión anterior sólo retenía los últimos replay y modificaba todos
## los expertos a cada golpe. Restaurar una muestra equilibrada y las redes
## originales sin volver a sumar los encuentros ni sustituir la red local.
func _refresh_legacy_specialists(paths: Array[String]) -> void:
	if paths.is_empty():
		return
	paths.sort()
	var local_experts := neural_experts.duplicate(true)
	var original_experts: Array = []
	var quota := MAX_REPLAY_SAMPLES / maxi(1, paths.size() + (1 if not replay_samples.is_empty() else 0))
	replay_samples = _thin_replay(replay_samples, quota)
	var known_models: Dictionary = {}
	for path in paths:
		var parsed: Variant = _read_memory_json(path)
		if not _validated_payload(parsed):
			push_warning("No se pudo reequilibrar una memoria histórica: " + path)
			continue
		_merge_replay(parsed.get("replay_samples", []), quota)
		if parsed.has("neural_model"):
			var signature := JSON.stringify(parsed.neural_model)
			if not known_models.has(signature) and original_experts.size() < MAX_NEURAL_EXPERTS:
				known_models[signature] = true
				original_experts.append({"model": parsed.neural_model.duplicate(true), "samples": _primary_samples(parsed)})
	# La red principal sigue siendo la del jugador; los originales tienen
	# prioridad como especialistas congelados. Conservar también otros
	# expertos actuales dentro del presupuesto del móvil.
	for expert in local_experts:
		var signature := JSON.stringify(expert.model)
		if not known_models.has(signature) and original_experts.size() < MAX_NEURAL_EXPERTS:
			known_models[signature] = true
			original_experts.append(expert)
	neural_experts = original_experts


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
	# Mismos pesos, tanh y orden de acumulación que antes. Evita una lista
	# temporal de activaciones y las búsquedas repetidas del diccionario.
	var w1: Array = model.w1
	var b1: Array = model.b1
	var w2: Array = model.w2
	var output := float(model.b2)
	for h in range(NN_HIDDEN):
		var row: Array = w1[h]
		var z := float(b1[h])
		for i in range(NN_INPUTS):
			z += float(row[i]) * float(x[i])
		output += float(w2[h]) * tanh(z)
	return clampf(tanh(output), -1.0, 1.0)


func _ensemble_score(x: Array) -> float:
	# La red adaptable siempre conserva influencia propia. Los expertos no se
	# reentrenan con cada impacto, para no destruir su especialización histórica.
	var primary := _score_neural_model(neural_model, x)
	var expert_total := 0.0
	var confidence_total := 0.0
	for expert in neural_experts:
		if expert is Dictionary and expert.get("model", {}) is Dictionary:
			var confidence := sqrt(float(maxi(1, int(expert.get("samples", 0)))))
			if confidence > 0.0:
				expert_total += _score_neural_model(expert.model, x) * confidence
				confidence_total += confidence
	if confidence_total <= 0.0:
		return primary
	var own_confidence := sqrt(float(maxi(1, neural_model_samples)))
	var adaptive_share := clampf(own_confidence / (own_confidence + confidence_total), 0.40, 0.75)
	return clampf(primary * adaptive_share + expert_total / confidence_total * (1.0 - adaptive_share), -1.0, 1.0)


func neural_score(attacker: Fighter, defender: Fighter, slot: String) -> float:
	if attacker == null or defender == null:
		return 0.0
	_ensure_neural_model()
	return _ensemble_score(_neural_features(attacker, defender, slot))


func _train_neural(attacker: Fighter, defender: Fighter, slot: String, target: float) -> void:
	if attacker == null or defender == null:
		return
	_train_neural_features(_neural_features(attacker, defender, slot), target, true, true)


## Una actualización por experiencia y una pequeña repetición de memoria
## histórica determinista. Los contadores saturan, el aprendizaje no.
func _train_neural_features(x: Array, target: float, count_sample: bool = true, remember: bool = false) -> void:
	if x.size() != NN_INPUTS:
		return
	_ensure_neural_model()
	_train_one_neural_model(neural_model, x, target)
	if count_sample:
		neural_samples = mini(MAX_NEURAL_SAMPLES, neural_samples + 1)
		neural_model_samples = mini(MAX_NEURAL_SAMPLES, neural_model_samples + 1)
	if remember:
		# Una muestra anterior en aproximadamente 1/8 de las observaciones; no
		# consume RNG ni vuelve a entrenar todo el buffer al arrancar.
		var sample_hash := hash(x)
		if not replay_samples.is_empty() and posmod(sample_hash, 8) == 0:
			var old: Dictionary = replay_samples[posmod(sample_hash / 8, replay_samples.size())]
			_train_one_neural_model(neural_model, old.x, float(old.y))
		replay_seen = mini(MAX_HISTORY_COUNT, replay_seen + 1)
		var sample := {"x": x.duplicate(), "y": clampf(target, -1.0, 1.0)}
		if replay_samples.size() < MAX_REPLAY_SAMPLES:
			replay_samples.append(sample)
		else:
			# Reservoir sampling sobre TODO el historial, con RNG privado
			# determinista. Una observación nueva no expulsa sistemáticamente
			# la más antigua ni usa la aleatoriedad del combate.
			var reservoir_rng := RandomNumberGenerator.new()
			reservoir_rng.seed = replay_seen ^ hash(x)
			var replace_at := int(reservoir_rng.randf() * float(replay_seen))
			if replace_at < MAX_REPLAY_SAMPLES:
				replay_samples[replace_at] = sample


func _train_one_neural_model(model: Dictionary, x: Array, target: float) -> void:
	if x.size() != NN_INPUTS:
		return
	var w1: Array = model.w1
	var b1: Array = model.b1
	var w2: Array = model.w2
	var hidden: Array = []
	for h in range(NN_HIDDEN):
		var row: Array = w1[h]
		var z := float(b1[h])
		for i in range(NN_INPUTS):
			z += float(row[i]) * float(x[i])
		hidden.append(tanh(z))
	var raw := float(model.b2)
	for h in range(NN_HIDDEN):
		raw += float(w2[h]) * float(hidden[h])
	var prediction := tanh(raw)
	var delta := clampf(target - prediction, -1.5, 1.5) * (1.0 - prediction * prediction)
	for h in range(NN_HIDDEN):
		# w2[h] no fue actualizado por otros índices. Es el mismo valor
		# previo que se leía de la copia completa de w2.
		var grad_hidden := delta * float(w2[h]) * (1.0 - float(hidden[h]) * float(hidden[h]))
		w2[h] = clampf(float(w2[h]) + NN_LEARNING_RATE * delta * float(hidden[h]), -2.5, 2.5)
		b1[h] = clampf(float(b1[h]) + NN_LEARNING_RATE * grad_hidden, -2.5, 2.5)
		var row: Array = w1[h]
		for i in range(NN_INPUTS):
			row[i] = clampf(float(row[i]) + NN_LEARNING_RATE * grad_hidden * float(x[i]), -2.5, 2.5)
	model.b2 = clampf(float(model.b2) + NN_LEARNING_RATE * delta, -2.5, 2.5)


func _key(character_id: String, opponent_id: String, slot: String) -> String:
	return "%s|%s|%s" % [character_id, opponent_id, slot]


## Excluye por ID, nunca borra el personaje ni su experiencia histórica.
func tournament_eligible(character_ids: Array) -> Array:
	var available: Array = []
	for raw_id in character_ids:
		var character_id := str(raw_id)
		if character_id != "" and not Game.tournament_excluded_ids.has(character_id) and not available.has(character_id):
			available.append(character_id)
	return available


## Inicia una escalera nueva con dos personajes distintos elegidos al azar.
func start_tournament(character_ids: Array) -> Dictionary:
	var available := tournament_eligible(character_ids)
	if available.size() < 2:
		last_error = "El torneo necesita al menos dos personajes habilitados."
		return {}
	available.shuffle()
	var before := tournament.duplicate(true)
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
		tournament = before
		return {}
	return {"p1_id": tournament.champion_id, "p2_id": tournament.opponent_id}


## Reanuda un torneo vigente. Reemplaza participantes excluidos o desinstalados
## sin borrar el número de rondas ni la experiencia aprendida.
func resume_tournament(character_ids: Array) -> Dictionary:
	var available := tournament_eligible(character_ids)
	if available.size() < 2:
		last_error = "El torneo necesita al menos dos personajes habilitados."
		return {}
	if not bool(tournament.get("active", false)):
		return start_tournament(character_ids)
	var before := tournament.duplicate(true)
	var champion := str(tournament.get("champion_id", ""))
	var opponent := str(tournament.get("opponent_id", ""))
	available.shuffle()
	if not available.has(champion):
		champion = str(available[0])
		tournament.streak = 0
	if not available.has(opponent) or opponent == champion:
		for id in available:
			if id != champion:
				opponent = str(id)
				break
	tournament.champion_id = champion
	tournament.opponent_id = opponent
	last_error = ""
	if tournament != before and not save_local():
		tournament = before
		return {}
	return {"p1_id": champion, "p2_id": opponent}


## Registra la ronda y prepara al azar el siguiente rival del campeón.
## En un empate, el campeón vigente conserva su puesto.
func record_tournament_round(f1: Fighter, f2: Fighter, winner: int, character_ids: Array) -> Dictionary:
	if not bool(tournament.get("active", false)) or f1 == null or f2 == null:
		return {}
	var id1 := str(f1.base_data.get("id", ""))
	var id2 := str(f2.base_data.get("id", ""))
	var available := tournament_eligible(character_ids)
	if available.size() < 2:
		last_error = "El torneo necesita al menos dos personajes habilitados."
		return {}
	# Salvaguarda si el conjunto cambia mientras una pelea está abierta.
	if not available.has(id1) or not available.has(id2):
		return resume_tournament(character_ids)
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
	for raw_id in available:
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

func _action_count(record: Dictionary) -> int:
	var total := 0
	for field in OUTCOME_FIELDS:
		total += int(record.get(field, 0))
	return total


func _empty_action_record() -> Dictionary:
	return {"hits": 0, "blocks": 0, "parries": 0, "immune": 0, "misses": 0, "hit_score_sum": 0.0}


func _action_estimate(key: String) -> float:
	var legacy := clampf(float(weights.get(key, 0.0)), -MAX_WEIGHT, MAX_WEIGHT)
	var record: Dictionary = matchup_actions.get(key, {})
	if record.is_empty():
		return legacy
	var n := float(_action_count(record))
	# A mayor evidencia del mismo enfrentamiento, más peso tienen TODOS
	# sus resultados observados. El prior histórico estabiliza muestras pequeñas.
	var cumulative := float(record.hit_score_sum) - 0.35 * float(record.blocks) - 0.75 * float(record.parries) - 0.60 * float(record.immune) - 0.25 * float(record.misses)
	return clampf((legacy * TACTIC_PRIOR_COUNT + cumulative * MAX_WEIGHT) / (TACTIC_PRIOR_COUNT + n), -MAX_WEIGHT, MAX_WEIGHT)


func action_bias(character_id: String, opponent_id: String, slot: String) -> float:
	var exact_key := _key(character_id, opponent_id, slot)
	var exact := _action_estimate(exact_key)
	var vs_opponent := _action_estimate(_key("*", opponent_id, slot))
	var general := _action_estimate(_key("*", "*", slot))
	var n := float(_action_count(matchup_actions.get(exact_key, {})))
	var exact_share := 0.60 + 0.35 * n / (20.0 + n)
	var other_share := 1.0 - exact_share
	return clampf(exact * exact_share + vs_opponent * other_share * 0.625 + general * other_share * 0.375, -MAX_WEIGHT, MAX_WEIGHT)


func _observe_action(key: String, outcome: String, target: float) -> void:
	if not _valid_matchup_key(key):
		return
	if not matchup_actions.has(key):
		if matchup_actions.size() >= MAX_MATCHUP_ACTIONS:
			return
		matchup_actions[key] = _empty_action_record()
	var record: Dictionary = matchup_actions[key]
	var field := ""
	match outcome:
		"hit": field = "hits"
		"block": field = "blocks"
		"parry": field = "parries"
		"immune": field = "immune"
		"miss": field = "misses"
		_: return
	# MAX_HISTORY_COUNT está por debajo del límite exacto de JSON.
	if _action_count(record) < MAX_HISTORY_COUNT:
		record[field] = int(record[field]) + 1
		if field == "hits":
			record.hit_score_sum = minf(float(record.hits), float(record.hit_score_sum) + clampf(target, 0.0, 1.0))




## Si un rival ha ganado muchas veces, probar alternativas poco exploradas
## (sin superar las penalizaciones aprendidas ni la comprobación de alcance).
func exploration_bonus(character_id: String, opponent_id: String, slot: String) -> float:
	var record: Dictionary = wins_by_character.get("%s|%s" % [character_id, opponent_id], {})
	var wins := float(record.get("wins", 0))
	var losses := float(record.get("losses", 0))
	var draws := float(record.get("draws", 0))
	var loss_rate := (losses + 0.5) / (wins + losses + draws + 1.0)
	var n := float(_action_count(matchup_actions.get(_key(character_id, opponent_id, slot), {})))
	return clampf((0.75 + 2.25 * loss_rate) / sqrt(1.0 + n / 4.0), 0.0, 3.0)


func neural_influence() -> float:
	# La red empieza con influencia pequeña y gana autoridad con datos reales.
	return clampf(float(neural_samples) / 160.0, 0.0, 1.0)

func defense_bias(character_id: String, opponent_id: String) -> float:
	return clampf(action_bias(character_id, opponent_id, "defense") / MAX_WEIGHT, -1.0, 1.0)


func observe_defense(defender: Fighter, attacker: Fighter, result: String) -> void:
	if Game.tutorial_active:
		return
	if defender == null or attacker == null:
		return
	var reward := 0.0
	match result:
		"parry": reward = 1.0
		"block": reward = 0.5
		_: return
	var defender_id := str(defender.base_data.get("id", ""))
	var attacker_id := str(attacker.base_data.get("id", ""))
	# Una defensa lograda es un resultado positivo para el defensor, no una
	# penalización de ataque. Conservar herencia de pesos y éxitos acumulados.
	_observe_action(_key("*", "*", "defense"), "hit", reward)
	_observe_action(_key("*", attacker_id, "defense"), "hit", reward)
	_observe_action(_key(defender_id, attacker_id, "defense"), "hit", reward)
	observations = mini(MAX_OBSERVATIONS, observations + 1)
	_learning_dirty = true


func observe_attack(attacker: Fighter, defender: Fighter, slot: String, damage: float, result: String) -> void:
	if Game.tutorial_active:
		return
	if attacker == null or defender == null or slot == "":
		return
	var neural_target := 0.0
	match result:
		"hit": neural_target = clampf(0.25 + maxf(damage, 0.0) / 55.0, 0.25, 1.0)
		"block": neural_target = -0.35
		"parry": neural_target = -0.75
		"immune": neural_target = -0.60
		"miss": neural_target = -0.25
		_: return
	_train_neural(attacker, defender, slot, neural_target)
	var attacker_id := str(attacker.base_data.get("id", ""))
	var defender_id := str(defender.base_data.get("id", ""))
	# Dejar los pesos históricos como evidencia inicial. Asegurar los registros
	# global y del rival primero para disponer de fallback si hay miles de mods.
	_observe_action(_key("*", "*", slot), result, neural_target)
	_observe_action(_key("*", defender_id, slot), result, neural_target)
	_observe_action(_key(attacker_id, defender_id, slot), result, neural_target)
	observations = mini(MAX_OBSERVATIONS, observations + 1)
	_learning_dirty = true

func record_round(f1: Fighter, f2: Fighter, winner: int) -> void:
	if Game.tutorial_active:
		return
	if f1 == null or f2 == null:
		return
	matches = mini(MAX_HISTORY_COUNT, matches + 1)
	var id1 := str(f1.base_data.get("id", "unknown"))
	var id2 := str(f2.base_data.get("id", "unknown"))
	var key1 := "%s|%s" % [id1, id2]
	var key2 := "%s|%s" % [id2, id1]
	var a: Dictionary = wins_by_character.get(key1, {"wins": 0, "losses": 0, "draws": 0}).duplicate(true)
	if key1 == key2:
		# Dos perspectivas del mismo emparejamiento; no sobrescribir una.
		if winner == 1 or winner == 2:
			a.wins = mini(MAX_HISTORY_COUNT, int(a.get("wins", 0)) + 1)
			a.losses = mini(MAX_HISTORY_COUNT, int(a.get("losses", 0)) + 1)
		else:
			a.draws = mini(MAX_HISTORY_COUNT, int(a.get("draws", 0)) + 2)
		wins_by_character[key1] = a
	else:
		var b: Dictionary = wins_by_character.get(key2, {"wins": 0, "losses": 0, "draws": 0}).duplicate(true)
		if winner == 1:
			a.wins = mini(MAX_HISTORY_COUNT, int(a.get("wins", 0)) + 1)
			b.losses = mini(MAX_HISTORY_COUNT, int(b.get("losses", 0)) + 1)
		elif winner == 2:
			a.losses = mini(MAX_HISTORY_COUNT, int(a.get("losses", 0)) + 1)
			b.wins = mini(MAX_HISTORY_COUNT, int(b.get("wins", 0)) + 1)
		else:
			a.draws = mini(MAX_HISTORY_COUNT, int(a.get("draws", 0)) + 1)
			b.draws = mini(MAX_HISTORY_COUNT, int(b.get("draws", 0)) + 1)
		wins_by_character[key1] = a
		wins_by_character[key2] = b
	save_local()

func _payload() -> Dictionary:
	return {"format": "FIGHT_CLASH_AI", "version": FORMAT_VERSION, "observations": observations, "matches": matches, "weights": weights, "wins_by_character": wins_by_character, "tournament": tournament, "neural_model": neural_model, "neural_samples": neural_samples, "neural_model_samples": neural_model_samples, "neural_experts": neural_experts, "replay_samples": replay_samples, "replay_seen": replay_seen, "matchup_actions": matchup_actions, "imported_memories": imported_memories}


## Guarda en un archivo temporal junto al destino. Si se trata de la memoria
## local, conserva la última copia íntegra para recuperar una escritura cortada.
func _write_atomic(path: String, data: String, backup_local: bool) -> bool:
	var temp := path + ".fightclash.tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		last_error = "No se pudo crear el archivo temporal de entrenamiento."
		return false
	file.store_string(data)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp)
		last_error = "No se pudo escribir toda la memoria de IA."
		return false
	var backed_up := false
	if backup_local and FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			DirAccess.remove_absolute(temp)
			last_error = "No se pudo proteger la memoria anterior."
			return false
		backed_up = true
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		if backed_up:
			DirAccess.rename_absolute(path + ".bak", path)
		last_error = "No se pudo confirmar el guardado de la memoria de IA."
		return false
	last_error = ""
	return true


func export_file(path: String) -> bool:
	return _write_atomic(path, JSON.stringify(_payload(), "	"), false)


func _read_memory_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	if file.get_length() > MAX_MEMORY_BYTES:
		file.close()
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


func _valid_digest(value: Variant) -> bool:
	if not value is String or value.length() != 64:
		return false
	for character in value:
		if character not in "0123456789abcdef":
			return false
	return true


func _valid_history_count(value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	var n := float(value)
	return is_finite(n) and n >= 0.0 and n <= float(MAX_HISTORY_COUNT) and floorf(n) == n


func _valid_import_hashes(value: Variant) -> bool:
	if not value is Dictionary or value.size() > MAX_IMPORT_HASHES:
		return false
	for digest in value:
		if not _valid_digest(digest) or not value[digest] is bool or not value[digest]:
			return false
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


func _valid_sample_count(value: Variant) -> bool:
	# Godot's JSON parser reads numbers as floats, even when exported as integers.
	if not (value is int or value is float):
		return false
	var n := float(value)
	return is_finite(n) and n >= 0.0 and n <= float(MAX_NEURAL_SAMPLES) and floorf(n) == n


func _normalized_experts(experts: Array) -> Array:
	var normalized := experts.duplicate(true)
	for expert in normalized:
		expert["samples"] = int(expert.get("samples", 0))
	return normalized


func _valid_matchup_key(key: Variant) -> bool:
	if not key is String or key.length() > 512:
		return false
	var parts: PackedStringArray = key.split("|")
	return parts.size() == 3 and not parts[0].is_empty() and not parts[1].is_empty() and not parts[2].is_empty()


func _normalized_action_record(row: Dictionary) -> Dictionary:
	var normalized := _empty_action_record()
	for field in OUTCOME_FIELDS:
		normalized[field] = int(row[field])
	normalized.hit_score_sum = float(row.hit_score_sum)
	return normalized


func _normalized_matchup_actions(value: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in value:
		result[key] = _normalized_action_record(value[key])
	return result


func _valid_matchup_actions(value: Variant) -> bool:
	if not value is Dictionary or value.size() > MAX_MATCHUP_ACTIONS:
		return false
	for key in value:
		if not _valid_matchup_key(key):
			return false
		var row: Variant = value[key]
		if not row is Dictionary:
			return false
		for field in OUTCOME_FIELDS:
			if not _valid_history_count(row.get(field, -1)):
				return false
		if _action_count(row) > MAX_HISTORY_COUNT:
			return false
		var positive: Variant = row.get("hit_score_sum", null)
		if not (positive is int or positive is float) or not is_finite(float(positive)) or float(positive) < 0.0 or float(positive) > float(row.hits):
			return false
	return true


func _replay_seen_for(payload: Dictionary) -> int:
	return int(payload.get("replay_seen", maxi(payload.get("replay_samples", []).size(), int(payload.get("neural_samples", 0)))))


func _validated_payload(parsed: Variant) -> bool:
	if not parsed is Dictionary or parsed.get("format", "") != "FIGHT_CLASH_AI" or not _valid_history_count(parsed.get("version", 0)) or int(parsed.get("version", 0)) < 1 or int(parsed.get("version", 0)) > FORMAT_VERSION:
		return false
	if not (parsed.get("weights", null) is Dictionary) or not (parsed.get("wins_by_character", null) is Dictionary):
		return false
	if parsed.has("tournament") and not (parsed.tournament is Dictionary):
		return false
	if parsed.has("neural_model") and not _valid_neural_model(parsed.neural_model):
		return false
	var experts: Variant = parsed.get("neural_experts", [])
	if not experts is Array or experts.size() > MAX_NEURAL_EXPERTS or (not experts.is_empty() and not parsed.has("neural_model")):
		return false
	for expert in experts:
		if not expert is Dictionary or not expert.has("model") or not _valid_neural_model(expert.model):
			return false
		var expert_samples: Variant = expert.get("samples", 0)
		if not _valid_sample_count(expert_samples):
			return false
	if not _valid_sample_count(parsed.get("neural_samples", 0)):
		return false
	if parsed.has("neural_model_samples") and (not _valid_sample_count(parsed.neural_model_samples) or int(parsed.neural_model_samples) > int(parsed.get("neural_samples", 0))):
		return false
	if not _valid_import_hashes(parsed.get("imported_memories", {})):
		return false
	if not _valid_matchup_actions(parsed.get("matchup_actions", {})):
		return false
	if parsed.has("replay_seen") and not _valid_history_count(parsed.replay_seen):
		return false
	if parsed.has("replay_samples"):
		var replay: Variant = parsed.replay_samples
		if not replay is Array or replay.size() > MAX_REPLAY_SAMPLES:
			return false
		if parsed.has("replay_seen") and int(parsed.replay_seen) < replay.size():
			return false
		for sample in replay:
			if not sample is Dictionary or not sample.has("x") or not sample.has("y"):
				return false
			if not sample.x is Array or sample.x.size() != NN_INPUTS:
				return false
			for feature in sample.x:
				if not (feature is int or feature is float) or not is_finite(float(feature)) or absf(float(feature)) > 2.0:
					return false
			if not (sample.y is int or sample.y is float) or not is_finite(float(sample.y)) or absf(float(sample.y)) > 1.0:
				return false
	if not _valid_history_count(parsed.get("observations", -1)) or not _valid_history_count(parsed.get("matches", -1)):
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
			if not _valid_history_count(record.get(field, -1)):
				return false
	return true
func _primary_samples(payload: Dictionary) -> int:
	if payload.has("neural_model_samples"):
		return int(payload.neural_model_samples)
	var total := int(payload.get("neural_samples", 0))
	var expert_count := 0
	for expert in payload.get("neural_experts", []):
		expert_count += int(expert.get("samples", 0))
	# Los bloques antiguos solían contar todo el conjunto; aproximar sólo
	# cuando no se guardó un conteo independiente.
	return maxi(0, total - expert_count)


func _merge_neural_ensemble(parsed: Dictionary) -> void:
	var candidates: Array = []
	if neural_samples > 0 or neural_model_samples > 0:
		candidates.append({"model": neural_model.duplicate(true), "samples": neural_model_samples})
	for expert in neural_experts:
		candidates.append({"model": expert.model.duplicate(true), "samples": int(expert.get("samples", 0))})
	candidates.append({"model": parsed.neural_model.duplicate(true), "samples": _primary_samples(parsed)})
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
	# Conservar todos los modelos de fuentes actuales. La inicial sin
	# experiencias no debe diluir las otras redes.
	unique.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.samples) > int(b.samples))
	neural_model = unique[0].model.duplicate(true)
	neural_model_samples = int(unique[0].samples)
	neural_experts.clear()
	var omitted: Array = []
	for candidate in unique.slice(1):
		if neural_experts.size() < MAX_NEURAL_EXPERTS:
			neural_experts.append(candidate)
		else:
			omitted.append(candidate)
	# Si se supera el límite de móviles, destilar una pequeña representación
	# de los expertos restantes mediante las experiencias disponibles. No es
	# equivalente a mantener todas las redes, pero evita ignorarlas totalmente.
	if not omitted.is_empty() and not replay_samples.is_empty():
		for index in range(mini(32, replay_samples.size())):
			var sample: Dictionary = replay_samples[int(index * (replay_samples.size() - 1) / maxf(1.0, 31.0))]
			var target := 0.0
			var total_confidence := 0.0
			for candidate in omitted:
				var confidence := sqrt(float(maxi(1, int(candidate.samples))))
				target += _score_neural_model(candidate.model, sample.x) * confidence
				total_confidence += confidence
			if total_confidence > 0.0:
				var blend := lerpf(_score_neural_model(neural_model, sample.x), target / total_confidence, 0.30)
				_train_one_neural_model(neural_model, sample.x, blend)


func _thin_replay(samples: Array, limit: int) -> Array:
	if samples.size() <= limit or limit <= 0:
		return samples
	if limit == 1:
		return [samples.back()]
	var retained: Array = []
	for i in range(limit):
		var at := int(float(i) * float(samples.size() - 1) / float(limit - 1))
		retained.append(samples[at])
	return retained


func _merge_replay(incoming: Array, source_limit: int = 0) -> void:
	var combined: Array = []
	var known: Dictionary = {}
	for group in [replay_samples, _thin_replay(incoming, source_limit)]:
		for sample in group:
			# No depender del formato (entero o float) del JSON.
			var signature := JSON.stringify(sample)
			if not known.has(signature):
				known[signature] = true
				combined.append(sample)
	# Muestra uniforme determinista, incluye primer y último elemento; no
	# conserva sólo el archivo más reciente y mantiene un límite de memoria.
	replay_samples = _thin_replay(combined, MAX_REPLAY_SAMPLES)


func _apply_payload(parsed: Dictionary) -> void:
	weights = parsed.weights.duplicate(true)
	wins_by_character = parsed.wins_by_character.duplicate(true)
	for key in wins_by_character:
		for field in ["wins", "losses", "draws"]:
			wins_by_character[key][field] = int(wins_by_character[key][field])
	observations = mini(MAX_OBSERVATIONS, int(parsed.observations))
	matches = int(parsed.matches)
	tournament = parsed.get("tournament", {"active": false, "champion_id": "", "opponent_id": "", "rounds": 0, "streak": 0}).duplicate(true)
	neural_model = parsed.get("neural_model", {}).duplicate(true)
	neural_samples = int(parsed.get("neural_samples", 0))
	neural_model_samples = _primary_samples(parsed)
	neural_experts = _normalized_experts(parsed.get("neural_experts", []))
	replay_samples = parsed.get("replay_samples", []).duplicate(true)
	replay_seen = _replay_seen_for(parsed)
	matchup_actions = _normalized_matchup_actions(parsed.get("matchup_actions", {}))
	imported_memories = parsed.get("imported_memories", {}).duplicate(true)
	_ensure_neural_model()


func _merge_matchup_actions(incoming: Dictionary, shared_history: bool) -> void:
	for key in incoming:
		var other: Dictionary = incoming[key]
		if not matchup_actions.has(key):
			if matchup_actions.size() < MAX_MATCHUP_ACTIONS:
				matchup_actions[key] = _normalized_action_record(other)
			continue
		var current: Dictionary = matchup_actions[key]
		var current_hits := int(current.hits)
		var incoming_hits := int(other.hits)
		var hit_sum := float(current.hit_score_sum)
		var incoming_sum := float(other.hit_score_sum)
		for field in OUTCOME_FIELDS:
			var n := int(current[field])
			var m := int(other[field])
			current[field] = maxi(n, m) if shared_history else mini(MAX_HISTORY_COUNT, n + m)
		if shared_history:
			# En un agregado que comparte fuentes no se puede recuperar
			# exactamente lo que ya estaba sumado: evitar inflar los conteos.
			hit_sum = incoming_sum if incoming_hits > current_hits else (hit_sum if current_hits > incoming_hits else (hit_sum + incoming_sum) * 0.5)
		else:
			hit_sum += incoming_sum
		var total := _action_count(current)
		if total > MAX_HISTORY_COUNT:
			var old_hits := int(current.hits)
			var scale := float(MAX_HISTORY_COUNT) / float(total)
			var remaining := MAX_HISTORY_COUNT
			for field in OUTCOME_FIELDS:
				current[field] = mini(remaining, int(floor(float(current[field]) * scale)))
				remaining -= int(current[field])
			hit_sum *= float(current.hits) / maxf(1.0, float(old_hits))
		current.hit_score_sum = minf(float(current.hits), hit_sum)


func import_file(path: String, merge: bool = true, replay_quota: int = 0) -> bool:
	last_import_status = ""
	if _local_save_blocked:
		last_error = "La memoria local dañada está protegida. Exporta tu aprendizaje antes de recuperar el guardado."
		return false
	var parsed: Variant = _read_memory_json(path)
	if not _validated_payload(parsed):
		last_error = "Archivo incompatible, incompleto, demasiado grande o dañado."
		return false
	var digest := FileAccess.get_sha256(path)
	if not _valid_digest(digest):
		last_error = "No se pudo identificar con seguridad el archivo de entrenamiento."
		return false
	if merge and imported_memories.has(digest):
		last_error = ""
		last_import_status = "Este archivo exacto ya estaba integrado; no se duplicaron los datos."
		return true
	var incoming_hashes: Dictionary = parsed.get("imported_memories", {}).duplicate()
	var shared_history := false
	if merge:
		for inherited in incoming_hashes:
			if imported_memories.has(inherited):
				shared_history = true
				break
		incoming_hashes.merge(imported_memories)
	incoming_hashes[digest] = true
	if incoming_hashes.size() > MAX_IMPORT_HASHES:
		last_error = "Se alcanzó el límite de bloques identificados; no se modificó la memoria."
		return false
	if merge:
		var new_action_keys := 0
		for key in parsed.get("matchup_actions", {}):
			if not matchup_actions.has(key):
				new_action_keys += 1
		if matchup_actions.size() + new_action_keys > MAX_MATCHUP_ACTIONS:
			last_error = "La fusión superaría el límite de enfrentamientos registrados; no se modificó la memoria."
			return false
	# Rollback: no queda fusión parcial en RAM si no se puede salvar.
	var before := _payload().duplicate(true)
	var was_dirty := _learning_dirty
	if merge:
		for key in parsed.weights:
			var old := float(weights.get(key, 0.0))
			var value := float(parsed.weights[key])
			# Una exportación agregada puede compartir fuentes. No volver a
			# sumar su historia completa; conservar una señal conservadora.
			if shared_history and weights.has(key):
				var consensus := (old + value) * 0.5 if signf(old) != signf(value) else (old if absf(old) >= absf(value) else value)
				weights[key] = clampf(consensus, -MAX_WEIGHT, MAX_WEIGHT)
			else:
				weights[key] = clampf(old + value, -MAX_WEIGHT, MAX_WEIGHT)
		for key in parsed.wins_by_character:
			var current: Dictionary = wins_by_character.get(key, {"wins": 0, "losses": 0, "draws": 0}).duplicate(true)
			var other: Dictionary = parsed.wins_by_character[key]
			for field in ["wins", "losses", "draws"]:
				var n := int(current.get(field, 0))
				var m := int(other.get(field, 0))
				current[field] = maxi(n, m) if shared_history else mini(MAX_HISTORY_COUNT, n + m)
			wins_by_character[key] = current
		if shared_history:
			observations = mini(MAX_OBSERVATIONS, maxi(observations, int(parsed.observations)))
			matches = maxi(matches, int(parsed.matches))
		else:
			observations = mini(MAX_OBSERVATIONS, observations + int(parsed.observations))
			matches = mini(MAX_HISTORY_COUNT, matches + int(parsed.matches))
		_merge_matchup_actions(parsed.get("matchup_actions", {}), shared_history)
		var seen := _replay_seen_for(parsed)
		replay_seen = maxi(replay_seen, seen) if shared_history else mini(MAX_HISTORY_COUNT, replay_seen + seen)
		if parsed.has("neural_model"):
			_ensure_neural_model()
			var count := maxi(0, int(parsed.get("neural_samples", 0)))
			_merge_replay(parsed.get("replay_samples", []), replay_quota)
			_merge_neural_ensemble(parsed)
			neural_samples = maxi(neural_samples, count) if shared_history else mini(MAX_NEURAL_SAMPLES, neural_samples + count)
	else:
		_apply_payload(parsed)
	imported_memories = incoming_hashes
	if not save_local():
		var save_error := last_error
		_apply_payload(before)
		_learning_dirty = was_dirty
		last_error = save_error
		return false
	last_import_status = "Memorias con fuentes compartidas: se incorporaron redes y experiencias sin volver a sumar todo el historial." if shared_history else "Entrenamiento importado y combinado."
	return true


func save_local() -> bool:
	if _local_save_blocked:
		last_error = "La memoria local dañada está protegida; no se sobrescribirá."
		return false
	if not _write_atomic(SAVE_PATH, JSON.stringify(_payload()), true):
		return false
	_learning_dirty = false
	return true


func load_local() -> void:
	_local_save_blocked = false
	_migrate_legacy_marker = false
	var present := FileAccess.file_exists(SAVE_PATH)
	var parsed: Variant = _read_memory_json(SAVE_PATH)
	if not _validated_payload(parsed):
		var backup: Variant = _read_memory_json(SAVE_PATH + ".bak")
		if _validated_payload(backup):
			if present:
				# Conservar el archivo incompatible para diagnóstico, sin
				# sacrificar la última copia que sí se pudo validar.
				var corrupt := SAVE_PATH + ".corrupt-" + str(Time.get_ticks_usec())
				if DirAccess.rename_absolute(SAVE_PATH, corrupt) != OK:
					_local_save_blocked = true
					last_error = "No se pudo proteger el guardado dañado; se bloqueó la escritura."
					return
			parsed = backup
		elif not present and not FileAccess.file_exists(SAVE_PATH + ".bak"):
			return
		else:
			_local_save_blocked = true
			last_error = "La memoria local y su copia no se pudieron validar; se protegen sin sobrescribir."
			return
	_migrate_legacy_marker = not parsed.has("imported_memories")
	_apply_payload(parsed)
	_learning_dirty = false
	last_error = ""
