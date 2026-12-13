class_name MainMenu
extends Control
## Menú principal: botones Jugar y Salir. Es la escena principal del proyecto
## (run/main_scene en project.godot).
##
## Jugar llama a GameManager.start_game(): la partida empieza de cero en el cuarto (planta 3)
## y GameManager emite floor_changed(3). SceneTransition escucha esa señal, funde a negro y
## carga la escena de la planta; al aparecer, el Player captura el ratón en su _ready.
## Por eso este menú no carga escenas por su cuenta: así hay un único camino de carga.

## Ocultar el botón Salir en la versión web (allí el navegador no deja cerrar el juego).
@export var hide_quit_on_web: bool = true

@onready var play_button: Button = %PlayButton
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	# En el menú el ratón tiene que verse (al volver de una partida estaría capturado).
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Por si se llega aquí desde un menú de pausa con el árbol pausado.
	get_tree().paused = false

	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	if hide_quit_on_web and OS.has_feature("web"):
		quit_button.visible = false

	# Foco inicial para poder jugar también con teclado o mando.
	play_button.grab_focus()


func _on_play_pressed() -> void:
	# Evita pulsar dos veces mientras dura el fundido.
	play_button.disabled = true
	quit_button.disabled = true
	GameManager.start_game()


func _on_quit_pressed() -> void:
	get_tree().quit()
