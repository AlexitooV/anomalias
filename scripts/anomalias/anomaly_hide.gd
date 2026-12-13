class_name AnomalyHide
extends Anomaly
## Anomalía "oculta": al activarse, el objeto (target) desaparece de la vista.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - Peligrosa o inofensiva según "is_dangerous":
##     inofensiva: algo que la familia pudo quitar (una taza que ya no está, un cojín recogido).
##     peligrosa:  algo imposible (falta el pomo de la puerta, el reflejo del espejo, una pata de la mesa).
##
## POR QUÉ SE DEJA LA COLISIÓN (opción por defecto)
## Para marcar una anomalía el rayo tiene que dar en la colisión del target. Si se ocultara el
## objeto entero (colisión incluida) sería imposible marcarlo. Por eso, por defecto, solo se
## oculta la parte VISUAL y la colisión sigue ahí: el jugador apunta al "hueco" y pulsa E.
##
## QUÉ SE OCULTA (sin "hidden_part")
## Se recorre el target y todos sus hijos (salvo este propio nodo Anomaly, si cuelga de él):
## - MeshInstance3D, Label3D, Sprite3D, partículas... (GeometryInstance3D), Decal y Light3D
##   (una lámpara que desaparece se lleva su luz): visible = false. Ocultar estos nodos no
##   afecta a ningún StaticBody3D/CollisionShape3D, ni aunque sean hijos suyos.
## - CSG: un CSG raíz (con use_collision) NO se oculta con visible, porque su colisión forma
##   parte del propio nodo y no queremos depender de cómo trate el motor la colisión de un CSG
##   oculto. En su lugar se pone transparency = 1.0 (totalmente transparente) y cast_shadow
##   desactivado (para que no quede su sombra). La colisión no cambia nada: sigue marcable.
##   Las piezas CSG hijas de otro CSG no se dibujan por separado (forman parte de la malla de
##   su raíz), así que ya quedan ocultas con la raíz y no se tocan.
## - LIMITACIÓN: si el target es una pieza CSG hija de otro CSG (p. ej. un CSGBox3D dentro de
##   un CSGCombiner3D), no hay forma de ocultarla dejando su colisión: su forma se funde en la
##   de la raíz. Se oculta con visible = false (desaparece también su colisión) y se avisa.
##   Solución: target = el CSG raíz (el conjunto) y hidden_part = esa pieza.
##
## "hidden_part" (opcional): ocultar una pieza de un conjunto
## Si se asigna, se oculta SOLO esa pieza (visible = false) en vez de lo visual del target.
## Ej.: target = Mesa (con su colisión), hidden_part = Mesa/Pata3. El jugador marca la mesa.
## La pieza puede perder su propia colisión (p. ej. una pieza CSG), pero se marca el target.
##
## "hide_collision": ocultar también la colisión
## true = todo desaparece de verdad: visible = false y se desactivan las colisiones
## (CollisionShape3D/CollisionPolygon3D y use_collision de los CSG raíz) del target o de
## hidden_part. OJO: sin hidden_part, el objeto ya NO se puede marcar (solo tiene sentido para
## una anomalía inofensiva que el jugador simplemente no debe marcar, o si hay otra colisión).
##
## Al desactivarse se restaura EXACTAMENTE el estado previo de cada nodo tocado (se guarda al
## activar). Activar dos veces seguidas no vuelve a guardar el estado ya oculto.
##
## Compatible con mark_feedback.gd: al acertar, este llama a deactivate() (aquí se restaura todo)
## y DESPUÉS oculta el target y desactiva sus colisiones con set_deferred, que se aplica después
## de lo que se restaura aquí, así que el objeto queda oculto y sin colisión como espera.

## Pieza concreta a ocultar. Vacío = se oculta la parte visual de todo el target.
@export var hidden_part: Node3D
## true = ocultar también la colisión (el objeto deja de poder marcarse; ver cabecera).
@export var hide_collision: bool = false

# Estado original de cada nodo tocado, para restaurarlo tal cual al desactivar.
var _saved_visible: Dictionary[Node3D, bool] = {}
var _saved_transparency: Dictionary[GeometryInstance3D, float] = {}
var _saved_cast_shadow: Dictionary[GeometryInstance3D, int] = {}
var _saved_shape_disabled: Dictionary[Node3D, bool] = {}
var _saved_use_collision: Dictionary[CSGShape3D, bool] = {}
var _is_hidden: bool = false


func _on_activate() -> void:
	# Si ya está oculto no se vuelve a guardar (se guardaría el estado oculto como "original").
	if _is_hidden:
		return
	var object: Node3D = hidden_part if is_instance_valid(hidden_part) else null
	var use_part: bool = object != null
	if not use_part:
		object = get_target()
	if not is_instance_valid(object):
		return
	_is_hidden = true

	if use_part or hide_collision:
		# Ocultación completa de un nodo: visible = false oculta también a sus hijos.
		_hide_visible(object)
		if hide_collision:
			_disable_collisions(object)
		return

	# Opción por defecto: solo lo visual, la colisión se queda.
	if object is CSGShape3D and not (object as CSGShape3D).is_root_shape():
		push_warning("AnomalyHide '%s': el target '%s' es una pieza CSG hija; se oculta con su colisión y no se podrá marcar. Usa target = el CSG raíz y hidden_part = esta pieza." % [name, object.name])
		_hide_visible(object)
		return
	_hide_visuals(object)


func _on_deactivate() -> void:
	if not _is_hidden:
		return
	# Se recorre con Variant: una clave puede ser un nodo ya liberado y no se puede
	# asignar a una variable tipada; is_instance_valid() lo descarta antes de usarlo.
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
			# Diferido: cambiar colisiones en mitad de un paso de física da error.
			(key as Node3D).set_deferred(&"disabled", _saved_shape_disabled[key])
	for key: Variant in _saved_use_collision.keys():
		if is_instance_valid(key):
			(key as CSGShape3D).use_collision = _saved_use_collision[key]
	_saved_visible.clear()
	_saved_transparency.clear()
	_saved_cast_shadow.clear()
	_saved_shape_disabled.clear()
	_saved_use_collision.clear()
	_is_hidden = false


# Oculta la parte visual de node y de sus hijos, sin tocar ninguna colisión.
func _hide_visuals(node: Node) -> void:
	if node == self:
		return
	if node is CSGShape3D:
		var csg: CSGShape3D = node as CSGShape3D
		# Solo el CSG raíz se dibuja; las piezas hijas van dentro de su malla.
		if csg.is_root_shape():
			_hide_transparent(csg)
	elif node is GeometryInstance3D or node is Decal or node is Light3D:
		_hide_visible(node as Node3D)
	# Se sigue bajando: puede haber más mallas, luces o CSG dentro (también de un CSG).
	for child: Node in node.get_children():
		_hide_visuals(child)


# Oculta un nodo con visible = false, guardando su valor original.
func _hide_visible(node: Node3D) -> void:
	if not _saved_visible.has(node):
		_saved_visible[node] = node.visible
	node.visible = false


# Hace invisible una geometría sin ocultar el nodo (conserva la colisión de un CSG).
func _hide_transparent(geometry: GeometryInstance3D) -> void:
	if not _saved_transparency.has(geometry):
		_saved_transparency[geometry] = geometry.transparency
		_saved_cast_shadow[geometry] = geometry.cast_shadow
	geometry.transparency = 1.0
	geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Desactiva las colisiones de node y de todo lo que tenga dentro, guardando su estado.
func _disable_collisions(node: Node) -> void:
	if node == self:
		return
	if node is CollisionShape3D or node is CollisionPolygon3D:
		var shape: Node3D = node as Node3D
		if not _saved_shape_disabled.has(shape):
			_saved_shape_disabled[shape] = bool(shape.get(&"disabled"))
		shape.set_deferred(&"disabled", true)
	elif node is CSGShape3D and (node as CSGShape3D).is_root_shape():
		var csg: CSGShape3D = node as CSGShape3D
		if not _saved_use_collision.has(csg):
			_saved_use_collision[csg] = csg.use_collision
		csg.use_collision = false
	for child: Node in node.get_children():
		_disable_collisions(child)
