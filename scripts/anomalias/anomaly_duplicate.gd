class_name AnomalyDuplicate
extends Anomaly
## Anomalía "duplicado": al activarse aparece una copia (o varias) del objeto (target) a su lado.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - Peligrosa o inofensiva según "is_dangerous":
##     peligrosa:  algo imposible (una segunda silla idéntica junto a la primera, dos relojes
##                 iguales en la pared, el mismo cuadro repetido).
##     inofensiva: algo que la familia pudo poner (una segunda taza en la mesa, otro cojín
##                 en el sofá, un par de zapatillas más en la entrada).
## - "offset": dónde aparece la primera copia respecto al objeto. Con "copy_count" > 1, la
##   copia número i (empezando en 0) se coloca a offset * (i + 1): quedan en fila.
## - "use_local_space": false = offset en ejes globales del mundo; true = en los ejes del padre
##   del objeto (lo mismo que tocar "position" en el inspector; incluye la escala del padre).
##
## CÓMO SE CREA LA COPIA
## - Node3D.duplicate() del target, añadida como hermana suya (mismo padre) y con su misma
##   rotación y escala. Conserva grupos (p. ej. "marcable") y colisiones: un CSG raíz
##   duplicado mantiene use_collision y un StaticBody3D duplicado lleva su CollisionShape3D,
##   así que la copia se puede marcar igual que el original.
## - Antes de añadirla al árbol se eliminan de la copia todos los nodos Anomaly que hubiera
##   dentro (p. ej. este mismo nodo si cuelga del target): así no se registran ni se activan
##   por duplicado en el GameManager.
## - Marcar una copia cuenta como marcar esta anomalía: se sobrescribe
##   _get_extra_owner_distance() (ver anomaly.gd). Marcar el ORIGINAL también cuenta (es el
##   target), igual que en el resto de tipos.
## - La copia se coloca antes de insertarla y se inserta en DIFERIDO (call_deferred): activate()
##   se llama desde FloorLevel._ready() y un add_child() directo podría fallar ("Parent node is
##   busy setting up children"). Aparece en el árbol al final del frame de activación.
## - Al desactivarse se borran todas las copias (también las aún no insertadas: esas no se
##   llegan a insertar). Activar dos veces seguidas no crea más.
##
## AL ACERTAR (mark_feedback.gd)
## Se desvanecen las COPIAS (get_feedback_nodes() las devuelve a ellas), no el original: la
## habitación vuelve a quedar como debe, con un solo objeto. Después mark_feedback llama a
## deactivate(), que las libera.

## Desplazamiento de la primera copia respecto al objeto, en metros.
@export var offset: Vector3 = Vector3(1.0, 0, 0)
## true = offset en los ejes del padre del objeto; false = en ejes globales del mundo.
@export var use_local_space: bool = false
## Número de copias que aparecen (la copia i se coloca a offset * (i + 1)).
@export_range(1, 4) var copy_count: int = 1

# Copias creadas al activar; se liberan al desactivar.
var _copies: Array[Node3D] = []


func _on_activate() -> void:
	# Si ya hay copias no se crean más (evita acumularlas).
	if not _copies.is_empty():
		return
	var object: Node3D = get_target()
	if object == null:
		return
	var parent: Node = object.get_parent()
	if parent == null:
		push_warning("AnomalyDuplicate '%s': el target '%s' no tiene padre; no se puede duplicar." % [name, object.name])
		return

	for i: int in copy_count:
		var copy: Node3D = object.duplicate() as Node3D
		if copy == null:
			push_warning("AnomalyDuplicate '%s': no se ha podido duplicar '%s'." % [name, object.name])
			return
		_remove_anomalies(copy)
		copy.name = "%s_Copia%d" % [object.name, i + 1]
		# Se coloca ANTES de insertarla (con "position", sin global_position): así aparece ya
		# en su sitio y no hace falta que esté en el árbol.
		_place_copy(object, parent, copy, offset * float(i + 1))
		# Se guarda ya: deactivate() y la atribución de marcas la conocen aunque no esté insertada.
		_copies.append(copy)
		# Inserción diferida: activate() suele llamarse desde FloorLevel._ready() y add_child()
		# directo podría fallar con "Parent node is busy setting up children".
		_insert_copy.call_deferred(parent, copy)


func _on_deactivate() -> void:
	# Variant: una copia puede haberse liberado ya (p. ej. al descargar la planta).
	for item: Variant in _copies:
		if not is_instance_valid(item):
			continue
		var copy: Node = item as Node
		if copy.get_parent() == null:
			# Aún no se ha insertado (inserción diferida pendiente): nadie más la referencia.
			# _insert_copy verá que ya no es válida y no hará nada.
			copy.free()
		else:
			copy.queue_free()
	_copies.clear()


func _notification(what: int) -> void:
	# Si este nodo se libera (p. ej. se descarga la planta) con copias aún sin insertar, nadie
	# más las liberaría: se liberan aquí para no dejar nodos huérfanos en memoria.
	if what == NOTIFICATION_PREDELETE:
		for item: Variant in _copies:
			if is_instance_valid(item) and (item as Node).get_parent() == null:
				(item as Node).free()
		_copies.clear()


## Al acertar se desvanecen las copias; si no hay ninguna, el comportamiento normal (el target).
func get_feedback_nodes() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for item: Variant in _copies:
		if is_instance_valid(item):
			result.append(item as Node3D)
	if result.is_empty():
		return super.get_feedback_nodes()
	return result


# Las copias (y todo lo que tienen dentro) pertenecen a esta anomalía.
func _get_extra_owner_distance(node: Node) -> int:
	for item: Variant in _copies:
		if not is_instance_valid(item):
			continue
		var distance: int = _distance_from(item as Node, node)
		if distance >= 0:
			return distance
	return -1


# Inserta (en diferido) una copia como hija de parent. Parámetros Variant: si la copia se
# liberó entre medias, no se puede pasar a un parámetro tipado.
func _insert_copy(parent: Variant, copy: Variant) -> void:
	if not is_instance_valid(copy) or not is_instance_valid(parent):
		return
	var copy_node: Node3D = copy as Node3D
	# Si se desactivó (y quizá reactivó) entre medias, esta copia ya no es de las actuales.
	if not is_active or not _copies.has(copy_node) or copy_node.get_parent() != null:
		return
	(parent as Node).add_child(copy_node, true)


# Coloca la copia (aún fuera del árbol) con la transformación del objeto, desplazada
# "displacement". Solo usa "position"/"transform", relativos al padre, nunca global_position.
func _place_copy(object: Node3D, parent: Node, copy: Node3D, displacement: Vector3) -> void:
	copy.transform = object.transform
	if use_local_space:
		copy.position += displacement
		return
	var parent_3d: Node3D = parent as Node3D
	if parent_3d != null and parent_3d.is_inside_tree():
		# Offset global pasado al espacio del padre: posición global deseada -> local.
		var global_target: Vector3 = object.global_position + displacement
		copy.position = parent_3d.global_transform.affine_inverse() * global_target
	else:
		# Padre que no es Node3D (sus ejes son los globales) o fuera del árbol: respecto al padre.
		copy.position += displacement


# Elimina de la copia (aún fuera del árbol) todos los nodos Anomaly que tenga dentro.
func _remove_anomalies(copy: Node) -> void:
	var found: Array[Node] = []
	_collect_anomalies(copy, found)
	for anomaly: Node in found:
		# free() también la quita de su padre. Es seguro: la copia aún no está en el árbol.
		anomaly.free()


func _collect_anomalies(node: Node, found: Array[Node]) -> void:
	for child: Node in node.get_children():
		if child is Anomaly:
			# Sus hijos se van con ella: no hace falta seguir bajando.
			found.append(child)
		else:
			_collect_anomalies(child, found)
