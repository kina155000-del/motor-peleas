extends Node

var failures := 0
var battle
var x: Fighter
var y: Fighter
var actual := false

func ok(label: String, value: bool) -> void:
	print(label, ": ", value)
	if not value:
		failures += 1

func _domain_raw(legacy: bool, lock: bool, duration: int = 900) -> Dictionary:
	var a := {"id": "fixture_void" if legacy else "fixture_shrine", "name":"Domain", "kind":"spawn",
		"damage":[{"type":"magic", "amount":0 if legacy else 36}], "cost":100, "gain":0,
		"startup":36,"active":1,"recovery":1,"cooldown":1800,"hitstop":0,"hitstun":4,
		"knockback":{"x":0,"y":0}, "color":"#68edff" if legacy else "#e53958",
		"spawn":{"entity":"zone","duration":duration,"x":65,"w":400,"h":300,"hp":2000,"interval":30,"arm":0,"max_alive":1}}
	if legacy:
		a["self_effects"] = [{"type":"muryo","duration":duration,"strength":1},{"type":"might","duration":duration,"strength":1}]
	else:
		a.spawn["domain"] = true
		a.spawn["domain_lock"] = lock
	return a

func _fixture(actor: Fighter, legacy: bool) -> void:
	actor.data = actor.data.duplicate(true)
	var err: Array = []
	actor.data.slots.ulti = CharDB._norm_attack(_domain_raw(legacy, false), "ulti", err)
	if legacy:
		# Mirrors the real package's cast time-stop, zero-knockback, and repeated muryo lock.
		var rules: Array = [
			{"on":"cast","slot":"ulti","cond":{},"do":[{"act":"timestop","frames":36},{"act":"knockback","target":"enemy","x":0,"y":0}],"chance":1.0,"cooldown":0},
			{"on":"tick","slot":"","cond":{"has_status":"muryo"},"do":[{"act":"timestop","frames":15}],"chance":1.0,"cooldown":0,"every":5}]
		actor.runner = ScriptRunner.new(battle, actor, rules, "fixture")
	ok("fixture normalized", err.is_empty())

func _reset(dir: int) -> void:
	battle._start_round()
	battle.phase = "fight"
	battle.hitstop = 0
	x.pos = Vector2(640 - dir * 55, Game.GROUND_Y)
	y.pos = Vector2(640 + dir * 55, Game.GROUND_Y)
	x.facing = dir
	y.facing = -dir
	x.energy = 100
	y.energy = 100
	if not actual:
		_fixture(x, true)
		_fixture(y, false)
	x.sync_node()
	y.sync_node()

func _step(in1: Dictionary = {}, in2: Dictionary = {}) -> void:
	x.record_input(in1)
	y.record_input(in2)
	battle._fight_tick(in1, in2)

func _steps(n: int) -> void:
	for i in range(n):
		_step()

func _owned(actor: Fighter) -> Dictionary:
	for e in battle.entities:
		if e.owner == actor and e.spec.get("domain", false):
			return e
	return {}

func _ready() -> void:
	Game.show_vs_intro = false
	Game.announcer = false
	Game.unlimited_time = true
	Game.mode = "versus"
	Game.p1_id = "palito"
	Game.p2_id = "palito"
	var gp := OS.get_environment("DOMAIN_GOJO")
	var sp := OS.get_environment("DOMAIN_SUKUNA")
	if gp != "" and sp != "":
		var g := CharDB.import_cha(gp)
		var s := CharDB.import_cha(sp)
		ok("real Gojo imports", g.ok)
		ok("real Sukuna imports", s.ok)
		if not g.ok or not s.ok:
			print("IMPORT ", g, s)
			get_tree().quit(1)
			return
		actual = true
		Game.p1_id = g.character.id
		Game.p2_id = s.character.id
	var prior := CharDB._perms
	CharDB._perms = ["spawn", "time", "visual"]
	var raw := _domain_raw(false, false)
	var err: Array = []
	var normalized := CharDB._norm_attack(raw, "ulti", err)
	ok("valid domain schema", err.is_empty() and normalized.spawn.domain and not normalized.spawn.domain_lock)
	var bad := raw.duplicate(true)
	bad.spawn.entity = "turret"
	CharDB._norm_attack(bad, "ulti", err)
	ok("invalid non-zone domain rejected", not err.is_empty())
	err.clear()
	bad = raw.duplicate(true)
	bad.spawn.domain_lock = false
	bad.spawn.domain = false
	CharDB._norm_attack(bad, "ulti", err)
	ok("orphan domain_lock rejected", not err.is_empty())

	battle = load("res://scripts/fight_screen.gd").new()
	add_child(battle)
	battle.set_physics_process(false)
	x = battle.f1
	y = battle.f2
	for dir in [-1, 1]:
		_reset(dir)
		ok("legacy detected without package modification", x.data.slots.ulti.spawn.domain and x.data.slots.ulti.spawn.domain_lock)
		_step({"ulti":true})
		_steps(40)
		var outer := _owned(x)
		ok("Gojo alone keeps 400x300 domain, no global time stop " + str(dir), not outer.is_empty() and outer.w == 400 and outer.h == 300 and battle.freeze_t == 0)
		ok("legacy scoped damage buff and lock", x.out_mult() == 2.0 and battle.domain_locked(y) and not x.status.has("muryo"))
		var held := y.pos
		_step({}, {"move":float(dir), "jump":true,"a1":true})
		ok("normal movement and attacks stopped", y.pos.distance_to(held) < 0.01 and y.state != Fighter.S.ATTACK)
		# Even when locked, the other fighter may cast a ready domain.
		_step({}, {"ulti":true})
		_steps(40)
		var inner := _owned(y)
		ok("domain response inside older field", not inner.is_empty() and battle.entities.size() == 2)
		if inner.is_empty() or outer.is_empty():
			continue
		var small: Rect2 = battle.entity_rect(inner)
		var large: Rect2 = battle.entity_rect(outer)
		ok("inner smaller and wholly inside the outer", large.encloses(small) and inner.w < outer.w and inner.h < outer.h and inner.domain_parent == outer.seq)
		ok("inner suppresses outer buff and lock at overlapping fighters", x.out_mult() == 1.0 and not battle.domain_locked(y) and battle.dominant_domain(x.pos - Vector2(0,x.data.h*0.5)).seq == inner.seq)
		var hp := x.health
		_steps(32)
		ok("inside Shrine periodic damage while Void suppressed", x.health < hp)
		if actual:
			ok("real domain atlases loaded", inner.anim != null and outer.anim != null)
		# End only inner early to verify that the still-living outer resumes.
		inner.t = int(inner.spec.duration)
		_step()
		ok("inner expiry restores the outer effects", _owned(y).is_empty() and x.out_mult() == 2.0 and battle.domain_locked(y))
		outer.t = int(outer.spec.duration)
		_step()
		ok("zero domains cleanly release both", battle.entities.is_empty() and not battle.domain_locked(y) and x.out_mult() == 1.0)
		# Activate both on the same simulation tick, in both spatial orientations.
		_reset(dir)
		_step({"ulti":true}, {"ulti":true})
		_steps(42)
		outer = _owned(x)
		inner = _owned(y)
		ok("same-tick domain casts both release " + str(dir), not outer.is_empty() and not inner.is_empty() and inner.w == 400 and outer.w == 400)
		if outer.is_empty() or inner.is_empty():
			continue
		var center: Vector2 = battle.entity_rect(outer).intersection(battle.entity_rect(inner)).get_center()
		ok("contested overlap cancels both domains and shader has both", battle.dominant_domain(center).is_empty() and not battle._domain_clash_partner(inner).is_empty() and not battle.domain_locked(y) and x.out_mult() == 1.0)
		hp = x.health
		_steps(35)
		ok("clash neutralizes periodic slashes in overlap", x.health >= hp and battle.freeze_t == 0)
		outer.t = int(outer.spec.duration)
		_step()
		_steps(35)
		ok("surviving Shrine resumes after its opponent expires", _owned(x).is_empty() and x.health < hp)
		# Opposite sequential activation: Shrine outer, Void inner.
		_reset(dir)
		_step({}, {"ulti":true})
		_steps(45)
		_step({"ulti":true})
		_steps(45)
		var shrine := _owned(y)
		var void_field := _owned(x)
		ok("Gojo can open inside Shrine", not shrine.is_empty() and not void_field.is_empty())
		if not shrine.is_empty() and not void_field.is_empty():
			ok("nested Void controls overlap", void_field.w < shrine.w and x.out_mult() == 2.0 and battle.domain_locked(y))
			hp = x.health
			_steps(35)
			ok("outer Shrine cannot damage inside Void", x.health >= hp)
	_reset(1)
	ok("round reset no residual domains", battle.entities.is_empty() and x.out_mult() == 1.0 and not battle.domain_locked(y))
	CharDB._perms = prior
	print("DOMAIN FAILS ", failures)
	battle.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
