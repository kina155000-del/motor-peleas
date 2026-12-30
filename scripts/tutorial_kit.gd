extends RefCounted
## Training instances derive from the real selectable builtin manikin.
## Never mutate CharDB's normalized definition or the normal combat stats.
static func make(base: Dictionary, instructor: bool) -> Dictionary:
	var ch := base.duplicate(true)
	ch.name = "INSTRUCTOR" if instructor else "APRENDIZ"
	ch.health = 3000.0
	ch.energy_max = 100.0
	ch.scripts = []
	ch.script_meter = {}
	ch.resist = {}
	ch.immune = []
	ch.round_protection_ticks = 0
	ch.phases = {}
	ch.slots.escudo.meter = 500.0
	ch.slots.escudo.mitigation = 0.8
	ch.slots.escudo.parry_window = 4
	ch.slots.escudo.by = {}
	# Preserve the authored ordered punch/kick cycle and all visual keys.
	var a: Dictionary=ch.slots.ataque_1
	_training_melee(a)
	for move in a.get("cycle",[]):
		_training_melee(move)
	var ball:Dictionary=ch.slots.ataque_2
	ball.merge({"startup":7,"active":2,"recovery":7,"cooldown":12,"cost":0.0,"gain":10.0,"damage":[{"type":"energy","amount":180.0}],"hitstun":12,"hitstop":2,"knockback":Vector2(2,0)},true)
	ball.projectile.merge({"speed":19.0 if instructor else 11.0,"w":32.0,"h":32.0,"lifetime":120,"clashable":true},true)
	var beam:Dictionary=ch.slots.ataque_3
	beam.merge({"startup":7,"active":90,"recovery":10,"cooldown":8,"cost":0.0,"gain":0.0,"color":Color("#ff6c84") if instructor else Color("#53e6ff"),"damage":[{"type":"energy","amount":32.0}],"max_hits":12,"rehit":15,"hitstun":4,"hitstop":0,"knockback":Vector2.ZERO},true)
	beam.beam_config.merge({"range":1400.0,"thickness":22.0,"interval":15,"energy_per_tick":0.12},true)
	var super_attack:Dictionary=ch.slots.ulti
	super_attack.merge({"startup":18,"active":2,"recovery":16,"cooldown":25,"cost":100.0,"gain":0.0,"damage":[{"type":"energy","amount":320.0}],"hitstun":20,"hitstop":3,"knockback":Vector2(3,0)},true)
	super_attack.projectile.merge({"speed":15.0,"w":66.0,"h":66.0,"lifetime":130},true)
	return ch

static func _training_melee(move:Dictionary)->void:
	move.merge({"startup":6,"active":4,"recovery":12,"cooldown":10,"cost":0.0,"gain":10.0,"damage":[{"type":"physical","amount":75.0}],"hitbox":Rect2(12,-125,126,112),"hitstun":12,"hitstop":2,"knockback":Vector2(2,0)},true)
