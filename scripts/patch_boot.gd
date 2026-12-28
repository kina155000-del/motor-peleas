extends Node
## Autoload "Patch". DEBE ser el primero: carga el parche de actualización antes
## que el resto del juego. No depende de ningún otro script, y un parche nunca lo
## reemplaza (si cambia, se exige la APK completa).

const DIR := "user://patch"
const ACTIVE := DIR + "/active.json"
const BOOTS := DIR + "/boots"
const MAX_FAILED_BOOTS := 3

var base_number := 0          # compilación de la APK instalada
var active: Dictionary = {}   # parche cargado ({} = ninguno)
var rolled_back := false


func _init() -> void:
	base_number = int(_read_json("res://engine_build.json").get("number", 0))
	if not FileAccess.file_exists(ACTIVE):
		return
	var row := _read_json(ACTIVE)
	var pck := DIR.path_join(str(row.get("pck", "")).get_file())
	# APK reinstalada o parche incompleto: se descarta.
	if base_number <= 0 or int(row.get("base", -1)) != base_number or int(row.get("number", 0)) <= base_number \
			or not FileAccess.file_exists(pck) or FileAccess.get_sha256(pck) != str(row.get("sha256", "")):
		discard()
		return
	var boots := int(FileAccess.get_file_as_string(BOOTS)) if FileAccess.file_exists(BOOTS) else 0
	if boots >= MAX_FAILED_BOOTS:
		# El juego no llegó a abrir con este parche: volver a la APK instalada.
		discard()
		rolled_back = true
		return
	_write(BOOTS, str(boots + 1))
	if ProjectSettings.load_resource_pack(pck, true):
		active = row
		_remove_other_packs(pck.get_file())
	else:
		discard()


## La pantalla de selección abrió correctamente: el parche es bueno.
func confirm() -> void:
	if FileAccess.file_exists(BOOTS):
		DirAccess.remove_absolute(BOOTS)


## Deja el parche listo para el próximo arranque.
func activate(row: Dictionary) -> bool:
	confirm()
	if not _write(ACTIVE + ".tmp", JSON.stringify(row)):
		return false
	return DirAccess.rename_absolute(ACTIVE + ".tmp", ACTIVE) == OK


func discard() -> void:
	DirAccess.remove_absolute(ACTIVE)
	DirAccess.remove_absolute(BOOTS)
	_remove_other_packs("")


func _remove_other_packs(keep: String) -> void:
	for name in DirAccess.get_files_at(DIR):
		if name.ends_with(".pck") and name != keep:
			DirAccess.remove_absolute(DIR.path_join(name))


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}


func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var ok := file.get_error() == OK
	file.close()
	return ok
