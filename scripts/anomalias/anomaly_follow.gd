class_name AnomalyFollow
extends Anomaly
## Anomalía "te sigue con la mirada": al activarse, el objeto (target) gira despacio para
## mirar al jugador, y sigue girando mientras el jugador se mueve.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - "front_axis" es el eje LOCAL del objeto que hace de "cara" y que apuntará al jugador.
##   Por defecto -Z (el "adelante" de Godot). Un cuadro, una cara o un muñeco deben tener su
##   frente en ese eje: si el modelo mira hacia +Z, +X..., elige ese eje en el inspector.
## - "yaw_only" (recomendado): solo gira sobre el eje Y del mundo, así el objeto no se inclina
##   aunque el jugador esté más arriba o más abajo. Se conserva su inclinación original.
##   Si se desactiva, el objeto apunta su frente directamente al jugador (también en vertical)
##   y se mantiene "derecho" respecto al mundo: su giro original sobre el eje frontal se pierde.
## - "turn_speed_degrees": grados por segundo como máximo. Valores bajos = giro inquietante.
## - "turn_only_when_unseen": si se activa, solo gira cuando el objeto está fuera de la pantalla
##   (estilo estatua: te das la vuelta y, al volver a mirar, te está mirando). Se comprueba con el
##   encuadre de la cámara, sin tener en cuenta paredes que lo tapen.
## - Peligrosa o inofensiva según "is_dangerous":
##     peligrosa:  un cuadro, un muñeco o una cabeza de ciervo que se giran para mirarte.
##     inofensiva: poco creíble para este tipo; como mucho un ventilador o una cámara de
##                 vigilancia girando muy despacio (algo que la familia pudo dejar encendido).
##
## EL JUGADOR
## Se busca al activar: el primer nodo del grupo "player" que sea un Player; si no hay grupo, el
## primer Player dentro de la escena actual. Se guarda y se revalida en cada paso. Si no hay
## jugador, se avisa una sola vez y el objeto se queda quieto.
##
## Al desactivarse el objeto vuelve EXACTAMENTE a su transform original (se guarda al activar).
## Activar dos veces seguidas no vuelve a guardarlo.
##
## Compatible con mark_feedback.gd: mientras encoge el objeto, este script sigue girándolo
## leyendo la escala ACTUAL en cada paso (no pisa el encogido); al terminar, mark_feedback llama
## a deactivate(), que para el giro y restaura el transform original.

enum FrontAxis { NEG_Z, POS_Z, NEG_X, POS_X, NEG_Y, POS_Y }

## Grupo en el que se busca primero al jugador.
const PLAYER_GROUP: StringName = &"player"
# Por debajo de esta longitud una dirección se considera nula (evita divisiones por cero).
const EPSILON: float = 0.0001

## Velocidad máxima de giro, en grados por segundo.
@export_range(1.0, 360.0, 1.0) var turn_speed_degrees: float = 30.0
## true = solo gira sobre el eje Y del mundo (no se inclina).
@export var yaw_only: bool = true
## Eje local del objeto que debe apuntar al jugador (su "frente").
@export var front_axis: FrontAxis = FrontAxis.NEG_Z
## true = solo gira cuando el objeto no está en pantalla (estilo estatua).
@export var turn_only_when_unseen: bool = false

# Objeto que gira y su transform original (relativo a su padre). Se guardan al activar.
var _turning_target: Node3D = null
var _original_transform: Transform3D = Transform3D.IDENTITY
var _has_saved_transform: bool = false

# Jugador cacheado y si ya se avisó de que no existe (para avisar una sola vez).
var _player: Player = null
var _warned_no_player: bool = false
# Si la última búsqueda falló: no se repite cada frame (se vuelve a intentar al reactivar).
var _player_search_failed: bool = false


func _ready() -> void:
	super._ready()
	# El giro solo corre mientras la anomalía está activa.
	set_process(false)


func _on_activate() -> void:
	# Si ya está aplicada no se vuelve a guardar (se guardaría un transform ya girado).
	if _has_saved_transform:
		return
	var object: Node3D = get_target()
	if not is_instance_valid(object):
		return
	_turning_target = object
	_original_transform = object.transform
	_has_saved_transform = true
	_player_search_failed = false
	_find_player()
	set_process(true)


func _on_deactivate() -> void:
	set_process(false)
	if not _has_saved_transform:
		return
	if is_instance_valid(_turning_target):
		_turning_target.transform = _original_transform
	_turning_target = null
	_has_saved_transform = false


func _process(delta: float) -> void:
	if not is_instance_valid(_turning_target) or not _turning_target.is_inside_tree():
		# El objeto se ha liberado o ha salido del árbol: no hay nada que girar.
		set_process(false)
		return
	var player: Player = _find_player()
	if player == null:
		return
	if turn_only_when_unseen and _is_on_screen(player):
		return

	var to_player: Vector3 = player.global_position - _turning_target.global_position
	var max_step: float = deg_to_rad(turn_speed_degrees) * delta
	var current: Basis = _turning_target.global_basis
	# Escala actual (no la guardada): mark_feedback puede estar encogiendo el objeto.
	var axis_scale: Vector3 = current.get_scale()
	var orientation: Quaternion = current.get_rotation_quaternion()

	var new_orientation: Quaternion
	if yaw_only:
		new_orientation = _yaw_step(orientation, to_player, max_step)
	else:
		new_orientation = _look_step(orientation, to_player, max_step)
	if new_orientation.is_equal_approx(orientation):
		return

	# Reaplica la escala en los ejes propios (columnas) para no deformar el objeto.
	var rotated: Basis = Basis(new_orientation)
	rotated.x *= axis_scale.x
	rotated.y *= axis_scale.y
	rotated.z *= axis_scale.z
	_turning_target.global_basis = rotated


# Gira solo sobre el eje Y del mundo, como mucho max_step radianes, para que el frente
# (proyectado en el suelo) apunte al jugador (también proyectado). Conserva la inclinación.
func _yaw_step(orientation: Quaternion, to_player: Vector3, max_step: float) -> Quaternion:
	var front: Vector3 = orientation * _get_front_vector()
	front.y = 0.0
	var wanted: Vector3 = Vector3(to_player.x, 0.0, to_player.z)
	# Si el frente es vertical o el jugador está justo encima/debajo, no hay giro posible.
	if front.length() < EPSILON or wanted.length() < EPSILON:
		return orientation
	# Ángulo con signo alrededor de +Y que lleva el frente hasta el jugador (entre -PI y PI).
	var angle: float = front.signed_angle_to(wanted, Vector3.UP)
	var step: float = clampf(angle, -max_step, max_step)
	# Giro en ejes del mundo: se aplica por la izquierda.
	return (Quaternion(Vector3.UP, step) * orientation).normalized()


# Gira hacia la orientación que apunta el frente al jugador manteniéndose derecho (arriba = +Y),
# como mucho max_step radianes.
func _look_step(orientation: Quaternion, to_player: Vector3, max_step: float) -> Quaternion:
	if to_player.length() < EPSILON:
		return orientation
	var direction: Vector3 = to_player.normalized()
	# looking_at falla si la dirección es paralela a "arriba": en ese caso no se gira.
	if absf(direction.dot(Vector3.UP)) > 0.999:
		return orientation
	# looking_at deja -Z apuntando al jugador; "to_neg_z" lleva el frente elegido a -Z, así
	# el resultado deja el frente elegido apuntando al jugador.
	var looking: Quaternion = Basis.looking_at(direction, Vector3.UP).get_rotation_quaternion()
	var wanted: Quaternion = (looking * _front_to_neg_z()).normalized()
	var angle: float = orientation.angle_to(wanted)
	if angle < EPSILON:
		return wanted
	var weight: float = minf(1.0, max_step / angle)
	return orientation.slerp(wanted, weight).normalized()


# Vector local del eje elegido como frente.
func _get_front_vector() -> Vector3:
	match front_axis:
		FrontAxis.POS_Z:
			return Vector3.BACK
		FrontAxis.NEG_X:
			return Vector3.LEFT
		FrontAxis.POS_X:
			return Vector3.RIGHT
		FrontAxis.NEG_Y:
			return Vector3.DOWN
		FrontAxis.POS_Y:
			return Vector3.UP
	return Vector3.FORWARD


# Rotación fija que lleva el eje frontal elegido hasta -Z.
func _front_to_neg_z() -> Quaternion:
	var front: Vector3 = _get_front_vector()
	if front.is_equal_approx(Vector3.FORWARD):
		return Quaternion.IDENTITY
	if front.is_equal_approx(Vector3.BACK):
		# Vectores opuestos: el arco más corto no está definido, se gira media vuelta en Y.
		return Quaternion(Vector3.UP, PI)
	return Quaternion(front, Vector3.FORWARD)


# Indica si el objeto está dentro del encuadre de la cámara activa (no mira si algo lo tapa).
func _is_on_screen(player: Player) -> bool:
	var camera: Camera3D = player.get_viewport().get_camera_3d()
	if camera == null:
		return false
	return camera.is_position_in_frustum(_turning_target.global_position)


# Devuelve el jugador cacheado si sigue siendo válido; si no, lo busca (grupo "player" y,
# si no, la escena actual). Avisa una sola vez si no lo encuentra. Tras una búsqueda fallida
# no vuelve a buscar hasta la siguiente activación (recorrer la escena cada frame es caro).
func _find_player() -> Player:
	if is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	_player = null
	if _player_search_failed or not is_inside_tree():
		return null
	for node: Node in get_tree().get_nodes_in_group(PLAYER_GROUP):
		if node is Player:
			_player = node as Player
			return _player
	var root: Node = get_tree().current_scene
	if root == null:
		root = get_tree().root
	_player = _find_player_in(root)
	_player_search_failed = _player == null
	if _player == null and not _warned_no_player:
		_warned_no_player = true
		push_warning("AnomalyFollow '%s': no se ha encontrado al jugador (un nodo Player)." % name)
	return _player


# Busca recursivamente el primer Player en node y sus hijos.
static func _find_player_in(node: Node) -> Player:
	if node is Player:
		return node as Player
	for child: Node in node.get_children():
		var result: Player = _find_player_in(child)
		if result != null:
			return result
	return null
