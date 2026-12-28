class_name FightAnnouncer
extends RefCounted
## Recordings are generated offline with a Spanish neural voice. The bank is
## opened only for the selected fighter, never during game or roster startup.

const BANK_DIR := "res://assets/announcer/"
const CORNER_FALLBACK := "__corner__"
static var _index: Dictionary = {}
static var _index_loaded := false

static func corner(index: int) -> String:
	return "derecha" if index == 2 else "izquierda"

static func phrase(index: int, fighter_name: String) -> String:
	return "¡En la esquina %s! ¡%s!" % [corner(index), spoken_name(fighter_name)]

static func spoken_name(fighter_name: String) -> String:
	# A custom CHA name is data, not SSML or an instruction. Remove control
	# characters and markup; bound speech length even for malformed packs.
	var clean := fighter_name.replace("\n", " ").replace("\r", " ").replace("\t", " ").replace("<", "").replace(">", "").strip_edges()
	return clean.left(80) if not clean.is_empty() else "Luchador"

static func _load_index() -> void:
	if _index_loaded:
		return
	_index_loaded = true
	if not FileAccess.file_exists(BANK_DIR + "index.json"):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(BANK_DIR + "index.json"))
	if data is Dictionary:
		var voices = data.get("voices", {})
		if voices is Dictionary:
			_index = voices

static func recording(id: String, fighter_name: String, index: int) -> AudioStreamOggVorbis:
	_load_index()
	var row = _index.get(id, {})
	if not row is Dictionary or row.is_empty():
		return null
	# If a pack is renamed, don't announce a stale name from a previous release.
	if str(row.get("name", "")).strip_edges() != fighter_name.strip_edges():
		return null
	var bank := ZIPReader.new()
	if bank.open(BANK_DIR + str(row.get("bank", ""))) != OK:
		return null
	var bytes := bank.read_file("%s_%s.ogg" % [id, "right" if index == 2 else "left"])
	bank.close()
	if bytes.is_empty():
		return null
	return AudioStreamOggVorbis.load_from_buffer(bytes)

static func fallback_corner(index: int) -> AudioStreamOggVorbis:
	return recording(CORNER_FALLBACK, "", index)

static func spanish_voice() -> String:
	if DisplayServer.get_name() == "headless" or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return ""
	var voices := DisplayServer.tts_get_voices_for_language("es")
	if voices.is_empty():
		return ""
	# Prefer a clearly named masculine/neural voice when the platform offers one.
	for voice in voices:
		var label := voice.to_lower()
		if "neural" in label or "jorge" in label or "pablo" in label or "diego" in label or "raul" in label:
			return voice
	return voices[0]
