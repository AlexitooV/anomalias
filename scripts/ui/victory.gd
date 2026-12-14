class_name VictoryScreen
extends Control
## Pantalla de victoria: se muestra al salir por la puerta del garaje con la planta superada.
##
## La carga SceneTransition al recibir GameManager.game_won (ver victory_scene allí).
## El botón "Volver al menú" deja la partida en reposo (GameManager.reset_to_idle()) y vuelve
## al menú principal con fundido; desde allí Jugar empieza una partida nueva desde cero.

## Título grande de la pantalla.
@export var title_text: String = "HAS ESCAPADO"
## Texto bajo el título.
@export_multiline var message_text: String = "Has salido de la casa por la puerta del garaje."
## Escena a la que lleva el botón "Volver al menú".
@export_file("*.tscn") var menu_scene: String = "res://scenes/ui/main_menu.tscn"

@onready var title_label: Label = %TitleLabel
@onready var message_label: Label = %MessageLabel
@onready var back_button: Button = %BackButton


func _ready() -> void:
	# Al llegar desde la partida el ratón estaba capturado por el Player.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false

	title_label.text = title_text
	message_label.text = message_text
	back_button.pressed.connect(_on_menu_pressed)

	# Foco inicial para poder usarlo también con teclado o mando.
	back_button.grab_focus()


func _on_menu_pressed() -> void:
	# Evita pulsar dos veces mientras dura el fundido.
	back_button.disabled = true
	GameManager.reset_to_idle()
	SceneTransition.change_scene_with_fade(menu_scene)
