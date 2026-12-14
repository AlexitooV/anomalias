class_name AnomalyColor
extends Anomaly
## Anomalía "color": al activarse, el objeto (target) cambia de color o de material.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - Peligrosa o inofensiva según "is_dangerous":
##     inofensiva: algo que la familia pudo cambiar (un cojín de otro color, otro mantel).
##     peligrosa:  algo imposible (una silla de un rojo sangre imposible, un cuadro en negativo).
##
## QUÉ SE CAMBIA
## - "new_material" (opcional): si se asigna, se usa ese material tal cual.
## - Si no, se crea un StandardMaterial3D de color plano con albedo_color = "new_color".
##   OJO: el color plano sustituye al material entero, así que si el objeto tenía textura
##   (madera, tela...) se pierde y queda liso. Para una anomalía suele bastar; si se quiere
##   conservar la textura, crear un material con esa textura teñida y ponerlo en new_material.
## - Se usa material_override (de GeometryInstance3D): los materiales originales del objeto
##   (los de la malla o del CSG) NO se tocan, solo se tapan mientras la anomalía está activa.
##
## QUÉ NODOS SE RECORREN
## - El target y, si "affect_children" está activo, todos sus hijos (salvo este nodo Anomaly).
## - MeshInstance3D, Sprite3D, Label3D... (cualquier GeometryInstance3D): material_override.
## - CSG: solo el CSG raíz se dibuja (las piezas hijas van fundidas en su malla), así que se
##   le pone material_override a la raíz y a las piezas hijas no se les toca nada.
## - Si el target es una pieza CSG hija de otro CSG (p. ej. el asiento dentro de un
##   CSGCombiner3D "Silla"), material_override no tendría efecto: en ese caso se cambia la
##   propiedad "material" de esa pieza (y de sus piezas CSG hijas si affect_children), que solo
##   colorea esa parte del conjunto. También se restaura exactamente al desactivar.
##
## Al desactivarse se restaura EXACTAMENTE el material previo de cada nodo tocado (que puede ser
## null). Activar dos veces seguidas no vuelve a guardar el estado ya cambiado.

## Color plano que toma el objeto (solo si new_material está vacío).
@export var new_color: Color = Color(0.8, 0.1, 0.1)
## Material que se pone al objeto. Si se asigna, se usa en vez de new_color.
@export var new_material: Material = null
## true = se cambian también los hijos del target; false = solo el propio target.
@export var affect_children: bool = true

# Material previo de cada nodo tocado, para restaurarlo tal cual al desactivar (puede ser null).
var _saved_override: Dictionary[GeometryInstance3D, Material] = {}
var _saved_csg_material: Dictionary[CSGPrimitive3D, Material] = {}
var _is_changed: bool = false


func _on_activate() -> void:
	# Si ya está cambiado no se vuelve a guardar (se guardaría el material nuevo como "original").
	if _is_changed:
		return
	var object: Node3D = get_target()
	if not is_instance_valid(object):
		return
	_is_changed = true
	var material: Material = _build_material()

	if object is CSGShape3D and not (object as CSGShape3D).is_root_shape():
		# Pieza CSG hija: hay que cambiar su "material", no el override (ver cabecera).
		_apply_to_csg_pieces(object, material)
	else:
		_apply_to_geometry(object, material)

	if _saved_override.is_empty() and _saved_csg_material.is_empty():
		push_warning("AnomalyColor '%s': el target '%s' no tiene nada visible a lo que cambiar el color." % [name, object.name])


func _on_deactivate() -> void:
	if not _is_changed:
		return
	# Se recorre con Variant: una clave puede ser un nodo ya liberado y no se puede
	# asignar a una variable tipada; is_instance_valid() lo descarta antes de usarlo.
	for key: Variant in _saved_override.keys():
		if is_instance_valid(key):
			(key as GeometryInstance3D).material_override = _saved_override[key]
	for key: Variant in _saved_csg_material.keys():
		if is_instance_valid(key):
			(key as CSGPrimitive3D).set(&"material", _saved_csg_material[key])
	_saved_override.clear()
	_saved_csg_material.clear()
	_is_changed = false


# Material a aplicar: new_material si existe; si no, uno de color plano con new_color.
func _build_material() -> Material:
	if new_material != null:
		return new_material
	var flat: StandardMaterial3D = StandardMaterial3D.new()
	flat.albedo_color = new_color
	# Si el color trae transparencia (alfa < 1), que se respete.
	if new_color.a < 1.0:
		flat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return flat


# Pone material_override a las geometrías de node (y de sus hijos si affect_children).
func _apply_to_geometry(node: Node, material: Material) -> void:
	if node == self:
		return
	if node is CSGShape3D:
		var csg: CSGShape3D = node as CSGShape3D
		# Solo el CSG raíz se dibuja; las piezas hijas van dentro de su malla.
		if csg.is_root_shape():
			_set_override(csg, material)
	elif node is GeometryInstance3D:
		_set_override(node as GeometryInstance3D, material)
	if not affect_children:
		return
	# Se sigue bajando: puede haber más mallas dentro (también dentro de un CSG).
	for child: Node in node.get_children():
		_apply_to_geometry(child, material)


# Cambia la propiedad "material" de las piezas CSG de node (target que es pieza CSG hija).
func _apply_to_csg_pieces(node: Node, material: Material) -> void:
	if node == self:
		return
	if node is CSGPrimitive3D:
		# "material" no está en CSGPrimitive3D sino en cada tipo (CSGBox3D, CSGSphere3D...),
		# así que se lee y escribe por nombre.
		var piece: CSGPrimitive3D = node as CSGPrimitive3D
		if &"material" in piece:
			if not _saved_csg_material.has(piece):
				_saved_csg_material[piece] = piece.get(&"material") as Material
			piece.set(&"material", material)
	elif node is GeometryInstance3D and not (node is CSGShape3D):
		# Una malla normal colgando de la pieza sí se dibuja por separado.
		_set_override(node as GeometryInstance3D, material)
	if not affect_children:
		return
	for child: Node in node.get_children():
		_apply_to_csg_pieces(child, material)


# Pone material_override a una geometría, guardando su valor original.
func _set_override(geometry: GeometryInstance3D, material: Material) -> void:
	if not _saved_override.has(geometry):
		_saved_override[geometry] = geometry.material_override
	geometry.material_override = material
