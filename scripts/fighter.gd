class_name Fighter
extends Node2D
## Luchador. Toda la lógica corre a 60 ticks/s y los tiempos están en frames.
## Estados: IDLE, WALK, AIR, ATTACK, HIT, GUARD, KO.

enum S { IDLE, WALK, AIR, ATTACK, HIT, GUARD, KO }

const GRAVITY := 0.75
const FRICTION := 0.82
const BUFFER_FRAMES := 8
const ACT_SLOT := {"a1": "ataque_1", "a2": "ataque_2", "a3": "ataque_3", "ulti": "ulti"}
const SLOT_ACT := {"ataque_1": "a1", "ataque_2": "a2", "ataque_3": "a3", "ulti": "ulti"}
const CANCEL_ORDER := ["ataque_1", "ataque_2", "ataque_3", "ulti"]
const DOT_TYPES := ["burn", "poison", "bleed"]
## Estados negativos, bonificaciones y "efectos de anulación" (no se guardan: actúan al instante).
const NEGATIVE_STATUS := ["slow", "burn", "poison", "bleed", "silence", "seal", "webbed"]
const BUFF_STATUS := ["haste", "might", "armor", "regen", "ward", "immune"]
const POWER_NEGATION := ["silence", "seal", "dispel", "webbed"]   # los bloquea "ward" (y "immune" bloquea todo lo negativo)

var data: Dictionary = {}
var index := 1
var opp = null
# El rival de la ronda no cambia. El foco solo afecta orientación y puntería.
var npc_focus: Dictionary = {}


func focus_side() -> int:
	var x: float = opp.pos.x if npc_focus.is_empty() else npc_focus.pos.x
	if absf(aim_input.x) > 0.2 and aim_guide and not npc_focus.is_empty():
		return int(signf(aim_input.x))
	return 1 if x >= pos.x else -1

## Lado hacia el que el jugador está apuntando o caminando este tick (0 = ninguno).
var _look := 0

func input_side(inp: Dictionary) -> int:
	# La CPU usa "face" para encarar al rival cuando ataca mientras retrocede.
	if int(inp.get("face", 0)) != 0:
		return int(signf(float(inp.face)))
	if absf(aim_input.x) > 0.2:
		return 1 if aim_input.x > 0.0 else -1
	var walk := float(inp.get("move", 0.0))
	if absf(walk) > 0.2:
		return 1 if walk > 0.0 else -1
	return 0

## Se mira hacia donde se apunta o camina; sin indicar nada, al rival.
func look_side() -> int:
	return _look if _look != 0 else focus_side()

var fight = null
const LIFT_TIME := 38
var lift_ticks := 0
var lift_velocity := Vector2.ZERO
var runner = null             # ScriptRunner de mods (null si el personaje no tiene scripts)
var born_tick := 0
var base_data: Dictionary = {}   # datos efectivos del personaje en su fase base
var geometry_source_data: Dictionary = {} # datos canónicos para reconstruir una skin/fase sin duplicar escala
# Palito takes a local, non-recursive snapshot of the opponent's current form.
var palito_adaptive := false
var palito_damage_bonus := 0.0
var saitama_growth: SaitamaGrowth = null
var _palito_signature := Vector3(-1.0, -1.0, -1.0)
var phase_id := "base"
var phase_lock := 0              # enfriamiento entre cambios de fase (fotogramas)
var visual_timer := 0
var visual_level := 0
var visual_style := ""
var visual_tint := Color.WHITE
var visual_scale := 1.0
var visual_original_skin: Dictionary = {}
var disguise_timer := 0
var last_cast_slot := ""
var last_cycle_attack: Dictionary = {}
var copied_slot := ""
var copied_slot_timer := 0
var copied_slot_original: Dictionary = {}
var randomized_copy := false
var copy_head_art: Dictionary = {}
var copied_source_name := ""
var borrowed_runner = null
var borrowed_started := false
var borrowed_source: Dictionary = {}
var borrowed_source_slot := ""
var borrowed_attack_id := ""
var borrowed_stats: Dictionary = {}
var borrowed_phase_t := 0
var borrowed_aura := Color.TRANSPARENT
var borrowed_phase_id := "base"
var borrowed_protection := false
var mirror_active := false
var roster_mirror_t := 0
var random_phase_active := false
var mirror_source: Dictionary = {}
var mirror_source_id := ""
var mirror_base_skin_id := ""
var mirror_factor := 1.0
var mirror_original_runner = null
var mirror_original_sounds: Dictionary = {}
var mirror_original_custom := false
var mirror_original_color := Color.WHITE

# La guardia anclada protege la posición lógica y descarta impulsos, incluso
# si otro subsistema escribe directamente pos.x/pos.y o vel. No se acumula
# velocidad para lanzarla al soltar el escudo.
# La telaraña fija X y descarta fuerzas externas; solo la integración
# física propia tiene derecho a actualizar Y para que caiga por gravedad.
var _webbed_integrating := false
var pos := Vector2.ZERO:
	set(value):
		if guard_anchored():
			return
		if is_webbed():
			if _webbed_integrating:
				pos = Vector2(pos.x, value.y)
			return
		pos = value
var vel := Vector2.ZERO:
	set(value):
		if guard_anchored():
			vel = Vector2.ZERO
		elif is_webbed():
			vel = Vector2(0.0, maxf(0.0, value.y if _webbed_integrating else vel.y))
		else:
			vel = value
var facing := 1
var state: int = S.IDLE

var health := 100.0
var max_health := 100.0
var energy := 0.0
var energy_max := 100.0

var attack = null
var slot_in_use := ""
var atk_frame := 0
var atk_hits := 0
var atk_last_hit := -999
var atk_connected := false

var stun := 0
var guard_meter := 100.0
var guard_frames := 0
var cooldowns := {}
var buffer := {}
var revive_used := false
var revive_grace := 0
var revive_at := -10000
var phase_remaining := 0
var phase_protection := 0
# Independiente de fases/copias; consume exclusivamente ticks de combate.
var round_protection := 0
var flying := false
var _lift_taps := 0
var _drop_taps := 0
var _tap_left := 0
var _down_prev := false
var _drive := Vector2.ZERO
var _heat_hold := false
var beam_cast_serial := 0
var _heat_frame := -1
var _beam_last_frame := -1
var _energy_beam_ticks := 0
var _carry := 0
var _lift_start := Vector2.ZERO
var _arc_drive := Vector2.ZERO
var _arc_end := Vector2.ZERO
var _arc_victim_start := Vector2.ZERO
var _arc_hover_point := Vector2.ZERO
var _arc_drop_start := Vector2.ZERO
var jump_buf := 0
var drop_through_t := 0
var air_jumps := 0          # saltos en el aire ya usados (máximo 1: doble salto)
var dash_t := 0
var custom_color := Color.WHITE      # color elegido por el jugador (personajes con customizable_color)
var has_custom_color := false
var dash_cd := 0
var dash_dir := 1
var aim_input := Vector2.ZERO
var aim_guide := false      # el jugador está apuntando con el stick derecho
var attack_aim := Vector2.ZERO
var attack_aimed := false    # el ataque se lanzó apuntando con el stick derecho
var guard_break_t := 0
var status := {}
var combo_taken := 0
var invuln := 0
var flash := 0
var anim_t := 0
var entrance_frame := -1 # solo presentación, nunca un estado de combate
var skin: Dictionary = {}         # recursos visuales de la skin elegida (CharDB.get_skin_res)
var base_skin: Dictionary = {}
# Strong references for the bounded phase resources prepared before combat.
# An unrelated copy/mirror load can evict an LRU entry without re-decoding
# this fighter's own transformation on the attack/cinematic tick.
var prepared_phase_skins: Dictionary = {}
var training_dummy := false
var relay_pool := 0.0      # vida recuperable mientras espera (modo 3 contra 3)
var relay_last_hp := 0.0
var relay_entered := false
var training_anchor := Vector2.ZERO
var sounds: Dictionary = {}       # evento -> [AudioStream] (CharDB.get_sounds)
var state_t := 0                  # ticks desde el último cambio de estado (para animar sprites)
var _last_state := -1
var _tv_sprite_draw_key: Array = []
var _last_slot := ""
var _attack_anim := false
var _carry_anim := 0
# Caída visual del resultado: no cambia salud, posición lógica ni audio.
var _defeat_active := false
var _defeat_native := false
var _defeat_elapsed := 0
var _defeat_duration := 24
var _defeat_origin := Vector2.ZERO
var _defeat_floor := Vector2.ZERO
var _defeat_bounds := Rect2()

var _flight_sprite := false
var _flight_visual_lean := 0.0
var attack1_is_kick := false
var _attack1_next_kick := false
var _rig_angles: Array[float] = []
var _rig_from: Array[float] = []
var _rig_to: Array[float] = []
var _rig_transition_t := 8
var _rig_offset := Vector2.ZERO
const RIG_TRANSITION_FRAMES := 8

var combo_display := 0
var combo_t := 0
var counter_riposte := false     # el ataque en curso es la respuesta de un contraataque
var counter_mult_active := 1.0
var hp_history: Array[float] = []   # vida cada HIST_STEP ticks (para 'rewind')
const HIST_STEP := 6
const HIST_MAX := 60                # 6 s de historial


func setup(ch: Dictionary, idx: int, skin_res: Dictionary = {}, snd: Dictionary = {}, ready_phases: Dictionary = {}) -> void:
	geometry_source_data = ch
	data = CharDB.combat_data_for_skin(ch, skin_res)
	base_data = data
	palito_adaptive = str(ch.get("id", "")) == "palito" and str(ch.get("source", "")) == "builtin"
	saitama_growth = SaitamaGrowth.new() if str(ch.get("id","")) in ["saitama", "garou"] else null
	if saitama_growth != null and str(ch.get("id","")) == "garou":
		saitama_growth.divisor = 15.0
	index = idx
	skin = skin_res
	base_skin = skin_res
	prepared_phase_skins = ready_phases.duplicate(false)
	sounds = snd
	_reset_rig_pose()
	max_health = ch.health
	energy_max = ch.energy_max


## Nominal damage of a complete use: sum its declared damage components,
## account for the declared multi-hit or projectile burst, not hypothetical
## secondary effects, summoned entities, or instant-KO scripts.
static func adaptive_move_damage(move: Dictionary) -> float:
	var raw := 0.0
	for part in move.get("damage", []):
		raw += maxf(0.0, float(part.get("amount", 0.0)))
	var hits := maxi(1, int(move.get("max_hits", 1)))
	if str(move.get("kind", "")) == "projectile":
		hits = maxi(hits, int(move.get("projectile", {}).get("burst_count", 1)))
	return raw * hits


## Each of the four buttons counts once, even when it alternates variants.
## Use the expected value of the declared cycle, not the randomly selected
## move of this frame, to avoid changing Palito's buff on every rival punch.
static func adaptive_slot_damage(move: Dictionary) -> float:
	var cycle: Array = move.get("cycle", [])
	if cycle.is_empty():
		return adaptive_move_damage(move)
	var mode := str(move.get("cycle_mode", "ordered"))
	if mode == "ordered_bonus" and cycle.size() > 1:
		var normal := 0.0
		for i in range(cycle.size() - 1):
			normal += adaptive_move_damage(cycle[i])
		var probability := clampf(float(move.get("cycle_bonus_chance", 0.0)), 0.0, 1.0)
		return lerpf(normal / float(cycle.size() - 1), adaptive_move_damage(cycle.back()), probability)
	var weights: Array = move.get("cycle_weights", [])
	var total := 0.0
	var total_weight := 0.0
	for i in range(cycle.size()):
		var weight := maxf(0.0, float(weights[i])) if mode == "random" and weights.size() == cycle.size() else 1.0
		total += adaptive_move_damage(cycle[i]) * weight
		total_weight += weight
	return total / maxf(1.0, total_weight)


static func adaptive_damage_addition(slots: Dictionary) -> float:
	var total := 0.0
	for slot in CharDB.ATTACK_SLOTS:
		total += adaptive_slot_damage(slots.get(slot, {}))
	# User formula: half the summed damage, then divide among four abilities.
	return total / 8.0


static func _adapt_palito_move(base_move: Dictionary, scale_ratio: float, bonus: float) -> Dictionary:
	var move := base_move.duplicate(true)
	var rect: Rect2 = move.hitbox
	move.hitbox = Rect2(rect.position * scale_ratio, rect.size * scale_ratio)
	# One bonus per complete attack, not one full bonus on each punch of
	# combo/ulti. Partial combos receive the proportional fraction.
	var per_hit := bonus / float(maxi(1, int(move.get("max_hits", 1))))
	var found := false
	for part in move.damage:
		if str(part.get("type", "")) == "physical":
			part.amount = float(part.amount) + per_hit
			found = true
			break
	if not found and per_hit > 0.0:
		move.damage.append({"type":"physical", "amount":per_hit})
	return move


## Height and maximum HP follow the main rival's current form. Preserve
## Palito's own HP fraction when the rival transforms: no free full heal,
## no copying the rival's current HP and no resurrection. Only size, HP
## and the requested damage bonus change; the original roster is immutable.
func sync_palito_adaptation() -> void:
	if not palito_adaptive or mirror_active or not is_instance_valid(opp) or state == S.KO or health <= 0.0:
		return
	var rival_data: Dictionary = opp.data
	if rival_data.is_empty():
		return
	# Two Palitos use their original unmodified figures/damage, not each
	# other's boosted slots. No feedback loop or exponential growth.
	var rival_slots: Dictionary = opp.base_data.slots if opp.palito_adaptive and not opp.mirror_active else rival_data.slots
	var next_height := maxf(1.0, float(opp.base_data.h if opp.palito_adaptive and not opp.mirror_active else rival_data.h))
	var next_hp := maxf(1.0, float(opp.base_data.health if opp.palito_adaptive and not opp.mirror_active else opp.max_health))
	var addition := adaptive_damage_addition(rival_slots)
	var signature := Vector3(next_height, next_hp, addition)
	if _palito_signature.is_equal_approx(signature):
		return
	_palito_signature = signature
	palito_damage_bonus = addition
	var ratio := next_height / maxf(1.0, float(base_data.h))
	var own := base_data.duplicate(false)
	own.h = next_height
	own.w = float(base_data.w) * ratio
	own.health = next_hp
	var boxes: Array = base_data.get("hurtboxes", []).duplicate(true)
	for b in boxes:
		for key in ["x", "y", "w", "h"]:
			if b.has(key):
				b[key] = float(b[key]) * ratio
	own.hurtboxes = boxes
	var slots: Dictionary = base_data.slots.duplicate(false)
	for slot in CharDB.ATTACK_SLOTS:
		if slots.has(slot):
			slots[slot] = _adapt_palito_move(slots[slot], ratio, addition)
	own.slots = slots
	var life_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	max_health = next_hp
	health = life_ratio * max_health
	data = own
	# A transformation that occurs during an ongoing physical combo changes
	# subsequent hits as well, but does not restart the action or its timers.
	if attack != null and slots.has(slot_in_use) and CharDB.ATTACK_SLOTS.has(slot_in_use):
		attack.damage = slots[slot_in_use].damage.duplicate(true)
		attack.hitbox = slots[slot_in_use].hitbox
	sync_node()
	queue_redraw()


## Cambia de fase ("base" o una definida por el personaje). Devuelve false si no existe,
## ya está en ella o hay enfriamiento (3 s) para evitar cambios continuos.
func set_phase(id: String, spawning: bool = false) -> bool:
	if mirror_active:
		return _set_mirror_phase(id)
	if id == phase_id or phase_lock > 0 or state == S.KO:
		return false
	if id != "base" and not base_data.get("phases", {}).has(id):
		return false
	restore_copied_skill()
	var authored := geometry_source_data if base_data.get("skin_combat_geometry", false) and not geometry_source_data.is_empty() else base_data
	var wanted_skin := str(base_skin.get("id", "")) if id == "base" else CharDB.phase_skin_id(authored, id, str(base_skin.get("id", "")))
	if not visual_original_skin.is_empty() and (data.get("skin_combat_geometry", false) or skin.has("combat_geometry") or visual_original_skin.has("combat_geometry") or (id != "base" and CharDB.skin_spec(authored, wanted_skin).has("combat_geometry"))):
		restore_visual()
	if id == "base":
		data = base_data
		skin = base_skin
	else:
		var phs: Dictionary = authored.get("phases", {})
		var pd: Dictionary = phs[id]
		var d: Dictionary = authored.duplicate(false)
		var sl: Dictionary = authored.slots.duplicate(false)
		for k in pd.slots.keys():
			sl[k] = pd.slots[k]
		d["slots"] = sl
		d["health"] = pd.get("health", base_data.health)
		d["flight"] = pd.get("flight", base_data.get("flight", false))
		d["speed"] = pd.speed
		# Cada fase opta por separado; sin campo conserva su speed efectivo.
		d.erase("ground_speed")
		if pd.has("ground_speed"):
			d["ground_speed"] = pd.ground_speed
		d["jump"] = pd.jump
		d["body_mass"] = pd.get("body_mass", base_data.get("body_mass", 1.0))
		d["knockback_resist"] = pd.get("knockback_resist", base_data.get("knockback_resist", 0.0))
		d["w"] = pd.w
		d["h"] = pd.h
		d["hurtboxes"] = pd.get("hurtboxes", base_data.get("hurtboxes", []))
		d["color"] = pd.color
		d["phase_name"] = pd.name
		data = d
		var phase_skin: Dictionary = prepared_phase_skins.get(wanted_skin, {})
		if phase_skin.is_empty():
			phase_skin = CharDB.get_skin_res(str(base_data.id), wanted_skin)
		if not phase_skin.is_empty():
			skin = phase_skin
		data = CharDB.combat_data_for_skin(d, skin)
	_randomize_cycle_slots()
	_reset_rig_pose()
	# Cambiar el máximo conserva la proporción. La curación se declara en el personaje.
	var next_max := float(data.health)
	if next_max != max_health:
		health = clampf(health / maxf(max_health, 1.0), 0.0, 1.0) * next_max
		max_health = next_max
	var form: Dictionary = base_data.get("phases", {}).get(id, {})
	# Opt-in declarative healing floor only on a successful combat transformation. Never lowers life.
	# Initial selection and a fighter with no remaining health cannot receive this recovery.
	if not spawning and health > 0.0 and form.has("health_floor_on_transform"):
		health = maxf(health, max_health * float(form.health_floor_on_transform))
	phase_remaining = int(form.get("duration", 0))
	phase_protection = int(form.get("protection_ticks", 0))
	if phase_protection > 0:
		for effect in NEGATIVE_STATUS:
			status.erase(effect)
	if not data.get("flight", false) and form_character_id() != "superman":
		flying = false
		_lift_taps = 0
		_drop_taps = 0
		_tap_left = 0
		_drive = Vector2.ZERO
	phase_id = id
	if saitama_growth != null and str(base_data.get("id","")) == "garou":
		saitama_growth.reset() # reloj nuevo/cero al entrar o abandonar Cósmico
	# La fase no impone overlays ni auras prefabricadas.
	# Se conserva la apariencia, animación y efectos propios de la skin/personaje.
	phase_lock = 0               # sin enfriamiento: lo limita el diseño de cada habilidad
	if spawning:
		# La fase de selección ya está activa, no es una transformación en combate.
		guard_meter = float(data.slots.escudo.meter)
		flash = 0
		queue_redraw()
	else:
		_snd("phase_change")
		guard_meter = minf(guard_meter, float(data.slots.escudo.meter))
		flash = 10
		var label: String = "BASE" if id == "base" else str(data.get("phase_name", id)).to_upper()
		if fight != null:
			fight.add_spark(Vector2(pos.x, pos.y - data.h * 0.6), data.color, 1.8, label)
			fight.log_line("J%d cambia a fase %s" % [index, id])
	return true


func reset_round(start_pos: Vector2, face: int) -> void:
	if saitama_growth != null:
		saitama_growth.reset()
	_palito_signature = Vector3(-1.0, -1.0, -1.0)
	palito_damage_bonus = 0.0
	entrance_frame = -1
	# Soltar un anclaje de la ronda anterior antes de cualquier reposición.
	status.erase("webbed")
	_webbed_integrating = false
	state = S.IDLE
	_defeat_active = false
	_defeat_native = false
	_defeat_elapsed = 0
	rotation = 0.0
	_clear_mirror()
	random_phase_active = false
	lift_ticks = 0
	npc_focus = {}
	phase_remaining = 0
	phase_protection = 0
	round_protection = int(base_data.get("round_protection_ticks", 0))
	revive_used = false
	revive_grace = 0
	revive_at = -10000
	flying = false
	_flight_visual_lean = 0.0
	_lift_taps = 0
	_drop_taps = 0
	_tap_left = 0
	_down_prev = false
	_heat_hold = false
	_heat_frame = -1
	_beam_last_frame = -1
	_energy_beam_ticks = 0
	_carry = 0
	_drive = Vector2.ZERO
	restore_copied_skill()
	data = base_data
	_randomize_cycle_slots()
	if base_data.get("skin_combat_geometry", false) or skin.has("combat_geometry") or visual_original_skin.has("combat_geometry"):
		visual_original_skin = {}
	skin = base_skin
	visual_level = 0
	visual_style = ""
	visual_tint = Color.WHITE
	visual_scale = 1.0
	phase_id = "base"
	phase_lock = 0
	last_cast_slot = ""
	last_cycle_attack = {}
	restore_visual()
	if runner != null:
		runner.reset()
	pos = start_pos
	vel = Vector2.ZERO
	facing = face
	state = S.IDLE
	_look = 0
	max_health = base_data.health
	health = max_health
	energy = 0.0
	attack = null
	stun = 0
	guard_meter = data.slots.escudo.meter
	guard_frames = 0
	cooldowns.clear()
	buffer.clear()
	status.clear()
	jump_buf = 0
	drop_through_t = 0
	air_jumps = 0
	combo_taken = 0
	invuln = 0
	flash = 0
	combo_display = 0
	combo_t = 0
	dash_t = 0
	dash_cd = 0
	dash_dir = face
	aim_input = Vector2.ZERO
	aim_guide = false
	attack_aim = Vector2.ZERO
	guard_break_t = 0
	counter_riposte = false
	counter_mult_active = 1.0
	hp_history.clear()
	sync_node()


func sync_node() -> void:
	# Solo presentación: inclina suavemente la pose según su desplazamiento real,
	# incluso cuando retrocede mirando al rival. No modifica posición ni hitboxes.
	var target_lean := clampf(vel.x * float(facing) / maxf(float(data.get("speed", 1.0)), 0.1), -1.0, 1.0) if flying else 0.0
	_flight_visual_lean = lerpf(_flight_visual_lean, target_lean, 0.18)
	if _defeat_active:
		_apply_defeat_transform()
	else:
		transform = Transform2D(0.0, Vector2(float(facing), visual_scale), 0.0, pos)
	if state != _last_state or (state == S.ATTACK and slot_in_use != _last_slot):
		_last_state = state
		_last_slot = slot_in_use
		state_t = 0
		if not skin.get("rig", {}).is_empty():
			_begin_rig_transition()
	else:
		state_t += 1
	_tick_rig_transition()
	# En las TVs, una hoja plana sin overlays conserva los comandos hasta
	# que realmente cambie el cuadro. La posición/facing se actualizan arriba
	# en todos los ticks; ataques, rig, efectos, estados y vuelo siguen a 60 Hz.
	if not Game.tv_performance_enabled() or _tv_sprite_needs_redraw():
		queue_redraw()


func _tv_sprite_needs_redraw() -> bool:
	if str(data.get("visual_mode", "")) != "assets" or state not in [S.IDLE, S.WALK, S.AIR] or flying or _defeat_active \
			or not skin.get("body_parts", []).is_empty() or bool(skin.get("body_parts_hide_base", false)) \
			or form_character_id() in ["metamorfo", "operador", "sellador"] or not status.is_empty() \
			or flash > 0 or dash_t > 0 or guard_break_t > 0 or revive_at >= 0 or lift_ticks > 0 \
			or round_protection > 0 or visual_level > 0 or visual_style != "" or not copy_head_art.is_empty() \
			or (randomized_copy and borrowed_aura.a > 0) or (fight != null and fight.freeze_t > 0):
		_tv_sprite_draw_key.clear()
		return true
	var anims: Dictionary = skin.get("anims", {})
	var anim = anims.get("walk" if state == S.WALK else ("air" if state == S.AIR else "idle"), anims.get("idle"))
	if anim == null or anim.get("tex") == null:
		_tv_sprite_draw_key.clear()
		return true
	var n := maxi(1, int(anim.frames))
	var frame := int(float(state_t) * float(anim.fps) / 60.0)
	frame = frame % n if anim.loop else mini(frame, n - 1)
	var key: Array = [state, anim.tex.get_instance_id(), frame, skin.scale, skin.anchor,
		skin.tint, visual_tint, data.w, data.h, anim.fw, anim.fh]
	var changed := key != _tv_sprite_draw_key
	if changed:
		_tv_sprite_draw_key = key
	return changed


func _snd(event: String, variant: String = "") -> void:
	if fight != null and fight.has_method("play_sound"):
		fight.play_sound(self, event, variant)


# ================================================================ consultas

## Postura de contraataque: mientras dura la ventana de preparación de un ataque
## con 'counter', un golpe recibido se anula y se convierte en la respuesta.
func is_countering() -> bool:
	if state != S.ATTACK or attack == null or counter_riposte:
		return false
	var win: int = mini(int(attack.get("counter", 0)), int(attack.startup))
	return win > 0 and atk_frame <= win


func trigger_counter() -> void:
	counter_riposte = true
	counter_mult_active = float(attack.get("counter_mult", 2.0))
	atk_frame = int(attack.startup)    # el siguiente tick libera el golpe
	invuln = maxi(invuln, 8)


## Deshace daño reciente: recupera la vida que tenía hace 'seconds' segundos,
## hasta 'max_frac' de la vida máxima, y limpia los estados negativos propios.
func rewind_health(seconds: float, max_frac: float) -> float:
	var healed := 0.0
	if not hp_history.is_empty():
		var back: int = maxi(1, int(round(seconds * 60.0 / float(HIST_STEP))))
		var idx: int = maxi(0, hp_history.size() - back)
		var target: float = hp_history[idx]
		healed = clampf(target - health, 0.0, max_frac * max_health)
		health = minf(max_health, health + healed)
	for n in NEGATIVE_STATUS:
		status.erase(n)
	if fight != null:
		fight.add_spark(pos + Vector2(0, -data.h * 0.6), Color("#fff2c2"), 1.2, "REVISIÓN +%d" % int(round(healed)))
	return healed


func is_active() -> bool:
	if state != S.ATTACK or attack == null:
		return false
	return atk_frame > attack.startup and atk_frame <= attack.startup + attack.active


## Devuelve cada zona anatómica en coordenadas globales, espejada según la orientación.
func hurtbox_parts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var specs: Array = data.get("hurtboxes", [])
	# La geometría efectiva se calculó al seleccionar la skin/formar la fase.
	# Un disfraz temporal que solo trae arte no altera las cajas de combate.
	var logical_skin := skin
	if skin.has("combat_geometry") and not visual_original_skin.is_empty():
		logical_skin = visual_original_skin
	if not data.get("skin_combat_geometry", false) and not logical_skin.has("combat_geometry") and bool(logical_skin.get("hurtboxes_custom", false)):
		specs = logical_skin.get("hurtboxes", specs)
	if specs.is_empty():
		out.append({"part": "body", "rect": Rect2(pos.x - data.w * 0.5, pos.y - data.h, data.w, data.h)})
		return out
	for spec in specs:
		var w := float(spec.get("w", data.w))
		var x := float(spec.get("x", -data.w * 0.5))
		var world_x := pos.x + x if facing >= 0 else pos.x - x - w
		var rect := Rect2(Vector2(world_x, pos.y + float(spec.get("y", -data.h))), Vector2(w, float(spec.get("h", data.h))))
		out.append({"part": str(spec.get("part", "body")), "rect": rect})
	return out


## Compatibilidad: caja envolvente para sistemas antiguos que necesitan una sola área.
func hurtbox() -> Rect2:
	var parts := hurtbox_parts()
	if parts.is_empty():
		return Rect2(pos.x - data.w * 0.5, pos.y - data.h, data.w, data.h)
	var result: Rect2 = parts[0].rect
	for i in range(1, parts.size()):
		result = result.merge(parts[i].rect)
	return result


func hurtbox_intersects(box: Rect2) -> bool:
	for part in hurtbox_parts():
		if box.intersects(part.rect):
			return true
	return false


## La guardia normal de suelo se amplía únicamente al vuelo activo.
func can_guard_here() -> bool:
	# Saltar o caer no equivale a volar. Solo el vuelo activo amplía la guardia.
	return flying or grounded()


## Guardia anclada opcional, también durante el vuelo activo.
## Se desactiva al soltarla, vaciar el medidor, sellarla o salir de GUARD.
func guard_anchored() -> bool:
	return state == S.GUARD and guard_meter > 0.0 and not status.has("seal") and bool(data.get("slots", {}).get("escudo", {}).get("anchor", false))


## Inmovilización horizontal de la telaraña, independiente de guardia.
func is_webbed() -> bool:
	return state != S.KO and status.has("webbed")


func motion_locked() -> bool:
	return guard_anchored() or is_webbed()


func grounded() -> bool:
	var custom_ground := fight != null and bool(fight.stage.get("custom_ground", false))
	var on_main_ground := false if custom_ground else pos.y >= Game.GROUND_Y - 0.01
	if fight != null and bool(fight.stage.get("pit_edges", false)) and not custom_ground:
		on_main_ground = on_main_ground and pos.y <= Game.GROUND_Y + 0.01 and pos.x >= Game.STAGE_LEFT and pos.x <= Game.STAGE_RIGHT
	var on_segment: bool = false
	if custom_ground:
		on_segment = bool(fight.is_on_ground_segment(self))
	return on_main_ground or on_segment or (fight != null and (fight.is_on_platform(self) or fight.is_on_solid_block(self)))


func reach(slot: String) -> float:
	var a = data.slots[slot]
	if a.has("beam_config"):
		return float(a.beam_config.range) + float(a.beam_config.origin_x)
	if bool(a.get("beam", false)):
		return 1400.0
	if a.kind == "projectile":
		return 700.0
	if a.kind == "spawn":
		return float(a.spawn.x) + 250.0
	return a.hitbox.position.x + a.hitbox.size.x


func can_use(slot: String) -> bool:
	if slot == "ulti" and not Game.ultimates and not Game.tutorial_active:
		return false
	if is_webbed():
		return false
	var a = data.slots.get(slot)
	if a == null:
		return false
	if a.has("random_roster") and (mirror_active or _roster_candidates().is_empty()):
		return false
	if a.has("random_phase") and _random_phase_choices(a).is_empty():
		return false
	if cooldowns.get(slot, 0) > 0:
		return false
	if status.has("silence") and slot != "escudo":
		return false
	if status.has("seal") and slot == "escudo":
		return false
	return energy + 0.000001 >= float(a.beam_config.energy_per_tick) if a.get("beam_config", {}).has("energy_per_tick") else energy >= a.cost


func slow_mult() -> float:
	var m := 1.0
	if status.has("slow"):
		m -= minf(0.95, status.slow.k)
	var haste := float(status.haste.k) if status.has("haste") else 0.0
	if fight != null:
		haste = maxf(haste, fight.domain_effect(self, "haste"))
	m += minf(10.0, haste)
	return m


## Saitama gana barra de súper un 25% más lento. La barra es energía
## compartida: costes, gasto, porcentajes restaurados y asignaciones de
## tutorial/ronda quedan intactos; solo se escala la ganancia positiva.
func gain_energy(amount: float) -> void:
	var gain_scale := 0.75 if saitama_growth != null and str(base_data.get("id","")) == "saitama" and not mirror_active and amount > 0.0 else 1.0
	energy = clampf(energy + amount * gain_scale, 0.0, energy_max)


func has_active_combat_growth() -> bool:
	return saitama_growth != null and not mirror_active and (str(base_data.get("id","")) == "saitama" or (str(base_data.get("id","")) == "garou" and phase_id == "cosmic"))


## No se copia, no se disipa y no se acumula; pertenece al asalto del Saitama real.
func has_saitama_comeback() -> bool:
	return str(base_data.get("id", "")) == "saitama" and has_active_combat_growth() and saitama_growth.comeback_active


func rival_damage_factor(attacker: Fighter) -> float:
	return 0.55 if has_saitama_comeback() and is_instance_valid(attacker) and attacker != self and attacker.index != index else 1.0


func sync_saitama_growth(advance: bool = false) -> void:
	if not has_active_combat_growth() or state == S.KO or health <= 0.0 or not is_instance_valid(opp):
		return
	saitama_growth.sync(opp, max_health, advance)


## Multiplicador del daño que inflige (estado "might").
func out_mult() -> float:
	var might := float(status.might.k) if status.has("might") else 0.0
	if fight != null:
		might = maxf(might, fight.domain_effect(self, "might"))
	return (1.0 + might) * float(borrowed_stats.get("damage_factor", 1.0))


## Multiplicador del daño que recibe (estado "armor": reduce hasta un 80 %).
func in_mult() -> float:
	var armor := float(status.armor.k) if status.has("armor") else 0.0
	if fight != null:
		armor = maxf(armor, fight.domain_effect(self, "armor"))
	return maxf(0.0, 1.0 - armor)


# ================================================================ entrada

func record_input(inp: Dictionary) -> void:
	for k in ACT_SLOT.keys():
		if inp.get(k, false):
			buffer[ACT_SLOT[k]] = BUFFER_FRAMES
	if inp.get("jump", false):
		jump_buf = 6
	var next_aim: Vector2 = inp.get("aim", Vector2.ZERO)
	# Al soltar el stick derecho se vuelve a disparar de frente.
	aim_input = next_aim.normalized() if next_aim.length() > Controls.AIM_DEADZONE else Vector2.ZERO
	aim_guide = bool(inp.get("aim_stick", false)) and aim_input != Vector2.ZERO


# ================================================================ tick

## Pose de presentación (pantalla VS): no avanza la simulación ni gasta recursos.
func demo_step(mode: String, frame: int) -> void:
	entrance_frame = maxi(0, frame) if mode == "intro" else -1
	anim_t += 1
	state_t += 1
	vel = Vector2.ZERO
	match mode:
		"walk":
			attack = null
			state = S.WALK
		"air":
			attack = null
			state = S.AIR
		"guard":
			attack = null
			state = S.GUARD
		"attack":
			var a = data.slots.get("ataque_1")
			if a != null:
				attack = a
				slot_in_use = "ataque_1"
				state = S.ATTACK
				atk_frame = frame
			else:
				attack = null
				state = S.IDLE
		_:
			attack = null
			state = S.IDLE
	_tick_rig_transition()
	sync_node()
	queue_redraw()


## Avanza únicamente la presentación visual mientras este luchador está congelado.
## No ejecuta IA, scripts, estados, física, cooldowns ni lógica de combate.
func tick_frozen_visual() -> void:
	anim_t += 1
	state_t += 1
	_tick_rig_transition()
	queue_redraw()


func tick(inp: Dictionary) -> void:
	anim_t += 1
	_look = input_side(inp)
	if state == S.GUARD and _look != 0:
		facing = _look # con el escudo arriba también se puede girar
	if anim_t % HIST_STEP == 0 and state != S.KO:
		hp_history.append(health)
		if hp_history.size() > HIST_MAX:
			hp_history.pop_front()
	if training_dummy:
		health = max_health
		state = S.IDLE
		attack = null
		vel = Vector2.ZERO
		pos = training_anchor
		sync_node()
		return
	if flash > 0:
		flash -= 1
	if invuln > 0:
		invuln -= 1
	if revive_grace > 0:
		revive_grace -= 1
	if combo_t > 0:
		combo_t -= 1
	if phase_protection > 0:
		phase_protection -= 1
	if roster_mirror_t > 0:
		roster_mirror_t -= 1
		if roster_mirror_t == 0:
			end_roster_mirror()
	if phase_remaining > 0 and state != S.KO:
		phase_remaining -= 1
		if phase_remaining == 0:
			if random_phase_active:
				finish_random_phase()
			else:
				set_phase("base")
	if phase_lock > 0:
		phase_lock -= 1
	if visual_timer > 0:
		visual_timer -= 1
		if visual_timer <= 0:
			visual_level = 0
			visual_style = ""
			visual_tint = Color.WHITE
			visual_scale = 1.0
	if disguise_timer > 0:
		disguise_timer -= 1
		if disguise_timer <= 0 and not visual_original_skin.is_empty():
			skin = visual_original_skin
			_reset_rig_pose()
			visual_original_skin = {}
	if copied_slot_timer > 0:
		copied_slot_timer -= 1
		if copied_slot_timer <= 0:
			restore_copied_skill()
	if dash_cd > 0:
		dash_cd -= 1
	if drop_through_t > 0:
		drop_through_t -= 1
	if guard_break_t > 0:
		guard_break_t -= 1
	_tick_status()
	# Recuperación pasiva: la vida y la energía suben gradualmente durante el combate.
	if state != S.KO:
		health = minf(max_health, health + max_health * 0.00005)
		if not uses_energy_beam() or atk_frame > int(attack.startup + attack.active):
			gain_energy(energy_max * 0.00025)
	if runner != null and state != S.KO:
		runner.tick()
	if borrowed_runner != null and borrowed_started and state != S.KO:
		borrowed_runner.tick()
	if borrowed_phase_t > 0:
		borrowed_phase_t -= 1
		if borrowed_phase_t == 0:
			_restore_borrowed_stats()
			borrowed_phase_id = "base"
			borrowed_aura = Color.TRANSPARENT
			if borrowed_runner != null:
				borrowed_runner.borrowed_phase = "base"
	if _using_heat() and attack.get("_copy_heat", false):
		_heat_hold = bool(inp.get(str(SLOT_ACT.get(slot_in_use, "ulti")) + "_hold", inp.get(str(SLOT_ACT.get(slot_in_use, "ulti")), false)))
	for s in cooldowns.keys():
		if cooldowns[s] > 0:
			cooldowns[s] -= 1
	for s in buffer.keys():
		buffer[s] -= 1
		if buffer[s] <= 0:
			buffer.erase(s)
	if jump_buf > 0 and not inp.get("jump", false):
		jump_buf -= 1

	if is_webbed():
		# Mantener estados/cooldowns/curación normales, descartar inputs
		# acumulados y bajar al suelo sin desplazamiento horizontal.
		buffer.clear()
		jump_buf = 0
		flying = false
		dash_t = 0
		state = S.IDLE if grounded() else S.AIR
		stun = 0
		combo_taken = 0
		_webbed_integrating = true
		_integrate()
		_webbed_integrating = false
		guard_meter = minf(data.slots.escudo.meter, guard_meter + data.slots.escudo.regen)
		return

	if form_character_id() == "superman" or data.get("flight", false):
		_flight_input(inp)
	match state:
		S.KO:
			_tick_ko()
		S.HIT:
			_tick_hit()
		S.ATTACK:
			_tick_attack(inp)
		S.GUARD:
			_tick_guard(inp)
		_:
			_tick_free(inp)
	_integrate()
	if state != S.GUARD:
		guard_meter = minf(data.slots.escudo.meter, guard_meter + data.slots.escudo.regen)


func _tick_free(inp: Dictionary) -> void:
	var on_ground := grounded()
	if on_ground:
		air_jumps = 0
	if dash_t > 0:
		dash_t -= 1
		vel.x = float(dash_dir) * data.speed * 2.8
		state = S.WALK if on_ground else S.AIR
		if dash_t <= 0:
			vel.x *= 0.55
		return
	if _look != 0:
		facing = _look
	elif opp != null and (on_ground or not npc_focus.is_empty()):
		facing = focus_side()
	if _try_attacks():
		return
	if bool(inp.get("dash", false)) and dash_cd <= 0:
		var dash_input := clampf(float(inp.get("move", 0.0)), -1.0, 1.0)
		dash_dir = int(signf(dash_input)) if absf(dash_input) > 0.1 else facing
		facing = dash_dir
		dash_t = 10
		dash_cd = 42
		vel.x = float(dash_dir) * data.speed * 2.8
		state = S.WALK if on_ground else S.AIR
		_snd("dash")
		return
	if can_guard_here() and inp.get("shield", false) and guard_meter > 5.0 and not status.has("seal"):
		state = S.GUARD
		guard_frames = 0
		if guard_anchored():
			vel = Vector2.ZERO
		else:
			vel.x = 0.0
		_snd("escudo")
		return
	if on_ground and jump_buf > 0 and bool(inp.get("down", false)) and fight != null and (fight.is_on_platform(self) or (bool(fight.stage.get("custom_ground", false)) and fight.is_on_ground_segment(self))):
		drop_through_t = 14
		pos.y += 2.0
		vel.y = 2.0
		state = S.AIR
		jump_buf = 0
		on_ground = false
	elif on_ground and jump_buf > 0:
		vel.y = -float(data.jump)
		_snd("jump")
		state = S.AIR
		jump_buf = 0
		on_ground = false
	elif not on_ground and jump_buf > 0 and air_jumps < 1:
		vel.y = -float(data.jump) * 0.85
		air_jumps += 1
		jump_buf = 0
		_snd("jump")
		state = S.AIR
	var mv := clampf(float(inp.get("move", 0.0)), -1.0, 1.0)
	var spd: float = data.speed * slow_mult()
	if on_ground:
		# Solo la marcha libre: el salto, dash, vuelo y demás estados usan speed.
		if data.has("ground_speed"):
			spd = float(data.ground_speed) * slow_mult()
		vel.x = mv * spd
		state = S.WALK if absf(mv) > 0.1 else S.IDLE
	else:
		vel.x = lerpf(vel.x, mv * spd, 0.2)


func _try_attacks() -> bool:
	for slot in ["ulti", "ataque_3", "ataque_2", "ataque_1"]:
		if buffer.has(slot) and can_use(slot):
			buffer.erase(slot)
			start_attack(slot)
			return true
	return false


# Selecciona la próxima variante antes de que la IA o can_use consulten
# su coste, alcance y tipo. Cada sorteo es independiente, incluida la primera.
func _set_cycle_variant(slot: String, a: Dictionary, index_value: int, normal_index: int = 0) -> void:
	var cycle: Array = a.cycle
	var next_attack: Dictionary = cycle[index_value].duplicate(true)
	next_attack["cycle"] = cycle
	next_attack["_cycle_index"] = index_value
	next_attack["cycle_mode"] = a.get("cycle_mode", "ordered")
	if next_attack.cycle_mode == "ordered_bonus":
		next_attack["cycle_bonus_chance"] = a.cycle_bonus_chance
		next_attack["_cycle_normal_index"] = normal_index
	if a.has("cycle_weights"):
		next_attack["cycle_weights"] = a.cycle_weights
	var next_data: Dictionary = data.duplicate(false)
	var next_slots: Dictionary = data.slots.duplicate(false)
	next_slots[slot] = next_attack
	next_data["slots"] = next_slots
	data = next_data


func _roll_cycle(a: Dictionary) -> int:
	var weights: Array = a.get("cycle_weights", [])
	if weights.size() != a.cycle.size():
		return fight.rng.randi_range(0, a.cycle.size() - 1) if fight != null else randi_range(0, a.cycle.size() - 1)
	var total := 0
	for weight in weights:
		total += int(weight)
	var roll: int = fight.rng.randi_range(1, total) if fight != null else randi_range(1, total)
	for i in range(weights.size()):
		roll -= int(weights[i])
		if roll <= 0:
			return i
	return weights.size() - 1


# Only a new offer rolls the bonus. Merely checking can_use, reach, UI
# or AI never consumes the RNG and never advances the normal sequence.
func _roll_ordered_bonus(a: Dictionary, normal_index: int) -> int:
	var chance := float(a.cycle_bonus_chance)
	var draw: float = fight.rng.randf() if fight != null else randf()
	return a.cycle.size() - 1 if chance >= 1.0 or draw < chance else normal_index


func _randomize_cycle_slots() -> void:
	for slot in CharDB.ATTACK_SLOTS:
		var a: Dictionary = data.slots.get(slot, {})
		var options: Array = a.get("cycle", [])
		if options.is_empty():
			continue
		match str(a.get("cycle_mode", "ordered")):
			"random":
				_set_cycle_variant(slot, a, _roll_cycle(a))
			"ordered_bonus":
				_set_cycle_variant(slot, a, _roll_ordered_bonus(a, 0), 0)


func start_attack(slot: String) -> void:
	if is_webbed():
		return
	if fight != null:
		fight.cancel_cinematic_interrupt(self)
	var a: Dictionary = data.slots[slot].duplicate(true)
	last_cycle_attack = {}
	var cycle: Array = a.get("cycle", [])
	if not cycle.is_empty():
		var next_index := (int(a.get("_cycle_index", 0)) + 1) % cycle.size()
		var normal_index := 0
		match str(a.get("cycle_mode", "ordered")):
			"random":
				next_index = _roll_cycle(a)
			"ordered_bonus":
				normal_index = int(a.get("_cycle_normal_index", 0))
				# A bonus uses the offer but not the next normal punch.
				if int(a.get("_cycle_index", 0)) != cycle.size() - 1:
					normal_index = (normal_index + 1) % (cycle.size() - 1)
				next_index = _roll_ordered_bonus(a, normal_index)
		_set_cycle_variant(slot, a, next_index, normal_index)
		a.erase("cycle")
		a.erase("_cycle_index")
		a.erase("cycle_mode")
		a.erase("cycle_weights")
		a.erase("cycle_bonus_chance")
		a.erase("_cycle_normal_index")
		last_cycle_attack = a.duplicate(true)
	_heat_frame = -1
	_beam_last_frame = -1
	_energy_beam_ticks = 0
	if slot == "ataque_1":
		attack1_is_kick = _attack1_next_kick
		_attack1_next_kick = not _attack1_next_kick
	elif slot == "ataque_2" and not a.has("beam_config"):
		a.color = Color("#ff4058") if index == 1 else Color("#369bff")
	elif slot == "ataque_3" and not a.has("beam_config"):
		a.color = Color("#a855f7")
	# El potencial se muestrea al lanzar la habilidad; una fase rival que
	# acaba de cambiar se ve antes del siguiente golpe. La copia de ataque
	# recibe el extra, jamás las ranuras canónicas. El súper queda intacto.
	if has_active_combat_growth() and fight != null and fight.phase == "fight":
		sync_saitama_growth(false)
		saitama_growth.add_to_move(a, slot)
	# A summoned companion or projectile may outlive the Omnitrix form.
	if roster_mirror_t > 0 or random_phase_active:
		var art_key := str(a.get("visual_key", slot))
		if a.kind == "spawn":
			var art: Dictionary = skin.get("entities", {})
			a["_copy_entity_anim"] = art.get(art_key, art.get(slot, null))
			a["_copy_entity_art"] = art.duplicate(false)
			a["_copy_source_slot"] = slot
		elif a.kind == "projectile":
			var art: Dictionary = skin.get("projectiles", {})
			a["_copy_projectile_anim"] = art.get(art_key, art.get(slot, null))
	if a.get("spawn", {}).get("domain", false) and fight != null:
		a["_domain_cast_tick"] = fight.tick_count
	attack = a
	beam_cast_serial += 1
	last_cast_slot = slot
	attack_aim = aim_input
	attack_aimed = aim_guide
	slot_in_use = slot
	atk_frame = 0
	atk_hits = 0
	atk_last_hit = -999
	atk_connected = false
	energy -= a.cost
	state = S.ATTACK
	# Único momento que interrumpe una voz de ataque anterior: otro lanzamiento
	# real del mismo luchador (incluido un combo o una nueva definitiva).
	if fight != null and fight.sfx != null:
		fight.sfx.begin_attack_audio(get_instance_id())
	_snd("ataque_2" if a.get("_random_copy", false) else slot, "" if a.get("_random_copy", false) else str(a.get("visual_key", "")))
	_snd("attack_charge")
	if slot == "ulti" and not a.get("_random_copy", false):
		_snd("ultimate_charge")
	fight.fire(self, "cast", {"slot": slot, "attack_id": str(a.id)})
	if a.get("_random_copy", false) and borrowed_runner != null:
		borrowed_started = true
		borrowed_runner.fire("cast", {"slot": borrowed_source_slot, "attack_id": borrowed_attack_id})
		if a.get("_copy_motion", "") == "copy_truck" and fight.freezer == self:
			phase_protection = maxi(phase_protection, int(a.startup + a.active + a.recovery))
			borrowed_protection = true
	if grounded():
		vel.x = 0.0
	if _look != 0:
		facing = _look
	elif opp != null and (grounded() or not npc_focus.is_empty()):
		facing = focus_side()


func _tick_attack(inp: Dictionary = {}) -> void:
	if _using_heat():
		_tick_heat()
		return
	if _carry > 0:
		atk_frame += 1
		return
	var a = attack
	var energy_beam := uses_energy_beam()
	var first_emission := true
	if energy_beam and atk_frame <= int(a.startup + a.active):
		var action := str(SLOT_ACT.get(slot_in_use, "ulti"))
		var held := bool(inp.get(action + "_hold", inp.get(action, false)))
		var rate: float = float(a.beam_config.energy_per_tick)
		if not held:
			if atk_frame <= int(a.startup):
				_end_attack()
				return
			atk_frame = int(a.startup + a.active) + 1
		elif atk_frame >= int(a.startup):
			if energy + 0.000001 < rate:
				energy = 0.0
				atk_frame = int(a.startup + a.active) + 1
			else:
				energy = maxf(0.0, energy - rate)
				first_emission = _energy_beam_ticks == 0
				_energy_beam_ticks += 1
				atk_frame = mini(atk_frame + 1, int(a.startup + a.active))
		else:
			atk_frame += 1
	else:
		atk_frame += 1
	# La puntería de un disparo se puede corregir hasta el momento de soltarlo.
	if str(a.get("kind", "")) == "projectile" and atk_frame <= int(a.startup) and aim_input.length() > 0.2:
		attack_aim = aim_input
		attack_aimed = aim_guide
		if absf(aim_input.x) > 0.2:
			facing = 1 if aim_input.x > 0.0 else -1
	if uses_continuous_beam():
		var horizontal := aim_input.x if aim_input.length() > 0.08 else _beam_target().x - pos.x
		if absf(horizontal) > 0.08:
			facing = 1 if horizontal > 0.0 else -1
		# Mantener el último cuadro de emisión mientras exista contacto real.
		# Al romperse el choque, el ataque retoma su recuperación original.
		if not energy_beam and fight != null and atk_frame == int(a.startup + a.active) + 1:
			atk_frame -= 1
			if not fight.beam_clash_holds(self):
				atk_frame += 1
	if a.has("arc_slam") and (atk_hits > 0 or atk_frame > a.startup + a.active):
		# Sin captura se omiten los cuadros del vuelo y el impacto.
		atk_frame = maxi(atk_frame, a.startup + a.active + a.arc_slam.frames)
	if atk_frame == a.startup + 1 and first_emission:
		if a.has("random_phase"):
			_snd("attack_release")
			if slot_in_use == "ulti" and not a.get("_random_copy", false):
				_snd("ultimate_release")
			if begin_random_phase(a):
				if a.get("_random_copy", false):
					cooldowns[slot_in_use] = float(a.get("cooldown", 0.0))
				attack = null
				attack_aim = Vector2.ZERO
				state = S.IDLE if grounded() else S.AIR
				return
		if a.has("random_roster") and not a.get("_random_copy", false):
			_snd("attack_release")
			_snd("ultimate_release")
			if begin_roster_mirror(int(a.random_roster.duration)):
				attack = null
				attack_aim = Vector2.ZERO
				state = S.IDLE if grounded() else S.AIR
				return
		if a.has("mirror_stats"):
			if a.get("_random_copy", false):
				_apply_borrowed_mirror_stats(float(a.mirror_stats.boost))
			elif begin_mirror(opp, float(a.mirror_stats.boost)):
				# La transformación ya reservó el coste de la ulti. No se
				# aplica enfriamiento a la nueva ranura ni se hereda el golpe.
				attack = null
				attack_aim = Vector2.ZERO
				state = S.IDLE if grounded() else S.AIR
				return
		_snd("attack_release")
		if slot_in_use == "ulti" and not a.get("_random_copy", false):
			_snd("ultimate_release")
		if a.kind == "projectile":
			_snd("projectile_spawn")
		elif a.kind == "spawn":
			_snd("entity_spawn")
		# Domain buffs are resolved spatially by the engine, never leaked into normal statuses.
		if not a.get("spawn", {}).get("domain", false):
			for e in a.get("self_effects", []):
				add_status(e.type, e.duration, e.strength)
		if float(a.get("rewind", 0.0)) > 0.0:
			rewind_health(float(a.rewind), float(a.get("rewind_heal", 0.35)))
		if a.get("timestop", 0) > 0 and not a.has("ultimate_special"):
			fight.start_timestop(self, a.timestop)
		if a.get("_random_copy", false) and str(a.get("_copy_phase", "")) != "":
			apply_borrowed_phase(str(a._copy_phase))
		elif str(a.get("phase", "")) != "":
			set_phase(str(a.phase))
		if a.has("ultimate_special") and a.ultimate_special != "serious_punch":
			fight.release_ultimate_special(self, a)
		elif a.kind == "projectile":
			fight.spawn_projectile(self, a)
		elif a.kind == "spawn":
			fight.spawn_entity(self, a)
	if bool(a.get("lunge_stop_on_hit", false)) and atk_connected:
		vel.x = 0.0 # ya hubo contacto; no volver a empujar durante la animación
	elif atk_frame > a.startup and atk_frame <= a.startup + a.active and a.lunge != 0.0:
		vel.x = facing * a.lunge
	elif grounded():
		vel.x *= (fight.stage_friction if fight != null else FRICTION)
	# Cancelación al conectar: permite encadenar hacia una ranura superior.
	if atk_connected and atk_frame > a.startup:
		var cur := CANCEL_ORDER.find(slot_in_use)
		for i in range(cur + 1, CANCEL_ORDER.size()):
			var s: String = CANCEL_ORDER[i]
			if buffer.has(s) and can_use(s):
				cooldowns[slot_in_use] = float(a.get("cooldown", 0.0))
				buffer.erase(s)
				start_attack(s)
				return
	if atk_frame >= a.startup + a.active + a.recovery and (not energy_beam or not is_active()):
		_end_attack()


func _end_attack() -> void:
	_heat_frame = -1
	counter_riposte = false
	counter_mult_active = 1.0
	if attack != null:
		# El bocado no hereda su propio enfriamiento en la ranura copiada;
		# una habilidad ya caducada tampoco altera el nuevo bocado.
		if not (randomized_copy and copied_slot == slot_in_use and attack.has("copy_on_hit")) and not (attack.get("_random_copy", false) and (not randomized_copy or str(attack.id) != str(data.slots.get(slot_in_use, {}).get("id", "")))):
			cooldowns[slot_in_use] = float(attack.get("cooldown", 0.0))
		# Solo penaliza fallos confirmados de CPU; un proyectil puede impactar
		# después de que termine la animación de lanzamiento.
		if not atk_connected and str(attack.get("kind", "melee")) != "projectile" and fight != null and AITraining != null:
			var is_cpu: bool = (fight.brain != null and fight.f2 == self) or (fight.brain1 != null and fight.f1 == self)
			if is_cpu:
				var opponent: Fighter = fight.f2 if fight.f1 == self else fight.f1
				AITraining.observe_attack(self, opponent, slot_in_use, 0.0, "miss")
	if fight != null and fight.sfx != null:
		fight.sfx.stop_owner(get_instance_id())
	attack = null
	attack_aim = Vector2.ZERO
	state = S.IDLE if grounded() else S.AIR


func _tick_hit() -> void:
	stun -= 1
	if grounded():
		vel.x *= 0.85
	if stun <= 0:
		combo_taken = 0
		state = S.IDLE if grounded() else S.AIR


func _tick_guard(inp: Dictionary) -> void:
	guard_frames += 1
	if guard_anchored():
		vel = Vector2.ZERO
		# Sin prolongar un combo indefinidamente sobre una guardia no aturdida.
		stun = 0
		combo_taken = 0
	else:
		vel.x *= 0.8
	if not can_guard_here() or not inp.get("shield", false) or guard_meter <= 0.0 or status.has("seal"):
		state = S.AIR if flying or not grounded() else S.IDLE
		guard_frames = 0


## Devuelve el rectángulo local de los píxeles visibles de una pose, sin
## incluir los márgenes transparentes del atlas. Los rigs usan su tamaño.
func _defeat_sprite_bounds(anim: Dictionary, last: bool) -> Rect2:
	if anim.is_empty() or int(anim.get("bounds_frames", 0)) != int(anim.get("frames", 0)):
		return Rect2(-data.w * 0.55, -data.h, data.w * 1.1, data.h)
	var used: Rect2 = Rect2(anim.get("last_bounds" if last else "first_bounds", Rect2i()))
	var size := Vector2(float(anim.fw), float(anim.fh))
	if not used.has_area() or used.size.is_equal_approx(size):
		return Rect2(-data.w * 0.55, -data.h, data.w * 1.1, data.h)
	var sc: float = skin.scale
	var origin := Vector2(-size.x * sc * 0.5, -size.y * sc) + Vector2(skin.anchor)
	return Rect2(origin + used.position * sc, used.size * sc)


## El ganador queda sin cambios. Toda derrota, también por tiempo o caída
## aérea, termina en una pose horizontal sobre la superficie del escenario.
## Si el paquete ya tiene una caída horizontal auténtica, la conservamos.
func begin_defeat_pose() -> void:
	status.erase("webbed")
	_defeat_active = true
	_defeat_elapsed = 0
	_defeat_duration = 24
	var ko_anim: Dictionary = skin.get("anims", {}).get("ko", {})
	var ko_bounds := _defeat_sprite_bounds(ko_anim, true)
	var native_ticks := ceili(float(maxi(0, int(ko_anim.get("frames", 1)) - 1)) * 60.0 / maxf(1.0, float(ko_anim.get("fps", 1))))
	_defeat_native = bool(skin.get("ko_result_animation", false)) and not ko_anim.is_empty() and not bool(ko_anim.get("loop", true)) and ko_bounds.size.x >= ko_bounds.size.y * 1.15 and native_ticks <= 75
	state = S.KO
	flying = false
	vel = Vector2.ZERO
	state_t = 0
	if _defeat_native:
		_defeat_bounds = ko_bounds
		_defeat_duration = maxi(24, native_ticks)
	else:
		var idle: Dictionary = skin.get("anims", {}).get("idle", {})
		_defeat_bounds = _defeat_sprite_bounds(idle, false)
		# Congela una pose erguida para no rotar dos veces dibujos/rigs KO.
		state = S.IDLE
		_reset_rig_pose()
		state = S.KO
	var safe_x: float = fight.stage_spawn_x(pos.x) if fight != null else clampf(pos.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	var floor_y: float = fight.stage_spawn_y(safe_x) if fight != null else Game.GROUND_Y
	if fight != null:
		var surface: float = fight.stage_surface_landing_y(self, pos.y - 1.0, floor_y)
		if surface >= 0.0:
			floor_y = surface
	_defeat_origin = Vector2(pos.x, minf(pos.y, floor_y))
	_defeat_floor = Vector2(safe_x - float(facing) * 10.0, floor_y)
	_apply_defeat_transform()
	queue_redraw()


func _apply_defeat_transform() -> void:
	var t := clampf(float(_defeat_elapsed) / float(maxi(1, _defeat_duration)), 0.0, 1.0)
	var angle := 0.0 if _defeat_native else -float(facing) * PI * 0.5 * smoothstep(0.0, 1.0, t)
	var min_x := INF
	var max_x := -INF
	var bottom := -INF
	var rect := _defeat_bounds
	for p in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var transformed := Vector2(p.x * float(facing), p.y * visual_scale).rotated(angle)
		min_x = minf(min_x, transformed.x)
		max_x = maxf(max_x, transformed.x)
		bottom = maxf(bottom, transformed.y)
	var target_y := _defeat_floor.y - bottom
	var px := lerpf(_defeat_origin.x, _defeat_floor.x, smoothstep(0.0, 1.0, t))
	var min_root := Game.STAGE_LEFT - min_x
	var max_root := Game.STAGE_RIGHT - max_x
	px = clampf(px, min_root, max_root) if min_root <= max_root else (Game.STAGE_LEFT + Game.STAGE_RIGHT - min_x - max_x) * 0.5
	var py := minf(lerpf(_defeat_origin.y, target_y, t*t), target_y)
	transform = Transform2D(angle, Vector2(float(facing), visual_scale), 0.0, Vector2(px, py))


## Avanza en paralelo a los diálogos. Nunca prolonga el menú ni simula daño.
func advance_result_ko_visual() -> void:
	if _defeat_active:
		if _defeat_elapsed >= _defeat_duration:
			return
		_defeat_elapsed += 1
		_apply_defeat_transform()
		queue_redraw()
		if not _defeat_native:
			return
	if state != S.KO or not bool(skin.get("ko_result_animation", false)):
		return
	var clip := _rig_clip()
	if not clip.is_empty() and not clip.loop:
		if state_t < int(clip.ticks):
			state_t += 1
			anim_t += 1
			_tick_rig_transition()
			queue_redraw()
		return
	var a: Dictionary = skin.get("anims", {}).get("ko", {})
	if a.is_empty() or bool(a.get("loop", true)):
		return
	var last_tick := ceili(float(maxi(0, int(a.frames) - 1)) * 60.0 / maxf(1.0, float(a.fps)))
	if state_t < last_tick:
		state_t += 1
		anim_t += 1
		queue_redraw()


func _tick_ko() -> void:
	if grounded():
		vel.x *= 0.8


func _integrate() -> void:
	if guard_anchored():
		# Mantiene el anclaje también en vuelo activo. Si pierde vuelo y suelo,
		# _tick_guard devuelve el control a AIR y la gravedad funciona.
		vel = Vector2.ZERO
		sync_node()
		return
	var origin := pos
	if lift_ticks > 0 and state == S.HIT:
		lift_ticks -= 1
		vel = Vector2.ZERO
		var elapsed := LIFT_TIME - lift_ticks
		if elapsed <= 20:
			pos.y -= minf(maxf(0.0, pos.y - 182.0), 11.0 * sin(PI * elapsed / 21.0))
		if fight != null:
			fight.resolve_solid_motion(self, origin)
		if lift_ticks == 0:
			vel = lift_velocity
		return
	if state == S.ATTACK and attack != null and attack.has("arc_slam"):
		if _carry > 0:
			return
		if is_active():
			if atk_frame == attack.startup + 1:
				var direction := Vector2(facing, 0)
				if flying and opp != null:
					# Fijar dirección al salir para que el objetivo pueda esquivar.
					direction = Vector2(facing * maxf(1.0, absf(opp.pos.x - pos.x)), opp.pos.y - pos.y).normalized()
				_arc_drive = direction * float(attack.arc_slam.speed)
			vel.x = _arc_drive.x
			if flying:
				pos.x = clampf(pos.x + vel.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
				pos.y = clampf(pos.y + _arc_drive.y, 182.0, Game.GROUND_Y - 20.0)
				if fight != null:
					fight.resolve_solid_motion(self, origin)
				sync_node()
				return
		elif atk_frame > attack.startup + attack.active:
			vel.x = 0.0
	if flying and state in [S.IDLE, S.AIR, S.WALK, S.ATTACK, S.GUARD] and _carry == 0:
		if state != S.ATTACK:
			if state != S.GUARD:
				state = S.AIR
			if opp != null:
				facing = look_side()
		if state == S.ATTACK and attack != null and is_active() and bool(attack.get("air_lunge", false)) and float(attack.lunge) != 0.0:
			# La embestida sustituye al control manual solamente en emisión.
			# Conserva la altitud y usa el mismo avance firmado que en suelo.
			vel = Vector2(0.0 if bool(attack.get("lunge_stop_on_hit", false)) and atk_connected else facing * float(attack.lunge), 0.0)
		else:
			vel = _drive * float(data.speed) * slow_mult()
		pos += vel
		pos.y = clampf(pos.y, 182.0, Game.GROUND_Y - 20.0)
		pos.x = clampf(pos.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
		if fight != null:
			fight.resolve_solid_motion(self, origin)
		sync_node()
		return
	var previous_y := pos.y
	vel.y += GRAVITY * (fight.stage_gravity if fight != null else 1.0)
	pos += vel
	if fight != null:
		fight.resolve_solid_motion(self, origin)
	if fight != null and vel.y >= 0.0 and drop_through_t <= 0:
		var surface_y: float = fight.stage_surface_landing_y(self, previous_y, pos.y)
		if surface_y >= 0.0:
			pos.y = surface_y
			vel.y = 0.0
			if state == S.AIR:
				state = S.IDLE
	var pit_edges := fight != null and bool(fight.stage.get("pit_edges", false))
	if pit_edges and pos.y > float(fight.stage.get("fall_y", 850.0)) and state != S.KO:
		if has_absolute_immunity():
			pos.x = fight.stage_spawn_x(pos.x)
			pos.y = fight.stage_spawn_y(pos.x)
			vel = Vector2.ZERO
			state = S.IDLE
			sync_node()
			return
		health = 0.0
		match str(fight.stage.get("scene", "")):
			"ocean": fight.emit_particles(Vector2(pos.x, 660.0), Color("#cdefff"), 40, 45, 8.0, 0.25)
			"quake": fight.emit_particles(Vector2(pos.x, 690.0), Color("#ff8a3d"), 30, 40, 8.0, 0.15)
		ko(-facing)
		return
	var inside_stage := pos.x >= Game.STAGE_LEFT and pos.x <= Game.STAGE_RIGHT
	if pos.y >= Game.GROUND_Y and (not pit_edges or (inside_stage and previous_y <= Game.GROUND_Y + 0.01)) and not bool(fight.stage.get("custom_ground", false) if fight != null else false):
		pos.y = Game.GROUND_Y
		if vel.y > 0.0:
			vel.y = 0.0
		if state == S.AIR:
			state = S.IDLE
	if not pit_edges or (fight != null and bool(fight.stage.get("walls", false))):
		pos.x = clampf(pos.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	sync_node()


# ================================================================ efectos recibidos

## Una fase puede declarar inmunidad absoluta durante toda su vigencia,
## incluidos ataques que normalmente saltan protecciones. También se hereda
## por las copias de forma, pero nunca al volver a la forma base.
func has_absolute_immunity() -> bool:
	if phase_id != "base":
		var source: Dictionary = mirror_source if mirror_active else base_data
		if source.get("phases", {}).get(phase_id, {}).get("absolute_immunity", false):
			return true
	if randomized_copy and borrowed_phase_id != "base" and borrowed_phase_t > 0:
		return bool(borrowed_source.get("phases", {}).get(borrowed_phase_id, {}).get("absolute_immunity", false))
	return false


func start_hit(stun_frames: int, v: Vector2) -> void:
	if round_protection > 0 or phase_protection > 0 or revive_grace > 0 or has_absolute_immunity():
		return
	if motion_locked():
		# El daño (incluso si ignora la guardia) se calcula aparte; no
		# desplazar ni forzar HIT durante anclaje o inmovilización.
		vel = Vector2.ZERO
		return
	if fight != null and state == S.ATTACK and attack != null:
		fight.cancel_cinematic_interrupt(self)
	_carry = 0
	counter_riposte = false
	counter_mult_active = 1.0
	_heat_frame = -1
	if fight != null and fight.sfx != null:
		fight.sfx.stop_owner(get_instance_id())
	dash_t = 0
	state = S.HIT
	lift_ticks = 0
	stun = stun_frames
	vel = v
	attack = null
	attack_aim = Vector2.ZERO
	guard_frames = 0
	buffer.clear()


func ko(dir: int) -> void:
	status.erase("webbed")
	lift_ticks = 0
	# Un solo intento por ronda, antes de despachar el KO. Incluye daño directo y periódico.
	var revive: Dictionary = mirror_source.get("revive", {}) if mirror_active else base_data.get("revive", {})
	if not revive_used and not revive.is_empty() and state != S.KO and health <= 0.0:
		revive_used = true
		if fight.rng.randf() < float(revive.chance):
			health = max_health * float(revive.fraction)
			revive_grace = int(revive.grace)
			invuln = maxi(invuln, revive_grace)
			for effect in NEGATIVE_STATUS:
				status.erase(effect)
			attack = null
			buffer.clear()
			vel = Vector2.ZERO
			_carry = 0
			state = S.IDLE if grounded() else S.AIR
			if pos.y > float(fight.stage.get("fall_y", 850.0)):
				pos.x = clampf(pos.x, Game.STAGE_LEFT, Game.STAGE_RIGHT)
				pos.y = fight.stage_spawn_y(pos.x)
				fight.resolve_solid_motion(self, pos)
				vel = Vector2.ZERO
				state = S.IDLE
			sync_node()
			revive_at = anim_t
			_snd("revive")
			if skin.get("effects", {}).get("revive", {}).is_empty():
				fight.emit_particles(pos - Vector2(0, data.h * 0.55), Color("#70ff85"), 32, 44, 4.0, 0.055, 4.0, TAU)
			return
	flying = false
	_carry = 0
	_heat_frame = -1
	if state != S.KO:
		# La voz de derrota se despacha en el intermedio, después de la victoria.
		fight.fire(self, "ko", {})
	if random_phase_active:
		finish_random_phase()
	state = S.KO
	if roster_mirror_t > 0:
		end_roster_mirror()
	if fight != null and self in [fight.f1, fight.f2]:
		fight.cancel_cinematic()
	# El KO definitivo corta incluso una frase a mitad. La resurrección
	# retorna antes de llegar aquí y su voz de revive se conserva.
	if fight != null and fight.sfx != null:
		fight.sfx.stop_owner_voices(get_instance_id())
	attack = null
	if randomized_copy:
		restore_copied_skill()
	vel = Vector2(dir * 6.0, -8.0)


func apply_visual_form(style: String, tint: Color, scale_factor: float, duration: int, level: int = 0) -> void:
	visual_style = style
	visual_tint = tint
	visual_scale = clampf(scale_factor, 0.5, 1.8)
	visual_level = clampi(level, 0, 3)
	visual_timer = clampi(duration, 1, 3600)
	sync_node()


func apply_corruption(style: String, level: int, duration: int) -> void:
	var palette := Color("#b36bff")
	match style:
		"dark": palette = Color("#54216f")
		"infected": palette = Color("#75d65a")
		"ice": palette = Color("#83eaff")
		"stone": palette = Color("#a4a7b0")
		_: palette = Color("#b36bff")
	apply_visual_form("glitch" if style == "digital" else style, palette, 1.0 + float(level) * 0.025, duration, level)


## Identidad de combate permanente (data.id) separada de la forma imitada.
func form_character_id() -> String:
	return mirror_source_id if mirror_active else str(data.get("id", ""))


## Transformación completa hasta fin de ronda. El cuerpo, hitboxes y
## animaciones coinciden con el rival. Las estadísticas de rendimiento tienen
## un multiplicador independiente, no una mutación del personaje fuente.
func begin_mirror(source: Fighter, factor: float = 1.15) -> bool:
	if source == null or source == self or state == S.KO or mirror_active or fight == null:
		return false
	var perms: Array = base_data.get("permissions", [])
	if not perms.has("phase") or not perms.has("visual"):
		return false
	restore_copied_skill()
	restore_visual()
	var original := source.geometry_source_data if source.base_data.get("skin_combat_geometry", false) and not source.geometry_source_data.is_empty() else source.base_data
	mirror_source = (source.mirror_source if source.mirror_active else original).duplicate(false)
	mirror_source_id = source.form_character_id()
	mirror_base_skin_id = source.mirror_base_skin_id if source.mirror_active else str(source.base_skin.get("id", ""))
	mirror_factor = clampf(factor, 1.0, 1.15) * (source.mirror_factor if source.mirror_active else 1.0)
	mirror_original_runner = runner
	mirror_original_sounds = sounds
	mirror_original_custom = has_custom_color
	mirror_original_color = custom_color
	mirror_active = true
	var active_data: Dictionary = source.data.duplicate(false)
	# Si el rival tiene una copia temporal, conserva la ranura real de su
	# repertorio en lugar de apilar estados prestados.
	if source.randomized_copy and source.copied_slot_original.has(source.copied_slot):
		active_data.slots = source.data.slots.duplicate(false)
		active_data.slots[source.copied_slot] = source.copied_slot_original[source.copied_slot]
	# Una imitación de otra imitación usa su origen sin multiplicar dos veces.
	if source.mirror_active:
		active_data = _mirror_form_data(source.phase_id)
	var form_skin := source.skin
	if not source.visual_original_skin.is_empty() and (source.data.get("skin_combat_geometry", false) or source.skin.has("combat_geometry") or source.visual_original_skin.has("combat_geometry")):
		form_skin = source.visual_original_skin
	_apply_mirror_data(active_data, source.phase_id, form_skin)
	phase_remaining = source.phase_remaining
	phase_protection = source.phase_protection
	# Copiar efectos/diálogos de habilidades del paquete autorizado, conservando
	# la presentación y el resultado propios de Ditto.
	sounds = source.sounds.duplicate(false)
	for event in sounds.keys():
		if str(event).get_slice("/", 1) in ["intro", "win", "ko"]:
			sounds.erase(event)
	for event in ["intro", "win", "ko"]:
		sounds.erase(event)
		if mirror_original_sounds.has(event):
			sounds[event] = mirror_original_sounds[event]
	has_custom_color = source.has_custom_color
	custom_color = source.custom_color
	var rules: Array = mirror_source.get("scripts", [])
	runner = ScriptRunner.new(fight, self, rules, mirror_source_id) if not rules.is_empty() else null
	if runner != null:
		runner.mirrored = true
	cooldowns.clear()
	buffer.clear()
	fight.resolve_solid_motion(self, pos)
	fight.add_spark(pos + Vector2(0, -data.h * 0.65), Color("#d8a6ff"), 1.4, "IMITACIÓN +15%")
	fight.emit_particles(pos - Vector2(0, data.h * 0.5), Color("#e8bbff"), 28, 24, 4.0, 0.05, 4.0, TAU)
	sync_node()
	return true


## A package can choose among its own declared, timed phases. Neither the
## opponent nor the installed roster can influence which forms are available.
func _random_phase_choices(a: Dictionary) -> Array[String]:
	var borrowed: bool = a.get("_random_copy", false)
	var source: Dictionary = borrowed_source if borrowed else (mirror_source if mirror_active else base_data)
	var current: String = borrowed_phase_id if borrowed else phase_id
	var pool: Array[String] = []
	for id in a.get("random_phase", []):
		if id != current and int(source.get("phases", {}).get(id, {}).get("duration", 0)) > 0:
			pool.append(str(id))
	return pool


func begin_random_phase(a: Dictionary) -> bool:
	if fight == null or state == S.KO or not base_data.permissions.has("phase") or not base_data.permissions.has("visual"):
		return false
	var choices := _random_phase_choices(a)
	if choices.is_empty():
		return false
	var target: String = choices[fight.rng.randi_range(0, choices.size() - 1)]
	if a.get("_random_copy", false):
		return apply_borrowed_phase(target)
	if not set_phase(target):
		return false
	random_phase_active = true
	buffer.clear()
	cooldowns.clear()
	hp_history.clear()
	fight.resolve_solid_motion(self, pos)
	sync_node()
	return true


## End the opt-in timed form without continuing its old attack on the base
## body. Existing phases/characters keep their existing expiry behaviour.
func finish_random_phase() -> void:
	if not random_phase_active:
		return
	random_phase_active = false
	if fight != null:
		fight.cancel_cinematic(self)
		if fight.sfx != null:
			fight.sfx.stop_owner(get_instance_id())
			fight.sfx.stop_owner_voices(get_instance_id())
	attack = null
	attack_aim = Vector2.ZERO
	_carry = 0
	_heat_hold = false
	_heat_frame = -1
	_beam_last_frame = -1
	_energy_beam_ticks = 0
	counter_riposte = false
	counter_mult_active = 1.0
	buffer.clear()
	cooldowns.clear()
	hp_history.clear()
	phase_lock = 0
	restore_visual()
	if state in [S.ATTACK, S.GUARD]:
		state = S.IDLE if grounded() else S.AIR
	set_phase("base")
	if fight != null:
		fight.resolve_solid_motion(self, pos)
	sync_node()


## Roster selection uses stable IDs and the match RNG (including custom imports).
func _roster_candidates() -> Array:
	var candidates: Array = []
	for id in CharDB.ids():
		if str(id) != str(base_data.id) and CharDB.get_character(str(id)) != null:
			candidates.append(str(id))
	candidates.sort()
	return candidates


func begin_roster_mirror(duration: int) -> bool:
	if state == S.KO or mirror_active or fight == null:
		return false
	var perms: Array = base_data.get("permissions", [])
	if not perms.has("phase") or not perms.has("visual"):
		return false
	var candidates := _roster_candidates()
	if candidates.is_empty():
		return false
	var target: String = candidates[fight.rng.randi_range(0, candidates.size() - 1)]
	var source: Dictionary = CharDB.get_character(target)
	var form_skin: Dictionary = CharDB.get_skin_res(target, CharDB.phase_skin_id(source, "base"))
	if form_skin.is_empty():
		return false
	restore_copied_skill()
	restore_visual()
	mirror_source = source.duplicate(false)
	mirror_source_id = target
	mirror_base_skin_id = str(form_skin.get("id", ""))
	mirror_factor = 1.0
	mirror_original_runner = runner
	mirror_original_sounds = sounds
	mirror_original_custom = has_custom_color
	mirror_original_color = custom_color
	mirror_active = true
	roster_mirror_t = clampi(duration, 1, 1800)
	_apply_mirror_data(_mirror_form_data("base"), "base", form_skin)
	phase_remaining = 0
	phase_protection = 0
	# Borrow attack/phase audio, never identity/result voices.
	sounds = CharDB.get_sounds(target).duplicate(false)
	for event in sounds.keys():
		if str(event).get_slice("/", 1) in ["intro", "win", "ko"]:
			sounds.erase(event)
	for event in ["intro", "win", "ko"]:
		sounds.erase(event)
		if mirror_original_sounds.has(event):
			sounds[event] = mirror_original_sounds[event]
	has_custom_color = false
	custom_color = Color.WHITE
	var rules: Array = mirror_source.get("scripts", [])
	runner = ScriptRunner.new(fight, self, rules, mirror_source_id) if not rules.is_empty() else null
	if runner != null:
		runner.mirrored = true
	hp_history.clear()
	cooldowns.clear()
	buffer.clear()
	fight.resolve_solid_motion(self, pos)
	fight.add_spark(pos - Vector2(0, data.h * 0.65), Color("#79ff67"), 1.4, str(source.name).to_upper())
	fight.emit_particles(pos - Vector2(0, data.h * 0.5), Color("#79ff67"), 24, 25, 4.0, 0.05, 4.0, TAU)
	sync_node()
	return true


## Restore original form without healing or carrying borrowed attack/phase state.
func end_roster_mirror() -> void:
	if not mirror_active:
		return
	var life_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	var energy_ratio := clampf(energy / maxf(energy_max, 1.0), 0.0, 1.0)
	var guard_ratio := clampf(guard_meter / maxf(float(data.slots.escudo.meter), 1.0), 0.0, 1.0)
	var was_ko := state == S.KO
	if fight != null:
		fight.cancel_cinematic(self)
		if fight.sfx != null:
			fight.sfx.stop_owner(get_instance_id())
			fight.sfx.stop_owner_voices(get_instance_id())
	_clear_mirror()
	phase_id = "base"
	phase_remaining = 0
	phase_protection = 0
	phase_lock = 0
	max_health = float(base_data.health)
	health = 0.0 if was_ko else life_ratio * max_health
	energy = energy_ratio * energy_max
	guard_meter = guard_ratio * float(data.slots.escudo.meter)
	flying = false
	_carry = 0
	_heat_hold = false
	_heat_frame = -1
	_beam_last_frame = -1
	_energy_beam_ticks = 0
	attack = null
	attack_aim = Vector2.ZERO
	atk_frame = 0
	counter_riposte = false
	counter_mult_active = 1.0
	hp_history.clear()
	buffer.clear()
	cooldowns.clear()
	visual_timer = 0
	visual_level = 0
	visual_style = ""
	visual_tint = Color.WHITE
	visual_scale = 1.0
	if state in [S.ATTACK, S.GUARD]:
		state = S.IDLE if grounded() else S.AIR
	_randomize_cycle_slots()
	if fight != null:
		fight.resolve_solid_motion(self, pos)
		if not was_ko:
			fight.add_spark(pos - Vector2(0, data.h * 0.65), Color("#79ff67"), 1.2, "FORMA BASE")
	sync_node()


func _mirror_form_data(id: String) -> Dictionary:
	var d := mirror_source.duplicate(false)
	var pd: Dictionary = mirror_source.get("phases", {}).get(id, {})
	if not pd.is_empty():
		var sl: Dictionary = mirror_source.slots.duplicate(false)
		sl.merge(pd.get("slots", {}), true)
		d["slots"] = sl
		d.erase("ground_speed")
		for key in ["health", "flight", "speed", "ground_speed", "jump", "body_mass", "knockback_resist", "w", "h", "hurtboxes", "color"]:
			if pd.has(key):
				d[key] = pd[key]
		d["phase_name"] = str(pd.get("name", id))
	return d


func _apply_mirror_data(source_form: Dictionary, id: String, form_skin: Dictionary) -> void:
	source_form = CharDB.combat_data_for_skin(source_form, form_skin)
	var life_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	var energy_ratio := clampf(energy / maxf(energy_max, 1.0), 0.0, 1.0)
	var previous_guard := float(data.slots.escudo.meter)
	var guard_ratio := clampf(guard_meter / maxf(previous_guard, 1.0), 0.0, 1.0)
	var d := source_form.duplicate(false)
	d["id"] = str(base_data.id)
	d["name"] = str(base_data.name)
	d["phase_name"] = str(mirror_source.get("name", "Rival")) + (" · " + str(source_form.get("phase_name", id)) if id != "base" else "")
	d["permissions"] = base_data.permissions
	for key in ["health", "speed", "jump", "energy_max"]:
		d[key] = float(source_form[key]) * mirror_factor
	if source_form.has("ground_speed"):
		d["ground_speed"] = float(source_form.ground_speed) * mirror_factor
	d["flight"] = bool(source_form.get("flight", false)) and base_data.permissions.has("movement")
	var resist: Dictionary = source_form.get("resist", {}).duplicate(true)
	for kind in resist:
		var value := float(resist[kind])
		resist[kind] = minf(1.0, value * mirror_factor) if value >= 0 else value / mirror_factor
	d["resist"] = resist
	d["immune"] = source_form.get("immune", []).duplicate()
	var slots: Dictionary = source_form.slots.duplicate(true)
	for slot in CharDB.ATTACK_SLOTS:
		var a: Dictionary = slots[slot]
		var variants: Array = a.get("cycle", [])
		for variant in variants:
			if not base_data.permissions.has("visual"):
				variant.erase("attack_backdrop")
			for required in CharDB.ULTIMATE_SPECIAL_PERMS.get(str(variant.get("ultimate_special", "")), []):
				if not base_data.permissions.has(required):
					variant.erase("ultimate_special")
					break
			for vh in variant.get("damage", []):
				vh.amount = float(vh.amount) * mirror_factor
			variant["gain"] = minf(115.0, float(variant.get("gain", 0.0)) * mirror_factor)
			if variant.has("blast_bonus"):
				variant.blast_bonus = float(variant.blast_bonus) * mirror_factor
			if not base_data.permissions.has("time"): variant["timestop"] = 0
			if not base_data.permissions.has("heal"): variant["rewind"] = 0.0
			if not base_data.permissions.has("movement"):
				variant.erase("arc_slam")
				variant["telekinesis"] = false
			if variant.kind == "spawn" and not base_data.permissions.has("spawn"):
				a.erase("cycle")
				a.erase("_cycle_index")
				a.erase("cycle_mode")
				a.erase("cycle_weights")
				a.erase("cycle_bonus_chance")
				a.erase("_cycle_normal_index")
		# Solo una transformación por ronda, incluyendo Ditto vs Ditto.
		a.erase("mirror_stats")
		a.erase("random_roster")
		if not base_data.permissions.has("visual"):
			a.erase("attack_backdrop")
		for required in CharDB.ULTIMATE_SPECIAL_PERMS.get(str(a.get("ultimate_special", "")), []):
			if not base_data.permissions.has(required):
				a.erase("ultimate_special")
				break
		for hit in a.get("damage", []):
			hit.amount = float(hit.amount) * mirror_factor
		a["gain"] = minf(115.0, float(a.get("gain", 0.0)) * mirror_factor)
		if a.has("blast_bonus"):
			a.blast_bonus = float(a.blast_bonus) * mirror_factor
		if not base_data.permissions.has("phase"):
			a["phase"] = ""
		if not base_data.permissions.has("time"):
			a["timestop"] = 0
		if not base_data.permissions.has("heal"):
			a["rewind"] = 0.0
		if not base_data.permissions.has("movement"):
			a.erase("arc_slam")
			a["telekinesis"] = false
		if a.kind == "spawn" and not base_data.permissions.has("spawn"):
			# No se conceden acciones no autorizadas, aun al imitar.
			a = base_data.slots[slot].duplicate(true)
			slots[slot] = a
	var shield: Dictionary = slots.escudo
	shield["meter"] = float(shield.meter) * mirror_factor
	shield["regen"] = float(shield.regen) * mirror_factor
	shield["mitigation"] = minf(1.0, float(shield.mitigation) * mirror_factor)
	for kind in shield.get("by", {}):
		shield.by[kind] = minf(1.0, float(shield.by[kind]) * mirror_factor)
	d["slots"] = slots
	data = d
	_randomize_cycle_slots()
	skin = form_skin
	_reset_rig_pose()
	phase_id = id
	max_health = float(d.health)
	health = life_ratio * max_health
	energy_max = float(d.energy_max)
	energy = energy_ratio * energy_max
	guard_meter = guard_ratio * float(shield.meter)
	if not d.flight and mirror_source_id != "superman":
		flying = false
	visual_scale = 1.0
	visual_tint = Color.WHITE
	queue_redraw()


func _set_mirror_phase(id: String) -> bool:
	if id == phase_id or state == S.KO or (id != "base" and not mirror_source.get("phases", {}).has(id)):
		return false
	restore_copied_skill()
	restore_visual()
	var form: Dictionary = _mirror_form_data(id)
	var skin_id := CharDB.phase_skin_id(mirror_source, id, mirror_base_skin_id)
	_apply_mirror_data(form, id, CharDB.get_skin_res(mirror_source_id, skin_id))
	var pd: Dictionary = mirror_source.get("phases", {}).get(id, {})
	phase_remaining = int(pd.get("duration", 0))
	phase_protection = int(pd.get("protection_ticks", 0))
	if phase_protection > 0:
		for effect in NEGATIVE_STATUS:
			status.erase(effect)
	_snd("phase_change")
	if fight != null:
		fight.resolve_solid_motion(self, pos)
	queue_redraw()
	return true


func _clear_mirror() -> void:
	if not mirror_active:
		return
	restore_copied_skill()
	runner = mirror_original_runner
	mirror_original_runner = null
	sounds = mirror_original_sounds
	mirror_original_sounds = {}
	has_custom_color = mirror_original_custom
	custom_color = mirror_original_color
	mirror_active = false
	roster_mirror_t = 0
	random_phase_active = false
	mirror_source = {}
	mirror_source_id = ""
	mirror_base_skin_id = ""
	mirror_factor = 1.0
	visual_original_skin = {}
	disguise_timer = 0
	data = base_data
	skin = base_skin
	energy_max = float(base_data.energy_max)
	_reset_rig_pose()


## Si Kirby copia la ulti de Ditto conserva su cuerpo y el reloj de su
## habilidad prestada; recibe los atributos durante el tiempo restante.
func _apply_borrowed_mirror_stats(factor: float) -> void:
	if not randomized_copy or opp == null or not borrowed_stats.is_empty():
		return
	var boost := clampf(factor, 1.0, 1.15)
	borrowed_stats = {"speed": data.speed, "jump": data.jump, "flight": data.get("flight", false), "health": data.health, "max_health": max_health, "energy_max": energy_max, "resist": data.get("resist", {}), "immune": data.get("immune", []), "damage_factor": boost}
	var d := data.duplicate(false)
	d.speed = float(opp.data.speed) * boost
	d.jump = float(opp.data.jump) * boost
	d.flight = bool(opp.data.get("flight", false)) and base_data.permissions.has("movement")
	var life_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	var energy_ratio := clampf(energy / maxf(energy_max, 1.0), 0.0, 1.0)
	max_health = opp.max_health * boost
	health = life_ratio * max_health
	energy_max = opp.energy_max * boost
	energy = energy_ratio * energy_max
	d.health = max_health
	d.energy_max = energy_max
	d.resist = opp.data.get("resist", {}).duplicate(true)
	for kind in d.resist:
		var value := float(d.resist[kind])
		d.resist[kind] = minf(1.0, value * boost) if value >= 0 else value / boost
	d.immune = opp.data.get("immune", []).duplicate()
	data = d


func copy_skill_from(source, destination_slot: String, duration: int) -> bool:
	if source == null or source.last_cast_slot == "" or not data.slots.has(source.last_cast_slot):
		return false
	if not CharDB.ATTACK_SLOTS.has(destination_slot):
		return false
	var source_attack: Dictionary = source.last_cycle_attack if not source.last_cycle_attack.is_empty() else source.data.slots[source.last_cast_slot]
	if source_attack.has("arc_slam") and not base_data.get("permissions", []).has("movement"):
		return false
	if source_attack.kind == "spawn" and not base_data.get("permissions", []).has("spawn"):
		return false
	for required in CharDB.ULTIMATE_SPECIAL_PERMS.get(str(source_attack.get("ultimate_special", "")), []):
		if not base_data.permissions.has(required):
			return false
	if int(source_attack.get("timestop", 0)) > 0 and not base_data.get("permissions", []).has("time"):
		return false
	if str(source_attack.get("phase", "")) != "" and not base_data.get("permissions", []).has("phase"):
		return false
	if copied_slot != "":
		restore_copied_skill()
	copied_slot_original = {destination_slot: data.slots[destination_slot]}
	var copied: Dictionary = source_attack.duplicate(true)
	if not base_data.permissions.has("visual"):
		copied.erase("attack_backdrop")
	copied.erase("cycle")
	copied.erase("_cycle_index")
	copied.erase("cycle_mode")
	copied.erase("cycle_weights")
	copied.erase("cycle_bonus_chance")
	copied.erase("_cycle_normal_index")
	copied["slot"] = destination_slot
	copied["id"] = "copied_" + str(source.data.id) + "_" + str(source.last_cast_slot)
	var next_data: Dictionary = data.duplicate(false)
	var next_slots: Dictionary = data.slots.duplicate(false)
	next_slots[destination_slot] = copied
	next_data["slots"] = next_slots
	data = next_data
	copied_slot = destination_slot
	copied_slot_timer = clampi(duration, 1, 1800)
	return true


## Copia solo datos ya validados del repertorio activo; nunca scripts ajenos.
func _can_copy_random(a: Dictionary) -> bool:
	if a.is_empty() or a.has("random_roster") or a.get("_random_copy", false) or str(a.get("id", "")).begins_with("copied_"):
		return false
	var perms: Array = base_data.get("permissions", [])
	for required in CharDB.ULTIMATE_SPECIAL_PERMS.get(str(a.get("ultimate_special", "")), []):
		if not perms.has(required):
			return false
	if (a.has("arc_slam") or a.get("telekinesis", false)) and not perms.has("movement"):
		return false
	if int(a.get("timestop", 0)) > 0 and not perms.has("time"):
		return false
	if float(a.get("rewind", 0.0)) > 0.0 and not perms.has("heal"):
		return false
	if a.get("kind", "") == "spawn" and not perms.has("spawn"):
		return false
	if a.has("random_phase") and not perms.has("visual"):
		return false
	if (a.has("copy_on_hit") or a.has("random_phase") or str(a.get("phase", "")) != "") and not perms.has("phase"):
		return false
	return a.get("kind", "") in ["melee", "projectile", "spawn"]


func copy_random_from(source: Fighter, destination_slot: String, spec: Dictionary, forced_slot: String = "", replace_active: bool = false) -> bool:
	if source == null or source == self or fight == null or state == S.KO or not CharDB.ATTACK_SLOTS.has(destination_slot):
		return false
	if randomized_copy and not replace_active and (attack == null or not attack.get("_random_copy", false) or not attack.has("copy_on_hit")):
		return false
	if not base_data.get("permissions", []).has("phase") or not data.slots.has(destination_slot):
		return false
	var choices: Array[String] = []
	var source_slots: Dictionary = source.data.slots.duplicate(false)
	# Si absorbe a otro Kirby, su botón prestado representa la habilidad
	# original de absorción, no una cadena recursiva de copias temporales.
	if source.randomized_copy and source.copied_slot_original.has(source.copied_slot):
		source_slots[source.copied_slot] = source.copied_slot_original[source.copied_slot]
	for slot in CharDB.ATTACK_SLOTS:
		var candidate: Dictionary = source_slots.get(slot, {})
		var target_phase := str(candidate.get("phase", ""))
		if _can_copy_random(candidate) and (target_phase in ["", "base"] or (source.mirror_source if source.mirror_active else source.base_data).get("phases", {}).has(target_phase)):
			choices.append(slot)
	if choices.is_empty():
		return false
	var source_slot: String = forced_slot if choices.has(forced_slot) else choices[fight.rng.randi_range(0, choices.size() - 1)]
	var copied: Dictionary = source_slots[source_slot].duplicate(true)
	if not base_data.permissions.has("visual"):
		copied.erase("attack_backdrop")
	copied.erase("cycle")
	copied.erase("_cycle_index")
	copied.erase("cycle_mode")
	copied.erase("cycle_weights")
	copied.erase("cycle_bonus_chance")
	copied.erase("_cycle_normal_index")
	restore_copied_skill()
	copied_slot_original = {destination_slot: data.slots[destination_slot]}
	copied["slot"] = destination_slot
	copied["id"] = "copied_" + str(source.data.id) + "_" + source_slot
	copied["_random_copy"] = true
	borrowed_source_slot = source_slot
	borrowed_attack_id = str(source_slots[source_slot].id)
	borrowed_source = (source.mirror_source if source.mirror_active else source.base_data).duplicate(false)
	borrowed_phase_id = source.phase_id
	borrowed_aura = _phase_copy_color(source.form_character_id(), source.phase_id, source.data.get("color", Color.WHITE))
	if source.phase_id != "base" and source.form_character_id() != "goku":
		for aura in fight.auras:
			if aura.owner == source:
				borrowed_aura = aura.color
				break
	var rules := _borrowed_rules((source.mirror_source if source.mirror_active else source.base_data).get("scripts", []), source_slot, source_slots[source_slot])
	borrowed_runner = ScriptRunner.new(fight, self, rules, str(source.data.id))
	borrowed_runner.borrowed = true
	borrowed_runner.borrowed_phase = source.phase_id
	if str(copied.get("phase", "")) != "":
		copied["_copy_phase"] = str(copied.phase)
		copied["phase"] = ""
	if str(source.data.id) == "superman" and borrowed_attack_id == "sky_slam":
		copied["arc_slam"] = {"frames": 32, "height": 186.0, "distance": 0.0, "speed": 32.0}
	if str(source.data.id) == "superman" and source_slot == "ataque_2":
		copied["_copy_heat"] = true
	copied["_copy_motion"] = _borrowed_motion(copied, borrowed_attack_id)
	# Los scripts de embestida se invocan con el slot original; la colisión
	# de ataques ordinarios se adapta en vertical al tamaño del nuevo cuerpo.
	if copied.kind == "melee" and copied._copy_motion != "copy_truck":
		var ratio := clampf(float(data.h) / maxf(float(source.data.h), 1.0), 0.25, 4.0)
		var hb: Rect2 = copied.hitbox
		copied.hitbox = Rect2(hb.position.x, hb.position.y * ratio, hb.size.x, maxf(4.0, hb.size.y * ratio))
		if copied.has("beam_config"):
			# La boca del receptor es proporcional a su propio tamaño.
			copied.beam_config.origin_x *= clampf(float(data.w) / maxf(float(source.data.w), 1.0), 0.25, 4.0)
			copied.beam_config.origin_y *= ratio
	if copied.kind == "projectile":
		var ratio := clampf(float(data.h) / maxf(float(source.data.h), 1.0), 0.25, 4.0)
		copied.projectile.spawn_y *= ratio
	# Se pagó el coste del bocado; la copia no necesita volver a llenar la barra.
	# Las ultis costosas mantienen al menos dos segundos entre usos.
	copied["cooldown"] = maxi(int(copied.cooldown), 120 if float(copied.cost) > 0.0 else 0)
	copied["cost"] = 0.0
	if copied.has("copy_on_hit"):
		copied.copy_on_hit["head"] = bool(spec.get("head", false))
	if copied.kind == "spawn":
		copied.spawn["persistent"] = false
		copied["_copy_entity_anim"] = source.skin.get("entities", {}).get(str(source_slots[source_slot].get("visual_key", source_slot)), source.skin.get("entities", {}).get(source_slot, null))
		copied["_copy_entity_art"] = source.skin.get("entities", {}).duplicate(false)
		copied["_copy_source_slot"] = source_slot
	if copied.kind == "projectile":
		copied["_copy_projectile_anim"] = source.skin.get("projectiles", {}).get(str(source_slots[source_slot].get("visual_key", source_slot)), source.skin.get("projectiles", {}).get(source_slot, null))
	var next_data: Dictionary = data.duplicate(false)
	var next_slots: Dictionary = data.slots.duplicate(false)
	next_slots[destination_slot] = copied
	next_data["slots"] = next_slots
	data = next_data
	copied_slot = destination_slot
	copied_slot_timer = clampi(int(spec.get("duration", 1800)), 1, 1800)
	randomized_copy = true
	copied_source_name = str(source.data.name)
	cooldowns.erase(destination_slot)
	if spec.get("head", false) and base_data.get("permissions", []).has("visual"):
		copy_head_art = _copy_head_from(source)
	fight.add_spark(pos + Vector2(0, -data.h * 0.9), copied.color, 1.0, "COPIA: " + str(copied.name))
	queue_redraw()
	return true


## Solo se trasladan reglas acotadas relacionadas con la ranura copiada.
## Las reglas de tick deben depender de variables/estados de esa habilidad,
## no de pasivas incondicionales ni de rasgos permanentes del oponente.
func _borrowed_rules(source_rules: Array, source_slot: String, a: Dictionary) -> Array:
	var out: Array = []
	var vars_used := {}
	var effects := {}
	for effect in a.get("effects", []) + a.get("self_effects", []):
		effects[str(effect.type)] = true
	for rule in source_rules:
		var cond: Dictionary = rule.get("cond", {})
		if rule.get("slot", "") not in ["", source_slot] or (cond.has("attack_id") and cond.attack_id != a.id):
			continue
		if rule.on not in ["cast", "hit"]:
			continue
		out.append(rule.duplicate(true))
		for action in rule.get("do", []):
			if action.act == "add_var":
				vars_used[str(action.name)] = true
			if action.act == "status":
				effects[str(action.type)] = true
	# Dependencias transitivas para combos/cuentas atrás de la habilidad.
	for pass_index in range(source_rules.size()):
		var added := false
		for rule in source_rules:
			if rule.on != "tick" or rule.get("slot", "") not in ["", source_slot] or out.has(rule):
				continue
			var cond: Dictionary = rule.get("cond", {})
			var target_phase := str(a.get("phase", ""))
			var related: bool = (cond.has("var_gte") and vars_used.has(str(cond.var_gte[0]))) or (cond.has("has_status") and effects.has(str(cond.has_status))) or (cond.has("enemy_has_status") and effects.has(str(cond.enemy_has_status))) or (target_phase != "" and cond.get("phase_is", "") == target_phase)
			if not related:
				continue
			out.append(rule.duplicate(true))
			added = true
			for action in rule.get("do", []):
				if action.act == "add_var":
					vars_used[str(action.name)] = true
				if action.act == "status":
					effects[str(action.type)] = true
		if not added:
			break
	return out


func borrowed_copy_action(duration: int) -> void:
	if not randomized_copy or opp == null or borrowed_runner == null:
		return
	# El cambio ocupa la misma ranura y nunca amplía el tiempo restante.
	var remaining := mini(copied_slot_timer, duration)
	if remaining > 0:
		copy_random_from(opp, copied_slot, {"duration": remaining, "head": false}, str(opp.last_cast_slot), true)


func borrowed_hit(atk: Dictionary, combo: int) -> void:
	if atk.get("_random_copy", false) and randomized_copy and borrowed_runner != null and str(atk.id) == str(data.slots.get(copied_slot, {}).get("id", "")):
		borrowed_runner.fire("hit", {"slot": borrowed_source_slot, "attack_id": borrowed_attack_id, "combo": combo})


func _borrowed_motion(a: Dictionary, source_id: String) -> String:
	if source_id == "truck" or (float(a.get("lunge", 0.0)) >= 15.0 and int(a.get("active", 0)) >= 30):
		return "copy_truck"
	if a.has("arc_slam"):
		return "copy_grab"
	if a.get("_copy_heat", false) or a.get("beam", false):
		return "copy_beam"
	if str(a.get("_copy_phase", "")) != "":
		return "copy_transform"
	if a.kind in ["projectile", "spawn"]:
		return "copy_cast"
	for d in a.get("damage", []):
		if str(d.type) == "slash":
			return "copy_slash"
	return "copy_charge"


func _phase_copy_color(source_id: String, phase: String, fallback: Color) -> Color:
	if phase == "base":
		return Color.TRANSPARENT
	if source_id == "goku":
		match phase:
			"ssj1": return Color("#ffd54d")
			"god": return Color("#ff4e6b")
			"blue": return Color("#47cbff")
			"ultra": return Color("#d5e9ff")
	return fallback if fallback != Color.WHITE else Color("#aee5ff")


## Una forma prestada aporta prestaciones y protección proporcionales,
## sin sustituir el cuerpo, la skin ni los demás botones de Kirby.
func apply_borrowed_phase(id: String) -> bool:
	if not randomized_copy or not base_data.get("permissions", []).has("phase"):
		return false
	if id == "base":
		_restore_borrowed_stats()
		borrowed_phase_id = "base"
		borrowed_aura = Color.TRANSPARENT
		if borrowed_runner != null:
			borrowed_runner.borrowed_phase = "base"
		return true
	var form: Dictionary = borrowed_source.get("phases", {}).get(id, {})
	if form.is_empty():
		return false
	_restore_borrowed_stats()
	borrowed_stats = {"speed": data.speed, "jump": data.jump, "flight": data.get("flight", false), "health": data.health, "max_health": max_health}
	var next_data := data.duplicate(false)
	next_data.speed = clampf(float(data.speed) * float(form.speed) / maxf(float(borrowed_source.speed), 0.1), 0.1, 12.0)
	next_data.jump = clampf(float(data.jump) * float(form.jump) / maxf(float(borrowed_source.jump), 1.0), 0.0, 22.0)
	next_data.flight = bool(form.get("flight", false)) and base_data.get("permissions", []).has("movement")
	var next_max := clampf(max_health * float(form.get("health", borrowed_source.health)) / maxf(float(borrowed_source.health), 1.0), 1.0, 5000.0)
	health = clampf(health / maxf(max_health, 1.0), 0.0, 1.0) * next_max
	max_health = next_max
	next_data.health = next_max
	data = next_data
	if int(form.get("protection_ticks", 0)) > 0:
		phase_protection = maxi(phase_protection, mini(copied_slot_timer, int(form.get("protection_ticks", 0))))
		borrowed_protection = true
	borrowed_phase_t = mini(copied_slot_timer, int(form.get("duration", 0))) if int(form.get("duration", 0)) > 0 else copied_slot_timer
	borrowed_phase_id = id
	borrowed_aura = _phase_copy_color(str(borrowed_source.id), id, form.get("color", Color.WHITE))
	if borrowed_runner != null:
		borrowed_runner.borrowed_phase = id
	return true


func _restore_borrowed_stats() -> void:
	if borrowed_stats.is_empty():
		return
	var next_data := data.duplicate(false)
	for key in ["speed", "jump", "flight", "health", "energy_max", "resist", "immune"]:
		if borrowed_stats.has(key):
			next_data[key] = borrowed_stats[key]
	if borrowed_stats.has("energy_max"):
		var ratio := clampf(energy / maxf(energy_max, 1.0), 0.0, 1.0)
		energy_max = float(borrowed_stats.energy_max)
		energy = ratio * energy_max
	health = clampf(health / maxf(max_health, 1.0), 0.0, 1.0) * float(borrowed_stats.max_health)
	max_health = float(borrowed_stats.max_health)
	data = next_data
	if not data.flight:
		flying = false
	borrowed_stats.clear()
	borrowed_phase_t = 0


func _draw_borrowed_aura(w: float, h: float) -> void:
	if borrowed_aura.a <= 0 or state == S.KO or not randomized_copy:
		return
	# Llamas 2D de energía alrededor del cuerpo propio; color de la fase
	# capturada. No se extraen ni dibujan el cabello o la piel del rival.
	var points := PackedVector2Array()
	var center := Vector2(0, -h * 0.53)
	for i in range(40):
		var angle := TAU * float(i) / 40.0
		var flame := 1.0 + 0.16 * sin(float(i) * 3.4 + anim_t * 0.22)
		var ry := h * (0.80 if sin(angle) < 0 else 0.56)
		points.append(center + Vector2(cos(angle) * w * 0.96, sin(angle) * ry) * flame)
	draw_colored_polygon(points, Color(borrowed_aura, 0.18))
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, Color(borrowed_aura, 0.76), 3.0, true)
	for i in range(9):
		var t := fposmod(float(i) / 9.0 + float(anim_t) * 0.017, 1.0)
		var x := sin(float(i) * 2.4 + anim_t * 0.07) * w * 0.85
		var y := -h * 1.2 * t
		draw_line(Vector2(x, y + 9), Vector2(x * 0.94, y - 4), Color(borrowed_aura, 0.9 * (1.0 - t)), 2.5, true)


## Usa un accesorio modular real si existe. Con hojas planas, muestra solo
## la parte superior de la cabeza indicada por las hurtboxes (no el cuerpo).
## En texturas paginadas solo se utiliza una tesela que contiene el recorte.
func _copy_head_from(source: Fighter) -> Dictionary:
	for part in source.skin.get("body_parts", []):
		var pid := str(part.get("id", "")).to_lower()
		if not ("head" in pid or "helmet" in pid or "hat" in pid or "crown" in pid or "cabeza" in pid or "casco" in pid or "corona" in pid):
			continue
		var a: Dictionary = part.get("anims", {}).get("idle", {})
		if not a.is_empty() and a.get("tex") != null:
			var portion := Rect2(0, 0, a.fw, a.fh if ("hat" in pid or "crown" in pid or "corona" in pid) else a.fh * 0.7)
			var mapped := CharDB.first_frame_region(a, portion)
			if not mapped.is_empty() and (mapped.region as Rect2).size.is_equal_approx(portion.size):
				mapped.tint = source.skin.get("tint", Color.WHITE)
				return mapped
	var a: Dictionary = source.skin.get("anims", {}).get("idle", {})
	if a.is_empty() or a.get("tex") == null:
		return {}
	var sc := float(source.skin.get("scale", 1.0))
	var anchor: Vector2 = source.skin.get("anchor", Vector2.ZERO)
	if sc <= 0.0:
		return {}
	var boxes: Array = source.skin.get("hurtboxes", []) if source.skin.get("hurtboxes_custom", false) and not source.data.get("skin_combat_geometry", false) and not source.skin.has("combat_geometry") else source.data.get("hurtboxes", [])
	for hb in boxes:
		if str(hb.get("part", "")) != "head":
			continue
		var region := Rect2((float(hb.x) - anchor.x) / sc + float(a.fw) * 0.5, (float(hb.y) - anchor.y) / sc + float(a.fh), float(hb.w) / sc, float(hb.h) * 0.68 / sc)
		region = region.intersection(Rect2(0, 0, a.fw, a.fh))
		var mapped := CharDB.first_frame_region(a, region)
		if not mapped.is_empty() and mapped.region.size.x >= 4 and mapped.region.size.y >= 4:
			mapped.tint = source.skin.get("tint", Color.WHITE)
			return mapped
	return {}


func _draw_copied_head(w: float, h: float) -> void:
	if copy_head_art.is_empty() or state == S.KO:
		return
	var region: Rect2 = copy_head_art.region
	var size := region.size * minf(w * 0.63 / region.size.x, h * 0.34 / region.size.y)
	var bob := sin(float(anim_t) * 0.13) * 1.5
	draw_texture_rect_region(copy_head_art.tex, Rect2(Vector2(-size.x * 0.5, -h - size.y * 0.58 + bob), size), region, copy_head_art.tint)


func restore_copied_skill() -> void:
	_restore_borrowed_stats()
	if borrowed_protection:
		phase_protection = 0
	borrowed_protection = false
	borrowed_runner = null
	borrowed_started = false
	borrowed_source = {}
	borrowed_source_slot = ""
	borrowed_attack_id = ""
	borrowed_phase_id = "base"
	borrowed_aura = Color.TRANSPARENT
	if copied_slot != "" and copied_slot_original.has(copied_slot):
		var next_data: Dictionary = data.duplicate(false)
		var next_slots: Dictionary = data.slots.duplicate(false)
		next_slots[copied_slot] = copied_slot_original[copied_slot]
		next_data["slots"] = next_slots
		data = next_data
	if randomized_copy:
		cooldowns.erase(copied_slot)
	randomized_copy = false
	copied_source_name = ""
	copy_head_art = {}
	copied_slot = ""
	copied_slot_timer = 0
	copied_slot_original.clear()


func set_visual_skin(skin_id: String, duration: int) -> bool:
	var found := false
	var skin_owner: Dictionary = mirror_source if mirror_active else base_data
	for spec in skin_owner.get("skins", []):
		if str(spec.get("id", "")) == skin_id:
			found = true
			break
	if not found:
		return false
	if visual_original_skin.is_empty():
		visual_original_skin = skin
	var loaded := CharDB.get_skin_res(str(skin_owner.get("id", "")), skin_id)
	if loaded.is_empty():
		return false
	skin = loaded
	_reset_rig_pose()
	disguise_timer = clampi(duration, 1, 1800)
	queue_redraw()
	return true


func disguise_with(source, duration: int) -> void:
	if source == null:
		return
	if visual_original_skin.is_empty():
		visual_original_skin = skin
	skin = source.skin
	_reset_rig_pose()
	disguise_timer = clampi(duration, 1, 1800)
	queue_redraw()


func restore_visual() -> void:
	if not visual_original_skin.is_empty():
		skin = visual_original_skin
	_reset_rig_pose()
	visual_original_skin = {}
	disguise_timer = 0
	visual_timer = 0
	visual_level = 0
	visual_style = ""
	visual_tint = Color.WHITE
	visual_scale = 1.0
	if is_inside_tree():
		sync_node()


## Devuelve true si el efecto se aplicó; false si una defensa (ward/immune) lo bloqueó.
func add_status(t: String, dur: int, k: float, origin: Fighter = null) -> bool:
	if t == "webbed" and state == S.KO:
		return false
	if (round_protection > 0 or phase_protection > 0 or revive_grace > 0 or has_absolute_immunity()) and (NEGATIVE_STATUS.has(t) or t == "dispel"):
		return false
	# Efectos instantáneos de anulación (no ocupan un hueco de estado).
	if t == "cleanse":
		for n in NEGATIVE_STATUS:
			status.erase(n)
		fight.add_spark(pos + Vector2(0, -data.h * 0.6), Color("#bfffd8"), 0.9, "LIMPIO")
		return true
	if t == "dispel":
		if status.has("ward"):
			fight.add_spark(pos + Vector2(0, -data.h), Color("#ffd166"), 0.8, "BLOQUEADO")
			return false
		var removed := 0
		for n in status.keys():
			var is_buff: bool = BUFF_STATUS.has(n) and n != "ward"
			var is_neg: bool = NEGATIVE_STATUS.has(n)
			if (k >= 2.0 and (is_buff or is_neg)) or (k >= 1.0 and k < 2.0 and is_neg) or (k < 1.0 and is_buff):
				status.erase(n)
				removed += 1
		fight.add_spark(pos + Vector2(0, -data.h * 0.6), Color("#d9a8ff"), 0.9, "DISIPADO" if removed > 0 else "SIN EFECTO")
		return removed > 0
	if POWER_NEGATION.has(t) and status.has("ward"):
		fight.add_spark(pos + Vector2(0, -data.h), Color("#ffd166"), 0.8, "BLOQUEADO")
		return false
	if NEGATIVE_STATUS.has(t) and status.has("immune"):
		fight.add_spark(pos + Vector2(0, -data.h), Color("#ffffff"), 0.7, "INMUNE")
		return false
	# Silenciar interrumpe un ataque que todavía está cargándose (antes de la fase activa).
	if t == "silence" and state == S.ATTACK and attack != null and atk_frame <= attack.startup and slot_in_use != "escudo":
		if fight != null:
			fight.cancel_cinematic_interrupt(self)
		cooldowns[slot_in_use] = attack.get("cooldown", 0)
		attack = null
		attack_aim = Vector2.ZERO
		state = S.IDLE if grounded() else S.AIR
		fight.add_spark(pos + Vector2(0, -data.h), Color("#c58bff"), 0.9, "INTERRUMPIDO")
	if t == "webbed":
		dur = clampi(dur, 1, 900)
		# Aplica tras el contacto y cancela cualquier movimiento/ataque
		# interrumpible, incluido un agarre activo y un rayo sostenido.
		if state == S.ATTACK and attack != null:
			if fight != null:
				fight.cancel_cinematic_interrupt(self)
				if fight.sfx != null:
					fight.sfx.stop_owner(get_instance_id())
			cooldowns[slot_in_use] = attack.get("cooldown", 0)
		attack = null
		attack_aim = Vector2.ZERO
		_carry = 0
		counter_riposte = false
		counter_mult_active = 1.0
		_heat_frame = -1
		lift_ticks = 0
		dash_t = 0
		flying = false
		_drive = Vector2.ZERO
		_lift_taps = 0
		_drop_taps = 0
		_tap_left = 0
		jump_buf = 0
		drop_through_t = 0
		buffer.clear()
		guard_frames = 0
		stun = 0
		combo_taken = 0
		state = S.IDLE if grounded() else S.AIR
		# Primer impacto puede haber asignado knockback. No conservarlo.
		# Una segunda telaraña no cancela una caída que ya estaba en marcha.
		var falling_speed := maxf(0.0, vel.y) if is_webbed() else 0.0
		_webbed_integrating = true
		vel = Vector2(0.0, falling_speed)
		_webbed_integrating = false
	if status.has(t):
		status[t].t = maxi(status[t].t, dur)
		# El efecto más fuerte determina el origen de sus pulsos. Las
		# renovaciones de escenario o auto-daño no heredan resistencia.
		if DOT_TYPES.has(t) and k >= float(status[t].k):
			status[t]["rival_origin"] = is_instance_valid(origin) and origin != self and origin.index != index
		status[t].k = maxf(status[t].k, k)
	else:
		status[t] = {"t": dur, "k": k, "n": 0}
		if DOT_TYPES.has(t):
			status[t]["rival_origin"] = is_instance_valid(origin) and origin != self and origin.index != index
	if t == "webbed":
		queue_redraw()
	return true


func _tick_status() -> void:
	for t in status.keys():
		if not status.has(t):
			continue
		var s = status[t]
		s.t -= 1
		s.n += 1
		if DOT_TYPES.has(t) and s.n % 30 == 0 and state != S.KO:
			fight.dot_damage(self, s.k, t, bool(s.get("rival_origin", false)))
		elif t == "regen" and s.n % 30 == 0 and state != S.KO:
			health = minf(max_health, health + s.k)
		if s.t <= 0:
			status.erase(t)


# ================================================================ dibujo (formas simples)

## Animación de sprites que corresponde al estado actual, o null si hay que usar formas.
func _current_anim(allow_fallback: bool = true):
	_attack_anim = false
	_carry_anim = 0
	_flight_sprite = false
	if skin.is_empty() or not skin.get("has_sprites", false):
		return null
	var an: Dictionary = skin.anims
	if entrance_frame >= 0 and an.has("intro"):
		return an.intro
	if _defeat_active and not _defeat_native:
		return an.get("idle", an.get("hit", an.get("walk", null)))
	# Cada skin puede definir su propia animación de tiempo detenido.
	# Se usa en ambos luchadores sin alterar su estado lógico.
	if fight != null and fight.freeze_t > 0:
		var frozen_anim = an.get("timestop", null)
		if frozen_anim != null:
			return frozen_anim
	# Volar sostenidamente no es saltar. Los paquetes antiguos conservan AIR,
	# mientras las skins con sprites propios de vuelo pueden separar reposo y desplazamiento.
	if flying and state in [S.IDLE, S.WALK, S.AIR]:
		var flying_anim = an.get("fly_move", null) if vel.length_squared() > 0.36 else null
		if flying_anim == null:
			flying_anim = an.get("fly", null)
		if flying_anim != null:
			_flight_sprite = true
			return flying_anim
	var selected = null
	match state:
		S.ATTACK:
			if attack != null and _carry > 0 and attack.get("arc_slam", {}).get("hover_end", false):
				var carrying := _carry <= int(attack.arc_slam.frames)
				selected = skin.attacks.get("carry_hold" if carrying else "carry_release", null)
				if selected != null:
					_carry_anim = 1 if carrying else 2
					return selected
			if attack != null and attack.get("_random_copy", false):
				# Mantener el cuerpo de Kirby; no volver a reproducir la absorción.
				var motion: String = str(attack.get("_copy_motion", "copy_cast"))
				var fallback_slot: String = {"copy_charge": "ataque_1", "copy_slash": "ataque_3", "copy_grab": "ataque_3", "copy_truck": "ataque_1"}.get(motion, "ataque_2")
				selected = skin.attacks.get(motion, skin.attacks.get(fallback_slot, an.get("attack", null)))
				if selected != null:
					_attack_anim = true
					return selected
				return an.get("idle", null)
			if flying and attack != null:
				var airborne_attacks: Dictionary = skin.get("air_attacks", {})
				var air_key := str(attack.get("visual_key", ""))
				selected = airborne_attacks.get(air_key, null) if air_key != "" else null
				if selected == null and slot_in_use == "ataque_1":
					var air_variant := "ataque_1_patada" if attack1_is_kick else "ataque_1_puno"
					selected = airborne_attacks.get(air_variant, null)
				if selected == null:
					selected = airborne_attacks.get(slot_in_use, null)
				if selected != null:
					_attack_anim = true
					return selected
			selected = skin.attacks.get(str(attack.get("visual_key", "")), null) if attack != null else null
			if selected == null and slot_in_use == "ataque_1":
				var alt_key := "ataque_1_patada" if attack1_is_kick else "ataque_1_puno"
				selected = skin.attacks.get(alt_key, null)
			if selected == null:
				selected = skin.attacks.get(slot_in_use, null)
			if selected != null and attack != null:
				_attack_anim = true
				return selected
			selected = an.get("attack", null)
			if selected != null and attack != null:
				_attack_anim = true
				return selected
		S.WALK:
			selected = an.get("walk", null)
		S.AIR:
			selected = an.get("air", null)
		S.HIT:
			selected = an.get("hit", null)
		S.GUARD:
			selected = an.get("guard", null)
		S.KO:
			selected = an.get("ko", null)
		S.IDLE:
			selected = an.get("idle", null)
	if selected != null:
		return selected
	return an.get("idle", null) if allow_fallback else null


func _anim_frame(a: Dictionary) -> int:
	if entrance_frame >= 0 and skin.get("anims", {}).get("intro", null) == a:
		return mini(int(float(entrance_frame) * float(a.fps) / 60.0), int(a.frames) - 1)
	if _defeat_active and not _defeat_native:
		return 0
	var n: int = a.frames
	if n <= 1:
		return 0
	if _carry_anim == 1:
		return int(float(_carry) * float(a.fps) / 60.0) % n
	if _carry_anim == 2 and attack != null:
		var progress := float(_carry - int(attack.arc_slam.frames) - 1) / maxf(1.0, float(attack.arc_slam.drop_frames))
		return clampi(int(progress * n), 0, n - 1)
	if _attack_anim and attack != null:
		# el ataque reparte sus cuadros a lo largo de startup + active + recovery
		var total := maxf(1.0, float(attack.get("startup", 0) + attack.get("active", 0) + attack.get("recovery", 0)))
		return clampi(int(float(atk_frame) / total * n), 0, n - 1)
	var t := float(state_t) * float(a.fps) / 60.0
	if a.loop:
		return int(t) % n
	return mini(int(t), n - 1)


func _rig_state_key() -> String:
	match state:
		S.WALK: return "walk"
		S.AIR: return "air"
		S.ATTACK: return slot_in_use if slot_in_use != "" else "attack"
		S.HIT: return "hit"
		S.GUARD: return "guard"
		S.KO: return "ko"
	return "idle"


func _rig_clip() -> Dictionary:
	var clips: Dictionary = skin.get("rig", {}).get("clips", {})
	return clips.get(_rig_state_key(), clips.get("attack", {}) if state == S.ATTACK else {})


func _rig_pose_for_state() -> Array[float]:
	var rig: Dictionary = skin.get("rig", {})
	var bones: Array = rig.get("bones", [])
	var poses: Dictionary = rig.get("poses", {})
	var pose_key := "idle"
	match state:
		S.WALK: pose_key = "walk"
		S.AIR: pose_key = "air"
		S.ATTACK: pose_key = slot_in_use if poses.has(slot_in_use) else "attack"
		S.HIT: pose_key = "hit"
		S.GUARD: pose_key = "guard"
		S.KO: pose_key = "ko"
	var chosen: Array = poses.get(pose_key, [])
	var result: Array[float] = []
	for i in range(bones.size()):
		var base_angle: float = float(bones[i].get("angle", 0.0))
		result.append(float(chosen[i]) if i < chosen.size() else base_angle)
	return result


func _reset_rig_pose() -> void:
	_rig_offset = Vector2.ZERO
	_rig_angles = _rig_pose_for_state()
	_rig_from = _rig_angles.duplicate()
	_rig_to = _rig_angles.duplicate()
	_rig_transition_t = RIG_TRANSITION_FRAMES


func _begin_rig_transition() -> void:
	var target := _rig_pose_for_state()
	if target.size() != _rig_angles.size():
		_rig_angles = target.duplicate()
		_rig_from = target.duplicate()
		_rig_to = target.duplicate()
		_rig_transition_t = RIG_TRANSITION_FRAMES
		return
	_rig_from = _rig_angles.duplicate()
	_rig_to = target
	_rig_transition_t = 0


func _tick_rig_transition() -> void:
	var clip := _rig_clip()
	if not clip.is_empty():
		var keys: Array = clip["keys"]
		var pct := float(state_t) / maxf(1.0, float(clip.ticks))
		if state == S.ATTACK and attack != null:
			pct = float(atk_frame) / maxf(1.0, float(attack.startup + attack.active + attack.recovery))
		pct = fposmod(pct, 1.0) if clip.loop else clampf(pct, 0.0, 1.0)
		var left: Dictionary = keys[0]
		var right: Dictionary = keys.back()
		for i in range(1, keys.size()):
			if pct <= float(keys[i].at):
				left = keys[i - 1]
				right = keys[i]
				break
		var blend := clampf((pct - float(left.at)) / maxf(0.001, float(right.at) - float(left.at)), 0.0, 1.0)
		_rig_angles.clear()
		for i in range(left.angles.size()):
			_rig_angles.append(lerp_angle(float(left.angles[i]), float(right.angles[i]), blend))
		_rig_offset = left.offset.lerp(right.offset, blend)
		_rig_transition_t = RIG_TRANSITION_FRAMES
		return
	_rig_offset = Vector2.ZERO
	if _rig_transition_t >= RIG_TRANSITION_FRAMES or _rig_to.is_empty():
		return
	_rig_transition_t += 1
	var blend := clampf(float(_rig_transition_t) / float(RIG_TRANSITION_FRAMES), 0.0, 1.0)
	_rig_angles.clear()
	for i in range(_rig_to.size()):
		_rig_angles.append(lerp_angle(_rig_from[i], _rig_to[i], blend))


func _draw_rig(w: float, h: float, tint: Color) -> bool:
	var rig: Dictionary = skin.get("rig", {})
	var bones: Array = rig.get("bones", [])
	if bones.is_empty() or bones.size() > 24:
		return false
	var starts: Array[Vector2] = []
	var ends: Array[Vector2] = []
	var directions: Array[float] = []
	for i in range(bones.size()):
		var bone: Dictionary = bones[i]
		var parent := int(bone.get("parent", -1))
		var start := Vector2(0.0, -h * 0.55) + _rig_offset if parent < 0 else starts[parent].lerp(ends[parent], float(bone.get("attach", 1.0)))
		var base_angle: float = float(_rig_angles[i]) if i < _rig_angles.size() else float(bone.get("angle", 0.0))
		var angle := base_angle + (directions[parent] if parent >= 0 else 0.0)
		var finish := start + Vector2.DOWN.rotated(angle) * float(bone.get("length", 24.0))
		starts.append(start)
		ends.append(finish)
		directions.append(angle)
		var bone_color := tint.lerp(Color.WHITE, 0.18) if parent < 0 else tint
		draw_line(start, finish, Color(bone_color, 0.96), float(bone.get("width", 6.0)), true)
		draw_circle(start, maxf(2.0, float(bone.get("width", 6.0)) * 0.58), Color.WHITE.lerp(bone_color, 0.35))
		draw_circle(finish, maxf(2.0, float(bone.get("width", 6.0)) * 0.42), bone_color)
	return true


func _draw_sprite(a: Dictionary) -> void:
	var sc: float = skin.scale
	var fw: float = a.fw
	var fh: float = a.fh
	# el punto de anclaje es el centro de los pies; 1 px del sprite = 1 px del juego (x escala)
	var dest := Rect2(-fw * sc * 0.5 + skin.anchor.x, -fh * sc + skin.anchor.y, fw * sc, fh * sc)
	if lift_ticks > 0 and lift_ticks <= 18:
		var pinch := sin(PI * lift_ticks / 19.0)
		var old_center := dest.get_center()
		dest.size *= Vector2(1.0 - 0.28 * pinch, 1.0 - 0.16 * pinch)
		dest.position = old_center - dest.size * 0.5
	var tint: Color = skin.tint * visual_tint
	if flash > 0:
		tint = Color(2.2, 2.2, 2.2, tint.a)
	elif status.has("slow"):
		tint = tint.lerp(Color("#9fd4ff"), 0.3)
	var rot := 0.0
	var origin := Vector2.ZERO
	if _flight_sprite:
		rot = _flight_visual_lean * deg_to_rad(12.0)
		# Rotación sobre el centro del cuerpo; no alrededor de los pies.
		var pivot := Vector2(0.0, -float(data.h) * 0.5)
		origin = pivot - pivot.rotated(rot) + Vector2(0.0, sin(float(anim_t) * 0.085) * 1.5)
	elif state == S.KO and not skin.anims.has("ko"):
		rot = -PI * 0.5
	draw_set_transform(origin, rot, Vector2.ONE)
	CharDB.draw_frame(self, a, _anim_frame(a), dest, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)



func _draw_effect_anim(a: Dictionary, dest: Rect2, tint: Color = Color.WHITE) -> void:
	if a.is_empty() or a.get("tex") == null:
		return
	var n := maxi(1, int(a.get("frames", 1)))
	var frame := int(float(anim_t) * float(a.get("fps", 8.0)) / 60.0) % n
	CharDB.draw_frame(self, a, frame, dest, tint)

## Renderiza piezas visuales independientes. En rigs, bone/attach coloca cada pieza
## sobre un punto interpolado del hueso; sin rig usa coordenadas locales desde los pies.
func _draw_body_parts(w: float, h: float) -> void:
	var parts: Array = skin.get("body_parts", [])
	if parts.is_empty():
		return
	var rig: Dictionary = skin.get("rig", {})
	var bones: Array = rig.get("bones", [])
	var starts: Array[Vector2] = []
	var ends: Array[Vector2] = []
	var directions: Array[float] = []
	for i in range(bones.size()):
		var bone: Dictionary = bones[i]
		var parent := int(bone.get("parent", -1))
		var start := Vector2(0.0, -h * 0.55) + _rig_offset if parent < 0 else starts[parent].lerp(ends[parent], float(bone.get("attach", 1.0)))
		var angle := (float(_rig_angles[i]) if i < _rig_angles.size() else float(bone.get("angle", 0.0))) + (directions[parent] if parent >= 0 else 0.0)
		starts.append(start)
		ends.append(start + Vector2.DOWN.rotated(angle) * float(bone.get("length", 24.0)))
		directions.append(angle)
	var pose_key := "idle"
	match state:
		S.WALK: pose_key = "walk"
		S.AIR: pose_key = "air"
		S.ATTACK: pose_key = slot_in_use if slot_in_use != "" else "attack"
		S.HIT: pose_key = "hit"
		S.GUARD: pose_key = "guard"
		S.KO: pose_key = "ko"
	for part in CharDB.body_parts_in_z_order(parts):
		var anchor := Vector2(float(part.get("x", 0.0)), float(part.get("y", -60.0)))
		var angle := 0.0
		var bone_index := int(part.get("bone", -1))
		if bone_index >= 0 and bone_index < starts.size():
			anchor = starts[bone_index].lerp(ends[bone_index], float(part.get("attach", 1.0)))
			angle = directions[bone_index]
		var offset := Vector2(float(part.get("x", 0.0)), float(part.get("y", 0.0)))
		if bone_index >= 0 and bone_index < starts.size():
			anchor += offset.rotated(angle)
		var anims: Dictionary = part.get("anims", {})
		var anim: Dictionary = anims.get(pose_key, anims.get("attack", {}) if pose_key in ["ataque_1", "ataque_2", "ataque_3", "ulti"] else anims.get("idle", {}))
		var scale_value := float(part.get("scale", 1.0))
		var part_w := float(part.get("w", 24.0))
		var part_h := float(part.get("h", 24.0))
		var pivot := Vector2(float(part.get("pivot_x", 0.0)), float(part.get("pivot_y", 0.0)))
		draw_set_transform(anchor, angle + float(part.get("rotation", 0.0)), Vector2(scale_value, scale_value))
		if not anim.is_empty() and anim.get("tex") != null:
			var frame_count := maxi(1, int(anim.get("frames", 1)))
			var frame := int(float(state_t) * float(anim.get("fps", 8.0)) / 60.0)
			if state == S.ATTACK and attack != null and anims.has(pose_key):
				frame = clampi(int(float(atk_frame) / maxf(1.0, float(attack.startup + attack.active + attack.recovery)) * frame_count), 0, frame_count - 1)
			else:
				frame = frame % frame_count if bool(anim.get("loop", true)) else mini(frame, frame_count - 1)
			var fw := float(anim.get("fw", anim.tex.get_width() / frame_count))
			var fh := float(anim.get("fh", anim.tex.get_height()))
			var dest := Rect2(-pivot.x, -pivot.y, part_w if part_w > 2.0 else fw, part_h if part_h > 2.0 else fh)
			CharDB.draw_frame(self, anim, frame, dest, skin.get("tint", Color.WHITE) * visual_tint)
		else:
			draw_rect(Rect2(-pivot.x, -pivot.y, part_w, part_h), part.get("color", Color.WHITE))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	if data.is_empty():
		return
	var generic_down := _defeat_active and not _defeat_native
	var saved_state := state
	if generic_down:
		state = S.IDLE
	var w: float = data.w
	var h: float = data.h
	var col: Color = skin.get("color", data.color) * visual_tint
	if has_custom_color:
		col = custom_color * visual_tint
	if flash > 0:
		col = col.lerp(Color.WHITE, 0.7)
	if status.has("burn"):
		col = col.lerp(Color("#ff8a3d"), 0.25)
	if status.has("poison"):
		col = col.lerp(Color("#7bd957"), 0.25)
	if status.has("slow"):
		col = col.lerp(Color("#7fc8ff"), 0.3)

	_draw_borrowed_aura(w, h)
	var visual_mode := str(data.get("visual_mode", "assets"))
	var anim = _current_anim(visual_mode != "hybrid")
	var full_entrance: bool = entrance_frame >= 0 and anim != null and skin.get("anims", {}).get("intro", null) == anim
	if full_entrance:
		_draw_sprite(anim)
	elif bool(skin.get("body_parts_hide_base", false)):
		pass
	elif visual_mode == "rig" and _draw_rig(w, h, col):
		pass
	elif visual_mode == "stickman":
		_draw_stickman(w, h, col)
	elif form_character_id() == "metamorfo":
		_draw_metamorfo(w, h, col)
	elif form_character_id() == "operador":
		_draw_operator(w, h)
	elif form_character_id() == "sellador" and (visual_mode == "code" or anim == null):
		_draw_sellador(w, h, col)
	elif visual_mode != "code" and anim != null:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if not flying and not _defeat_active:
			draw_rect(Rect2(-w * 0.55, -4, w * 1.1, 8), Color(0, 0, 0, 0.35))
		_draw_sprite(anim)
		if form_character_id() == "sellador" and not _defeat_active and state != S.KO:
			_draw_sellador_sprite_extras(w, h)
	elif visual_mode != "assets" and _draw_code_visual():
		pass
	else:
		_draw_shape(col, w, h)
	if not full_entrance:
		_draw_body_parts(w, h)
	_draw_copied_head(w, h)
	if generic_down:
		state = saved_state
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if _heat_frame >= 0 and _using_heat():
		_draw_heat()
	elif uses_continuous_beam() and is_active():
		_draw_continuous_beam()
	if visual_level > 0 or visual_style != "":
		_draw_visual_overlay(w, h)

	# Un estado guard dibujado en code_visual es dueño de su escudo; no superponer el prefab.
	var code_has_guard: bool = visual_mode == "code" and data.get("code_visual", {}).has("guard")
	# Efectos propios de cada skin; props.shield sustituye el escudo procedural.
	if state == S.GUARD and form_character_id() != "operador" and not code_has_guard:
		var g: Dictionary = data.slots.escudo
		var ratio := clampf(guard_meter / float(g.meter), 0.0, 1.0)
		var gc: Color = g.color
		var cpos := Vector2(w * 0.35, -h * 0.5)
		var shield_prop: Dictionary = skin.get("props", {}).get("shield", {})
		var shield_fx: Dictionary = skin.get("effects", {}).get("shield", {})
		if not shield_prop.is_empty():
			# El prop físico reemplaza el escudo genérico y el overlay para evitar superposición.
			_draw_effect_anim(shield_prop, Rect2(cpos.x - h * 0.5, cpos.y - h * 0.62, h * 0.92, h * 1.24), Color.WHITE)
		elif not shield_fx.is_empty():
			_draw_effect_anim(shield_fx, Rect2(cpos.x - h * 0.45, cpos.y - h * 0.55, h * 0.9, h * 1.1), Color(gc, 0.35 + 0.65 * ratio))
		# Sin prop ni efecto propio: solo se muestra la pose defensiva del personaje.
		if guard_frames <= g.parry_window:
			var parry_fx: Dictionary = skin.get("effects", {}).get("parry", {})
			if not parry_fx.is_empty():
				_draw_effect_anim(parry_fx, Rect2(cpos.x - h * 0.55, cpos.y - h * 0.65, h * 1.1, h * 1.3))
	if dash_t > 0:
		var dash_fx: Dictionary = skin.get("effects", {}).get("dash", {})
		if not dash_fx.is_empty():
			_draw_effect_anim(dash_fx, Rect2(-w * 1.2, -h * 0.72, w * 2.4, h * 0.65))
	if flash > 0:
		var hit_fx: Dictionary = skin.get("effects", {}).get("hit_flash", {})
		if not hit_fx.is_empty():
			_draw_effect_anim(hit_fx, Rect2(-w * 0.9, -h * 1.05, w * 1.8, h * 1.1))
	if guard_break_t > 0:
		var break_fx: Dictionary = skin.get("effects", {}).get("guard_break", {})
		if not break_fx.is_empty():
			_draw_effect_anim(break_fx, Rect2(-w, -h * 1.15, w * 2.0, h * 1.2))
	if state == S.KO:
		var ko_fx: Dictionary = skin.get("effects", {}).get("ko_effect", {})
		if not ko_fx.is_empty():
			_draw_effect_anim(ko_fx, Rect2(-w, -h * 1.1, w * 2.0, h * 1.2))
	if revive_at >= 0 and state != S.KO:
		var fx: Dictionary = skin.get("effects", {}).get("revive", {})
		if not fx.is_empty():
			var frame := int((anim_t - revive_at) * float(fx.fps) / 60.0)
			if frame >= 0 and frame < int(fx.frames):
				CharDB.draw_frame(self, fx, frame, Rect2(-h * 0.75, -h * 1.4, h * 1.5, h * 1.5), Color.WHITE)
	if is_webbed():
		_draw_webbed_net()
	# marcas de estado
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var sx := -w * 0.4
	if round_protection > 0:
		draw_circle(Vector2(sx, -h - 14), 6, Color("#eaffea"))
		draw_arc(Vector2(sx, -h - 14), 8, 0, TAU, 24, Color("#ffd166"), 1.5)
		sx += 16.0
	for t in status.keys():
		var c := Color.WHITE
		match t:
			"burn": c = Color("#ff8a3d")
			"poison": c = Color("#7bd957")
			"slow": c = Color("#7fc8ff")
			"bleed": c = Color("#d83a3a")
			"silence": c = Color("#c58bff")
			"seal": c = Color("#8a8f9c")
			"webbed": c = Color("#eef6ff")
			"ward": c = Color("#ffd166")
			"immune": c = Color("#eaffea")
			_: c = Color("#cccccc")
		draw_circle(Vector2(sx, -h - 14), 5, c)
		sx += 14.0

## Malla persistente de hilos plateados que envuelve toda la hurtbox,
## dibujada sobre el luchador. Coste fijo y sin texturas extras.
func _draw_webbed_net() -> void:
	var box := hurtbox()
	var center: Vector2 = transform.affine_inverse() * box.get_center()
	var rx := maxf(10.0, box.size.x * 0.59)
	var ry := maxf(14.0, box.size.y * 0.57 / maxf(0.1, visual_scale))
	var line_width := clampf(minf(rx, ry) * 0.052, 1.25, 4.0)
	var rows: Array[PackedVector2Array] = []
	for r in range(7):
		var v := -0.94 + float(r) * (1.88 / 6.0)
		var half := rx * sqrt(maxf(0.0, 1.0 - v * v))
		var row := PackedVector2Array()
		for col in range(5):
			var u := float(col) / 4.0 * 2.0 - 1.0
			row.append(center + Vector2(half * u, ry * v + cos(u * PI * 0.5) * ry * 0.035))
		rows.append(row)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var threads := PackedVector2Array()
	for r in range(rows.size() - 1):
		for col in range(4):
			threads.append_array(PackedVector2Array([rows[r][col], rows[r + 1][col + 1], rows[r][col + 1], rows[r + 1][col]]))
		threads.append_array(PackedVector2Array([rows[r][0], rows[r + 1][0], rows[r][4], rows[r + 1][4]]))
	for r in [0, 2, 4, 6]:
		for col in range(4):
			threads.append(rows[r][col])
			threads.append(rows[r][col + 1])
	# Dos lotes fijos, en vez de una llamada de dibujo por cada hilo.
	draw_multiline(threads, Color(0.15, 0.22, 0.3, 0.8), line_width + 1.7, true)
	draw_multiline(threads, Color(0.9, 0.95, 1.0, 0.96), line_width, true)
	for r in [0, 2, 4, 6]:
		for col in [0, 2, 4]:
			draw_circle(rows[r][col], line_width * 0.9, Color("#f4f9ff"))


## Silueta procedural propia de Metamorfo: cada fase sustituye anatomía y pose, no solo el tinte.
func _draw_metamorfo(w: float, h: float, col: Color) -> void:
	var step := sin(float(anim_t) * 0.22) * 6.0 if state == S.WALK else 0.0
	var bob := absf(cos(float(anim_t) * 0.44)) * 2.0 if state == S.WALK else 0.0
	var strike := 9.0 if state == S.ATTACK and is_active() else 0.0
	var dark := col.darkened(0.48)
	var light := col.lightened(0.42)
	match phase_id:
		"ignicion":
			# Armadura ígnea: hombros anchos, cresta de fuego, placas y cola.
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.42,-h*0.78),Vector2(-w*0.72,-h*0.92),Vector2(-w*0.52,-h*0.56),Vector2(-w*0.2,-h*0.48)]),light)
			draw_colored_polygon(PackedVector2Array([Vector2(w*0.42,-h*0.78),Vector2(w*0.72,-h*0.92),Vector2(w*0.52,-h*0.56),Vector2(w*0.2,-h*0.48)]),light)
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.42,-h*0.82),Vector2(-w*0.3,-h*0.98),Vector2(-w*0.12,-h*0.84),Vector2(0,-h*1.08),Vector2(w*0.14,-h*0.86),Vector2(w*0.34,-h*1.0),Vector2(w*0.43,-h*0.8)]),Color("#ffb15b"))
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.42,-h*0.78),Vector2(w*0.42,-h*0.78),Vector2(w*0.32,-h*0.34),Vector2(0,-h*0.26),Vector2(-w*0.32,-h*0.34)]),col)
			draw_circle(Vector2(0,-h*0.88),w*0.25,light)
			draw_circle(Vector2(0,-h*0.88),w*0.16,dark)
			draw_line(Vector2(-w*0.22,-h*0.38),Vector2(-w*0.3+step,-h*0.06),dark, maxf(8,w*0.18))
			draw_line(Vector2(w*0.22,-h*0.38),Vector2(w*0.3-step,-h*0.06),dark, maxf(8,w*0.18))
			draw_line(Vector2(-w*0.18,-h*0.28),Vector2(-w*0.24+step,-2),light,maxf(8,w*0.17))
			draw_line(Vector2(w*0.18,-h*0.28),Vector2(w*0.24-step,-2),light,maxf(8,w*0.17))
			for i in range(4):
				draw_colored_polygon(PackedVector2Array([Vector2(-w*0.3+i*w*0.2,-h*0.4),Vector2(-w*0.22+i*w*0.2,-h*0.6),Vector2(-w*0.12+i*w*0.2,-h*0.38)]),Color("#ffd078"))
		"tempestad":
			# Forma aérea: cuerpo estrecho, alas segmentadas y antenas eléctricas.
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.16,-h*0.62),Vector2(-w*1.0,-h*0.9),Vector2(-w*0.72,-h*0.48),Vector2(-w*0.12,-h*0.36)]),Color("#8deaff"))
			draw_colored_polygon(PackedVector2Array([Vector2(w*0.16,-h*0.62),Vector2(w*1.0,-h*0.9),Vector2(w*0.72,-h*0.48),Vector2(w*0.12,-h*0.36)]),Color("#8deaff"))
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.22,-h*0.72),Vector2(0,-h*0.94),Vector2(w*0.22,-h*0.72),Vector2(w*0.13,-h*0.26),Vector2(-w*0.13,-h*0.26)]),col)
			draw_circle(Vector2(0,-h*0.84),w*0.17,light)
			draw_circle(Vector2(0,-h*0.84),w*0.1,dark)
			draw_line(Vector2(-w*0.08,-h*0.78),Vector2(-w*0.28,-h*1.05),light,4)
			draw_line(Vector2(w*0.08,-h*0.78),Vector2(w*0.28,-h*1.05),light,4)
			draw_line(Vector2(-w*0.12,-h*0.28),Vector2(-w*0.18+step,-2),dark,maxf(6,w*0.12))
			draw_line(Vector2(w*0.12,-h*0.28),Vector2(w*0.18-step,-2),dark,maxf(6,w*0.12))
			for side in [-1.0,1.0]:
				draw_line(Vector2(side*w*0.35,-h*0.65),Vector2(side*w*0.62,-h*0.32),Color.WHITE,3)
				draw_line(Vector2(side*w*0.62,-h*0.32),Vector2(side*w*0.48,-h*0.18),light,3)
		"abismo":
			# Cuerpo pesado, corona de cuernos, placas y apéndices del vacío.
			for side in [-1.0,1.0]:
				draw_colored_polygon(PackedVector2Array([Vector2(side*w*0.25,-h*0.72),Vector2(side*w*0.78,-h*0.98),Vector2(side*w*0.62,-h*0.55),Vector2(side*w*0.28,-h*0.4)]),dark)
				draw_line(Vector2(side*w*0.3,-h*0.42),Vector2(side*w*0.66,-h*0.22+step),light,maxf(7,w*0.14))
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.52,-h*0.72),Vector2(-w*0.32,-h*0.9),Vector2(0,-h*0.82),Vector2(w*0.32,-h*0.9),Vector2(w*0.52,-h*0.72),Vector2(w*0.42,-h*0.25),Vector2(0,-h*0.18),Vector2(-w*0.42,-h*0.25)]),col)
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.22,-h*0.82),Vector2(-w*0.1,-h*1.08),Vector2(0,-h*0.88),Vector2(w*0.1,-h*1.08),Vector2(w*0.22,-h*0.82)]),light)
			draw_circle(Vector2(0,-h*0.76),w*0.22,dark)
			draw_circle(Vector2(-w*0.08,-h*0.77),4,Color("#ffffff"))
			draw_circle(Vector2(w*0.08,-h*0.77),4,Color("#ffffff"))
			draw_line(Vector2(-w*0.28,-h*0.24),Vector2(-w*0.34+step,-2),dark,maxf(10,w*0.2))
			draw_line(Vector2(w*0.28,-h*0.24),Vector2(w*0.34-step,-2),dark,maxf(10,w*0.2))
			for i in range(3):
				draw_line(Vector2(-w*0.35,-h*0.5+float(i)*14),Vector2(-w*0.72,-h*0.36+float(i)*20),light,3)
				draw_line(Vector2(w*0.35,-h*0.5+float(i)*14),Vector2(w*0.72,-h*0.36+float(i)*20),light,3)
		_:
			# Organismo primordial: silueta humanoide orgánica con núcleo expuesto.
			draw_line(Vector2(-w*0.18,-h*0.32),Vector2(-w*0.22+step,-2),dark,maxf(7,w*0.16))
			draw_line(Vector2(w*0.18,-h*0.32),Vector2(w*0.22-step,-2),dark,maxf(7,w*0.16))
			draw_colored_polygon(PackedVector2Array([Vector2(-w*0.34,-h*0.72),Vector2(-w*0.24,-h*0.42),Vector2(0,-h*0.32),Vector2(w*0.24,-h*0.42),Vector2(w*0.34,-h*0.72),Vector2(w*0.2,-h*0.3),Vector2(-w*0.2,-h*0.3)]),col)
			draw_circle(Vector2(0,-h*0.82),w*0.19,light)
			draw_circle(Vector2(0,-h*0.82),w*0.1,Color("#eafff5"))
			draw_line(Vector2(-w*0.28,-h*0.65),Vector2(-w*0.52,-h*0.38-strike),light,maxf(6,w*0.13))
			draw_line(Vector2(w*0.28,-h*0.65),Vector2(w*0.52,-h*0.38+strike),light,maxf(6,w*0.13))
	# Núcleo pulsante común, con distinta geometría según la fase.
	var core_y := -h * (0.58 if phase_id == "abismo" else 0.55)
	draw_circle(Vector2(0,core_y),maxf(5.0,w*0.09),Color.WHITE)
	draw_circle(Vector2(0,core_y),maxf(8.0,w*0.16),Color(col,0.38+0.22*sin(float(anim_t)*0.18)))


func _draw_visual_overlay(w: float, h: float) -> void:
	var strength := clampf(float(maxi(visual_level, 1)) / 3.0, 0.35, 1.0)
	var pulse := 0.65 + 0.35 * sin(float(anim_t) * 0.24)
	var c := visual_tint
	match visual_style:
		"glitch":
			for i in range(visual_level + 2):
				var yy := -h * (0.2 + float((i * 17 + anim_t * 3) % 70) / 100.0)
				var shift := float((anim_t * 7 + i * 19) % 18) - 9.0
				draw_rect(Rect2(-w * 0.58 + shift, yy, w * (0.55 + 0.08 * i), 3.0 + visual_level), Color(c, 0.35 + 0.35 * pulse))
				draw_line(Vector2(-w * 0.45, yy), Vector2(w * 0.45, yy - 5), Color.WHITE, 1.2)
		"dark", "infected", "shadow":
			for i in range(visual_level + 2):
				var side := -1.0 if i % 2 == 0 else 1.0
				var y0 := -h * (0.28 + float(i) * 0.12)
				draw_line(Vector2(side * w * 0.12, y0), Vector2(side * w * 0.32, y0 - 12), Color(c, 0.8 * pulse), 2.0 + visual_level)
				draw_circle(Vector2(side * w * 0.3, y0 - 12), 3.0 + visual_level, Color(c, 0.75))
		"ice":
			for i in range(visual_level + 2):
				var xx := -w * 0.45 + float(i) * w * 0.28
				draw_colored_polygon(PackedVector2Array([Vector2(xx, -h * 0.45), Vector2(xx + 7, -h * 0.45 - 16 - visual_level * 3), Vector2(xx + 12, -h * 0.35)]), Color(c, 0.7))
		"stone":
			draw_rect(Rect2(-w * 0.48, -h * 0.92, w * 0.96, h * 0.82), Color(c, 0.12), false, 3.0)
		"fire", "electric", "aura":
			var radius := maxf(w, h) * (0.42 + 0.06 * visual_level)
			draw_arc(Vector2(0, -h * 0.52), radius, -PI * 0.85, PI * 0.85, 32, Color(c, 0.45 * pulse), 3.0 + visual_level)
			if visual_style == "electric":
				for i in range(visual_level + 1):
					var xx := float((anim_t * 11 + i * 23) % int(maxf(w, 1.0))) - w * 0.5
					draw_line(Vector2(xx, -h * 0.8), Vector2(xx + 7, -h * 0.55), Color.WHITE, 2.0)
		_: pass
	if visual_level >= 2:
		draw_arc(Vector2(0, -h * 0.52), maxf(w, h) * 0.52, 0.0, TAU, 40, Color(c, 0.3 * strength), 2.0)


## Dibuja la animación de código definida en character.json. Coordenadas desde los pies.

func _draw_operator(_w: float, h: float) -> void:
	var sc := h / 124.0
	var rot := -PI * 0.5 if state == S.KO else 0.0
	draw_set_transform(Vector2.ZERO, rot, Vector2(sc, sc))
	var step := sin(float(anim_t) * 0.22) * 5.0 if state == S.WALK else 0.0
	var bob := absf(cos(float(anim_t) * 0.44)) * 2.0 if state == S.WALK else 0.0
	var kick := 2.0 if state == S.ATTACK and is_active() else 0.0
	draw_circle(Vector2(0,-1),28,Color(0.04,0.06,0.07,0.35))
	# Piernas, botas y rodilleras
	draw_line(Vector2(-10,-48+bob),Vector2(-15+step,-20),Color("#303b34"),13)
	draw_line(Vector2(10,-48+bob),Vector2(15-step,-20),Color("#4a5745"),13)
	draw_line(Vector2(-15+step,-20),Vector2(-17+step,-5),Color("#3d493b"),10)
	draw_line(Vector2(15-step,-20),Vector2(17-step,-5),Color("#4d5945"),10)
	draw_rect(Rect2(-25+step,-8,17,7),Color("#171e1d"))
	draw_rect(Rect2(10-step,-8,17,7),Color("#171e1d"))
	draw_rect(Rect2(-21+step,-30,12,9),Color("#777a60"))
	draw_rect(Rect2(9-step,-30,12,9),Color("#777a60"))
	# Armadura y chaleco
	draw_colored_polygon(PackedVector2Array([Vector2(-23,-94+bob),Vector2(16,-94+bob),Vector2(23,-53+bob),Vector2(0,-45+bob),Vector2(-24,-54+bob)]),Color("#465343"))
	draw_colored_polygon(PackedVector2Array([Vector2(-16,-91+bob),Vector2(13,-91+bob),Vector2(17,-62+bob),Vector2(-17,-62+bob)]),Color("#68745a"))
	draw_colored_polygon(PackedVector2Array([Vector2(-10,-88+bob),Vector2(10,-88+bob),Vector2(12,-66+bob),Vector2(-12,-66+bob)]),Color("#2b3730"))
	draw_rect(Rect2(-7,-84+bob,14,5),Color("#b99a55"))
	draw_rect(Rect2(-20,-59+bob,40,7),Color("#1d2824"))
	for px in [-16.0,-5.0,7.0]:
		draw_rect(Rect2(px,-58+bob,7,8),Color("#8b784b"))
	draw_line(Vector2(-15,-89+bob),Vector2(12,-63+bob),Color("#252e29"),3)
	draw_line(Vector2(15,-89+bob),Vector2(-12,-63+bob),Color("#252e29"),3)
	# Hombreras, brazos y guantes
	draw_circle(Vector2(-21,-88+bob),7.5,Color("#69745b"))
	draw_circle(Vector2(20,-88+bob),7.5,Color("#69745b"))
	draw_line(Vector2(-20,-87+bob),Vector2(-7,-76+bob),Color("#4b5947"),10)
	draw_line(Vector2(20,-87+bob),Vector2(34,-78+bob-kick),Color("#53604b"),10)
	draw_circle(Vector2(-7,-76+bob),4.5,Color("#1b2420"))
	draw_circle(Vector2(34,-78+bob-kick),4.5,Color("#1b2420"))
	# Casco, visor y máscara
	draw_rect(Rect2(-5,-103+bob,10,9),Color("#29352f"))
	draw_circle(Vector2(0,-111+bob),12.5,Color("#3e4c40"))
	draw_colored_polygon(PackedVector2Array([Vector2(-13,-112+bob),Vector2(-10,-123+bob),Vector2(0,-128+bob),Vector2(11,-122+bob),Vector2(13,-112+bob)]),Color("#758064"))
	draw_rect(Rect2(-12,-115+bob,24,5),Color("#e3a44b"))
	draw_rect(Rect2(-8,-109+bob,16,7),Color("#222d29"))
	# Arma visible según la ranura activa
	if state == S.ATTACK:
		match slot_in_use:
			"ataque_1":
				draw_rect(Rect2(28,-83-kick,25,6),Color("#20292c"))
				draw_rect(Rect2(34,-78-kick,8,11),Color("#4b5147"))
				draw_line(Vector2(32,-85-kick),Vector2(52,-85-kick),Color("#a9a88e"),2)
			"ataque_2":
				draw_rect(Rect2(24,-85-kick,36,8),Color("#252e30"))
				draw_rect(Rect2(35,-78-kick,13,7),Color("#686047"))
				draw_rect(Rect2(55,-84-kick,9,5),Color("#12191b"))
			"ataque_3":
				draw_rect(Rect2(22,-91-kick,43,14),Color("#465344"))
				draw_rect(Rect2(57,-92-kick,12,16),Color("#b65f37"))
				draw_rect(Rect2(30,-95-kick,16,4),Color("#7b8569"))
			"ulti":
				draw_rect(Rect2(22,-91-kick,35,15),Color("#36433a"))
				draw_rect(Rect2(51,-90-kick,20,13),Color("#202a2c"))
				for yy in [-87.0,-82.0,-77.0]:
					draw_line(Vector2(67,yy-kick),Vector2(91,yy-kick),Color("#151b1c"),5)
					draw_circle(Vector2(92,yy-kick),2,Color("#bda15f"))
				draw_line(Vector2(31,-77-kick),Vector2(53,-66-kick),Color("#c1a15e"),3)
		if is_active() and (slot_in_use != "ulti" or anim_t % 3 != 0):
			var muzzle := 70.0 if slot_in_use == "ulti" else (68.0 if slot_in_use == "ataque_3" else 61.0)
			draw_colored_polygon(PackedVector2Array([Vector2(muzzle,-84),Vector2(muzzle+8,-94),Vector2(muzzle+7,-84),Vector2(muzzle+17,-81),Vector2(muzzle+7,-76)]),Color("#ffe08a"))
	else:
		draw_rect(Rect2(13,-52,13,5),Color("#222a28"))
		draw_rect(Rect2(20,-49,5,8),Color("#4a5148"))
	# Solo dibujar un escudo físico cuando el personaje aporte su propio asset.
	if state == S.GUARD:
		var shield_prop: Dictionary = skin.get("props", {}).get("shield", {})
		if not shield_prop.is_empty():
			_draw_effect_anim(shield_prop, Rect2(13,-111,42,88), Color.WHITE)
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)

## Sellador: taumaturgo de anulación con capucha, túnica ceremonial y sellos flotantes.
func _draw_sellador(w: float, h: float, col: Color) -> void:
	var pulse := 0.7 + 0.3 * sin(float(anim_t) * 0.12)
	var sway := sin(float(anim_t) * 0.07) * 2.0 if state == S.IDLE or state == S.WALK else 0.0
	var dark := Color("#241b3b")
	var mid := Color("#493568")
	var violet := Color("#9364c9")
	var pale := Color("#e4d7ff")
	var gold := Color("#d9b86c")
	var step := sin(float(anim_t) * 0.25) * 5.0 if state == S.WALK else 0.0
	draw_circle(Vector2(0, -1), w * 0.58, Color(0, 0, 0, 0.28))
	# Túnica acampanada con faldones y ribetes.
	draw_colored_polygon(PackedVector2Array([Vector2(-w*0.25,-h*0.73),Vector2(w*0.25,-h*0.73),Vector2(w*0.53+sway,-h*0.08),Vector2(w*0.31,-2),Vector2(-w*0.31,-2),Vector2(-w*0.53+sway,-h*0.08)]),dark)
	draw_colored_polygon(PackedVector2Array([Vector2(-w*0.18,-h*0.7),Vector2(w*0.18,-h*0.7),Vector2(w*0.25,-h*0.12),Vector2(0,-h*0.04),Vector2(-w*0.25,-h*0.12)]),mid)
	draw_line(Vector2(-w*0.43+sway,-h*0.1),Vector2(-w*0.19,-h*0.72),violet,3)
	draw_line(Vector2(w*0.43+sway,-h*0.1),Vector2(w*0.19,-h*0.72),violet,3)
	draw_line(Vector2(0,-h*0.12),Vector2(0,-h*0.69),gold,2)
	# Botas y piernas visibles en movimiento.
	draw_line(Vector2(-w*0.14,-h*0.22),Vector2(-w*0.22+step,-5),dark,maxf(6.0,w*0.16))
	draw_line(Vector2(w*0.14,-h*0.22),Vector2(w*0.22-step,-5),dark,maxf(6.0,w*0.16))
	draw_line(Vector2(-w*0.22+step,-5),Vector2(-w*0.34+step,-4),gold,5)
	draw_line(Vector2(w*0.22-step,-5),Vector2(w*0.34-step,-4),gold,5)
	# Emblema de sello en el pecho.
	draw_colored_polygon(PackedVector2Array([Vector2(0,-h*0.65),Vector2(w*0.13,-h*0.56),Vector2(0,-h*0.47),Vector2(-w*0.13,-h*0.56)]),pale)
	draw_circle(Vector2(0,-h*0.56),maxf(3.0,w*0.045),violet)
	# Hombros y brazos; las manos forman una guardia frontal sin esfera.
	draw_colored_polygon(PackedVector2Array([Vector2(-w*0.28,-h*0.76),Vector2(-w*0.12,-h*0.83),Vector2(0,-h*0.76),Vector2(-w*0.2,-h*0.66)]),violet)
	draw_colored_polygon(PackedVector2Array([Vector2(w*0.28,-h*0.76),Vector2(w*0.12,-h*0.83),Vector2(0,-h*0.76),Vector2(w*0.2,-h*0.66)]),mid)
	var left_hand := Vector2(-w*0.18,-h*(0.63 if state == S.GUARD else 0.55))
	var right_hand := Vector2(w*(0.2 if state == S.ATTACK else 0.17),-h*(0.62 if state == S.GUARD else 0.52))
	if state == S.ATTACK:
		right_hand.x += 10.0 + (8.0 if is_active() else 0.0)
	draw_line(Vector2(-w*0.2,-h*0.73),left_hand,violet,maxf(5.0,w*0.13))
	draw_line(Vector2(w*0.2,-h*0.73),right_hand,mid,maxf(5.0,w*0.13))
	draw_circle(left_hand,5.0,pale)
	draw_circle(right_hand,5.0,pale)
	# Capucha alta y máscara ceremonial.
	draw_colored_polygon(PackedVector2Array([Vector2(-w*0.29,-h*0.84),Vector2(-w*0.2,-h*1.02),Vector2(0,-h*1.08),Vector2(w*0.2,-h*1.02),Vector2(w*0.29,-h*0.84),Vector2(w*0.17,-h*0.79),Vector2(-w*0.17,-h*0.79)]),dark)
	draw_circle(Vector2(0,-h*0.91),w*0.19,mid)
	draw_colored_polygon(PackedVector2Array([Vector2(-w*0.15,-h*0.91),Vector2(0,-h*0.85),Vector2(w*0.15,-h*0.91),Vector2(w*0.1,-h*0.84),Vector2(-w*0.1,-h*0.84)]),pale)
	draw_line(Vector2(-w*0.09,-h*0.91),Vector2(w*0.09,-h*0.91),dark,3)
	draw_circle(Vector2(-w*0.075,-h*0.93),2,Color.WHITE)
	draw_circle(Vector2(w*0.075,-h*0.93),2,Color.WHITE)
	# Cinco runas independientes orbitan el cuerpo; no forman una barrera automática.
	for i in range(5):
		var a := -PI*0.9 + float(i)*PI*0.45 + float(anim_t)*0.008
		var center := Vector2(cos(a)*w*0.42,-h*0.57+sin(a)*h*0.22)
		draw_colored_polygon(PackedVector2Array([center+Vector2(0,-4),center+Vector2(3,0),center+Vector2(0,4),center+Vector2(-3,0)]),Color(pale,0.45+0.45*pulse))
	if state == S.ATTACK and is_active():
		draw_arc(right_hand,18,-1.2,1.2,16,Color(pale,pulse),3)
	if state == S.GUARD:
		draw_arc(Vector2(0,-h*0.58),w*0.34,-1.1,1.1,20,Color(gold,0.5*pulse),2)
	_draw_sellador_extras(w, h, pulse, sway, violet, pale, gold)


## Anillo de sello: círculo doble con rayos y puntos rúnicos (solo dibujo).
func _seal_ring(center: Vector2, r: float, rot: float, col: Color, spokes: int, width: float) -> void:
	draw_arc(center, r, 0.0, TAU, 44, col, width)
	draw_arc(center, r * 0.76, 0.0, TAU, 36, Color(col, col.a * 0.6), 1.0)
	for i in range(spokes):
		var a: float = rot + float(i) * TAU / float(spokes)
		var dir := Vector2(cos(a), sin(a))
		draw_line(center + dir * r * 0.76, center + dir * r, col, width)
		draw_circle(center + dir * r * 1.08, maxf(1.5, width * 0.9), col)


func _draw_sellador_extras(w: float, h: float, pulse: float, sway: float, violet: Color, pale: Color, gold: Color) -> void:
	var t: float = float(anim_t)
	# Sello rúnico plano bajo los pies (elipse aplastada) que gira despacio.
	draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.0, 0.24))
	_seal_ring(Vector2.ZERO, w * 0.95, t * 0.02, Color(violet, 0.28 + 0.12 * pulse), 6, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Cintas de la estola que ondean tras la espalda.
	for k in range(2):
		var base := Vector2(-w * 0.16, -h * (0.7 - float(k) * 0.12))
		var prev := base
		for j in range(1, 5):
			var u: float = float(j) / 4.0
			var p := base + Vector2(-u * w * (0.55 + 0.1 * float(k)) + sway * u, u * h * 0.18 + sin(t * 0.09 + u * 3.0 + float(k)) * 3.5 * u)
			draw_line(prev, p, Color(violet if k == 0 else pale, 0.85 - u * 0.4), maxf(1.5, 4.0 * (1.0 - u)))
			prev = p
	# Efectos de cada habilidad mientras está activa.
	if state == S.ATTACK and is_active():
		var hand := Vector2(w * 0.2 + 18.0, -h * 0.52)
		match slot_in_use:
			"ataque_1":   # Sello del silencio: sello pequeño frente a la mano
				_seal_ring(hand + Vector2(14, 0), 15.0, t * 0.12, Color(pale, 0.9), 5, 2.0)
			"ataque_2":   # Grillete: dos arcos que se cierran
				draw_arc(hand + Vector2(10, 0), 17.0, 0.6, 2.5, 12, Color(0.78, 0.8, 0.88, 0.9), 3)
				draw_arc(hand + Vector2(10, 0), 17.0, 3.8, 5.7, 12, Color(0.78, 0.8, 0.88, 0.9), 3)
			"ataque_3":   # Disipar: onda de ruptura
				for k in range(3):
					draw_arc(hand + Vector2(8, 0), 12.0 + float(k) * 9.0, -1.0, 1.0, 12, Color(pale, 0.85 - float(k) * 0.25), 2.5)
			"ulti":       # Juicio del vacío: gran sello alrededor del cuerpo
				_seal_ring(Vector2(0, -h * 0.55), h * 0.62, t * 0.05, Color(gold, 0.85), 8, 3.0)
				_seal_ring(Vector2(0, -h * 0.55), h * 0.44, -t * 0.07, Color(pale, 0.7), 6, 2.0)
	# Estados de protección propios: ward (anillo pálido) e immune (anillo dorado).
	if status.has("ward"):
		draw_arc(Vector2(0, -h * 0.55), h * 0.58, 0.0, TAU, 40, Color(pale, 0.35 + 0.3 * pulse), 2.5)
	if status.has("immune"):
		for i in range(12):
			var a: float = float(i) * TAU / 12.0 + t * 0.03
			draw_arc(Vector2(0, -h * 0.55), h * 0.66, a, a + 0.28, 4, Color(gold, 0.7), 2.5)



## Efectos persistentes del Sellador ilustrado. La animación de sprites ya
## contiene sus gestos, tela y sellos de ataque; no dibujar el cuerpo legacy.
func _draw_sellador_sprite_extras(w: float, h: float) -> void:
	var t := float(anim_t)
	var pulse := 0.5 + 0.5 * sin(t * 0.09)
	var violet := Color("#c58bff")
	var pale := Color("#e6d7ff")
	var gold := Color("#ffd166")
	if grounded():
		draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.0, 0.24))
		_seal_ring(Vector2.ZERO, w * 0.95, t * 0.02, Color(violet, 0.28 + 0.12 * pulse), 6, 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if status.has("ward"):
		draw_arc(Vector2(0, -h * 0.55), h * 0.58, 0.0, TAU, 40, Color(pale, 0.35 + 0.3 * pulse), 2.5)
	if status.has("immune"):
		for i in range(12):
			var a: float = float(i) * TAU / 12.0 + t * 0.03
			draw_arc(Vector2(0, -h * 0.55), h * 0.66, a, a + 0.28, 4, Color(gold, 0.7), 2.5)


func _draw_code_visual() -> bool:
	var visuals: Dictionary = data.get("code_visual", {})
	if visuals.is_empty():
		return false
	var key := "idle"
	match state:
		S.WALK: key = "walk"
		S.AIR: key = "air"
		S.ATTACK: key = slot_in_use if visuals.has(slot_in_use) else "attack"
		S.HIT: key = "hit"
		S.GUARD: key = "guard"
		S.KO: key = "ko"
	var spec: Dictionary = visuals.get(key, {})
	if spec.is_empty() and key != "idle":
		spec = visuals.get("idle", {})
	if spec.is_empty():
		return false
	var frames: Array = spec.get("frames", [])
	if frames.is_empty():
		return false
	var frame_index := 0
	if state == S.ATTACK and attack != null:
		var total := maxi(1, attack.startup + attack.active + attack.recovery)
		frame_index = clampi(int(float(atk_frame) / float(total) * frames.size()), 0, frames.size() - 1)
	else:
		var k := int(float(state_t) * float(spec.get("fps", 8.0)) / 60.0)
		frame_index = (k % frames.size()) if bool(spec.get("loop", true)) else mini(k, frames.size() - 1)
	for part in frames[frame_index]:
		var color: Color = part.get("color", Color.WHITE)
		var pivot := Vector2(float(part.get("pivot_x", 0.0)), float(part.get("pivot_y", 0.0)))
		var part_scale := Vector2(float(part.get("scale_x", 1.0)), float(part.get("scale_y", 1.0)))
		var part_rotation := deg_to_rad(float(part.get("rotation", 0.0)))
		var transformed: bool = pivot != Vector2.ZERO or part_scale != Vector2.ONE or not is_zero_approx(part_rotation)
		if transformed:
			draw_set_transform(pivot, part_rotation, part_scale)
		match str(part.get("type", "")):
			"rect":
				var rect_pos := Vector2(float(part.get("x", 0.0)), float(part.get("y", 0.0))) - pivot
				draw_rect(Rect2(rect_pos, Vector2(float(part.get("w", 1.0)), float(part.get("h", 1.0)))), color)
			"circle":
				var circle_pos := Vector2(float(part.get("x", 0.0)), float(part.get("y", 0.0))) - pivot
				draw_circle(circle_pos, maxf(0.5, float(part.get("r", 1.0))), color)
			"line":
				var line_start := Vector2(float(part.get("x", 0.0)), float(part.get("y", 0.0))) - pivot
				var line_end := Vector2(float(part.get("x2", 0.0)), float(part.get("y2", 0.0))) - pivot
				draw_line(line_start, line_end, color, maxf(1.0, float(part.get("w", 2.0))))
			"polygon":
				var points: PackedVector2Array = part.get("points", PackedVector2Array())
				var local_points := PackedVector2Array()
				for point in points:
					local_points.append(point - pivot)
				draw_colored_polygon(local_points, color)
		if transformed:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


## Dibujo de respaldo con formas simples (personajes sin sprites o con sprites que fallaron).
func _draw_stickman(w: float, h: float, col: Color) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if state != S.KO:
		draw_rect(Rect2(-w * 0.7, -3, w * 1.4, 6), Color(0, 0, 0, 0.3))
	var kind := "idle"
	match state:
		S.WALK: kind = "walk"
		S.AIR: kind = "air"
		S.ATTACK: kind = "attack"
		S.HIT: kind = "hit"
		S.GUARD: kind = "guard"
		S.KO: kind = "ko"
	var ctx := {"kind": kind, "t": anim_t, "state_t": state_t, "af": atk_frame, "slot": slot_in_use, "vy": vel.y, "dash": dash_t > 0}
	if kind == "attack" and attack != null:
		ctx["startup"] = attack.startup
		ctx["active"] = attack.active
		ctx["recovery"] = attack.recovery
	elif kind == "attack":
		ctx["kind"] = "idle"
	StickmanDraw.render(self, StickmanDraw.pose(ctx), col, h, anim_t)


func _draw_shape(col: Color, w: float, h: float) -> void:
	# Personaje procedural articulado: la pose cambia con cada estado del combate.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(-w * 0.55, -4, w * 1.1, 8), Color(0, 0, 0, 0.35))
	var dark := col.darkened(0.38)
	var light := col.lightened(0.28)
	var phase := float(anim_t) * 0.22
	var walk := sin(phase) if state == S.WALK else 0.0
	var bob := absf(cos(phase * 2.0)) * 2.5 if state == S.WALK else 0.0
	var torso_shift := Vector2.ZERO
	var head_tilt := 0.0
	var leg_spread := 0.0
	var arm_reach := 0.0
	var arm_lift := 0.0
	var rotation := 0.0
	match state:
		S.AIR:
			leg_spread = 0.22
			arm_lift = -0.55 if vel.y < 0.0 else 0.35
			torso_shift.y = -3.0
		S.ATTACK:
			if attack != null:
				var progress := clampf(float(atk_frame) / float(maxi(1, attack.startup + attack.active)), 0.0, 1.0)
				arm_reach = lerpf(-0.15, 1.0, progress)
				arm_lift = -0.18
				torso_shift.x = -w * 0.06
		S.HIT:
			torso_shift = Vector2(-w * 0.10, -2.0)
			head_tilt = 0.18
			arm_lift = 0.65
		S.GUARD:
			arm_reach = 0.2
			arm_lift = -0.9
			torso_shift.x = -w * 0.04
		S.KO:
			rotation = -PI * 0.5
			torso_shift.y = 2.0
	var hip_y := -h * 0.34 + bob
	var shoulder := Vector2(torso_shift.x, -h * 0.68 + torso_shift.y + bob)
	var hip := Vector2(torso_shift.x, hip_y + torso_shift.y)
	# piernas con zancada alternada
	var left_foot := Vector2(-w * 0.2 + walk * w * 0.16, -2.0)
	var right_foot := Vector2(w * 0.2 - walk * w * 0.16, -2.0)
	if state == S.AIR:
		left_foot = Vector2(-w * 0.28, -h * 0.12)
		right_foot = Vector2(w * 0.28, -h * 0.18)
	elif state == S.KO:
		left_foot = Vector2(-w * 0.2, -2.0)
		right_foot = Vector2(w * 0.2, -2.0)
	draw_set_transform(Vector2.ZERO, rotation, Vector2.ONE)
	# piernas y botas
	draw_line(hip + Vector2(-w * 0.13, 0), Vector2(left_foot.x, -h * 0.17 + bob), dark, maxf(5.0, w * 0.17))
	draw_line(hip + Vector2(w * 0.13, 0), Vector2(right_foot.x, -h * 0.17 + bob), dark, maxf(5.0, w * 0.17))
	draw_rect(Rect2(left_foot.x - w * 0.12, left_foot.y - 7, w * 0.25, 7), Color("#252525"))
	draw_rect(Rect2(right_foot.x - w * 0.12, right_foot.y - 7, w * 0.25, 7), Color("#252525"))
	# torso, cuello y cabeza
	draw_rect(Rect2(torso_shift.x - w * 0.31, -h * 0.78 + torso_shift.y + bob, w * 0.62, h * 0.43), col)
	draw_rect(Rect2(torso_shift.x - w * 0.12, -h * 0.88 + torso_shift.y + bob, w * 0.24, h * 0.12), dark)
	draw_circle(Vector2(torso_shift.x, -h * 0.91 + torso_shift.y + bob), h * 0.115, light)
	draw_line(Vector2(torso_shift.x + w * 0.03, -h * 0.93 + torso_shift.y + bob), Vector2(torso_shift.x + w * 0.15, -h * 0.93 + torso_shift.y + bob), Color.BLACK, 3.0)
	# brazos articulados: el brazo delantero ejecuta ataque, guardia y reacción
	var back_hand := shoulder + Vector2(-w * 0.43, h * 0.02 + walk * 3.0)
	var front_hand := shoulder + Vector2(w * (0.38 + arm_reach * 0.5), h * (0.10 + arm_lift * 0.10))
	if state == S.ATTACK and attack != null and attack.kind == "melee":
		front_hand.x = maxf(front_hand.x, attack.hitbox.position.x + attack.hitbox.size.x * clampf(float(atk_frame) / float(maxi(1, attack.startup)), 0.35, 1.0))
	draw_line(shoulder + Vector2(-w * 0.18, 0), back_hand, light, maxf(4.0, w * 0.13))
	draw_line(shoulder + Vector2(w * 0.18, 0), front_hand, light, maxf(4.0, w * 0.13))
	draw_circle(back_hand, maxf(3.0, w * 0.07), light)
	draw_circle(front_hand, maxf(3.0, w * 0.07), light)
	if state == S.ATTACK and attack != null and attack.kind != "melee":
		var glow: Color = attack.projectile.color if attack.kind == "projectile" else attack.color
		draw_circle(front_hand, 9.0 + float(anim_t % 6), Color(glow, 0.55))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)



# Control de vuelo compartido: tres pulsaciones para despegar o aterrizar.
func _flight_input(inp: Dictionary) -> void:
	var down := bool(inp.get("down", false))
	var press := down and not _down_prev
	_down_prev = down
	_heat_hold = bool(inp.get("a2_hold", false))
	var vertical := float(inp.get("vertical", 1.0 if down else 0.0))
	if bool(inp.get("shield_from_down", false)):
		vertical = 0.0
	_drive = Vector2(float(inp.get("move", 0.0)), vertical).limit_length()
	if _tap_left > 0:
		_tap_left -= 1
	else:
		_lift_taps = 0
		_drop_taps = 0
	if state in [S.KO, S.HIT] or _carry > 0 or (guard_anchored() and not flying):
		return
	if not flying and bool(inp.get("jump", false)):
		if _lift_taps == 0:
			_tap_left = 45
		_lift_taps += 1
		if _lift_taps >= 3:
			flying = true
			if state == S.GUARD:
				state = S.AIR
				guard_frames = 0
			_lift_taps = 0
			_drop_taps = 0
			vel = Vector2.ZERO
			var takeoff_floor_y: float = Game.GROUND_Y
			if fight != null:
				takeoff_floor_y = float(fight.stage_spawn_y(pos.x))
			var launch_origin := pos
			pos.y = minf(pos.y, takeoff_floor_y - 64.0)
			if fight != null:
				fight.resolve_solid_motion(self, launch_origin)
			_snd("dash")
	if flying:
		jump_buf = 0
		if press:
			if _drop_taps == 0:
				_tap_left = 45
			_drop_taps += 1
			if _drop_taps >= 3:
				flying = false
				_drop_taps = 0
				_lift_taps = 0
				_tap_left = 0
				_drive = Vector2.ZERO
				# Al aterrizar nunca se conserva una pose de escudo: el modo de vuelo
				# debe devolver el control al movimiento/caída normal.
				if state == S.GUARD:
					state = S.AIR
					guard_frames = 0
				vel.y = maxf(4.0, vel.y)


func _using_heat() -> bool:
	return state == S.ATTACK and attack != null and not attack.has("beam_config") and ((form_character_id() == "superman" and slot_in_use == "ataque_2") or bool(attack.get("_copy_heat", false)))


func _heat_eye_y() -> float:
	return -float(data.h) * 0.68 if attack != null and attack.get("_copy_heat", false) else -148.0


## Alcance finito de Superman; la copia aleatoria y los demás rayos mantienen sus reglas.
func heat_max_range() -> float:
	return 470.0 if form_character_id() == "superman" else 1500.0


func _heat_points() -> Dictionary:
	var origin := pos + Vector2(6.0 * facing, _heat_eye_y())
	var dir := _heat_world_direction()
	if form_character_id() == "superman":
		dir = dir.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2(float(facing), 0.0)
	return {"start": origin, "end": origin + dir * heat_max_range()}


func _heat_world_direction() -> Vector2:
	if aim_input.length() > 0.08:
		return aim_input
	if not npc_focus.is_empty():
		return (fight.entity_rect(npc_focus).get_center() - pos - Vector2(6.0 * facing, _heat_eye_y())).normalized()
	return Vector2(facing, 0.0)


func _tick_heat() -> void:
	if attack == null:
		_end_attack()
		return
	if _heat_frame < 0:
		atk_frame += 1
		if atk_frame <= attack.startup:
			return
		_heat_frame = 0
	else:
		var sustaining_clash: bool = fight != null and fight.beam_clash_holds(self)
		if not _heat_hold or (not attack.get("_copy_heat", false) and energy < 0.5 and not sustaining_clash) or (attack.get("_copy_heat", false) and (not randomized_copy or (_heat_frame >= 120 and not sustaining_clash))):
			_end_attack()
			return
		if not attack.get("_copy_heat", false):
			energy = maxf(0.0, energy - 0.5)
		_heat_frame += 1
		atk_frame = attack.startup + 1 + (_heat_frame % 9)
	if absf(aim_input.x) > 0.08:
		facing = 1 if aim_input.x > 0.0 else -1


## Segmento visual del calor: mismo origen y extremo mundial que el daño.
func _heat_render_segment() -> Dictionary:
	var points := _heat_points()
	var world_start: Vector2 = points.start
	var world_end: Vector2 = points.end
	if fight != null and opp != null:
		var reflect_at: Vector2 = fight.beam_guard_intersection(self, opp, attack, world_start, world_end)
		var clash_at: Vector2 = fight.beam_clash_endpoint(self)
		if clash_at.is_finite():
			reflect_at = clash_at
		if reflect_at.is_finite():
			world_end = world_start + (reflect_at - world_start).limit_length(heat_max_range())
	var a := world_start - pos
	var b := world_end - pos
	return {"start": Vector2(a.x * facing, a.y), "end": Vector2(b.x * facing, b.y)}


func _draw_heat() -> void:
	var world_dir := _heat_world_direction()
	var local_dir := Vector2(world_dir.x * float(facing), world_dir.y).normalized()
	if local_dir.length_squared() < 0.01:
		local_dir = Vector2(1.0, 0.0)
	var pulse := 0.82 + 0.18 * sin(float(anim_t) * 0.7)
	var start := Vector2(2.0, _heat_eye_y())
	var finish := start + local_dir * heat_max_range()
	if fight != null and opp != null and form_character_id() != "superman":
		var world_start := pos + Vector2(6.0 * facing, _heat_eye_y())
		var reflect_at: Vector2 = fight.beam_guard_intersection(self, opp, attack, world_start, world_start + world_dir * 1500.0)
		var clash_at: Vector2 = fight.beam_clash_endpoint(self)
		if clash_at.is_finite():
			reflect_at = clash_at
		if reflect_at.is_finite():
			var delta := reflect_at - pos
			finish = Vector2(delta.x * facing, delta.y)
	if form_character_id() == "superman":
		var segment := _heat_render_segment()
		start = segment.start
		finish = segment.end
	draw_line(start, finish, Color(1.0, 0.02, 0.05, 0.20 * pulse), 18.0, true)
	draw_line(start, finish, Color("#ff1536"), 7.0, true)
	draw_line(start, finish, Color("#fff2ce"), 2.0, true)
	for eye in [Vector2(2.0, _heat_eye_y()), Vector2(11.0, _heat_eye_y())]:
		draw_circle(eye, 5.0 + pulse, Color(1.0, 0.12, 0.06, 0.85))


## Rayo opt-in: usa los cuadros normales del ataque, no la energía por
## tick ni el botón sostenido de visión de calor.
func uses_continuous_beam() -> bool:
	return state == S.ATTACK and attack != null and attack.has("beam_config")


func uses_energy_beam() -> bool:
	return uses_continuous_beam() and attack.beam_config.has("energy_per_tick")


func _beam_target() -> Vector2:
	if fight != null and not npc_focus.is_empty() and float(npc_focus.get("hp", 0.0)) > 0.0 and int(npc_focus.get("life", 0)) > 0:
		return fight.entity_rect(npc_focus).get_center()
	if opp != null:
		# Elegir una parte real, no el hueco entre varias cajas anatómicas.
		var biggest: Rect2 = opp.hurtbox()
		var largest := -1.0
		for part in opp.hurtbox_parts():
			var box: Rect2 = part.rect
			if box.get_area() > largest:
				biggest = box
				largest = box.get_area()
		return biggest.get_center()
	return pos + Vector2(100.0 * facing, -float(data.h) * 0.5)


func continuous_beam_points() -> Dictionary:
	var config: Dictionary = attack.beam_config
	var start := pos + Vector2(float(facing) * float(config.origin_x), float(config.origin_y))
	var aim := aim_input.normalized() if aim_input.length() > 0.08 else (_beam_target() - start).normalized()
	if aim.length_squared() < 0.01:
		aim = Vector2(facing, 0.0)
	# No atraviesa el cuerpo propio a quemarropa. La orientación sigue el
	# joystick o el objetivo; el origen siempre permanece en la boca.
	if aim.x * facing < 0.0:
		aim = Vector2(float(facing) * 0.12, aim.y).normalized()
	return {"start": start, "end": start + aim * float(config.range), "direction": aim}


## Geometría y color de cualquier emisión continua de luchador.
func clash_beam_points() -> Dictionary:
	if uses_continuous_beam() and is_active():
		var result := continuous_beam_points()
		result.width = float(attack.beam_config.thickness)
		result.color = attack.color
		return result
	if _using_heat() and _heat_frame >= 0:
		var points := _heat_points()
		points.width = 7.0
		points.color = Color("#ff1536")
		return points
	return {}


func _draw_continuous_beam() -> void:
	if fight == null or opp == null or opp.state == S.KO or fight.phase != "fight":
		return
	var points := continuous_beam_points()
	var trace: Dictionary = fight.continuous_beam_trace(self, attack, points.start, points.end)
	var inverse := transform.affine_inverse()
	var start: Vector2 = inverse * points.start
	var clash_at: Vector2 = fight.beam_clash_endpoint(self)
	var finish: Vector2 = inverse * (clash_at if clash_at.is_finite() else trace.end)
	var width := float(attack.beam_config.thickness)
	var c: Color = attack.color
	var pulse := 0.9 + sin(float(anim_t) * 0.67) * 0.1
	if attack.beam_config.get("visual_style", "energy") == "ice":
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_ice_stream_on(self, start, finish, width, anim_t, bool(trace.contact) or clash_at.is_finite())
		return
	# La línea permanece visible durante todos los frames activos: núcleo,
	# corona difusa y brillo de boca, sin convertirla en proyectiles.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_line(start, finish, Color(c, 0.16), width * 2.4 * pulse, true)
	draw_line(start, finish, Color(c, 0.45), width * 1.55, true)
	draw_line(start, finish, c, width, true)
	draw_line(start, finish, c.lerp(Color.WHITE, 0.79), width * 0.36 * pulse, true)
	draw_circle(start, width * 0.83 * pulse, Color(c, 0.66))
	draw_circle(start, width * 0.39, c.lerp(Color.WHITE, 0.88))
	if trace.contact:
		draw_circle(finish, width * 0.61, Color(c, 0.65))
		draw_circle(finish, width * 0.27, c.lerp(Color.WHITE, 0.76))


## Corriente de escarcha y cristales. Solo dibujo local: usa los extremos
## exactos de la traza ya resuelta y un reloj de simulación, sin RNG global,
## partículas con estado, hitboxes adicionales ni daño. Presupuesto fijo.
static func draw_ice_stream_on(canvas: CanvasItem, start: Vector2, finish: Vector2, width: float, tick: int, contact: bool, opacity: float = 1.0) -> void:
	var delta := finish - start
	var length := delta.length()
	if length < 0.01 or opacity <= 0.0:
		return
	var dir := delta / length
	var side := Vector2(-dir.y, dir.x)
	var w := clampf(width, 2.0, 100.0)
	var age := float(tick)
	# Estela continua de escarcha mate con bordes ondulados y rugosos.
	# No hay línea lisa, corona brillante, núcleo ni bolas de energía.
	var lobes := clampi(ceili(length / maxf(7.0, w * 0.43)), 5, 64)
	for layer in range(2):
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		for i in range(lobes + 1):
			var q := float(i) / float(lobes) * length
			var phase := q * 0.20 - age * 0.63 + float(layer) * 2.3
			var drift := side * (sin(q * 0.057 - age * 0.17 + float(layer)) * w * 0.13)
			var center := start + dir * q + drift
			var gate := clampf(q / maxf(1.0, w * 0.7), 0.25, 1.0)
			var r := w * (0.32 + 0.10 * sin(phase) + 0.075 * sin(phase * 2.37)) * gate
			if layer == 1:
				r *= 0.62
				center += side * cos(phase * 0.55) * w * 0.11
			upper.append(center + side * r)
			lower.append(center - side * r * (0.78 + 0.18 * cos(phase * 1.7)))
		lower.reverse()
		upper.append_array(lower)
		canvas.draw_colored_polygon(upper, Color("#b7dce7" if layer == 0 else "#e8f2f4", (0.35 if layer == 0 else 0.23) * opacity))
	# Pequeñas capas de niebla arrastrada, ligeramente irregulares, no burbujas.
	var wisps := clampi(ceili(length / maxf(12.0, w * 0.72)), 3, 36)
	for i in range(wisps):
		var q := fposmod(float(i) / float(wisps) * length + age * 6.3, length)
		var phase := float(i) * 2.399 + age * 0.09
		var center := start + dir * q + side * (sin(phase * 1.31) * w * 0.29)
		var left := minf(w * (0.45 + 0.10 * sin(phase)), q)
		var right := minf(w * (0.57 + 0.12 * cos(phase)), length - q)
		var r := w * (0.19 + 0.08 * sin(phase * 1.73))
		canvas.draw_colored_polygon(PackedVector2Array([center-dir*left,center-dir*left*0.4+side*r,center+dir*right*0.45+side*r*0.75,center+dir*right,center+dir*right*0.15-side*r*0.75,center-dir*left*0.62-side*r]),Color("#d0e7ee",0.34*opacity))
	# Láminas y astillas de hielo en tres carriles, con facetas visibles.
	var shards := clampi(ceili(length / maxf(8.0, w * 0.43)), 6, 48)
	for i in range(shards):
		var q := fposmod(float(i) / float(shards) * length + age * (7.7 + float(i % 3) * 1.3), length)
		var lane := float(i % 3 - 1)
		var center := start + dir * q + side * (lane * w * 0.30 + sin(age * 0.14 + float(i) * 1.9) * w * 0.13)
		var r := w * (0.12 + 0.026 * float(i % 4))
		var nose := center + dir * minf(w * (0.34 + 0.08 * float(i % 4)), length - q)
		var tail := center - dir * minf(w * (0.27 + 0.05 * float(i % 3)), q)
		var a := center + side * r
		var b := center - side * (r * 0.84)
		canvas.draw_colored_polygon(PackedVector2Array([tail, a, nose, b]), Color("#a7d1e3", 0.94 * opacity))
		canvas.draw_colored_polygon(PackedVector2Array([tail, a, nose]), Color("#f1f8fa", 0.95 * opacity))
		canvas.draw_colored_polygon(PackedVector2Array([tail, nose, b]), Color("#6fa6bf", 0.91 * opacity))
	# Nieve granulada que se desvía hacia los bordes de la corriente.
	var flakes := clampi(ceili(length / 34.0), 4, 26)
	for i in range(flakes):
		var q := fposmod(float(i) / float(flakes) * length + age * 4.2, length)
		var ripple := sin(float(i) * 2.7 + age * 0.12)
		var p := start + dir * q + side * (ripple * w * 0.76)
		var r := 1.2 + 0.44 * float(i % 3)
		canvas.draw_colored_polygon(PackedVector2Array([p - dir * r, p + side * r, p + dir * r, p - side * r]), Color("#eff7f8", 0.85 * opacity))
	# La boca/mano y el contacto se leen como pequeños cristales quebradizos,
	# no como esferas de energía. No van más allá del punto de contacto.
	for i in range(5):
		var side_sign := -1.0 if i % 2 == 0 else 1.0
		var travel := minf(length, w * 0.10 * float(i))
		var base := start + dir * travel
		var tip := base + dir * minf(length - travel, w * (0.28 + float(i) * 0.07)) + side * side_sign * w * (0.2 + float(i % 3) * 0.14)
		canvas.draw_colored_polygon(PackedVector2Array([base - side * w * 0.10, tip, base + side * w * 0.12]), Color("#dceef5", 0.88 * opacity))
	if contact:
		for i in range(7):
			var angle := (float(i) / 6.0 - 0.5) * PI
			var d := -dir * cos(angle) + side * sin(angle)
			var r := w * (0.24 + float(i % 3) * 0.11) * (0.84 + 0.16 * sin(age * 0.25 + i))
			var tip := finish + d * r * 1.65
			var n := Vector2(-d.y, d.x) * r * 0.25
			canvas.draw_colored_polygon(PackedVector2Array([finish, finish + d * r * 0.5 + n, tip, finish + d * r * 0.5 - n]), Color("#e7f4f6", 0.83 * opacity))


func resolve_continuous_beam() -> void:
	if fight != null and fight.beam_clash_holds(self):
		return
	if fight == null or opp == null or opp.state == S.KO or not uses_continuous_beam() or not is_active() or fight.phase != "fight" or fight.domain_locked(self):
		return
	# Un frame de simulación congelado jamás puede infligir varias veces el
	# mismo pulso. El primer frame activo es 0, luego interval/rehit.
	var clock := _energy_beam_ticks if uses_energy_beam() else atk_frame
	if clock == _beam_last_frame:
		return
	_beam_last_frame = clock
	var a: Dictionary = attack
	var elapsed := _energy_beam_ticks - 1 if uses_energy_beam() else atk_frame - int(a.startup) - 1
	var cadence := maxi(int(a.beam_config.interval), int(a.rehit))
	if elapsed < 0 or elapsed % cadence != 0 or (not uses_energy_beam() and elapsed >= cadence * int(a.max_hits)):
		return
	var points := continuous_beam_points()
	var trace: Dictionary = fight.continuous_beam_trace(self, a, points.start, points.end)
	if not trace.contact:
		return
	if not trace.entity.is_empty():
		atk_connected = true
		atk_hits += 1
		atk_last_hit = atk_frame
		fight._damage_entity(trace.entity, fight._damage_sum(a) * fight.hex_power(self) * out_mult())
		return
	if trace.fighter:
		var reflected: Vector2 = fight.beam_guard_intersection(self, opp, a, points.start, points.end)
		if reflected.is_finite():
			atk_connected = true
			atk_hits += 1
			atk_last_hit = atk_frame
			fight.reflect_beam(self, opp, a, points.start, reflected)
			return
		var dir := 1 if float(points.direction.x) > 0.0 else -1
		if absf(float(points.direction.x)) <= 0.0001:
			dir = facing
		var result: String = fight._apply_hit(self, opp, a, dir, false)
		if result != "skip" and uses_continuous_beam() and attack == a:
			atk_connected = true
			atk_hits += 1
			atk_last_hit = atk_frame


## Agarre opcional de un ataque melee. El arco empieza solo si conecta.
func carrying_arc() -> bool:
	return _carry > 0 and attack != null and attack.has("arc_slam")


func begin_arc_slam() -> void:
	if opp == null or opp.motion_locked():
		return
	_carry = 1
	atk_hits = 1
	atk_connected = true
	atk_frame = attack.startup + attack.active
	_lift_start = pos
	_arc_victim_start = opp.pos
	var target_x: float = fight.stage_spawn_x(pos.x + facing * (attack.arc_slam.distance + 50.0))
	_arc_end = Vector2(target_x, fight.stage_spawn_y(target_x))
	if attack.arc_slam.get("hover_end", false):
		var hover_x := clampf(target_x - facing * 50.0, Game.STAGE_LEFT, Game.STAGE_RIGHT)
		_arc_hover_point = Vector2(hover_x, maxf(182.0, minf(_lift_start.y, _arc_end.y - float(attack.arc_slam.height))))
	flying = false
	opp.flying = false
	vel = Vector2.ZERO
	opp.start_hit(4, Vector2.ZERO)


func resolve_arc_slam() -> void:
	if state != S.ATTACK or opp == null or opp.state == S.KO or opp.motion_locked():
		_carry = 0
		return
	var arc: Dictionary = attack.arc_slam
	if arc.get("hover_end", false):
		_resolve_hover_slam(arc)
		return
	var t := float(_carry) / float(arc.frames)
	var lift := minf(arc.height, maxf(0.0, minf(_lift_start.y, _arc_end.y) - 174.0))
	var end_x := clampf(_arc_end.x - facing * 50.0, Game.STAGE_LEFT, Game.STAGE_RIGHT)
	var old_pos := pos
	var old_opp: Vector2 = opp.pos
	pos = _lift_start.lerp(Vector2(end_x, _arc_end.y), t)
	pos.y -= 4.0 * lift * t * (1.0 - t)
	var grip := Vector2(clampf(pos.x + facing * 50.0, Game.STAGE_LEFT, Game.STAGE_RIGHT), pos.y - 28.0 * sin(PI * t))
	opp.pos = _arc_victim_start.lerp(grip, minf(1.0, t * 6.0))
	fight.resolve_solid_motion(self, old_pos)
	fight.resolve_solid_motion(opp, old_opp)
	opp.vel = Vector2.ZERO
	opp.stun = 4
	vel = Vector2.ZERO
	sync_node()
	opp.sync_node()
	_carry += 1
	if _carry > arc.frames:
		_carry = 0
		fight._apply_hit(self, opp, attack, facing, false)
		fight.emit_shockwave(opp.pos, attack.color, 174.0, 20, 6)
		fight.emit_particles(opp.pos, Color("#deae85"), 24, 25, 6.0, 0.35, 4.0)


## Transporte prolongado: mantiene la presa durante frames ticks, luego
## lanza a la víctima al suelo y el luchador permanece en vuelo.
func _resolve_hover_slam(arc: Dictionary) -> void:
	var old_pos := pos
	var old_opp: Vector2 = opp.pos
	if _carry <= int(arc.frames):
		var t := clampf(float(_carry) / float(arc.frames), 0.0, 1.0)
		var ascend := smoothstep(0.0, 0.25, t)
		var travel := smoothstep(0.08, 1.0, t)
		pos = Vector2(lerpf(_lift_start.x, _arc_hover_point.x, travel), lerpf(_lift_start.y, _arc_hover_point.y, ascend))
		var grip := Vector2(clampf(pos.x + facing * 48.0, Game.STAGE_LEFT, Game.STAGE_RIGHT), pos.y)
		opp.pos = _arc_victim_start.lerp(grip, smoothstep(0.0, 0.08, t))
		fight.resolve_solid_motion(self, old_pos)
		fight.resolve_solid_motion(opp, old_opp)
		if _carry == int(arc.frames):
			_arc_hover_point = pos
			_arc_drop_start = opp.pos
			var land_x: float = fight.stage_spawn_x(opp.pos.x + facing * 35.0)
			_arc_end = Vector2(land_x, fight.stage_spawn_y(land_x))
	else:
		var t := clampf(float(_carry-int(arc.frames)) / float(arc.drop_frames), 0.0, 1.0)
		pos = _arc_hover_point
		opp.pos = _arc_drop_start.lerp(_arc_end, t*t)
		fight.resolve_solid_motion(self, old_pos)
		fight.resolve_solid_motion(opp, old_opp)
	opp.vel = Vector2.ZERO
	opp.stun = 4
	vel = Vector2.ZERO
	sync_node()
	opp.sync_node()
	_carry += 1
	if _carry > int(arc.frames) + int(arc.drop_frames):
		_carry = 0
		flying = bool(data.get("flight", false)) or form_character_id() == "superman"
		_drive = Vector2.ZERO
		fight._apply_hit(self, opp, attack, facing, false)
		fight.emit_shockwave(opp.pos, attack.color, 180.0, 20, 6)
		fight.emit_particles(opp.pos, Color("#f5e3b3"), 24, 25, 6.0, 0.35, 4.0)


func begin_lift() -> void:
	if _carry > 0 or opp == null or opp.motion_locked():
		return
	_carry = 1
	atk_hits = 1
	atk_connected = true
	_lift_start = pos
	flying = false
	vel = Vector2.ZERO
	opp.start_hit(34, Vector2.ZERO)


func resolve_krypton() -> void:
	if fight != null and fight.beam_clash_holds(self):
		return
	if fight == null or opp == null:
		return
	if _using_heat() and _heat_frame >= 0 and _heat_frame % 15 == 0:
		var points := _heat_points()
		var start: Vector2 = points.start
		var end: Vector2 = points.end
		var reflect_at: Vector2 = fight.beam_guard_intersection(self, opp, attack, start, end)
		if reflect_at.is_finite():
			fight.hit_npcs_with_ray(self, start, reflect_at, attack)
			fight.reflect_beam(self, opp, attack, start, reflect_at)
			return
		fight.hit_npcs_with_ray(self, start, end, attack)
		for part in opp.hurtbox_parts():
			var box: Rect2 = part.rect
			var volume := AABB(Vector3(box.position.x, box.position.y, -1.0), Vector3(box.size.x, box.size.y, 2.0))
			if volume.grow(4.0).intersects_segment(Vector3(start.x, start.y, 0.0), Vector3(end.x, end.y, 0.0)) != null:
				var beam_dir := facing
				if absf(_heat_world_direction().x) > 0.08:
					beam_dir = 1 if _heat_world_direction().x > 0.0 else -1
				fight._apply_hit(self, opp, attack, beam_dir, false)
				break
	if _carry == 0:
		return
	if attack == null or state != S.ATTACK or opp.state == S.KO or opp.motion_locked():
		_carry = 0
		return
	var t := float(_carry) / 32.0
	var old_pos := pos
	var old_opp: Vector2 = opp.pos
	var apex := maxf(182.0, _lift_start.y - 186.0)
	if t <= 0.6:
		pos.y = lerpf(_lift_start.y, apex, sin(minf(t / 0.6, 1.0) * PI / 2.0))
	else:
		var slam_floor_y: float = Game.GROUND_Y - 8.0
		if fight != null:
			slam_floor_y = float(fight.stage_spawn_y(pos.x)) - 8.0
		pos.y = lerpf(apex, slam_floor_y, pow((t - 0.6) / 0.4, 2.0))
	pos.x = clampf(_lift_start.x, Game.STAGE_LEFT + 60.0, Game.STAGE_RIGHT - 60.0)
	opp.pos = pos + Vector2(56.0 * facing, -20.0 * sin(PI * t))
	fight.resolve_solid_motion(self, old_pos)
	fight.resolve_solid_motion(opp, old_opp)
	opp.vel = Vector2.ZERO
	opp.stun = 4
	vel = Vector2.ZERO
	sync_node()
	opp.sync_node()
	_carry += 1
	if _carry > 32:
		_carry = 0
		fight._apply_hit(self, opp, attack, facing, false)
		fight.emit_shockwave(opp.pos, Color("#ffeab0"), 163.0, 20, 6)
		fight.emit_particles(opp.pos, Color("#deae85"), 24, 25, 6.0, 0.35, 4.0)
