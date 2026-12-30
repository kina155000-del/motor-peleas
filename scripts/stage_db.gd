class_name StageDB
extends RefCounted
## Escenarios: integrados (res://stages/*.json) y los que traen los paquetes .CHA
## (character.json -> "stages": ["stages/volcan.json"]; id final "<personaje>/<id>").
##
## Un escenario define: tema visual, suelo, límites laterales, gravedad, fricción y peligros.

const DIR := "res://stages"
const DEFAULT_ID := "arena"
const MAX_HAZARDS := 64
const MAX_DECORATIONS := 96
const MAX_STAGES_PER_PACK := 16
const MAX_RIDGE_POINTS := 64
const FLOORS := ["lines", "tiles", "grid", "ice", "hex", "metal", "wood", "sand", "neon"]
const HAZARD_KINDS := ["damage", "heal", "status"]
const FIELD_MIN_W := 300.0
const SCENES := ["crowd", "volcano", "quake", "ocean", "city"]   # fondos animados
const WEATHER := ["rain", "storm", "snow", "fog", "sand", "leaves", "petals", "embers"]

const PRESETS := {
	"night": {"top": "#10182b", "horizon": "#3a2a5e", "ground": "#26233a", "ridge": "#1b2140", "line": "#5b4f8a"},
	"sunset": {"top": "#351d3e", "horizon": "#d46b55", "ground": "#4b2938", "ridge": "#713b50", "line": "#8a4f6a"},
	"storm": {"top": "#101b2b", "horizon": "#354f68", "ground": "#202c3a", "ridge": "#263e50", "line": "#4f7a99"},
	"void": {"top": "#090713", "horizon": "#30204c", "ground": "#171326", "ridge": "#211637", "line": "#6a4fb0"},
	"forest": {"top": "#102a25", "horizon": "#47765b", "ground": "#233b2e", "ridge": "#294b37", "line": "#5f9a6e"},
}
const DEFAULT_RIDGE := [[0, 470], [150, 430], [300, 520], [520, 380], [760, 540], [980, 420], [1280, 560]]

static var _cache: Dictionary = {}
static var _order: Array = []


static func _read_file(path: String):
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var j := JSON.new()
	if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return null
	return j.data


static func _color(v, fallback: Color) -> Color:
	var s := str(v)
	if s != "" and Color.html_is_valid(s):
		return Color.html(s)
	return fallback


static func _safe_id(s: String) -> bool:
	if s.is_empty() or s.length() > 32:
		return false
	for ch in s:
		if not ("abcdefghijklmnopqrstuvwxyz0123456789_-".contains(ch)):
			return false
	return true


static func preset_colors(name: String) -> Dictionary:
	var p: Dictionary = PRESETS.get(name, PRESETS.night)
	return {"top": Color(p.top), "horizon": Color(p.horizon), "ground": Color(p.ground), "ridge": Color(p.ridge), "line": Color(p.line)}


## Valida y completa un escenario. Los errores se acumulan en `errors`.
static func normalize(d: Dictionary, label: String, errors: Array) -> Dictionary:
	var id := str(d.get("id", "")).to_lower()
	if not _safe_id(id):
		errors.append("%s: 'id' del escenario inválido (solo a-z, 0-9, _ y -; máximo 32)" % label)
		return {}
	var th = d.get("theme", {})
	if typeof(th) != TYPE_DICTIONARY:
		th = {}
	var preset := str(th.get("preset", "night"))
	if not PRESETS.has(preset):
		errors.append("%s: tema base '%s' desconocido" % [label, preset])
		preset = "night"
	var colors := preset_colors(preset)
	for k in ["top", "horizon", "ground", "ridge", "line"]:
		if th.has(k):
			colors[k] = _color(th[k], colors[k])
	var floor_style := str(th.get("floor", "lines"))
	if not FLOORS.has(floor_style):
		errors.append("%s: suelo '%s' desconocido (%s)" % [label, floor_style, ", ".join(FLOORS)])
		floor_style = "lines"
	var moon = th.get("moon", null)
	var moon_out := {}
	if typeof(moon) == TYPE_DICTIONARY and not moon.is_empty():
		moon_out = {"x": CharDB._num(moon, "x", 0.0, 1280.0, 1000.0, label + " luna", errors, true),
			"y": CharDB._num(moon, "y", 0.0, 720.0, 160.0, label + " luna", errors, true),
			"r": CharDB._num(moon, "r", 8.0, 300.0, 70.0, label + " luna", errors, true),
			"color": _color(moon.get("color", "#f4e9c8"), Color("#f4e9c8"))}
	elif moon == null or (typeof(moon) == TYPE_DICTIONARY):
		moon_out = {"x": 1000.0, "y": 160.0, "r": 70.0, "color": Color("#f4e9c8")}
	# moon: false => sin luna
	var ridge: Array = []
	var rp = th.get("ridge_points", DEFAULT_RIDGE)
	if typeof(rp) != TYPE_ARRAY or rp.size() < 2 or rp.size() > MAX_RIDGE_POINTS:
		errors.append("%s: 'ridge_points' debe tener entre 2 y %d puntos" % [label, MAX_RIDGE_POINTS])
		rp = DEFAULT_RIDGE
	for pt in rp:
		if typeof(pt) == TYPE_ARRAY and pt.size() == 2:
			ridge.append(Vector2(clampf(float(pt[0]), 0.0, 1280.0), clampf(float(pt[1]), 0.0, 600.0)))
	if ridge.size() < 2:
		for pt in DEFAULT_RIDGE:
			ridge.append(Vector2(pt[0], pt[1]))

	var bounds = d.get("bounds", {})
	if typeof(bounds) != TYPE_DICTIONARY:
		bounds = {}
	var left: float = CharDB._num(bounds, "left", 0.0, 1280.0, 70.0, label + " límites", errors, true)
	var right: float = CharDB._num(bounds, "right", 0.0, 1280.0, 1210.0, label + " límites", errors, true)
	if right - left < FIELD_MIN_W:
		errors.append("%s: el campo de combate debe medir al menos %d de ancho" % [label, int(FIELD_MIN_W)])
		left = 70.0
		right = 1210.0

	var weather := {}
	var raw_weather = d.get("weather", null)
	if raw_weather != null:
		if typeof(raw_weather) != TYPE_DICTIONARY or not WEATHER.has(str(raw_weather.get("type", ""))):
			errors.append("%s: 'weather.type' debe ser uno de: %s" % [label, ", ".join(WEATHER)])
		else:
			weather = {"type": str(raw_weather.type),
				"intensity": CharDB._num(raw_weather, "intensity", 0.2, 2.0, 1.0, label + " clima", errors, true)}
	var wind := {}
	var raw_wind = d.get("wind", null)
	if raw_wind != null:
		if typeof(raw_wind) != TYPE_DICTIONARY:
			errors.append("%s: 'wind' inválido" % label)
		else:
			# force: píxeles por tick (negativo = hacia la izquierda); period 0 = constante.
			wind = {"force": CharDB._num(raw_wind, "force", -4.0, 4.0, 0.0, label + " viento", errors, true),
				"period": int(CharDB._num(raw_wind, "period", 0.0, 3600.0, 0.0, label + " viento", errors, true)),
				"alternate": bool(raw_wind.get("alternate", false))}

	var out := {
		"id": id,
		"weather": weather,
		"scene": str(d.get("scene", "")) if SCENES.has(str(d.get("scene", ""))) else "",
		"wind": wind,
		"name": str(d.get("name", id)).substr(0, 40),
		"description": str(d.get("description", "")).substr(0, 160),
		"preset": preset, "colors": colors, "floor": floor_style, "moon": moon_out,
		"mountains": bool(th.get("mountains", true)), "ridge_points": ridge,
		"left": left, "right": right,
		"gravity": CharDB._num(d, "gravity", 0.2, 3.0, 1.0, label, errors, true),
		"friction": CharDB._num(d, "friction", 0.5, 0.99, 0.82, label, errors, true),
		"hazards": [],
		"platforms": [],
		"decorations": [],
		"background": str(d.get("background", "")),
		"pit_edges": bool(d.get("pit_edges", false)),
		"walls": bool(d.get("walls", false)),
		"custom_ground": bool(d.get("custom_ground", false)),
		"ground_segments": [],
		# Cinta: ancho total recorrible (1280 = pantalla fija) y objetos movibles.
		"scroll_length": CharDB._num(d, "scroll_length", 1280.0, 8000.0, 1280.0, label, errors, true),
		"props": [],
		"random_props": bool(d.get("random_props", false)),
		"fall_y": CharDB._num(d, "fall_y", 650.0, 1600.0, 850.0, label, errors, true),
	}
	var raw_props = d.get("props", [])
	if typeof(raw_props) != TYPE_ARRAY:
		raw_props = []
	if raw_props.size() > 32:
		errors.append("%s: demasiados objetos (máximo 32)" % label)
	for item in raw_props.slice(0, 32):
		if typeof(item) != TYPE_DICTIONARY or not StageProps.KINDS.has(str(item.get("kind", ""))):
			errors.append("%s: objeto inválido (car, wall o building)" % label)
			continue
		var prop := {"kind": str(item.kind), "x": CharDB._num(item, "x", 0.0, 8000.0, 640.0, label + " objeto", errors, true)}
		if item.has("color"):
			prop["color"] = "#" + _color(item.color, Color.GRAY).to_html(false)
		out.props.append(prop)
	var raw_ground = d.get("ground_segments", [])
	if typeof(raw_ground) != TYPE_ARRAY:
		raw_ground = []
	if raw_ground.size() > 64:
		errors.append("%s: demasiados tramos de suelo (máximo 64)" % label)
	for segment in raw_ground.slice(0, 64):
		if typeof(segment) != TYPE_DICTIONARY:
			errors.append("%s: tramo de suelo inválido" % label)
			continue
		var gx := CharDB._num(segment, "x", 0.0, 1280.0, 100.0, label + " suelo", errors, true)
		var gy := CharDB._num(segment, "y", 80.0, 680.0, 560.0, label + " suelo", errors, true)
		var gw := CharDB._num(segment, "w", 40.0, 1280.0, 220.0, label + " suelo", errors, true)
		var gt := CharDB._num(segment, "thickness", 4.0, 48.0, 18.0, label + " suelo", errors, true)
		out.ground_segments.append({"x": gx, "y": gy, "w": minf(gw, 1280.0 - gx), "thickness": gt, "color": _color(segment.get("color", ""), colors.ground), "top_color": _color(segment.get("top_color", ""), colors.line)})
	if out.custom_ground:
		if out.ground_segments.is_empty():
			errors.append("%s: custom_ground requiere al menos un ground_segment" % label)
		out.pit_edges = true
	var raw_platforms = d.get("platforms", [])
	if typeof(raw_platforms) != TYPE_ARRAY:
		raw_platforms = []
	if raw_platforms.size() > 64:
		errors.append("%s: demasiadas plataformas (máximo 64)" % label)
	for platform in raw_platforms.slice(0, 64):
		if typeof(platform) != TYPE_DICTIONARY:
			errors.append("%s: plataforma inválida" % label)
			continue
		var px := CharDB._num(platform, "x", 0.0, 1280.0, 100.0, label + " plataforma", errors, true)
		var py := CharDB._num(platform, "y", 80.0, 590.0, 480.0, label + " plataforma", errors, true)
		var pw := CharDB._num(platform, "w", 60.0, 600.0, 220.0, label + " plataforma", errors, true)
		var motion_x := CharDB._num(platform, "motion_x", -400.0, 400.0, 0.0, label, errors)
		var motion_y := CharDB._num(platform, "motion_y", -250.0, 250.0, 0.0, label, errors)
		var motion_speed := CharDB._num(platform, "motion_speed", 0.001, 0.2, 0.04, label, errors)
		var motion_phase := CharDB._num(platform, "motion_phase", 0.0, 6.2832, 0.0, label, errors)
		var thickness := CharDB._num(platform, "thickness", 6.0, 36.0, 16.0, label, errors)
		out.platforms.append({"x": px, "y": py, "w": minf(pw, 1280.0 - px), "motion_x": motion_x, "motion_y": motion_y, "motion_speed": motion_speed, "motion_phase": motion_phase, "thickness": thickness, "color": _color(platform.get("color", ""), colors.ground), "top_color": _color(platform.get("top_color", ""), colors.line)})
	var raw_decorations = d.get("decorations", [])
	if typeof(raw_decorations) != TYPE_ARRAY:
		raw_decorations = []
	if raw_decorations.size() > MAX_DECORATIONS:
		errors.append("%s: demasiados elementos decorativos (máximo %d)" % [label, MAX_DECORATIONS])
	for item in raw_decorations.slice(0, MAX_DECORATIONS):
		if typeof(item) != TYPE_DICTIONARY:
			errors.append("%s: elemento decorativo inválido" % label)
			continue
		var shape := str(item.get("shape", "rect"))
		if not ["rect", "circle", "line", "polygon"].has(shape):
			errors.append("%s: forma decorativa inválida" % label)
			continue
		var layer := str(item.get("layer", "back"))
		if not ["back", "front"].has(layer):
			layer = "back"
		var deco := {"shape": shape, "layer": layer, "x": CharDB._num(item, "x", -256.0, 1536.0, 0.0, label, errors), "y": CharDB._num(item, "y", -256.0, 976.0, 0.0, label, errors), "w": CharDB._num(item, "w", 0.0, 1536.0, 80.0, label, errors), "h": CharDB._num(item, "h", 0.0, 976.0, 40.0, label, errors), "r": CharDB._num(item, "r", 0.0, 400.0, 24.0, label, errors), "x2": CharDB._num(item, "x2", -256.0, 1536.0, 80.0, label, errors), "y2": CharDB._num(item, "y2", -256.0, 976.0, 40.0, label, errors), "width": CharDB._num(item, "width", 1.0, 40.0, 3.0, label, errors), "color": _color(item.get("color", "#ffffff"), Color.WHITE), "points": PackedVector2Array()}
		var raw_points = item.get("points", [])
		var polygon_points := PackedVector2Array()
		if shape == "polygon":
			if typeof(raw_points) != TYPE_ARRAY or raw_points.size() < 3 or raw_points.size() > 24:
				errors.append("%s: polígono debe tener 3-24 puntos" % label)
			else:
				for point in raw_points:
					if typeof(point) == TYPE_ARRAY and point.size() == 2:
						polygon_points.append(Vector2(clampf(float(point[0]), -256.0, 1536.0), clampf(float(point[1]), -256.0, 976.0)))
					else:
						errors.append("%s: punto de polígono inválido" % label)
		deco["points"] = polygon_points
		out.decorations.append(deco)
	var hz = d.get("hazards", [])
	if typeof(hz) != TYPE_ARRAY:
		hz = []
	if hz.size() > MAX_HAZARDS:
		errors.append("%s: demasiados peligros (máximo %d)" % [label, MAX_HAZARDS])
		hz = hz.slice(0, MAX_HAZARDS)
	var n := 0
	for h in hz:
		n += 1
		if typeof(h) != TYPE_DICTIONARY:
			errors.append("%s: peligro %d inválido" % [label, n])
			continue
		var hl := "%s peligro %d" % [label, n]
		var kind := str(h.get("kind", "damage"))
		if not HAZARD_KINDS.has(kind):
			errors.append("%s: kind debe ser damage, heal o status" % hl)
			continue
		var period := int(CharDB._num(h, "period", 0.0, 7200.0, 0.0, hl, errors, true))
		var on_f := int(CharDB._num(h, "on", 1.0, 7200.0, float(maxi(period, 1)), hl, errors, true))
		var dtype := str(h.get("damage_type", "fire")).substr(0, 16)
		out.hazards.append({
			"kind": kind,
			"x": CharDB._num(h, "x", 0.0, 1280.0, 560.0, hl, errors, true),
			"y": CharDB._num(h, "y", -1.0, 720.0, -1.0, hl, errors),
			"w": CharDB._num(h, "w", 8.0, 1280.0, 120.0, hl, errors, true),
			"height": CharDB._num(h, "height", 8.0, 2000.0, 60.0, hl, errors, true),
			"every": int(CharDB._num(h, "every", 4.0, 600.0, 30.0, hl, errors, true)),
			"amount": CharDB._num(h, "amount", 0.0, 1.0e7, 5.0, hl, errors),
			"damage_type": dtype,
			"effects": CharDB._norm_effects(h.get("effects", []), hl, errors),
			"period": period, "on": mini(on_f, period) if period > 0 else on_f,
			"color": _color(h.get("color", "#ff6a3d"), Color("#ff6a3d")),
		})
	return out


static func rebuild() -> void:
	_cache.clear()
	_order.clear()
	var files := Array(DirAccess.get_files_at(DIR))
	files.sort()
	for f in files:
		if f.get_extension().to_lower() != "json":
			continue
		var raw = _read_file(DIR.path_join(f))
		if raw == null:
			push_warning("Escenario ilegible: %s" % f)
			continue
		var errs: Array = []
		var st := normalize(raw, f, errs)
		if st.is_empty() or errs.size() > 0:
			push_warning("Escenario %s: %s" % [f, "; ".join(errs)])
			if st.is_empty():
				continue
		_register(st.id, st, "")
	var owner_ids := CharDB.ids()
	owner_ids.sort()
	for cid in owner_ids:
		var ch = CharDB.get_character(cid)
		for st in ch.get("stage_defs", []):
			_register("%s/%s" % [cid, st.id], st, str(ch.name))
	for pack in MapPacks.installed():
		_register(pack.character.id, pack.stage, str(pack.character.author))
	# Integrated maps first, then sorted namespaced maps. Rebuilding after
	# a character install cannot shuffle the relative order of existing IDs.
	_order.sort_custom(func(a, b):
		var a_custom := str(a).contains("/")
		var b_custom := str(b).contains("/")
		return not a_custom if a_custom != b_custom else str(a).naturalnocasecmp_to(str(b)) < 0)


static func _register(full_id: String, st: Dictionary, owner_name: String) -> void:
	# Duplicate IDs make find() return an earlier occurrence and break
	# reversibility. "random" is reserved for the explicit menu choice.
	if _cache.has(full_id) or full_id == "random":
		return
	var s: Dictionary = st.duplicate(true)
	s["id"] = full_id
	s["owner"] = owner_name
	_cache[full_id] = s
	_order.append(full_id)


static func ids() -> Array:
	if _cache.is_empty():
		rebuild()
	return _order.duplicate()


static func get_stage(id: String) -> Dictionary:
	if _cache.is_empty():
		rebuild()
	if _cache.has(id):
		return _cache[id]
	if _cache.has(DEFAULT_ID):
		return _cache[DEFAULT_ID]
	var errs: Array = []
	return normalize({"id": DEFAULT_ID, "name": "Arena"}, "arena", errs)


## "random" elige uno de forma reproducible a partir de la semilla.
static func resolve(id: String, seed_value: int) -> Dictionary:
	if id == "random":
		var all := ids()
		if all.is_empty():
			return get_stage(DEFAULT_ID)
		var s := seed_value if seed_value != 0 else randi()
		return get_stage(all[absi(s) % all.size()])
	return get_stage(id)
