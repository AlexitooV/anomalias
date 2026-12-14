class_name AnomalyMove
extends Anomaly
## Anomalía "movida": al activarse, el objeto (target) aparece desplazado de su sitio.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - "offset" es cuánto se desplaza el objeto, en metros.
## - "use_local_space":
##     false = offset en ejes globales del mundo (X/Y/Z de la escena; Y siempre es "arriba").
##     true  = offset en los ejes propios del objeto (si la taza está girada, "X" es su lado).
##             Solo se usa su orientación, no su escala: 0.5 son 0.5 m aunque esté escalado.
## - Peligrosa o inofensiva según "is_dangerous":
##     inofensiva: un desplazamiento pequeño y creíble (taza movida, silla separada de la mesa).
##     peligrosa:  algo imposible (una silla pegada al techo, un cuadro fuera de la pared).
## - Al desactivarse el objeto vuelve EXACTAMENTE a su posición original (se guarda al activar).
##   Activar dos veces seguidas no acumula el desplazamiento.

## Desplazamiento del objeto en metros.
@export var offset: Vector3 = Vector3(0.5, 0, 0)
## true = offset en los ejes propios del objeto; false = en ejes globales del mundo.
@export var use_local_space: bool = false

# Objeto desplazado y su posición original (relativa a su padre). Se guardan al activar.
var _moved_target: Node3D = null
var _original_position: Vector3 = Vector3.ZERO
var _has_saved_position: bool = false


func _on_activate() -> void:
	# Si ya está desplazado no se vuelve a guardar ni a mover (evita acumular el offset).
	if _has_saved_position:
		return
	var object: Node3D = get_target()
	if object == null:
		return
	_moved_target = object
	_original_position = object.position
	_has_saved_position = true

	if use_local_space:
		# Ejes propios del objeto, sin su escala, expresados en el espacio de su padre.
		var axes: Basis = object.transform.basis.orthonormalized()
		object.position += axes * offset
	elif object.is_inside_tree():
		object.global_position += offset
	else:
		# Fuera del árbol no hay posición global: se aplica respecto al padre.
		object.position += offset


func _on_deactivate() -> void:
	if not _has_saved_position:
		return
	if is_instance_valid(_moved_target):
		_moved_target.position = _original_position
	_moved_target = null
	_has_saved_position = false
