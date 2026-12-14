extends CanvasLayer
## Transición entre plantas. Se registra como autoload "SceneTransition" (por eso no tiene
## class_name), DESPUÉS de GameManager.
##
## Escucha GameManager.floor_changed y: funde a negro, carga la escena de esa planta, coloca al
## jugador en el Marker3D "Inicio" y funde de vuelta. Durante la transición el árbol se pausa
## (el jugador no se mueve ni marca) y el rectángulo negro bloquea el ratón.
##
## Qué escena se carga para cada planta (en este orden):
## 1. floor_scenes[planta], si está puesta y el archivo existe.
## 2. floor_scene_pattern con el número de planta (p. ej. "res://scenes/casa/planta_-1.tscn"),
##    si el archivo existe.
## 3. fallback_scene (la planta de prueba) mientras no exista la casa de verdad.
##
## Evitar recargas dobles:
## - Al lanzar una planta suelta (F6), FloorLevel._ready llama a GameManager.start_game(), que
##   emite floor_changed con la planta que YA está cargada: se ignora si la escena actual es un
##   FloorLevel con ese floor_number.
## - Tras un fallo, GameManager emite game_failed y, en la misma pila, game_reset y
##   floor_changed(3). game_reset marca que hay que recargar aunque ya estemos en la planta 3
##   (la planta debe volver a su estado original).
## - Las peticiones se atienden en diferido y agrupadas: varias señales en el mismo frame (o
##   durante una transición) producen una sola transición hacia la última planta pedida.
##
## Victoria: al recibir GameManager.game_won funde a negro y carga victory_scene.
## change_scene_with_fade() sirve también para ir a cualquier otra escena con fundido
## (p. ej. volver al menú desde la pantalla de victoria).

## Duración de cada fundido (a negro y de vuelta), en segundos.
@export_range(0.0, 5.0, 0.05) var fade_duration: float = 0.4
## Escena de cada planta (clave = número de planta). Tiene prioridad sobre floor_scene_pattern.
@export var floor_scenes: Dictionary[int, String] = {}
## Patrón de ruta de las plantas; "%s" se sustituye por el número (3, 2, 1, 0, -1).
## Debe contener exactamente un "%s". Vacío = no se usa.
@export var floor_scene_pattern: String = "res://scenes/casa/planta_%s.tscn"
## Escena que se usa si la de la planta no existe (mientras Alex no haya hecho la casa).
@export_file("*.tscn") var fallback_scene: String = "res://scenes/prototipo/planta_prueba.tscn"
## Nombre del Marker3D donde aparece el jugador en cada planta.
@export var start_marker_name: String = "Inicio"
## Escena que se muestra al ganar (salir por la puerta del garaje).
@export_file("*.tscn") var victory_scene: String = "res://scenes/ui/victory.tscn"

## Capa por encima de cualquier HUD o menú.
const LAYER: int = 100
## Frames máximos que se espera a que aparezca la escena nueva antes de rendirse.
const MAX_LOAD_FRAMES: int = 60

var _rect: ColorRect
var _tween: Tween
## Hay una transición en marcha (o programada): las nuevas peticiones solo actualizan el destino.
var _is_busy: bool = false
## Hay una petición de planta sin atender.
var _has_request: bool = false
## Última planta pedida.
var _requested_floor: int = 0
## Recargar aunque la escena actual ya sea la planta pedida (tras un reinicio).
var _force_reload: bool = false


func _ready() -> void:
	layer = LAYER
	# Debe seguir funcionando mientras el árbol está pausado durante la transición.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_rect = ColorRect.new()
	_rect.name = "Fade"
	_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Mientras es visible se come los clics; oculto no estorba.
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_rect.visible = false
	add_child(_rect)

	GameManager.floor_changed.connect(_on_floor_changed)
	GameManager.game_reset.connect(_on_game_reset)
	GameManager.game_won.connect(_on_game_won)


## Funde a negro, cambia a la escena indicada y funde de vuelta. Para escenas que no son
## plantas (victoria, menú). Si ya hay una transición en marcha, se ignora con un aviso.
func change_scene_with_fade(path: String) -> void:
	if _is_busy:
		push_warning("SceneTransition: transición en marcha; se ignora el cambio a '%s'." % path)
		return
	_is_busy = true
	var tree: SceneTree = get_tree()
	tree.paused = true
	await _fade_to(1.0)

	var old_scene: Node = tree.current_scene
	var old_id: int = old_scene.get_instance_id() if old_scene != null else 0
	var error: Error = tree.change_scene_to_file(path)
	if error == OK:
		await _wait_for_new_scene(old_id)
	else:
		push_error("SceneTransition: no se pudo cargar '%s', error %d." % [path, error])

	# La escena nueva (menú, victoria) empieza siempre sin pausa.
	await _fade_to(0.0)
	tree.paused = false

	# Si mientras tanto se pidió una planta (p. ej. Jugar justo al aparecer el menú), se atiende.
	if _has_request:
		_process_requests()
	else:
		_is_busy = false


## Indica si hay un fundido o cambio de escena en marcha (lo usa el menú de pausa).
func is_busy() -> bool:
	return _is_busy


## Devuelve la ruta de la escena que se cargará para la planta indicada.
func get_floor_scene_path(floor_number: int) -> String:
	var path: String = floor_scenes.get(floor_number, "")
	if not path.is_empty() and ResourceLoader.exists(path):
		return path
	if not floor_scene_pattern.is_empty():
		path = floor_scene_pattern % str(floor_number)
		if ResourceLoader.exists(path):
			return path
	return fallback_scene


func _on_game_won() -> void:
	# Diferido: la señal llega dentro de try_exit() y no conviene cambiar de escena ahí.
	change_scene_with_fade.call_deferred(victory_scene)


func _on_game_reset() -> void:
	_force_reload = true


func _on_floor_changed(floor_number: int) -> void:
	_requested_floor = floor_number
	_has_request = true
	if _is_busy:
		return
	_is_busy = true
	# Diferido: la señal puede llegar en mitad del _ready de una escena o de un callback de
	# física; además así current_scene ya está asignada al comprobar si es la misma planta.
	_process_requests.call_deferred()


# Atiende las peticiones pendientes; solo hay una instancia en marcha gracias a _is_busy.
func _process_requests() -> void:
	var tree: SceneTree = get_tree()
	var was_paused: bool = tree.paused
	var is_dark: bool = false

	# El bucle solo termina con la pantalla visible y sin peticiones pendientes: las que lleguen
	# durante cualquier await (también el fundido de vuelta) se atienden en la siguiente vuelta.
	# Entre la última comprobación de _has_request y _is_busy = false no hay ningún await.
	while _has_request:
		var floor_number: int = _requested_floor
		var force: bool = _force_reload
		_has_request = false
		_force_reload = false

		if force or not _is_current_floor(floor_number):
			if not is_dark:
				tree.paused = true
				await _fade_to(1.0)
				is_dark = true
			# Si mientras tanto llegó otra petición, se carga directamente la más reciente.
			if _has_request:
				continue
			await _load_floor(floor_number)

		# Solo se vuelve a mostrar el juego cuando no queda nada pendiente.
		if is_dark and not _has_request:
			await _fade_to(0.0)
			is_dark = false
			tree.paused = was_paused

	_is_busy = false


# Indica si la escena actual ya es la planta pedida (caso F6: no hay que recargarla).
func _is_current_floor(floor_number: int) -> bool:
	var scene: Node = get_tree().current_scene
	return scene is FloorLevel and (scene as FloorLevel).floor_number == floor_number


# Cambia a la escena de la planta, espera a que esté en el árbol y coloca al jugador.
# Si la escena no se puede cargar, prueba la del cuarto (planta 3) y luego fallback_scene.
# Si todo falla se queda la escena anterior; quien llama hace el fundido de vuelta y quita
# la pausa igualmente, así que el juego no se queda bloqueado.
func _load_floor(floor_number: int) -> void:
	var tree: SceneTree = get_tree()
	var old_scene: Node = tree.current_scene
	var old_id: int = old_scene.get_instance_id() if old_scene != null else 0

	var candidates: Array[String] = [get_floor_scene_path(floor_number)]
	var first_floor: int = GameManager.FLOORS[0]
	if floor_number != first_floor:
		candidates.append(get_floor_scene_path(first_floor))
	candidates.append(fallback_scene)

	var path: String = ""
	var tried: Array[String] = []
	for candidate: String in candidates:
		# Varias opciones pueden acabar en la misma ruta (p. ej. todas en fallback_scene).
		if candidate.is_empty() or tried.has(candidate):
			continue
		tried.append(candidate)
		var error: Error = tree.change_scene_to_file(candidate)
		if error == OK:
			path = candidate
			break
		push_error("SceneTransition: no se pudo cargar '%s' (planta %d), error %d." \
				% [candidate, floor_number, error])
	if path.is_empty():
		push_error("SceneTransition: ninguna escena se pudo cargar para la planta %d." % floor_number)
		return

	var scene: Node = await _wait_for_new_scene(old_id)
	if scene != null:
		_place_player(scene)


# El cambio de escena se completa en un frame posterior: espera a que current_scene sea otra
# distinta de la anterior (old_id) y la devuelve; null si no aparece a tiempo.
func _wait_for_new_scene(old_id: int) -> Node:
	var tree: SceneTree = get_tree()
	for _i: int in MAX_LOAD_FRAMES:
		await tree.process_frame
		var scene: Node = tree.current_scene
		if scene != null and scene.get_instance_id() != old_id:
			return scene
	push_warning("SceneTransition: la escena nueva no terminó de cargar.")
	return null


# Pone al jugador de la escena en su Marker3D de inicio.
# El ratón lo vuelve a capturar el propio Player en su _ready.
func _place_player(scene: Node) -> void:
	var player: Player = _find_player(scene)
	var start: Marker3D = scene.find_child(start_marker_name, true, false) as Marker3D
	if player == null or start == null:
		push_warning("SceneTransition: la escena '%s' no tiene Player o Marker3D '%s'." \
				% [scene.name, start_marker_name])
		return
	# Solo posición y orientación: no se copia una posible escala del marcador.
	player.global_transform = Transform3D(start.global_basis.orthonormalized(), start.global_position)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


# Busca el primer nodo Player dentro de la escena.
func _find_player(node: Node) -> Player:
	if node is Player:
		return node as Player
	for child: Node in node.get_children():
		var found: Player = _find_player(child)
		if found != null:
			return found
	return null


# Funde el rectángulo negro hasta la opacidad indicada (1 = negro, 0 = transparente).
func _fade_to(alpha: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_rect.visible = true
	_tween = create_tween()
	_tween.tween_property(_rect, "color:a", alpha, fade_duration)
	await _tween.finished
	if alpha <= 0.0:
		_rect.visible = false
