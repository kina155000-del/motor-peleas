class_name AimGuide
extends Node2D
## Línea de puntos que muestra hacia dónde saldrá el disparo al mover el stick derecho.

const SPACING := 26.0
const MAX_LENGTH := 320.0
const AIM_GUIDE_OPACITY := 0.38
const AIM_GUIDE_COLOR := Color("#d9efff")

var fight = null
var _had_guides := false


func _init() -> void:
	z_index = 20


func _process(_delta: float) -> void:
	var active := fight != null and (_can_guide(fight.f1) or _can_guide(fight.f2))
	if active or _had_guides:
		queue_redraw() # también borra los puntos al soltar el stick
	_had_guides = active


## Primer proyectil que tiene el luchador ({} si no dispara nada).
static func projectile_of(f: Fighter) -> Dictionary:
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		var a: Dictionary = f.data.slots.get(slot, {})
		if str(a.get("kind", "")) == "projectile" and not a.get("projectile", {}).is_empty():
			return a.projectile
	return {}


## Proyectiles con salida distinta: cada uno tiene su propia línea. Primero el que se está lanzando.
static func muzzles_of(f: Fighter) -> Array:
	var slots := ["ataque_1", "ataque_2", "ataque_3", "ulti"]
	if f.state == Fighter.S.ATTACK and slots.has(f.slot_in_use):
		slots.erase(f.slot_in_use)
		slots.push_front(f.slot_in_use)
	var out: Array = []
	for slot in slots:
		var a: Dictionary = f.data.slots.get(slot, {})
		if str(a.get("kind", "")) != "projectile" or a.get("projectile", {}).is_empty():
			continue
		var p: Dictionary = a.projectile
		var at := Vector2(float(p.spawn_x), float(p.spawn_y))
		var repeated := false
		for other in out:
			repeated = repeated or at.distance_to(Vector2(float(other.spawn_x), float(other.spawn_y))) < 16.0
		if not repeated:
			out.append(p)
	return out


func _line(f: Fighter, p: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var from := Vector2(f.pos.x + f.facing * float(p.spawn_x), f.pos.y + float(p.spawn_y))
	var reach := minf(MAX_LENGTH, float(p.speed) * float(p.lifetime))
	var d := SPACING
	while d <= reach:
		out.append(from + f.aim_input * d)
		d += SPACING
	return out


func _can_guide(f: Fighter) -> bool:
	# También al apuntar con teclado o cruceta, no solo con el stick derecho.
	return f != null and fight.phase == "fight" and f.state != Fighter.S.KO and (f.aim_guide or absf(f.aim_input.y) > 0.2)


## Puntos donde caerían las invocaciones del luchador.
func spawn_marks(f: Fighter) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not _can_guide(f) or not f.aim_guide:
		return out
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		var a: Dictionary = f.data.slots.get(slot, {})
		if str(a.get("kind", "")) != "spawn":
			continue
		var at: Vector2 = fight.ground_point(fight.entity_spawn_x(f, a.spawn, 0.0, f.aim_input), f.pos.y)
		if not out.has(at):
			out.append(at)
	return out


## Puntos de la guía en coordenadas del escenario (vacío si no hay que dibujarla).
func points(f: Fighter) -> PackedVector2Array:
	if not _can_guide(f):
		return PackedVector2Array()
	var muzzles := muzzles_of(f)
	return PackedVector2Array() if muzzles.is_empty() else _line(f, muzzles[0])


func _draw() -> void:
	if fight == null:
		return
	# El mismo color y transparencia media se aplican a ambos luchadores.
	for f in [fight.f1, fight.f2]:
		if not _can_guide(f):
			continue
		var muzzles := muzzles_of(f)
		for m in range(muzzles.size()):
			var list := _line(f, muzzles[m])
			var strength := 1.0 if m == 0 else 0.45
			for i in range(list.size()):
				var alpha := strength * AIM_GUIDE_OPACITY * (1.0 - 0.15 * float(i) / float(maxi(1, list.size())))
				draw_circle(list[i], 6.0, Color(0, 0, 0, 0.12 * alpha))
				draw_circle(list[i], 5.0 if m == 0 else 4.0, Color(AIM_GUIDE_COLOR, alpha))
		for at in spawn_marks(f):
			draw_arc(at + Vector2(0, -4), 18.0, 0.0, TAU, 24, Color(AIM_GUIDE_COLOR, AIM_GUIDE_OPACITY), 3.0)
