extends Node
## Gestor de pantallas. Cada pantalla se construye por código.

const SCREENS := {
	"menu": preload("res://scripts/menu_screen.gd"),
	"select": preload("res://scripts/select_screen.gd"),
	"controls": preload("res://scripts/controls_screen.gd"),
	"mods": preload("res://scripts/mods_screen.gd"),
	"fight": preload("res://scripts/fight_screen.gd"),
}

var current = null
var current_name := ""


func _ready() -> void:
	Game.main = self
	get_tree().set_auto_accept_quit(false)
	show_screen("select")


func show_screen(screen: String) -> void:
	if current != null:
		current.queue_free()
		current = null
	current_name = screen
	current = SCREENS[screen].new()
	add_child(current)


func _notification(what: int) -> void:
	# Botón "atrás" de Android y cierre de ventana. Con quit_on_go_back=false el motor ya no
	# cierra la app por su cuenta: cada pantalla decide qué hace "atrás" (go_back).
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if current != null and current.has_method("go_back"):
			current.go_back()
		else:
			get_tree().paused = false
			show_screen("menu")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
