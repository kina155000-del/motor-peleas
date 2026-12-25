extends Node
var checks := 0
var failures := 0
func check(label: String, ok: bool) -> void:
	checks += 1
	print(label, ": ", ok)
	if not ok:
		failures += 1

func cast(f: Fighter) -> void:
	f.energy = f.energy_max
	f.start_attack("ulti")
	f.atk_frame = f.attack.startup
	f._tick_attack()

func _ready() -> void:
	Game.mode = "versus"
	Game.stage_id = "arena"
	Game.show_vs_intro = false
	Game.p1_id = "filo"
	Game.p2_id = "palito"
	Game.match_seed = 101
	var arena = load("res://scripts/fight_screen.gd").new()
	add_child(arena)
	arena.set_physics_process(false)
	arena.phase = "fight"
	var f: Fighter = arena.f1
	var original: Dictionary = f.base_data
	var original_order: Array = CharDB.order.duplicate()
	f.base_data = original.duplicate(true)
	f.base_data.permissions = CharDB.PERMISSIONS.keys()
	f.base_data.slots.ulti["random_roster"] = {"duration": 9}
	f.base_data.slots.ulti["cost"] = f.base_data.energy_max
	f.reset_round(Vector2(400, Game.GROUND_Y), 1)
	# Exact candidate list excludes own identity; managed singleton roster is safe.
	CharDB.order = ["filo"]
	check("empty roster unavailable", f._roster_candidates().is_empty() and not f.begin_roster_mirror(9) and not f.can_use("ulti"))
	CharDB.order = ["filo","metamorfo"]
	f.health = f.max_health * 0.5
	f.energy = f.energy_max
	check("AI chooses Omnitrix", NpcBrain.new(42)._best_phase_transition(f, 500.0, 0.0) == "ulti")
	var source: Dictionary = CharDB.get_character("metamorfo")
	var source_slots: Dictionary = source.slots.duplicate(true)
	cast(f)
	check("real ultimate copies other roster fighter", f.mirror_active and f.form_character_id() == "metamorfo" and f.data.id == original.id and f.attack == null)
	check("exact base stats and skin", f.max_health == float(source.health) and f.data.speed == source.speed and f.skin == CharDB.get_skin_res("metamorfo") and f.mirror_factor == 1.0 and f.health == f.max_health * 0.5)
	check("actual attacks and shield, source intact", f.data.slots.ataque_1.id == source.slots.ataque_1.id and f.data.slots.ataque_1.damage == source.slots.ataque_1.damage and f.data.slots.escudo.meter == source.slots.escudo.meter and source.slots == source_slots)
	check("nested roster transform blocked", not f.begin_roster_mirror(9))
	# Use the selected fighter's phase-changing ultimate normally.
	f.energy = f.energy_max
	cast(f)
	check("copied phase ultimate executes", f.mirror_active and f.phase_id != "base" and f.roster_mirror_t == 9)
	f.health = f.max_health * 0.25
	for _i in 9:
		f.tick({})
	check("expires and restores original form", not f.mirror_active and f.roster_mirror_t == 0 and f.max_health == original.health and f.data.slots.ulti.has("random_roster") and f.skin == f.base_skin and f.phase_id == "base")
	check("revert preserves damage", absf(f.health / f.max_health - 0.25) < 0.002)
	f.reset_round(Vector2(400, Game.GROUND_Y), 1)
	cast(f)
	f.health = 0
	f.ko(-1)
	check("KO restores and does not revive", not f.mirror_active and f.health == 0 and f.state == Fighter.S.KO and f.skin == f.base_skin)
	f.reset_round(Vector2(400, Game.GROUND_Y), 1)
	cast(f)
	f.reset_round(Vector2(400, Game.GROUND_Y), 1)
	check("round reset", not f.mirror_active and f.health == f.max_health and f.data.slots.ulti.has("random_roster") and f.roster_mirror_t == 0)
	CharDB.order = ["filo","metamorfo","palito","arcano"]
	arena.rng.seed = 700
	cast(f)
	var chosen: String = f.form_character_id()
	f.end_roster_mirror()
	CharDB.order.reverse()
	arena.rng.seed = 700
	cast(f)
	check("same seed independent of install order", f.form_character_id() == chosen and chosen != "filo")
	f.end_roster_mirror()
	var old_perms: Array = CharDB._perms
	var errors: Array = []
	CharDB._perms = ["phase","visual"]
	var raw := {"kind":"melee","damage":[{"type":"physical","amount":0}],"hitbox":{"x":0,"y":-20,"w":4,"h":4},"random_roster":{"duration":1800}}
	var normal: Dictionary = CharDB._norm_attack(raw,"ulti",errors)
	check("schema validates 1800 ticks", errors.is_empty() and normal.get("random_roster",{}).get("duration",0) == 1800)
	CharDB._perms = []
	errors.clear()
	CharDB._norm_attack(raw,"ulti",errors)
	check("schema rejects missing permission", not errors.is_empty())
	CharDB._perms = old_perms
	CharDB.order = original_order
	print("ROSTER_MIRROR: ", checks - failures, "/", checks)
	arena.queue_free()
	get_tree().quit(1 if failures else 0)
