extends CanvasLayer
## Menú de pausa: Continuar, sensibilidad del ratón y Salir al menú.
##
## Se registra como autoload "PauseMenu" (la escena scenes/ui/pause_menu.tscn), por eso no tiene
## class_name. Así está en todas las plantas sin que Alex tenga que añadirlo a cada una, y
## recuerda la sensibilidad elegida aunque el Player se vuelva a crear en cada planta.
##
## - La acción de input "pausa" (Escape) abre y cierra el menú. El Player ya no usa Escape.
## - Al abrir: pausa el árbol (get_tree().paused) y muestra el ratón. Al continuar: quita la
##   pausa y vuelve a capturar el ratón.
## - Solo se abre si hay partida en curso (GameManager.is_playing()), hay un Player en la escena
##   (grupo Player.GROUP) y no hay ningún fundido en marcha (SceneTransition.is_busy()). Por eso
##   no se abre en el menú principal, en la victoria ni durante un fundido.
## - El slider cambia Player.mouse_sensitivity. El valor elegido se guarda aquí y se aplica a
##   cada Player nuevo que entra en el árbol (al cambiar de planta o al reiniciar).

## Acción de input que abre y cierra la pausa (registrada en project.godot con Escape).
@export var pause_action: StringName = &"pausa"
## Sensibilidad mínima del slider (radianes por píxel, como Player.mouse_sensitivity).
@export var min_sensitivity: float = 0.0005
## Sensibilidad máxima del slider.
@export var max_sensitivity: float = 0.01
## Paso del slider.
@export var sensitivity_step: float = 0.0001
## Factor para mostrar la sensibilidad en pantalla con números cómodos (0.0025 -> 2.5).
@export var display_scale: float = 1000.0
## Escena a la que lleva el botón "Salir al menú".
@export_file("*.tscn") var menu_scene: String = "res://scenes/ui/main_menu.tscn"

## Capa por encima del HUD pero por debajo del fundido de SceneTransition (capa 100).
const LAYER: int = 50

## Sensibilidad elegida con el slider; negativa = aún no se ha tocado (se respeta la del Player).
var _chosen_sensitivity: float = -1.0

@onready var continue_button: Button = %ContinueButton
@onready var sensitivity_slider: HSlider = %SensitivitySlider
@onready var sensitivity_value: Label = %SensitivityValue
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	layer = LAYER
	# Tiene que seguir recibiendo input con el árbol pausado.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	sensitivity_slider.min_value = min_sensitivity
	sensitivity_slider.max_value = max_sensitivity
	sensitivity_slider.step = sensitivity_step

	continue_button.pressed.connect(close)
	quit_button.pressed.connect(_on_quit_pressed)
	sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	# Cada Player nuevo (planta nueva o reinicio) recibe la sensibilidad elegida.
	get_tree().node_added.connect(_on_node_added)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(pause_action):
		return
	if is_open():
		close()
		get_viewport().set_input_as_handled()
	elif can_open():
		open()
		get_viewport().set_input_as_handled()


## Indica si el menú de pausa está abierto.
func is_open() -> bool:
	return visible


## Indica si ahora mismo se puede abrir la pausa.
func can_open() -> bool:
	if not GameManager.is_playing() or SceneTransition.is_busy():
		return false
	# Si el árbol ya está pausado por otro sistema, no se toca.
	if get_tree().paused:
		return false
	return _get_player() != null


## Abre el menú: pausa el juego y muestra el ratón.
func open() -> void:
	var player: Player = _get_player()
	if player != null:
		# Sin emitir value_changed: solo refleja el valor actual del Player.
		sensitivity_slider.set_value_no_signal(player.mouse_sensitivity)
	_update_sensitivity_label()

	get_tree().paused = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	continue_button.grab_focus()


## Cierra el menú: quita la pausa y vuelve a capturar el ratón.
func close() -> void:
	if not is_open():
		return
	_hide_menu()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_quit_pressed() -> void:
	_hide_menu()
	get_tree().paused = false
	GameManager.reset_to_idle()
	# El menú principal deja el ratón visible en su _ready.
	SceneTransition.change_scene_with_fade(menu_scene)


func _on_sensitivity_changed(value: float) -> void:
	_chosen_sensitivity = value
	var player: Player = _get_player()
	if player != null:
		player.mouse_sensitivity = value
	_update_sensitivity_label()


func _on_node_added(node: Node) -> void:
	if node is Player and _chosen_sensitivity >= 0.0:
		var player: Player = node as Player
		player.mouse_sensitivity = _chosen_sensitivity


# Oculta el menú y quita el foco para que el teclado no siga actuando sobre los botones.
func _hide_menu() -> void:
	visible = false
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()


func _update_sensitivity_label() -> void:
	sensitivity_value.text = "%.1f" % (sensitivity_slider.value * display_scale)


# Devuelve el Player de la escena actual (grupo Player.GROUP) o null si no hay.
func _get_player() -> Player:
	for node: Node in get_tree().get_nodes_in_group(Player.GROUP):
		if node is Player and node.is_inside_tree():
			return node as Player
	return null
