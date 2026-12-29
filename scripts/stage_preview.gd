class_name StagePreview
extends Control
## Miniatura fiel de un escenario: fondo, suelo y plataformas a escala 16:9.

var stage: Dictionary = {}
# La textura debe vivir mientras exista el comando de dibujo (si no, sale en blanco).
var _background: Texture2D


func show_stage(value: Dictionary) -> void:
	stage = value
	var path := str(value.get("background", ""))
	_background = load(path) as Texture2D if not path.is_empty() and ResourceLoader.exists(path) else null
	queue_redraw()


func _draw() -> void:
	var k := minf(size.x / 1280.0, size.y / 720.0)
	var origin := (size - Vector2(1280, 720) * k) * 0.5
	draw_set_transform(origin, 0.0, Vector2(k, k))
	if stage.is_empty():
		draw_rect(Rect2(0, 0, 1280, 720), Color("#1a2540"))
		draw_string(ThemeDB.fallback_font, Vector2(0, 470), "?", HORIZONTAL_ALIGNMENT_CENTER, 1280, 320, Color("#8deaff"))
		return
	var colors: Dictionary = stage.colors
	for i in range(12):
		draw_rect(Rect2(0, i * 60, 1280, 61), colors.top.lerp(colors.horizon, i / 11.0))
	if _background != null:
		draw_texture_rect(_background, Rect2(0, 0, 1280, 720), false)
	if bool(stage.get("custom_ground", false)):
		for segment in stage.ground_segments:
			_surface(segment)
	else:
		draw_rect(Rect2(0, 600, 1280, 120), colors.ground)
		draw_rect(Rect2(0, 600, 1280, 10), colors.line)
	if str(stage.get("scene", "")) == "city":
		StageProps.draw_city(self, 0.0, 1280.0)
		StageProps.draw_street(self, 0.0, 1280.0)
		for item in [["building", 180.0], ["car", 560.0], ["wall", 860.0], ["car", 1090.0]]:
			var def: Dictionary = StageProps.KINDS[item[0]]
			StageProps.draw(self, item[0], Rect2(float(item[1]) - def.w * 0.5, 600.0 - def.h, def.w, def.h), Color(def.color), 1.0)
	for platform in stage.platforms:
		_surface(platform)
	# Zonas de daño o curación: solo una marca de color sobre el suelo.
	for hazard in stage.hazards:
		var y := float(hazard.y) + float(hazard.height) if float(hazard.y) >= 0.0 else 600.0
		draw_rect(Rect2(float(hazard.x), y - 14.0, float(hazard.w), 14.0), hazard.color)


func _surface(item: Dictionary) -> void:
	# Algo más grueso que en combate para que se lea en pequeño.
	var rect := Rect2(float(item.x), float(item.y), float(item.w), maxf(float(item.thickness), 24.0))
	draw_rect(rect, item.color)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 9.0)), item.top_color)
