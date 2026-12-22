class_name AimGuide
extends Node2D
## Línea de puntos que muestra hacia dónde saldrá el disparo al mover el stick derecho.

const SPACING := 26.0
const MAX_LENGTH := 260.0
const AIM_GUIDE_OPACITY := 0.5

var fight = null


func _init() -> void:
	z_index = 20


func _process(_delta: float) -> void:
	queue_redraw()


## Primer proyectil que tiene el luchador ({} si no dispara nada).
static func projectile_of(f: Fighter) -> Dictionary:
	for slot in ["ataque_1", "ataque_2", "ataque_3", "ulti"]:
		var a: Dictionary = f.data.slots.get(slot, {})
		if str(a.get("kind", "")) == "projectile" and not a.get("projectile", {}).is_empty():
			return a.projectile
	return {}


## Puntos de la guía en coordenadas del escenario (vacío si no hay que dibujarla).
func points(f: Fighter) -> PackedVector2Array:
	var out := PackedVector2Array()
	if f == null or fight.phase != "fight" or f.state == Fighter.S.KO or not f.aim_guide:
		return out
	var p := projectile_of(f)
	if p.is_empty():
		return out
	var from := Vector2(f.pos.x + f.facing * float(p.spawn_x), f.pos.y + float(p.spawn_y))
	var reach := minf(MAX_LENGTH, float(p.speed) * float(p.lifetime))
	var d := SPACING
	while d <= reach:
		out.append(from + f.aim_input * d)
		d += SPACING
	return out


func _draw() -> void:
	if fight == null:
		return
	# La misma transparencia media se aplica a ambos luchadores y a cualquier personaje seleccionado.
	for f in [fight.f1, fight.f2]:
		var list := points(f)
		var col := Color.WHITE if f == fight.f1 else Color("#ffd166")
		for i in range(list.size()):
			var alpha := AIM_GUIDE_OPACITY * (1.0 - 0.15 * float(i) / float(maxi(1, list.size())))
			draw_circle(list[i], 6.0, Color(0, 0, 0, 0.12 * alpha))
			draw_circle(list[i], 4.0, Color(col, alpha))
