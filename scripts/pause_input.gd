class_name PauseInput
extends Node
## Escucha Esc / Start / B mientras el juego está en pausa (los nodos normales no reciben
## entrada con el árbol pausado) y llama a `cb` para continuar.

var cb: Callable = Callable()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	var hit := false
	if event is InputEventKey and event.pressed and not event.echo:
		hit = InputMap.event_is_action(event, "p1_pause") or InputMap.event_is_action(event, "p2_pause")
	elif event is InputEventJoypadButton and event.pressed:
		hit = InputMap.event_is_action(event, "p1_pause") or InputMap.event_is_action(event, "p2_pause")
		# Compatibilidad con perfiles antiguos que aún no guardan la acción de pausa.
		hit = hit or event.button_index == JOY_BUTTON_START or event.button_index == JOY_BUTTON_B
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		hit = true
	if hit and cb.is_valid():
		get_viewport().set_input_as_handled()
		cb.call()
