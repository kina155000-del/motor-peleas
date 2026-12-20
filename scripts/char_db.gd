extends Node
## Catálogo de personajes (autoload "CharDB").
## Carga personajes integrados (res://characters/<id>/) y paquetes .CHA (ZIP)
## importados por el usuario (user://characters/<id>.cha). Todo se valida
## antes de registrarse; los errores se devuelven como texto legible.

const SLOTS := ["ataque_1", "ataque_2", "ataque_3", "ulti", "escudo"]
const MAX_CHA_BYTES := 20 * 1024 * 1024
const MAX_ENTRIES := 400
const MAX_JSON_BYTES := 512 * 1024
const MAX_IMAGE_BYTES := 8 * 1024 * 1024
const ENTITY_TYPES := ["turret", "barrier", "trap", "zone", "summon"]
const MAX_REPEAT_HIT := 150.0       # daño máximo por golpe de entidades que golpean repetidamente
const BUILTIN_DIR := "res://characters"
const USER_DIR := "user://characters"

var characters := {}      # id -> Dictionary normalizado
var order: Array = []     # ids en orden de aparición
var load_errors: Array = []


# ================================================================ paquetes (abstracción)

class DirPack:
	var root: String

	func _init(r: String) -> void:
		root = r

	func has(p: String) -> bool:
		var full := root.path_join(p)
		return FileAccess.file_exists(full) or ResourceLoader.exists(full)

	func read(p: String) -> PackedByteArray:
		var f := FileAccess.open(root.path_join(p), FileAccess.READ)
		if f == null:
			return PackedByteArray()
		return f.get_buffer(f.get_length())

	func texture(p: String) -> Texture2D:
		var full := root.path_join(p)
		if ResourceLoader.exists(full):
			return load(full) as Texture2D
		return null


class ZipPack:
	var z: ZIPReader
	var files: PackedStringArray

	func _init(reader: ZIPReader, names: PackedStringArray) -> void:
		z = reader
		files = names

	func has(p: String) -> bool:
		return files.has(p)

	func read(p: String) -> PackedByteArray:
		if not files.has(p):
			return PackedByteArray()
		return z.read_file(p)

	func texture(p: String) -> Texture2D:
		var bytes := read(p)
		if bytes.is_empty() or bytes.size() > CharDB.MAX_IMAGE_BYTES:
			return null
		var img := Image.new()
		var err := img.load_png_from_buffer(bytes)
		if err != OK:
			err = img.load_webp_from_buffer(bytes)
		if err != OK:
			err = img.load_jpg_from_buffer(bytes)
		if err != OK:
			return null
		if img.get_width() > 512 or img.get_height() > 512:
			var s := 512.0 / float(maxi(img.get_width(), img.get_height()))
			img.resize(int(img.get_width() * s), int(img.get_height() * s), Image.INTERPOLATE_BILINEAR)
		return ImageTexture.create_from_image(img)


# ================================================================ carga del catálogo

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	reload()


func reload() -> void:
	characters.clear()
	order.clear()
	load_errors.clear()

	var dirs := Array(DirAccess.get_directories_at(BUILTIN_DIR))
	dirs.sort()
	for d in dirs:
		var r := _build(DirPack.new(BUILTIN_DIR.path_join(d)), "builtin")
		if r.ok:
			_register(r.character)
		else:
			load_errors.append("%s: %s" % [d, r.error])
			push_warning("Personaje integrado inválido %s: %s" % [d, r.error])

	var files := Array(DirAccess.get_files_at(USER_DIR))
	files.sort()
	for f in files:
		if f.get_extension().to_lower() != "cha":
			continue
		var r := load_cha_file(USER_DIR.path_join(f), "user")
		if r.ok:
			if not characters.has(r.character.id):
				_register(r.character)
		else:
			load_errors.append("%s: %s" % [f, r.error])
			push_warning("Paquete inválido %s: %s" % [f, r.error])


func _register(ch: Dictionary) -> void:
	characters[ch.id] = ch
	order.append(ch.id)


func ids() -> Array:
	return order.duplicate()


func get_character(id: String):
	return characters.get(id, null)


# ================================================================ importación

func import_cha(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	if ext != "cha" and ext != "zip":
		return _err("El archivo debe tener extensión .cha")
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _err("No se pudo abrir el archivo (permiso o ruta). Código %d" % FileAccess.get_open_error())
	var length := f.get_length()
	if length <= 0 or length > MAX_CHA_BYTES:
		return _err("Tamaño inválido (máximo %d MB)" % (MAX_CHA_BYTES / 1048576))
	var bytes := f.get_buffer(length)
	f.close()

	var tmp := USER_DIR.path_join("_importando.cha")
	var w := FileAccess.open(tmp, FileAccess.WRITE)
	if w == null:
		return _err("No se pudo guardar el archivo temporal")
	w.store_buffer(bytes)
	w.close()

	var r := load_cha_file(tmp, "user")
	if not r.ok:
		DirAccess.remove_absolute(tmp)
		return r
	var id: String = r.character.id
	if characters.has(id) and characters[id].source == "builtin":
		DirAccess.remove_absolute(tmp)
		return _err("Ya existe un personaje integrado con el id '%s'" % id)
	var final_path := USER_DIR.path_join(id + ".cha")
	if FileAccess.file_exists(final_path):
		DirAccess.remove_absolute(final_path)
	DirAccess.rename_absolute(tmp, final_path)
	reload()
	return {"ok": true, "character": characters.get(id, r.character), "warnings": r.warnings, "error": ""}


## Elimina un personaje importado por el usuario (nunca uno integrado).
func remove_user(id: String) -> bool:
	if not characters.has(id) or characters[id].source != "user":
		return false
	var path := USER_DIR.path_join(id + ".cha")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	reload()
	return not characters.has(id)


func load_cha_file(path: String, source: String) -> Dictionary:
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return _err("No es un archivo .CHA (ZIP) válido")
	var names := z.get_files()
	if names.size() == 0 or names.size() > MAX_ENTRIES:
		z.close()
		return _err("Número de entradas inválido en el paquete")
	for n in names:
		if not _safe_path(n):
			z.close()
			return _err("Ruta no permitida dentro del paquete: %s" % n)
	var r := _build(ZipPack.new(z, names), source)
	z.close()
	return r


func _safe_path(n: String) -> bool:
	if n.begins_with("/") or n.contains("\\") or n.contains(":"):
		return false
	for part in n.split("/"):
		if part == "..":
			return false
	return true


# ================================================================ validación y normalización

func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "warnings": []}


func _read_json(pack, path: String):
	if not pack.has(path):
		return null
	var bytes: PackedByteArray = pack.read(path)
	if bytes.is_empty() or bytes.size() > MAX_JSON_BYTES:
		return null
	var j := JSON.new()
	if j.parse(bytes.get_string_from_utf8()) != OK:
		return null
	if typeof(j.data) != TYPE_DICTIONARY:
		return null
	return j.data


func _num(d: Dictionary, key: String, lo: float, hi: float, default_value: float, label: String, errors: Array) -> float:
	var v = d.get(key, default_value)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		errors.append("%s: '%s' debe ser un número" % [label, key])
		return default_value
	var f := float(v)
	if f < lo or f > hi:
		errors.append("%s: '%s' fuera de rango (%s a %s)" % [label, key, lo, hi])
		return clampf(f, lo, hi)
	return f


func _color(v, fallback: Color) -> Color:
	if typeof(v) == TYPE_STRING and Color.html_is_valid(v):
		return Color(v)
	return fallback


func _build(pack, source: String) -> Dictionary:
	var warnings: Array = []
	var man = _read_json(pack, "manifest.json")
	if man == null:
		return _err("Falta manifest.json o es inválido")
	for k in ["id", "name", "version", "api_version"]:
		if not man.has(k):
			return _err("manifest.json: falta el campo '%s'" % k)
	if int(man.api_version) > Game.API_VERSION:
		return _err("Requiere una versión más nueva del motor (API %d, tienes %d)" % [int(man.api_version), Game.API_VERSION])
	var id := str(man.id)
	var rx := RegEx.new()
	rx.compile("^[a-z0-9_]{2,32}$")
	if rx.search(id) == null:
		return _err("manifest.json: 'id' solo admite a-z, 0-9 y _ (2 a 32 caracteres)")

	var cj = _read_json(pack, "character.json")
	if cj == null:
		return _err("Falta character.json o es inválido")

	var errors: Array = []
	var stats: Dictionary = cj.get("stats", {})
	var ch := {
		"id": id,
		"name": str(cj.get("name", man.name)).substr(0, 32),
		"description": str(cj.get("description", "")).substr(0, 300),
		"author": str(man.get("author", "—")).substr(0, 40),
		"version": str(man.version).substr(0, 16),
		"color": _color(cj.get("color", ""), Color("#5aa9ff")),
		"health": _num(stats, "health", 200.0, 5000.0, 1000.0, "stats", errors),
		"speed": _num(stats, "speed", 1.0, 12.0, 5.0, "stats", errors),
		"jump": _num(stats, "jump", 8.0, 22.0, 15.0, "stats", errors),
		"energy_max": _num(stats, "energy_max", 50.0, 300.0, 100.0, "stats", errors),
		"w": _num(stats, "width", 30.0, 140.0, 58.0, "stats", errors),
		"h": _num(stats, "height", 70.0, 220.0, 120.0, "stats", errors),
		"resist": {},
		"immune": [],
		"slots": {},
		"portrait": null,
		"source": source,
	}
	var res = cj.get("resistances", {})
	if typeof(res) == TYPE_DICTIONARY:
		for k in res.keys():
			ch.resist[str(k)] = clampf(float(res[k]), -1.0, 0.9)
	var imm = cj.get("immunities", [])
	if typeof(imm) == TYPE_ARRAY:
		for k in imm:
			ch.immune.append(str(k))

	var slot_map = cj.get("slots", {})
	if typeof(slot_map) != TYPE_DICTIONARY:
		return _err("character.json: 'slots' debe ser un objeto")
	for s in SLOTS:
		if not slot_map.has(s):
			return _err("character.json: falta la ranura '%s'" % s)
		var rel := str(slot_map[s])
		if not _safe_path(rel):
			return _err("Ruta de ranura no permitida: %s" % rel)
		var data = _read_json(pack, rel)
		if data == null:
			return _err("No se pudo leer %s (ranura %s)" % [rel, s])
		if s == "escudo":
			ch.slots[s] = _norm_guard(data, s, errors)
		else:
			ch.slots[s] = _norm_attack(data, s, errors)
	if errors.size() > 0:
		return _err(errors[0] + ("  (+%d más)" % (errors.size() - 1) if errors.size() > 1 else ""))

	var ppath := str(cj.get("portrait", "assets/portraits/profile.png"))
	if _safe_path(ppath) and pack.has(ppath):
		ch.portrait = pack.texture(ppath)
		if ch.portrait == null:
			warnings.append("No se pudo leer el retrato; se usará uno genérico")
	else:
		warnings.append("Sin retrato; se usará uno genérico")
	return {"ok": true, "character": ch, "warnings": warnings, "error": ""}


func _norm_effects(list, label: String, errors: Array) -> Array:
	var out: Array = []
	if typeof(list) != TYPE_ARRAY:
		return out
	for e in list:
		if typeof(e) != TYPE_DICTIONARY or not e.has("type"):
			errors.append("%s: efecto inválido" % label)
			continue
		out.append({
			"type": str(e.type),
			"duration": int(_num(e, "duration", 1, 900, 60, label + " efecto", errors)),
			"strength": _num(e, "strength", 0.0, 50.0, 1.0, label + " efecto", errors),
		})
	return out


func _norm_attack(a: Dictionary, slot: String, errors: Array) -> Dictionary:
	var label := slot
	var kind := str(a.get("kind", "melee"))
	if kind != "melee" and kind != "projectile" and kind != "spawn":
		errors.append("%s: 'kind' debe ser melee, projectile o spawn" % label)
		kind = "melee"
	var sp = a.get("spawn", null)
	var no_damage_ok: bool = kind == "spawn" and typeof(sp) == TYPE_DICTIONARY and str(sp.get("entity", "")) == "barrier"
	var max_dmg := 900.0 if slot == "ulti" else 400.0
	var dmg: Array = []
	var raw = a.get("damage", [])
	if typeof(raw) != TYPE_ARRAY:
		raw = []
	for e in raw:
		if typeof(e) != TYPE_DICTIONARY or not e.has("type"):
			errors.append("%s: entrada de daño inválida" % label)
			continue
		dmg.append({"type": str(e.type), "amount": _num(e, "amount", 0.0, max_dmg, 0.0, label + " daño", errors)})
	if dmg.is_empty() and not no_damage_ok:
		errors.append("%s: debe declarar al menos un daño" % label)

	var out := {
		"id": str(a.get("id", slot)),
		"name": str(a.get("name", slot)).substr(0, 32),
		"kind": kind,
		"startup": int(_num(a, "startup", 1, 120, 8, label, errors)),
		"active": int(_num(a, "active", 1, 60, 3, label, errors)),
		"recovery": int(_num(a, "recovery", 1, 180, 12, label, errors)),
		"cooldown": int(_num(a, "cooldown", 0, 1800, 0, label, errors)),
		"cost": _num(a, "cost", 0.0, 300.0, 0.0, label, errors),
		"gain": _num(a, "gain", 0.0, 100.0, 7.0, label, errors),
		"damage": dmg,
		"hitstun": int(_num(a, "hitstun", 4, 120, 16, label, errors)),
		"hitstop": int(_num(a, "hitstop", 0, 30, 6, label, errors)),
		"lunge": _num(a, "lunge", -20.0, 20.0, 0.0, label, errors),
		"max_hits": int(_num(a, "max_hits", 1, 12, 1, label, errors)),
		"rehit": int(_num(a, "rehit", 1, 60, 8, label, errors)),
		"effects": _norm_effects(a.get("effects", []), label, errors),
		"knockback": Vector2(4, -3),
		"hitbox": Rect2(20, -100, 80, 50),
		"projectile": {},
		"spawn": {},
		"color": _color(a.get("color", ""), Color("#ffffff")),
	}
	var kb = a.get("knockback", {})
	if typeof(kb) == TYPE_DICTIONARY:
		out.knockback = Vector2(_num(kb, "x", -25.0, 25.0, 4.0, label + " knockback", errors), _num(kb, "y", -25.0, 25.0, -3.0, label + " knockback", errors))
	if kind == "melee":
		var hb = a.get("hitbox", null)
		if typeof(hb) != TYPE_DICTIONARY:
			errors.append("%s: falta 'hitbox'" % label)
		else:
			out.hitbox = Rect2(
				_num(hb, "x", -400.0, 400.0, 20.0, label + " hitbox", errors),
				_num(hb, "y", -400.0, 50.0, -100.0, label + " hitbox", errors),
				_num(hb, "w", 4.0, 400.0, 80.0, label + " hitbox", errors),
				_num(hb, "h", 4.0, 400.0, 50.0, label + " hitbox", errors))
	elif kind == "projectile":
		var pj = a.get("projectile", null)
		if typeof(pj) != TYPE_DICTIONARY:
			errors.append("%s: falta 'projectile'" % label)
		else:
			out.projectile = _norm_projectile(pj, out.color, label, errors)
	else:
		if typeof(sp) != TYPE_DICTIONARY:
			errors.append("%s: falta 'spawn'" % label)
		else:
			out.spawn = _norm_spawn(sp, out, label, errors)
	return out


func _norm_projectile(pj: Dictionary, fallback: Color, label: String, errors: Array) -> Dictionary:
	return {
		"speed": _num(pj, "speed", 1.0, 30.0, 10.0, label + " proyectil", errors),
		"lifetime": int(_num(pj, "lifetime", 1, 300, 80, label + " proyectil", errors)),
		"w": _num(pj, "w", 4.0, 240.0, 30.0, label + " proyectil", errors),
		"h": _num(pj, "h", 4.0, 240.0, 30.0, label + " proyectil", errors),
		"spawn_x": _num(pj, "spawn_x", -100.0, 200.0, 50.0, label + " proyectil", errors),
		"spawn_y": _num(pj, "spawn_y", -250.0, 0.0, -80.0, label + " proyectil", errors),
		"vy": _num(pj, "vy", -10.0, 10.0, 0.0, label + " proyectil", errors),
		"pierce": bool(pj.get("pierce", false)),
		"color": _color(pj.get("color", ""), fallback),
	}


## Entidades dinámicas (torreta, muro, trampa, zona, invocación). Todos los
## valores están acotados para que un mod no pueda saturar la partida.
func _norm_spawn(sp: Dictionary, atk: Dictionary, label: String, errors: Array) -> Dictionary:
	var lb := label + " spawn"
	var ent := str(sp.get("entity", ""))
	if not ENTITY_TYPES.has(ent):
		errors.append("%s: 'entity' debe ser turret, barrier, trap, zone o summon" % lb)
		ent = "zone"
	var out := {
		"entity": ent,
		"duration": int(_num(sp, "duration", 20, 900, 300, lb, errors)),
		"x": _num(sp, "x", -100.0, 600.0, 120.0, lb, errors),
		"w": _num(sp, "w", 10.0, 400.0, 60.0, lb, errors),
		"h": _num(sp, "h", 6.0, 300.0, 80.0, lb, errors),
		"hp": _num(sp, "hp", 1.0, 2000.0, 150.0, lb, errors),
		"interval": int(_num(sp, "interval", 5, 180, 40, lb, errors)),
		"arm": int(_num(sp, "arm", 0, 300, 20, lb, errors)),
		"range": _num(sp, "range", 100.0, 900.0, 500.0, lb, errors),
		"speed": _num(sp, "speed", 0.5, 12.0, 3.0, lb, errors),
		"max_alive": int(_num(sp, "max_alive", 1, 4, 1, lb, errors)),
		"projectile": {},
		"color": _color(sp.get("color", ""), atk.color),
	}
	if ent == "turret":
		var pj = sp.get("projectile", null)
		if typeof(pj) != TYPE_DICTIONARY:
			errors.append("%s: la torreta necesita 'projectile'" % lb)
		else:
			out.projectile = _norm_projectile(pj, out.color, lb, errors)
			out.projectile.pierce = false
	if ent == "zone" or ent == "turret" or ent == "summon":
		for e in atk.damage:
			if e.amount > MAX_REPEAT_HIT:
				errors.append("%s: el daño por golpe de una entidad repetitiva no puede pasar de %d" % [lb, int(MAX_REPEAT_HIT)])
				break
	return out


func _norm_guard(g: Dictionary, slot: String, errors: Array) -> Dictionary:
	var by := {}
	var raw = g.get("mitigation_by", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for k in raw.keys():
			by[str(k)] = clampf(float(raw[k]), 0.0, 1.0)
	return {
		"id": str(g.get("id", slot)),
		"name": str(g.get("name", "Guardia")).substr(0, 32),
		"kind": "guard",
		"mitigation": _num(g, "mitigation", 0.0, 1.0, 0.6, slot, errors),
		"by": by,
		"parry_window": int(_num(g, "parry_window", 0, 20, 6, slot, errors)),
		"meter": _num(g, "meter", 20.0, 300.0, 100.0, slot, errors),
		"regen": _num(g, "regen", 0.0, 2.0, 0.4, slot, errors),
		"color": _color(g.get("color", ""), Color("#8fd3ff")),
		"cost": 0.0,
		"cooldown": 0,
	}
