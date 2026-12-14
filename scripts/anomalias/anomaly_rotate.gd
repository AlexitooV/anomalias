class_name AnomalyRotate
extends Anomaly
## Anomalía "girada": al activarse, el objeto (target) aparece rotado sobre su propio centro.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - "rotation_degrees_offset" es cuánto se gira el objeto, en grados, en cada eje (X, Y, Z).
##   El objeto gira sobre su propio origen: no cambia de sitio ni de escala.
## - "use_local_space":
##     true  = giro en los ejes propios del objeto (si el cuadro ya está girado, "Z" es su frente).
##     false = giro en ejes globales del mundo (Y siempre es "arriba").
## - Peligrosa o inofensiva según "is_dangerous":
##     inofensiva: un giro pequeño y creíble (silla ligeramente girada: Y = 15).
##     peligrosa:  algo imposible (cuadro del revés: Z = 180; muñeco mirando a la pared: Y = 180).
## - Al desactivarse el objeto vuelve EXACTAMENTE a su transform original (se guarda al activar).
##   Activar dos veces seguidas no acumula el giro.

## Giro del objeto en grados por eje (X, Y, Z).
@export var rotation_degrees_offset: Vector3 = Vector3(0, 90, 0)
## true = giro en los ejes propios del objeto; false = en ejes globales del mundo.
@export var use_local_space: bool = true

# Objeto girado y su transform original (relativo a su padre). Se guardan al activar.
var _rotated_target: Node3D = null
var _original_transform: Transform3D = Transform3D.IDENTITY
var _has_saved_transform: bool = false


func _on_activate() -> void:
	# Si ya está girado no se vuelve a guardar ni a girar (evita acumular el giro).
	if _has_saved_transform:
		return
	var object: Node3D = get_target()
	if object == null:
		return
	_rotated_target = object
	_original_transform = object.transform
	_has_saved_transform = true

	var turn: Basis = Basis.from_euler(Vector3(
		deg_to_rad(rotation_degrees_offset.x),
		deg_to_rad(rotation_degrees_offset.y),
		deg_to_rad(rotation_degrees_offset.z)))

	if use_local_space:
		object.transform.basis = _rotate_keeping_scale(object.transform.basis, turn, false)
	elif object.is_inside_tree():
		object.global_transform.basis = _rotate_keeping_scale(object.global_transform.basis, turn, true)
	else:
		# Fuera del árbol no hay transform global: se gira respecto a los ejes del padre.
		object.transform.basis = _rotate_keeping_scale(object.transform.basis, turn, true)


func _on_deactivate() -> void:
	if not _has_saved_transform:
		return
	if is_instance_valid(_rotated_target):
		_rotated_target.transform = _original_transform
	_rotated_target = null
	_has_saved_transform = false


# Gira la orientación de "source" sin deformarla y le vuelve a poner su escala.
# turn_first = true aplica el giro en los ejes de fuera (padre/mundo); false, en los propios.
static func _rotate_keeping_scale(source: Basis, turn: Basis, turn_first: bool) -> Basis:
	var axis_scale: Vector3 = source.get_scale()
	var orientation: Basis = Basis(source.get_rotation_quaternion())
	var rotated: Basis = turn * orientation if turn_first else orientation * turn
	# Reaplica la escala en los ejes propios (columnas) para no meter cizalla.
	rotated.x *= axis_scale.x
	rotated.y *= axis_scale.y
	rotated.z *= axis_scale.z
	return rotated
