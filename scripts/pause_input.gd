class_name PauseInput
extends Node
## Siempre activo para Start/Esc y para cancelar el menú con B, incluso con SceneTree.paused.
## B sigue siendo ataque 3 durante el combate; nunca se intercepta allí.

var cb: Callable = Callable()
var back_cb: Callable = Callable()
var can_cancel: Callable = Callable()
var _last_b_msec := -10000


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func recent_b_event() -> bool:
	return Time.get_ticks_msec() - _last_b_msec < 180


func _input(event: InputEvent) -> void:
	Controls.observe_menu_event(event)
	# Procesar antes del foco GUI, sin consumir ni el B de combate ni sus releases.
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventJoypadButton and event.pressed)
	if not pressed:
		return
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B:
		_last_b_msec = Time.get_ticks_msec()
		if can_cancel.is_valid() and can_cancel.call() and back_cb.is_valid():
			get_viewport().set_input_as_handled()
			Controls.consume_menu_event(event)
			back_cb.call()
			return
	if InputMap.event_is_action(event, "p1_pause") or InputMap.event_is_action(event, "p2_pause"):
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
