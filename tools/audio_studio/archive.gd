extends RefCounted
## Document model. HTML is parsed as inert text; no interpreter, shell or browser.
const MAX_BYTES := 512 * 1024 * 1024
const MAX_HTML := 350 * 1024 * 1024
const MAX_ENTRIES := 20000
const MAX_AUDIO := 64 * 1024 * 1024
const MAX_MUSIC := 256 * 1024 * 1024
const EVENTS := ["jump","dash","hurt","hit","block","parry","guard_break","ko","intro","win","escudo","ataque_1","ataque_2","ataque_3","ulti","ataque_1_hit","ataque_2_hit","ataque_3_hit","ulti_hit","phase_change","attack_charge","attack_release","ultimate_charge","ultimate_release","projectile_spawn","entity_spawn","land","taunt","cancel","revive"]
const VARIANT_EVENTS := ["ataque_1_puno","ataque_1_patada","ataque_1_puno_1", "ataque_1_puno_2", "ataque_1_puno_3", "ataque_1_puno_4", "ataque_1_cuatro_punos", "ulti_1","ulti_2","ulti_3","ulti_4","ulti_5","ulti_6","ulti_7","ulti_8"]
const CINEMATIC_EVENTS := ["cinematic_1", "cinematic_2", "cinematic_3", "cinematic_4"]
var files: Dictionary = {}
var config: Dictionary = {}
var manifest: Dictionary = {}
var prefix := ""
var original_config: Dictionary = {}
var changed := false
var error := ""
var serial := 0

func fail(message: String) -> bool:
	error = message
	return false

func safe_path(path: String) -> bool:
	if path.is_empty() or path.begins_with("/") or path.contains("\\") or path.contains(":") or path.to_utf8_buffer().has(0):
		return false
	var parts := path.trim_suffix("/").split("/")
	for part in parts:
		if part.is_empty() or part == "." or part == "..":
			return false
	return true

func _read_bounded(path: String, limit: int) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		fail("No se pudo abrir el archivo. Si está en OneDrive, espera a que se descargue.")
		return PackedByteArray()
	var n := f.get_length()
	if n <= 0 or n > limit:
		f.close()
		fail("Archivo vacío o fuera del límite permitido (%d MiB)." % (limit / 1048576))
		return PackedByteArray()
	var data := f.get_buffer(n)
	f.close()
	if data.size() != n:
		fail("No se pudo leer el archivo completo.")
		return PackedByteArray()
	return data

## Inspect central directory and local header bounds BEFORE decompression.
func _zip_index(data: PackedByteArray) -> Dictionary:
	var n := data.size()
	if n < 22:
		fail("ZIP incompleto.")
		return {}
	var e := -1
	for i in range(n - 22, maxi(-1,n - 65558), -1):
		if data.decode_u32(i) == 0x06054b50 and i + 22 + data.decode_u16(i+20) == n:
			e = i
			break
	if e < 0 or data.decode_u16(e+4) != 0 or data.decode_u16(e+6) != 0 or data.decode_u16(e+8) != data.decode_u16(e+10):
		fail("ZIP dividido o directorio final inválido.")
		return {}
	var count := data.decode_u16(e+10)
	var p := data.decode_u32(e+16)
	var end := p + data.decode_u32(e+12)
	if count <= 0 or count > MAX_ENTRIES or end != e or p > e:
		fail("ZIP64, directorio inválido o demasiadas entradas.")
		return {}
	var entries := {}
	var total := 0
	var regions: Array = []
	for _i in range(count):
		if p + 46 > end or data.decode_u32(p) != 0x02014b50:
			fail("Directorio ZIP dañado.")
			return {}
		var flags := data.decode_u16(p+8)
		var method := data.decode_u16(p+10)
		var size := data.decode_u32(p+20)
		var raw := data.decode_u32(p+24)
		var nl := data.decode_u16(p+28)
		var xl := data.decode_u16(p+30)
		var cl := data.decode_u16(p+32)
		var off := data.decode_u32(p+42)
		if p+46+nl+xl+cl > end or flags & 1 or not method in [0,8] or data.decode_u16(p+34) != 0:
			fail("Compresión o cifrado ZIP no compatible.")
			return {}
		var name := data.slice(p+46,p+46+nl).get_string_from_utf8()
		total += raw
		if not safe_path(name) or entries.has(name) or raw > MAX_MUSIC or total > MAX_BYTES or off+30 > data.decode_u32(e+16):
			fail("Ruta ZIP inválida, duplicada o tamaño descomprimido excesivo.")
			return {}
		if data.decode_u32(off) != 0x04034b50 or data.decode_u16(off+6) & 1 or data.decode_u16(off+8) != method:
			fail("Cabecera local ZIP incoherente.")
			return {}
		var ln := data.decode_u16(off+26)
		var start := off+30+ln+data.decode_u16(off+28)
		if start+size > data.decode_u32(e+16) or data.slice(off+30,off+30+ln).get_string_from_utf8() != name or (method == 0 and size != raw):
			fail("Entrada ZIP incompleta o nombre incoherente.")
			return {}
		entries[name] = {"size":raw}
		regions.append(Vector2i(off,start+size))
		p += 46+nl+xl+cl
	if p != end:
		fail("Directorio ZIP incoherente.")
		return {}
	regions.sort_custom(func(a: Vector2i,b: Vector2i): return a.x < b.x)
	for i in range(1,regions.size()):
		if regions[i].x < regions[i-1].y:
			fail("Entradas ZIP superpuestas.")
			return {}
	return entries

func _unzip(path: String, bytes: PackedByteArray) -> Dictionary:
	var index := _zip_index(bytes)
	if index.is_empty():
		return {}
	var z := ZIPReader.new()
	if z.open(path) != OK:
		fail("No se pudo leer el ZIP.")
		return {}
	var out := {}
	var names := z.get_files()
	if names.size() != index.size():
		z.close()
		fail("El ZIP no coincide con su directorio.")
		return {}
	for name in names:
		if not index.has(name) or out.has(name):
			z.close()
			fail("El ZIP incluye nombres inesperados.")
			return {}
		var data := z.read_file(name)
		if data.size() != int(index[name].size):
			z.close()
			fail("Entrada ZIP incompleta: " + name)
			return {}
		out[name] = data
	z.close()
	return out

func _unzip_memory(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > MAX_BYTES:
		fail("El paquete incrustado supera 512 MiB.")
		return {}
	var tmp := "user://audio_studio_read_%s.zip" % Time.get_ticks_usec()
	var f := FileAccess.open(tmp,FileAccess.WRITE)
	if f == null:
		fail("No se pudo crear un archivo temporal.")
		return {}
	f.store_buffer(bytes)
	f.close()
	var out := _unzip(tmp,bytes)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return out

func _json_text(text: String) -> Variant:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data

func _b64(text: Variant) -> PackedByteArray:
	if not text is String or text.length() > MAX_HTML:
		return PackedByteArray()
	# Base64 may not contain scripts, whitespace or arbitrary encodings.
	var rx := RegEx.new()
	rx.compile("^[A-Za-z0-9+/]*={0,2}$")
	if text.length() % 4 != 0 or rx.search(text) == null:
		return PackedByteArray()
	var decoded := Marshalls.base64_to_raw(text)
	return decoded

func _script_json(text: String, id: String) -> Dictionary:
	# Read only known application/json data elements. Attribute order and spaces
	# may differ in HTML downloaded from a browser. Never evaluate script text.
	var tags := RegEx.new()
	tags.compile("(?i)<script\\b[^>]*\\bid\\s*=\\s*[\"']"+id+"[\"'][^>]*>")
	var hit := tags.search(text)
	if hit == null:
		return {"present":false,"data":null}
	var typ := RegEx.new()
	typ.compile("(?i)\\btype\\s*=\\s*[\"']application/json[\"']")
	if typ.search(hit.get_string()) == null:
		return {"present":true,"data":null}
	var start := hit.get_end()
	var end := text.find("</script>",start)
	if end < 0:
		return {"present":true,"data":null}
	return {"present":true,"data":_json_text(text.substr(start,end-start))}

func _decode_file_map(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.is_empty() or raw.size() > MAX_ENTRIES:
		fail("Datos incrustados ausentes o inválidos.")
		return {}
	var out := {}
	var total := 0
	for name in raw:
		if not name is String or not safe_path(name):
			fail("Ruta inválida en editor HTML.")
			return {}
		var data := _b64(raw[name])
		total += data.size()
		if (data.is_empty() and raw[name] != "") or data.size() > MAX_MUSIC or total > MAX_BYTES:
			fail("Archivo incrustado inválido o demasiado grande: " + name)
			return {}
		out[name] = data
	return out

func _parse_html(text: String) -> Dictionary:
	var embedded := _script_json(text,"embedded")
	if embedded.present:
		if not embedded.data is Dictionary:
			fail("Los datos incrustados del editor HTML son inválidos.")
			return {}
		var edits := _script_json(text,"edits")
		if edits.present and not edits.data is Dictionary:
			fail("La configuración de audio guardada está dañada; no se descartaron los cambios.")
			return {}
		return {"files":_decode_file_map(embedded.data),"edits":edits.data}
	# Bob Audio Studio: literal JSON after const packed=, never eval.
	var start := text.find("const packed=")
	if start >= 0:
		start += "const packed=".length()
		var end := text.find("; const enc=",start)
		if end < 0: end = text.find(";\nconst enc=",start)
		if end < 0:
			fail("Editor antiguo: no se encontró el límite de los datos.")
			return {}
		return {"files":_decode_file_map(_json_text(text.substr(start,end-start))),"edits":null}
	# Steve Audio Studio: embedded archive base64 literal.
	var marker := 'const embedded="'
	start = text.find(marker)
	if start >= 0:
		start += marker.length()
		var end := text.find('";',start)
		if end < 0:
			fail("Editor HTML incompleto.")
			return {}
		var bytes := _b64(text.substr(start,end-start))
		if bytes.is_empty():
			fail("Archivo incrustado inválido.")
			return {}
		return {"files":_unzip_memory(bytes),"edits":null}
	fail("Formato HTML no reconocido. Abre un editor de audio de Fight Clash, no una página web cualquiera.")
	return {}

func _find_prefix(table: Dictionary) -> String:
	if table.has("manifest.json") and table.has("character.json"):
		return ""
	var candidates: Array[String] = []
	for path in table:
		if path.ends_with("/manifest.json"):
			var root: String = path.trim_suffix("manifest.json")
			if table.has(root+"character.json"):
				candidates.append(root)
	return candidates[0] if candidates.size() == 1 else "!INVALID!"

func _load_config(table: Dictionary) -> bool:
	prefix = _find_prefix(table)
	if prefix == "!INVALID!":
		return fail("Falta manifest.json o character.json, o hay varios personajes en el mismo archivo.")
	var c = _json_text(table[prefix+"character.json"].get_string_from_utf8())
	var m = _json_text(table[prefix+"manifest.json"].get_string_from_utf8())
	if not c is Dictionary or not m is Dictionary or not m.get("id","") is String or str(m.get("id","")).is_empty():
		return fail("Configuración del personaje inválida.")
	if not c.get("sounds",{}) is Dictionary or not c.get("phases",[]) is Array:
		return fail("La estructura de sonidos o fases no es compatible.")
	for phase in c.get("phases",[]):
		if not phase is Dictionary or not phase.get("sounds",{}) is Dictionary:
			return fail("Fase de personaje inválida.")
	config = c
	manifest = m
	files = table
	error = ""
	return true

func open_document(path: String) -> bool:
	error = ""
	# Use a new temporary model; a failed open cannot erase an already open document.
	var tmp = get_script().new()
	var ext := path.get_extension().to_lower()
	var bytes: PackedByteArray = tmp._read_bounded(path,MAX_HTML if ext in ["html","htm"] else MAX_BYTES)
	if bytes.is_empty():
		return fail(tmp.error)
	var result: Dictionary
	if ext in ["html","htm"]:
		result = tmp._parse_html(bytes.get_string_from_utf8())
	elif ext in ["cha","zip","fcaudio"]:
		result = {"files":tmp._unzip(path,bytes),"edits":null}
	else:
		return fail("Selecciona un HTML de audio, CHA, ZIP o FCAUDIO.")
	if result.is_empty() or result.get("files",{}).is_empty() or not tmp._load_config(result.files):
		return fail(tmp.error if tmp.error != "" else "No se encontraron datos de personaje.")
	if result.get("edits") != null and not tmp._apply_legacy_edits(result.edits):
		return fail(tmp.error)
	tmp.original_config = tmp.config.duplicate(true)
	files = tmp.files
	config = tmp.config
	manifest = tmp.manifest
	prefix = tmp.prefix
	original_config = tmp.original_config
	changed = tmp.changed
	serial = tmp.serial
	error = ""
	return true

func phase_count() -> int:
	return config.get("phases",[]).size()

func _scope(c: Dictionary, phase: int) -> Dictionary:
	return c if phase < 0 else c.phases[phase]

func own_refs(phase: int,event: String,c: Dictionary = {}) -> Array[String]:
	if c.is_empty(): c = config
	var value = c.get("music","") if event == "music" else _scope(c,phase).get("sounds",{}).get(event,[])
	var arr: Array[String] = []
	if value is String and not value.is_empty():
		arr.append(value)
	elif value is Array:
		for p in value:
			if p is String and not p.is_empty(): arr.append(p)
	return arr

func refs(phase: int,event: String) -> Array[String]:
	var arr := own_refs(phase,event)
	if arr.is_empty() and phase >= 0 and event != "music":
		return own_refs(-1,event)
	return arr

func _set_refs(phase: int,event: String,arr: Array[String]) -> void:
	if event == "music":
		if arr.is_empty(): config.erase("music")
		else: config.music = arr[0]
	else:
		var scope := _scope(config,phase)
		if not scope.has("sounds"): scope.sounds = {}
		if arr.is_empty(): scope.sounds.erase(event)
		else: scope.sounds[event] = arr[0] if arr.size() == 1 else arr.duplicate()
	changed = true

## Las ranuras aparecen aunque el usuario todavía no les haya asignado audio.
func variant_labels(phase: int) -> Dictionary:
	var labels := {}
	var base_slots = config.get("slots", {})
	var phase_slots = _scope(config, phase).get("slots", {}) if phase >= 0 else {}
	if not base_slots is Dictionary: return labels
	if not phase_slots is Dictionary: phase_slots = {}
	for slot in ["ataque_1","ataque_2","ataque_3","ulti"]:
		var path := str(phase_slots.get(slot, base_slots.get(slot, "")))
		if not safe_path(path) or not files.has(prefix + path): continue
		var raw = JSON.parse_string(files[prefix + path].get_string_from_utf8())
		if not raw is Dictionary: continue
		var variants: Array = [raw]
		if raw.get("cycle", []) is Array:
			variants.append_array(raw.get("cycle", []).slice(0, 8))
		for attack in variants:
			if not attack is Dictionary: continue
			var key := str(attack.get("visual_key", ""))
			if key in VARIANT_EVENTS:
				labels[key] = str(attack.get("name", key))
	# Conservar acceso a referencias de audio importadas incluso sin una
	# variante declarada (por ejemplo, guardados de otra fase).
	for key in VARIANT_EVENTS:
		if not labels.has(key) and (config.get("sounds", {}).has(key) or _scope(config, phase).get("sounds", {}).has(key)):
			labels[key] = key
	return labels

## Read only inert, bounded JSON rule files already inside the package;
## no scripts are executed and no external paths are accessed.
func cinematic_labels(phase: int) -> Dictionary:
	var labels := {}
	var paths = config.get("scripts", [])
	if paths is Array:
		var rule_budget := 500
		for candidate in paths.slice(0, 32):
			if not candidate is String or not safe_path(candidate) or not files.has(prefix + candidate):
				continue
			var data: PackedByteArray = files[prefix + candidate]
			if data.size() > 16 * 1024 * 1024:
				continue
			var raw = JSON.parse_string(data.get_string_from_utf8())
			if not raw is Dictionary or not raw.get("rules", []) is Array:
				continue
			for rule in raw.get("rules", []).slice(0, maxi(0, rule_budget)):
				rule_budget -= 1
				if not rule is Dictionary or not rule.get("do", []) is Array:
					continue
				for action in rule.get("do", []).slice(0, 100):
					if not action is Dictionary or action.get("act") != "cinematic":
						continue
					var key = action.get("audio", action.get("art", ""))
					if key is String and key in CINEMATIC_EVENTS and not labels.has(key):
						labels[key] = str(action.get("title", key)).substr(0, 32)
			if rule_budget <= 0:
				break
	# Preserve existing audio references, even before the action is added.
	for key in CINEMATIC_EVENTS:
		if not labels.has(key) and (config.get("sounds", {}).has(key) or _scope(config, phase).get("sounds", {}).has(key)):
			labels[key] = key
	return labels

func valid_event(phase: int,event: String) -> bool:
	return phase >= -1 and phase < phase_count() and (event in EVENTS or event in VARIANT_EVENTS or event in CINEMATIC_EVENTS or (event == "music" and phase == -1))

func audio_from_bytes(data: PackedByteArray, ext: String) -> AudioStream:
	if data.is_empty(): return null
	match ext.to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(data)
		"mp3":
			var a := AudioStreamMP3.new()
			a.data = data
			return a if a.get_length() > 0.0 else null
		"wav":
			# Same supported WAV PCM format as CharDB in Fight Clash.
			if data.size() < 44 or data.slice(0,4).get_string_from_ascii() != "RIFF" or data.slice(8,12).get_string_from_ascii() != "WAVE":
				return null
			var pos := 12
			var channels := 0
			var rate := 0
			var bits := 0
			var tag := 0
			var raw := PackedByteArray()
			while pos+8 <= data.size():
				var cid := data.slice(pos,pos+4).get_string_from_ascii()
				var size := data.decode_u32(pos+4)
				var body := pos+8
				if body+size > data.size(): return null
				if cid == "fmt " and size >= 16:
					tag = data.decode_u16(body)
					channels = data.decode_u16(body+2)
					rate = data.decode_u32(body+4)
					bits = data.decode_u16(body+14)
				elif cid == "data":
					raw = data.slice(body,body+size)
					break
				pos = body+size+(size&1)
			if tag != 1 or bits != 16 or channels < 1 or channels > 2 or rate < 8000 or rate > 48000 or raw.size() < channels*2 or raw.size()%(channels*2) != 0:
				return null
			var a := AudioStreamWAV.new()
			a.format = AudioStreamWAV.FORMAT_16_BITS
			a.mix_rate = rate
			a.stereo = channels == 2
			a.data = raw
			return a
	return null

func audio_for(path: String) -> AudioStream:
	if not safe_path(path) or not files.has(prefix+path):
		return null
	return audio_from_bytes(files[prefix+path],path.get_extension())

func _edit_bytes(phase: int,event: String,data: PackedByteArray,ext: String,add: bool) -> bool:
	if not valid_event(phase,event):
		return fail("Evento o fase inválidos.")
	if not ext in ["ogg","wav","mp3"] or data.size() > (MAX_MUSIC if event == "music" else MAX_AUDIO):
		return fail("Formato o tamaño de audio inválido.")
	if audio_from_bytes(data,ext) == null:
		return fail("El motor no puede decodificar este audio. Usa WAV PCM 16-bit, OGG Vorbis o MP3.")
	var arr: Array[String] = []
	if add and event != "music": arr = refs(phase,event)
	if arr.size() >= 8:
		return fail("Máximo 8 variantes por evento.")
	var p := ""
	while p.is_empty() or files.has(prefix+p):
		serial += 1
		p = "audio_edit/p%d_%s_%d.%s" % [phase+1,event,serial,ext]
	files[prefix+p] = data
	arr.append(p)
	_set_refs(phase,event,arr)
	error = ""
	return true

func edit_file(phase: int,event: String,path: String,add: bool) -> bool:
	var data := _read_bounded(path,MAX_MUSIC if event == "music" else MAX_AUDIO)
	if data.is_empty(): return false
	return _edit_bytes(phase,event,data,path.get_extension().to_lower(),add)

func remove_variant(phase: int,event: String,index: int) -> bool:
	if not valid_event(phase,event): return fail("Evento inválido.")
	var arr := own_refs(phase,event)
	if index < 0 or index >= arr.size(): return fail("No hay variante propia seleccionada.")
	arr.remove_at(index)
	_set_refs(phase,event,arr)
	error = ""
	return true

func restore_event(phase: int,event: String) -> void:
	if valid_event(phase,event):
		_set_refs(phase,event,own_refs(phase,event,original_config))

func _apply_legacy_edits(edits: Variant) -> bool:
	if not edits is Dictionary or edits.size() > 1000:
		return fail("Cambios guardados inválidos.")
	var rx := RegEx.new()
	rx.compile("^p([0-9]+)_([a-z0-9_]+)$")
	for key in edits:
		var m := rx.search(str(key))
		var item = edits[key]
		if m == null or not item is Dictionary:
			return fail("Cambio de audio guardado inválido.")
		var phase := int(m.get_string(1))-1
		var event := m.get_string(2)
		var ext := str(item.get("ext","")).to_lower()
		var data := _b64(item.get("data",""))
		if not _edit_bytes(phase,event,data,ext,false):
			return false
	return true

func _verify_refs(c: Dictionary,table: Dictionary) -> bool:
	for phase in range(-1,phase_count()):
		var scope := _scope(c,phase)
		var sounds: Dictionary = scope.get("sounds",{})
		var events: Array = sounds.keys()
		if phase == -1 and c.has("music"): events.append("music")
		for event in events:
			var arr := own_refs(phase,str(event),c)
			if arr.size() > (1 if event == "music" else 8):
				return fail("Demasiadas variantes en " + str(event))
			for path in arr:
				if not safe_path(path) or not table.has(prefix+path) or not path.get_extension().to_lower() in ["ogg","wav","mp3"]:
					return fail("Falta un audio válido: " + path)
	return true

## Both CHA and FCAUDIO are ordinary package ZIPs; FCAUDIO is for editing later.
## Only character.json changes; all unrelated files retain original bytes.
func save_package(path: String) -> bool:
	if files.is_empty(): return fail("Abre un personaje primero.")
	var table := files.duplicate()
	if changed or config != original_config:
		table[prefix+"character.json"] = JSON.stringify(config,"  ",false,true).to_utf8_buffer()
	if not _verify_refs(config,table): return false
	var sum := 0
	for name in table:
		sum += table[name].size()
	if sum > MAX_BYTES or table.size() > MAX_ENTRIES:
		return fail("El personaje supera el límite de 512 MiB.")
	var tmp := path + ".writing-%d" % Time.get_ticks_usec()
	var z := ZIPPacker.new()
	if z.open(tmp) != OK:
		return fail("No se pudo iniciar el archivo de salida.")
	var ok := true
	for name in table:
		if z.start_file(name) != OK or z.write_file(table[name]) != OK or z.close_file() != OK:
			ok = false
			break
	z.close()
	if not ok:
		DirAccess.remove_absolute(tmp)
		return fail("No se pudo terminar el ZIP.")
	var bytes := _read_bounded(tmp,MAX_BYTES)
	var readback := _unzip(tmp,bytes)
	if readback.size() != table.size() or readback != table:
		DirAccess.remove_absolute(tmp)
		return fail("La comprobación del archivo exportado falló: " + error)
	var backup := path + ".backup-%d" % Time.get_ticks_usec()
	var exists := FileAccess.file_exists(path)
	if exists and DirAccess.rename_absolute(path,backup) != OK:
		DirAccess.remove_absolute(tmp)
		return fail("No se pudo reemplazar el archivo existente. Cierra programas que lo utilicen.")
	if DirAccess.rename_absolute(tmp,path) != OK:
		if exists: DirAccess.rename_absolute(backup,path)
		DirAccess.remove_absolute(tmp)
		return fail("No se pudo guardar el archivo final; se conservó el anterior.")
	if exists: DirAccess.remove_absolute(backup)
	error = ""
	return true
