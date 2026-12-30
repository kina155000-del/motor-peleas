extends Node
## Los mandos de TV que llegan como teclas navegan solo por el menú.

var failures := 0

func check(label: String, ok: bool) -> void:
	print("TV REMOTE ", label, ": ", ok)
	if not ok:
		failures += 1

func _ready() -> void:
	call_deferred("_run")

func _key(screen: Control, key: int, tv: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	screen._key_input(event, tv)

func _run() -> void:
	Game.mode = "versus"
	Controls.reset_player(1)
	Controls.reset_player(2)
	var screen = load("res://scripts/select_screen.gd").new()
	add_child(screen)
	await get_tree().process_frame
	var old_1: int = screen.idx[1]
	var old_2: int = screen.idx[2]
	_key(screen, KEY_RIGHT, true)
	check("D-pad TV changes J1 only", screen.idx[1] != old_1 and screen.idx[2] == old_2)
	screen.roster_grid.columns = screen.roster_tiles.size() # una sola fila: abajo entra en los ajustes
	_key(screen, KEY_DOWN, true)
	check("D-pad TV navigates row", screen.row[1] == 1)
	_key(screen, KEY_UP, true)
	check("D-pad TV navigates up", screen.row[1] == 0)
	_key(screen, KEY_ENTER, true)
	check("Remote center accepts", screen.ready_flag[1])
	_key(screen, KEY_ESCAPE, true)
	check("Remote back cancels ready", not screen.ready_flag[1])
	_key(screen, KEY_MENU, true)
	check("Remote menu opens center", screen.cursor[1] == 0)
	_key(screen, KEY_ESCAPE, true)
	check("Remote back closes center", screen.cursor[1] == -1)
	old_1 = screen.idx[1]
	_key(screen, KEY_RIGHT, false)
	check("PC arrow stays assigned to J2", screen.idx[1] == old_1 and screen.idx[2] != old_2)
	print("TV REMOTE FAILS ", failures)
	get_tree().quit(0 if failures == 0 else 1)
