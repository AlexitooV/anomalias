extends Node
## Gestor de la partida. Se registra como autoload "GameManager" (por eso no tiene class_name).
##
## Lleva el estado de la partida: planta actual, anomalías activas de la planta, si la planta
## está superada y qué anomalías se han usado ya. Decide acierto, fallo, victoria y reinicio.
## No carga escenas ni hace fundidos: solo emite señales para que otros sistemas reaccionen.
##
## Flujo esperado:
## 1. start_game() al empezar (o restart() tras un fallo) -> emite floor_changed(3).
## 2. La escena de la planta, ya cargada, llama a register_floor_anomalies() o
##    register_floor_anomalies_from() con sus anomalías; aquí se eligen y activan las de la planta.
## 3. El sistema de marcado llama a on_anomaly_marked() con el nodo marcado.
## 4. La zona de salida llama a try_exit(): pasa de planta, falla o gana.
##
## Las anomalías son nodos Anomaly (scripts/anomalias/anomaly.gd) dentro del nodo "Anomalias"
## de la planta, cada uno con su target (el objeto de la casa al que afecta). Las listas usan Node y
## llamadas por duck typing (activate(), deactivate(), is_dangerous) para no depender del tipo.

## Motivo de un fallo.
enum FailReason {
	WRONG_MARK, ## Se marcó un objeto normal o una anomalía inofensiva.
	EXIT_WITHOUT_MARK, ## Se bajó sin haber marcado ninguna anomalía peligrosa.
}

## Estado general de la partida.
enum State {
	IDLE, ## Aún no ha empezado la partida (p. ej. en el menú o tras volver de la victoria).
	PLAYING, ## Jugando en una planta.
	WON, ## Partida ganada.
}

## Plantas en orden de juego: la primera es el cuarto (inicio) y la última el garaje (final).
const FLOORS: Array[int] = [3, 2, 1, 0, -1]

## Emitida al empezar una partida nueva (también tras un reinicio).
signal game_started
## Emitida al entrar en una planta (al empezar, al pasar de planta o al volver al cuarto).
## Quien cargue las escenas debe escucharla para cargar la planta indicada.
signal floor_changed(floor_number: int)
## Emitida cuando se han elegido y activado las anomalías de la planta.
signal floor_anomalies_activated(dangerous: Array[Node], harmless: Array[Node])
## Emitida al marcar una anomalía peligrosa activa.
signal anomaly_marked_correct(anomaly: Node)
## Emitida la primera vez que la planta actual queda superada.
signal floor_cleared(floor_number: int)
## Emitida al marcar algo que no es una anomalía peligrosa activa.
signal mark_failed(marked: Node)
## Emitida en cualquier fallo, justo antes de reiniciar la partida.
signal game_failed(reason: FailReason)
## Emitida al salir por la puerta del garaje con la planta superada.
signal game_won
## Emitida al reiniciar el estado de la partida (tras un fallo o al volver a empezar).
signal game_reset

## Probabilidad (0-1) de que en una planta se activen 2 anomalías peligrosas en lugar de 1.
@export_range(0.0, 1.0, 0.01) var two_anomalies_chance: float = 0.35
## Probabilidad (0-1) de que en una planta se active además 1 anomalía inofensiva.
@export_range(0.0, 1.0, 0.01) var harmless_chance: float = 0.4

## Estado actual de la partida.
var state: State = State.IDLE
## Planta en la que está el jugador (uno de los valores de FLOORS).
var current_floor: int = FLOORS[0]
## Si en la planta actual ya se ha marcado al menos una anomalía peligrosa.
var is_floor_cleared: bool = false
## Anomalías peligrosas activas en la planta actual (las ya marcadas se quitan de aquí).
var active_dangerous: Array[Node] = []
## Anomalías inofensivas activas en la planta actual.
var active_harmless: Array[Node] = []
## Claves de las anomalías ya activadas en esta partida, para no repetirlas.
var used_anomalies: Array[String] = []

## Anomalías peligrosas ya marcadas en esta planta: marcarlas otra vez se ignora.
var _marked_this_floor: Array[Node] = []


func _ready() -> void:
	_reset_state()


## Empieza una partida nueva desde el cuarto (planta 3).
## first_floor permite empezar en otra planta; solo para probar una planta suelta
## (lo usa FloorLevel al lanzar su escena directamente desde el editor).
func start_game(first_floor: int = FLOORS[0]) -> void:
	if not FLOORS.has(first_floor):
		push_error("GameManager: la planta %d no existe; se empieza en el cuarto." % first_floor)
		first_floor = FLOORS[0]
	_reset_state()
	state = State.PLAYING
	game_started.emit()
	enter_floor(first_floor)


## Reinicia la partida desde cero y vuelve al cuarto.
func restart() -> void:
	_reset_state()
	game_reset.emit()
	start_game()


## Entra en una planta: actualiza el estado y avisa con floor_changed.
## Las anomalías se eligen después, cuando la planta llame a register_floor_anomalies().
func enter_floor(floor_number: int) -> void:
	if not FLOORS.has(floor_number):
		push_error("GameManager: la planta %d no existe." % floor_number)
		return
	current_floor = floor_number
	is_floor_cleared = false
	active_dangerous.clear()
	active_harmless.clear()
	_marked_this_floor.clear()
	floor_changed.emit(floor_number)


## Recibe las anomalías candidatas de la planta actual, las desactiva todas y activa
## las elegidas según las reglas: 1 o 2 peligrosas y 0 o 1 inofensiva, sin repetir
## ninguna ya usada en la partida.
func register_floor_anomalies(dangerous: Array[Node], harmless: Array[Node]) -> void:
	active_dangerous.clear()
	active_harmless.clear()
	_marked_this_floor.clear()

	# Todas empiezan desactivadas; solo se activan las elegidas.
	for item: Variant in dangerous + harmless:
		if is_instance_valid(item):
			_call_if_exists(item as Node, &"deactivate")

	var free_dangerous: Array[Node] = _filter_unused(dangerous)
	var free_harmless: Array[Node] = _filter_unused(harmless)
	free_dangerous.shuffle()
	free_harmless.shuffle()

	var dangerous_count: int = 2 if randf() < two_anomalies_chance else 1
	dangerous_count = mini(dangerous_count, free_dangerous.size())
	if dangerous_count == 0:
		push_warning("GameManager: la planta %d no tiene anomalías peligrosas libres." % current_floor)

	var harmless_count: int = 1 if randf() < harmless_chance else 0
	harmless_count = mini(harmless_count, free_harmless.size())

	for i: int in dangerous_count:
		_activate(free_dangerous[i], active_dangerous)
	for i: int in harmless_count:
		_activate(free_harmless[i], active_harmless)

	floor_anomalies_activated.emit(active_dangerous.duplicate(), active_harmless.duplicate())


## Variante cómoda: recibe el nodo "Anomalias" de la planta, busca todos los nodos Anomaly
## que haya dentro (a cualquier profundidad: lo normal es Anomalias > Anomaly)
## y los separa en peligrosos e inofensivos según su is_dangerous.
func register_floor_anomalies_from(container: Node) -> void:
	var dangerous: Array[Node] = []
	var harmless: Array[Node] = []
	for anomaly: Anomaly in _collect_anomalies(container):
		if anomaly.is_dangerous:
			dangerous.append(anomaly)
		else:
			harmless.append(anomaly)
	if dangerous.is_empty() and harmless.is_empty():
		push_warning("GameManager: '%s' no contiene ningún nodo Anomaly." % container.name)
	register_floor_anomalies(dangerous, harmless)


## Lo llama el sistema de marcado con el nodo que ha marcado el jugador.
## Acierto si es (o está dentro de) una anomalía peligrosa activa; si no, fallo.
func on_anomaly_marked(anomaly: Node) -> void:
	if state != State.PLAYING or anomaly == null:
		return

	# Se busca entre todas las anomalías relevantes la que está más cerca del nodo marcado,
	# para que un objeto dentro de otro (taza sobre una mesa) se atribuya al correcto.
	var candidates: Array[Node] = []
	candidates.append_array(_marked_this_floor)
	candidates.append_array(active_dangerous)
	candidates.append_array(active_harmless)
	var hit: Node = _find_owner_anomaly(anomaly, candidates)

	# Volver a marcar una anomalía ya acertada no cuenta ni para bien ni para mal.
	if hit != null and _marked_this_floor.has(hit):
		return

	if hit == null or not active_dangerous.has(hit):
		mark_failed.emit(anomaly)
		fail(FailReason.WRONG_MARK)
		return

	active_dangerous.erase(hit)
	_marked_this_floor.append(hit)
	anomaly_marked_correct.emit(hit)
	if not is_floor_cleared:
		is_floor_cleared = true
		floor_cleared.emit(current_floor)


## Lo llama la zona de salida (escaleras o puerta del garaje) al entrar el jugador.
## Con la planta superada pasa a la siguiente (o gana en el garaje); si no, fallo.
func try_exit() -> void:
	if state != State.PLAYING:
		return
	if not is_floor_cleared:
		fail(FailReason.EXIT_WITHOUT_MARK)
		return
	if is_last_floor():
		win()
	else:
		enter_floor(FLOORS[_get_floor_index() + 1])


## Fallo: avisa y reinicia la partida desde el cuarto.
func fail(reason: FailReason = FailReason.WRONG_MARK) -> void:
	if state != State.PLAYING:
		return
	game_failed.emit(reason)
	restart()


## Victoria: termina la partida.
func win() -> void:
	if state != State.PLAYING:
		return
	state = State.WON
	game_won.emit()


## Deja la partida en reposo (State.IDLE) con todo el estado inicial, p. ej. al volver al menú
## desde la pantalla de victoria. No emite señales: no debe cargar ninguna planta.
func reset_to_idle() -> void:
	_reset_state()


## Indica si la planta actual es la última (el garaje).
func is_last_floor() -> bool:
	return _get_floor_index() == FLOORS.size() - 1


## Indica si la partida está en curso.
func is_playing() -> bool:
	return state == State.PLAYING


# Deja todo el estado como al principio, sin emitir señales.
func _reset_state() -> void:
	state = State.IDLE
	current_floor = FLOORS[0]
	is_floor_cleared = false
	active_dangerous.clear()
	active_harmless.clear()
	used_anomalies.clear()
	_marked_this_floor.clear()


func _get_floor_index() -> int:
	return FLOORS.find(current_floor)


# Activa una anomalía, la apunta como usada y la añade a la lista indicada.
func _activate(anomaly: Node, target: Array[Node]) -> void:
	used_anomalies.append(_get_anomaly_key(anomaly))
	target.append(anomaly)
	_call_if_exists(anomaly, &"activate")


# Devuelve las anomalías que aún no se han usado en la partida.
func _filter_unused(anomalies: Array[Node]) -> Array[Node]:
	var result: Array[Node] = []
	# Variable sin tipar: asignar un nodo ya liberado a una variable Node da error.
	for item: Variant in anomalies:
		if is_instance_valid(item) and not used_anomalies.has(_get_anomaly_key(item as Node)):
			result.append(item as Node)
	return result


# Clave estable de una anomalía. No se guarda el nodo porque se libera al cambiar de escena.
# Se usa la planta + la ruta del nodo en el árbol.
func _get_anomaly_key(anomaly: Node) -> String:
	if anomaly.is_inside_tree():
		return "%d:%s" % [current_floor, anomaly.get_path()]
	return "%d:%s" % [current_floor, anomaly.name]


# Busca en la lista la anomalía a la que pertenece el nodo marcado. El rayo da en el target
# de la anomalía (o en algo dentro, p. ej. su colisión), así que se pregunta a cada Anomaly
# con get_owner_distance(). Si varias lo "poseen" (objetos anidados), gana la de target más
# cercano al nodo marcado; a igualdad, la activa. Dos anomalías con el MISMO target comparten
# atribución: el marcado se atribuye a una de ellas (la activa si solo lo está una).
func _find_owner_anomaly(marked: Node, anomalies: Array[Node]) -> Node:
	var best: Node = null
	var best_distance: int = -1
	var best_active: bool = false
	for item: Variant in anomalies:
		if not is_instance_valid(item):
			continue
		var anomaly: Node = item as Node
		var distance: int = _get_owner_distance(anomaly, marked)
		if distance < 0:
			continue
		var active_value: Variant = anomaly.get(&"is_active")
		var active: bool = active_value is bool and active_value
		if best == null or distance < best_distance \
				or (distance == best_distance and active and not best_active):
			best = anomaly
			best_distance = distance
			best_active = active
	return best


# Distancia (en niveles del árbol) entre una anomalía y el nodo marcado; -1 si no le pertenece.
# Los nodos que no son Anomaly se tratan como el propio objeto (duck typing).
func _get_owner_distance(anomaly: Node, marked: Node) -> int:
	if anomaly is Anomaly:
		return (anomaly as Anomaly).get_owner_distance(marked)
	if anomaly == marked:
		return 0
	if anomaly.is_ancestor_of(marked):
		return marked.get_path().get_name_count() - anomaly.get_path().get_name_count()
	return -1


# Devuelve todos los nodos Anomaly que hay dentro de un nodo, a cualquier profundidad.
func _collect_anomalies(root: Node) -> Array[Anomaly]:
	var result: Array[Anomaly] = []
	for child: Node in root.get_children():
		if child is Anomaly:
			result.append(child as Anomaly)
		result.append_array(_collect_anomalies(child))
	return result


func _call_if_exists(node: Node, method: StringName) -> void:
	if is_instance_valid(node) and node.has_method(method):
		node.call(method)
