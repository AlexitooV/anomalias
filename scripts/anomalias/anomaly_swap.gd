class_name AnomalySwap
extends Anomaly
## Anomalía "sustitución": al activarse, el objeto (target) se cambia por otro modelo que
## elige Alex ("replacement_scene").
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - En "replacement_scene" se arrastra la escena (.tscn o modelo importado) que lo sustituye.
##   Si se deja vacía, la anomalía avisa y no hace nada.
## - Peligrosa o inofensiva según "is_dangerous":
##     peligrosa:  algo imposible (el cuadro del pasillo muestra ahora una imagen imposible:
##                 la propia casa vista desde fuera con el jugador asomado a la ventana).
##     inofensiva: algo que la familia pudo cambiar (el jarrón de la entrada es otro jarrón).
##
## CÓMO SE COLOCA LA SUSTITUTA
## - Se añade como HERMANA del target (mismo padre), no dentro de él.
## - "inherit_transform" = true: se pone en la posición y rotación del target. Encima se aplica
##   la transformación propia de la raíz de la escena sustituta (la que tenga en su .tscn).
##   "extra_offset" y "extra_rotation_degrees" se aplican en los ejes del objeto (girados con
##   él, sin su escala).
## - "inherit_transform" = false: se queda con la transformación de su .tscn, relativa al padre
##   del target; "extra_offset"/"extra_rotation_degrees" van en los ejes de ese padre.
## - "inherit_scale" (solo con inherit_transform): false = la sustituta conserva su propia escala
##   del .tscn; true = además se multiplica por la escala del target.
## - Antes de añadirla al árbol se eliminan los nodos Anomaly que pudiera traer dentro, para que
##   el GameManager no los registre.
## - Se inserta en DIFERIDO (call_deferred), igual que AnomalyDuplicate: activate() se llama desde
##   FloorLevel._ready() y un add_child() directo podría fallar ("Parent node is busy setting up
##   children"). Aparece al final del frame de activación.
##
## QUÉ PASA CON EL ORIGINAL
## - "hide_original" = true (por defecto): se oculta solo lo VISUAL, con una versión mínima del
##   enfoque de AnomalyHide: MeshInstance3D, Sprite3D, luces, decals... (VisualInstance3D) con
##   visible = false; los CSG raíz con transparency = 1.0 y sin sombra (las piezas CSG hijas ya
##   van dentro de la malla de su raíz y no se tocan).
## - "disable_original_collision" = true (por defecto): además se desactivan las colisiones del
##   original (CollisionShape3D/CollisionPolygon3D con set_deferred y use_collision = false en
##   los CSG raíz). Así el jugador no choca ni marca un objeto invisible: lo que se ve y se marca
##   es la sustituta. Por eso LA ESCENA SUSTITUTA DEBE TRAER SU PROPIA COLISIÓN (un StaticBody3D
##   con su CollisionShape3D, o un CSG raíz con use_collision); si no la trae, se avisa y la
##   anomalía no se podrá marcar.
## - Con disable_original_collision = false la colisión del original sigue ahí (se puede marcar
##   el "hueco"). Recomendación para Alex: si la sustituta trae su colisión, deja esta opción en
##   true para que no haya dos colisiones superpuestas.
## - Todo lo tocado se guarda al activar y se restaura EXACTAMENTE al desactivar.
##
## MARCADO
## - Marcar la sustituta (o algo dentro de ella) cuenta como marcar esta anomalía: se sobrescribe
##   _get_extra_owner_distance() (ver anomaly.gd). Marcar el original también cuenta (es el target).
## - Si el target está en el grupo "marcable", la sustituta se añade también a ese grupo para que
##   el punto de mira reaccione igual. (Si el grupo está en un padre común, ya vale para las dos.)
##
## AL ACERTAR (mark_feedback.gd)
## Se desvanece la SUSTITUTA (get_feedback_nodes() la devuelve a ella). Después mark_feedback
## llama a deactivate(): la sustituta se libera y el original vuelve a verse como siempre.

## Escena que sustituye al objeto (la elige Alex). Vacía = la anomalía no hace nada.
@export var replacement_scene: PackedScene
## true = se oculta la parte visual del original mientras la anomalía está activa.
@export var hide_original: bool = true
## true = se desactivan las colisiones del original (la sustituta debe traer las suyas).
@export var disable_original_collision: bool = true
## true = la sustituta se coloca en la posición y rotación del target.
@export var inherit_transform: bool = true
## true = la escala de la sustituta se multiplica por la del target (solo con inherit_transform).
@export var inherit_scale: bool = false
## Desplazamiento extra de la sustituta, en metros (ejes del objeto o del padre; ver cabecera).
@export var extra_offset: Vector3 = Vector3.ZERO
## Rotación extra de la sustituta, en grados (ejes del objeto o del padre; ver cabecera).
@export var extra_rotation_degrees: Vector3 = Vector3.ZERO

## Grupo de objetos marcables (el mismo que usa aim_ray.gd).
const MARKABLE_GROUP: StringName = &"marcable"

# Sustituta creada al activar (null si no hay). Variant: puede haberse liberado desde fuera.
var _replacement: Variant = null
# Estado original de cada nodo tocado del original, para restaurarlo tal cual.
var _saved_visible: Dictionary[Node3D, bool] = {}
var _saved_transparency: Dictionary[GeometryInstance3D, float] = {}
var _saved_cast_shadow: Dictionary[GeometryInstance3D, int] = {}
var _saved_shape_disabled: Dictionary[Node3D, bool] = {}
var _saved_use_collision: Dictionary[CSGShape3D, bool] = {}
var _original_changed: bool = false


func _on_activate() -> void:
	# Si ya hay sustituta (o el original ya está cambiado) no se repite nada.
	if is_instance_valid(_replacement) or _original_changed:
		return
	if replacement_scene == null:
		push_warning("AnomalySwap '%s': no tiene replacement_scene asignada; no hace nada." % name)
		return
	var object: Node3D = get_target()
	if not is_instance_valid(object):
		return
	var parent: Node = object.get_parent()
	if parent == null:
		push_warning("AnomalySwap '%s': el target '%s' no tiene padre; no se puede sustituir." % [name, object.name])
		return

	var instance: Node = replacement_scene.instantiate()
	if instance == null:
		push_warning("AnomalySwap '%s': no se ha podido instanciar replacement_scene." % name)
		return
	var replacement: Node3D = instance as Node3D
	if replacement == null or replacement is Anomaly:
		# Una raíz Anomaly tampoco vale: no es un modelo y se colaría como anomalía.
		push_warning("AnomalySwap '%s': la raíz de replacement_scene no es un modelo Node3D válido; no se usa." % name)
		instance.free()
		return
	_remove_anomalies(replacement)
	replacement.name = "%s_Sustituta" % object.name
	if object.is_in_group(MARKABLE_GROUP) and not replacement.is_in_group(MARKABLE_GROUP):
		replacement.add_to_group(MARKABLE_GROUP, true)
	if disable_original_collision and not _has_collision(replacement):
		push_warning("AnomalySwap '%s': la sustituta no trae colisión y la del original se desactiva; no se podrá marcar." % name)
	# Se coloca ANTES de insertarla (con "transform", relativo al padre): aparece ya en su sitio.
	_place_replacement(object, replacement)
	# Se guarda ya: deactivate() y la atribución de marcas la conocen aunque no esté insertada.
	_replacement = replacement
	# Inserción diferida (ver cabecera).
	_insert_replacement.call_deferred(parent, replacement)

	_original_changed = true
	if hide_original:
		_hide_visuals(object)
	if disable_original_collision:
		_disable_collisions(object)


func _on_deactivate() -> void:
	_restore_original()
	if is_instance_valid(_replacement):
		var replacement: Node = _replacement as Node
		if replacement.get_parent() == null:
			# Aún no se ha insertado: nadie más la referencia. _insert_replacement verá que ya
			# no es válida y no hará nada.
			replacement.free()
		else:
			replacement.queue_free()
	_replacement = null


func _notification(what: int) -> void:
	# Si este nodo se libera con la sustituta aún sin insertar, nadie más la liberaría.
	if what == NOTIFICATION_PREDELETE:
		if is_instance_valid(_replacement) and (_replacement as Node).get_parent() == null:
			(_replacement as Node).free()
		_replacement = null


## Al acertar se desvanece la sustituta; si no está en el árbol, el comportamiento normal.
func get_feedback_nodes() -> Array[Node3D]:
	if is_instance_valid(_replacement) and (_replacement as Node3D).is_inside_tree():
		var result: Array[Node3D] = [_replacement as Node3D]
		return result
	return super.get_feedback_nodes()


# La sustituta (y todo lo que tiene dentro) pertenece a esta anomalía.
func _get_extra_owner_distance(node: Node) -> int:
	if not is_instance_valid(_replacement):
		return -1
	return _distance_from(_replacement as Node, node)


# Inserta (en diferido) la sustituta como hija de parent. Parámetros Variant: si la sustituta
# se liberó entre medias, no se puede pasar a un parámetro tipado.
func _insert_replacement(parent: Variant, replacement: Variant) -> void:
	if not is_instance_valid(replacement) or not is_instance_valid(parent):
		return
	var replacement_node: Node3D = replacement as Node3D
	# Si se desactivó (y quizá reactivó) entre medias, esta sustituta ya no es la actual.
	if not is_active or not is_same(_replacement, replacement_node) or replacement_node.get_parent() != null:
		return
	(parent as Node).add_child(replacement_node, true)


# Coloca la sustituta (aún fuera del árbol) según las @export. Solo usa "transform",
# relativo al padre común, nunca valores globales.
func _place_replacement(object: Node3D, replacement: Node3D) -> void:
	var own: Transform3D = replacement.transform
	var extra_basis: Basis = Basis.from_euler(extra_rotation_degrees * deg_to_rad(1.0))
	if not inherit_transform:
		replacement.transform = Transform3D(extra_basis * own.basis, own.origin + extra_offset)
		return
	# Rotación del objeto sin su escala (para el offset y, si no se hereda escala, la sustituta).
	var object_rotation: Basis = object.basis.orthonormalized()
	var object_basis: Basis = object.basis if inherit_scale else object_rotation
	var origin: Vector3 = object.position + object_rotation * extra_offset + object_basis * extra_basis * own.origin
	replacement.transform = Transform3D(object_basis * extra_basis * own.basis, origin)


# --- Original: ocultar y restaurar ---

# Oculta la parte visual de node y de sus hijos, sin tocar ninguna colisión.
func _hide_visuals(node: Node) -> void:
	if node == self:
		return
	if node is CSGShape3D:
		var csg: CSGShape3D = node as CSGShape3D
		if csg.is_root_shape():
			# Transparente en vez de visible = false: no depende de cómo trate el motor la
			# colisión de un CSG oculto (se gestiona aparte con disable_original_collision).
			if not _saved_transparency.has(csg):
				_saved_transparency[csg] = csg.transparency
				_saved_cast_shadow[csg] = csg.cast_shadow
			csg.transparency = 1.0
			csg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif node == get_target():
			# El target es una pieza CSG hija: no se dibuja sola; ocultarla es la única opción.
			_hide_visible(csg)
	elif node is VisualInstance3D:
		_hide_visible(node as Node3D)
	for child: Node in node.get_children():
		_hide_visuals(child)


func _hide_visible(node: Node3D) -> void:
	if not _saved_visible.has(node):
		_saved_visible[node] = node.visible
	node.visible = false


# Desactiva las colisiones de node y de todo lo que tenga dentro, guardando su estado.
func _disable_collisions(node: Node) -> void:
	if node == self:
		return
	if node is CollisionShape3D or node is CollisionPolygon3D:
		var shape: Node3D = node as Node3D
		if not _saved_shape_disabled.has(shape):
			_saved_shape_disabled[shape] = bool(shape.get(&"disabled"))
		# Diferido: cambiar colisiones en mitad de un paso de física da error.
		shape.set_deferred(&"disabled", true)
	elif node is CSGShape3D and (node as CSGShape3D).is_root_shape():
		var csg: CSGShape3D = node as CSGShape3D
		if not _saved_use_collision.has(csg):
			_saved_use_collision[csg] = csg.use_collision
		csg.use_collision = false
	for child: Node in node.get_children():
		_disable_collisions(child)


# Deja el original exactamente como estaba antes de activar.
func _restore_original() -> void:
	if not _original_changed:
		return
	# Claves como Variant: pueden ser nodos ya liberados (no se pueden asignar a una variable tipada).
	for key: Variant in _saved_visible.keys():
		if is_instance_valid(key):
			(key as Node3D).visible = _saved_visible[key]
	for key: Variant in _saved_transparency.keys():
		if is_instance_valid(key):
			(key as GeometryInstance3D).transparency = _saved_transparency[key]
	for key: Variant in _saved_cast_shadow.keys():
		if is_instance_valid(key):
			(key as GeometryInstance3D).cast_shadow = _saved_cast_shadow[key] as GeometryInstance3D.ShadowCastingSetting
	for key: Variant in _saved_shape_disabled.keys():
		if is_instance_valid(key):
			(key as Node3D).set_deferred(&"disabled", _saved_shape_disabled[key])
	for key: Variant in _saved_use_collision.keys():
		if is_instance_valid(key):
			(key as CSGShape3D).use_collision = _saved_use_collision[key]
	_saved_visible.clear()
	_saved_transparency.clear()
	_saved_cast_shadow.clear()
	_saved_shape_disabled.clear()
	_saved_use_collision.clear()
	_original_changed = false


# --- Sustituta: utilidades ---

# Indica si node (o algo dentro) tiene colisión que el rayo de marcado pueda tocar.
func _has_collision(node: Node) -> bool:
	if node is CollisionObject3D:
		return true
	if node is CSGShape3D and (node as CSGShape3D).is_root_shape() and (node as CSGShape3D).use_collision:
		return true
	for child: Node in node.get_children():
		if _has_collision(child):
			return true
	return false


# Elimina de la sustituta (aún fuera del árbol) todos los nodos Anomaly que tenga dentro.
func _remove_anomalies(root: Node) -> void:
	var found: Array[Node] = []
	_collect_anomalies(root, found)
	for anomaly: Node in found:
		# free() también la quita de su padre. Es seguro: la sustituta aún no está en el árbol.
		anomaly.free()


func _collect_anomalies(node: Node, found: Array[Node]) -> void:
	for child: Node in node.get_children():
		if child is Anomaly:
			found.append(child)
		else:
			_collect_anomalies(child, found)
