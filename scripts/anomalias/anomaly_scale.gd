class_name AnomalyScale
extends Anomaly
## Anomalía "escalada": al activarse, el objeto (target) aparece más grande o más pequeño.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - "scale_factor" multiplica la escala que ya tiene el objeto, eje a eje (X, Y, Z):
##   1.5 = un 50 % más grande; 0.8 = un 20 % más pequeño; 1 = sin cambio en ese eje.
##   Ningún factor puede ser 0: una escala nula rompe el Transform3D y la física (se avisa
##   y no se aplica).
## - Por defecto el objeto se escala sobre su propio origen (el punto de pivote del nodo).
##   Si el origen está en el centro, el objeto crece también hacia abajo y se hunde en el
##   suelo (o encoge y queda flotando).
## - "keep_on_floor" (opcional, desactivado por defecto): mantiene la base del objeto a la
##   misma altura compensando su posición en Y (eje Y del padre). La base se calcula con la
##   caja (AABB) de las partes visibles del objeto. Si el objeto ya tiene el origen en la base
##   no hace falta: no cambia nada. Si no se puede calcular la caja (objeto sin malla) se
##   escala sobre el origen como si estuviera desactivado.
## - Peligrosa o inofensiva según "is_dangerous":
##     peligrosa:  algo imposible (mesa gigante: scale_factor = 2.5, keep_on_floor = true).
##     inofensiva: un cambio pequeño y creíble (jarrón algo más pequeño: scale_factor = 0.85).
## - Al desactivarse el objeto vuelve EXACTAMENTE a su escala (y posición) original, que se
##   guarda al activar. Activar dos veces seguidas no acumula el escalado.

## Multiplicador de la escala del objeto por eje (>1 = más grande; <1 = más pequeño; nunca 0).
@export var scale_factor: Vector3 = Vector3(1.5, 1.5, 1.5)
## true = mantiene la base del objeto en su sitio (compensa la posición en Y). Opcional.
@export var keep_on_floor: bool = false

# Objeto escalado y su escala/posición original (relativas a su padre). Se guardan al activar.
var _scaled_target: Node3D = null
var _original_scale: Vector3 = Vector3.ONE
var _original_position: Vector3 = Vector3.ZERO
var _has_saved_state: bool = false


func _on_activate() -> void:
	# Si ya está escalado no se vuelve a guardar ni a escalar (evita acumular el factor).
	if _has_saved_state:
		return
	if is_zero_approx(scale_factor.x) or is_zero_approx(scale_factor.y) or is_zero_approx(scale_factor.z):
		push_warning("AnomalyScale '%s': scale_factor tiene un 0 (%s); no se aplica." % [name, scale_factor])
		return
	var object: Node3D = get_target()
	if object == null:
		return
	_scaled_target = object
	_original_scale = object.scale
	_original_position = object.position
	_has_saved_state = true

	# Punto más bajo del objeto en su espacio local, en el espacio del padre antes de escalar.
	var bottom: Vector3 = Vector3.ZERO
	var compensate: bool = false
	if keep_on_floor:
		var bounds: AABB = _local_visual_aabb(object, Transform3D.IDENTITY)
		if bounds.has_volume() or bounds.has_surface():
			bottom = bounds.get_center()
			bottom.y = bounds.position.y
			compensate = true
	var bottom_before: Vector3 = object.transform.basis * bottom

	object.scale = _original_scale * scale_factor

	if compensate:
		# Sube o baja el objeto lo que se haya movido su base al escalar.
		var bottom_after: Vector3 = object.transform.basis * bottom
		object.position.y += bottom_before.y - bottom_after.y


func _on_deactivate() -> void:
	if not _has_saved_state:
		return
	if is_instance_valid(_scaled_target):
		_scaled_target.scale = _original_scale
		_scaled_target.position = _original_position
	_scaled_target = null
	_has_saved_state = false


# Caja que envuelve todas las partes visibles de "node" y sus hijos, expresada en el espacio
# local del objeto ("to_object" lleva de "node" a ese espacio). Vacía si no hay nada visible.
# No necesita que el objeto esté en el árbol.
static func _local_visual_aabb(node: Node3D, to_object: Transform3D) -> AABB:
	var result: AABB = AABB()
	var has_result: bool = false
	if node is VisualInstance3D:
		var own: AABB = (node as VisualInstance3D).get_aabb()
		if own.has_volume() or own.has_surface():
			result = to_object * own
			has_result = true
	for child: Node in node.get_children():
		var child_3d: Node3D = child as Node3D
		if child_3d == null:
			continue
		var child_aabb: AABB = _local_visual_aabb(child_3d, to_object * child_3d.transform)
		if not (child_aabb.has_volume() or child_aabb.has_surface()):
			continue
		result = result.merge(child_aabb) if has_result else child_aabb
		has_result = true
	return result
