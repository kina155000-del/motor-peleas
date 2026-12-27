class_name PauseInput
extends Node
## Siempre activo para Start/Esc y para cancelar el menú con B, incluso con SceneTree.paused.
## B sigue siendo ataque 3 durante el combate; nunca se intercepta allí.

var cb: Callable = Callable()
var back_cb: Callable = Callable()
var can_cancel: Callable = Callable()
var _last_b_msec := -10000
var _pressed := {}
var _back_request_serial := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func recent_b_event() -> bool:
	if Time.get_ticks_msec() - _last_b_msec < 180:
		return true
	for source in _pressed:
		var bits: PackedStringArray = str(source).split(":")
		if bits.size() == 3 and bits[0] == "joy" and int(bits[2]) == JOY_BUTTON_B and Controls._source_pressed(source):
			return true
	return false


## Android can deliver the system Back request before or after JOY_BUTTON_B.
## Give the paired B event time to arrive; a real remote Back still works.
func schedule_android_back() -> void:
	if recent_b_event():
		return
	_back_request_serial += 1
	var serial := _back_request_serial
	await get_tree().create_timer(0.16, true).timeout
	if serial == _back_request_serial and not recent_b_event() and back_cb.is_valid():
		back_cb.call()


func _input(event: InputEvent) -> void:
	Controls.observe_menu_event(event)
	var source := Controls._menu_event_key(event)
	if not source.is_empty():
		if not event.is_pressed():
			_pressed.erase(source)
			return
		if event.is_echo() or _pressed.has(source):
			return
		_pressed[source] = true
	# Procesar antes del foco GUI, sin consumir ni el B de combate ni sus releases.
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventJoypadButton and event.pressed)
	if not pressed:
		return
	if event is InputEventKey and event.keycode == KEY_BACK:
		get_viewport().set_input_as_handled()
		schedule_android_back()
		return
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B:
		_last_b_msec = Time.get_ticks_msec()
		if can_cancel.is_valid() and can_cancel.call() and back_cb.is_valid():
			get_viewport().set_input_as_handled()
			Controls.consume_menu_event(event)
			back_cb.call()
			return
	if Controls.matches_press(event, "p1_pause") or Controls.matches_press(event, "p2_pause"):
		if cb.is_valid():
			get_viewport().set_input_as_handled()
			Controls.consume_menu_event(event)
			cb.call()
			return
	# Aceptar o navegar en una superposición puede compartir una acción de
	# combate personalizada. Se bloquea solo el mapa p*, nunca ui_accept/ui_*
	# (Godot sigue procesando los botones/foco del menú).
	if can_cancel.is_valid() and can_cancel.call():
		Controls.consume_menu_event(event)

func _process(_delta: float) -> void:
	for source in _pressed.keys():
		if not Controls._source_pressed(source):
			_pressed.erase(source)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_pressed.clear()
		_back_request_serial += 1
