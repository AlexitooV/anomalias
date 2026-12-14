class_name Anomaly
extends Node3D
## Clase base de todas las anomalías (peligrosas o inofensivas).
##
## CÓMO SE USA (forma principal)
## Cada planta tiene un nodo "Anomalias" y cada anomalía es un hijo directo suyo con este
## script (o con uno de los tipos de scripts/anomalias/, que heredan de Anomaly). En el
## inspector se asigna "target" al objeto de la casa al que afecta, esté donde esté en la
## escena: el objeto no se mueve ni se toca su jerarquía.
##
##   Planta (FloorLevel)
##   ├── Cocina
##   │   └── Taza              (el objeto: CSG, MeshInstance3D, StaticBody3D, escena importada...)
##   └── Anomalias
##       └── TazaMovida        (Anomaly, target = Cocina/Taza)
##
## Alternativa: poner el nodo Anomaly como hijo del propio objeto y dejar target vacío;
## entonces el target es su padre. Solo vale fuera de "Anomalias": si el padre es el
## contenedor "Anomalias" y no hay target, la anomalía avisa y no afecta a nada.
##
##   Anomalias
##   └── Taza                  (el objeto)
##       └── TazaMovida        (Anomaly, target vacío = Taza)
##
## No se pone el script sobre el objeto porque GDScript no permite herencia múltiple:
## un CSGBox3D o un MeshInstance3D no podría heredar a la vez de Anomaly.
##
## - is_dangerous: true = peligrosa (marcarla es acierto); false = inofensiva (marcarla es fallo).
## - El GameManager busca todos los nodos Anomaly bajo "Anomalias" (a cualquier profundidad),
##   los desactiva y activa los elegidos según las reglas de juego.
## - Para marcarla, el rayo debe dar en el target o en algo dentro de él (su colisión).
##   Si dos anomalías tienen el mismo target, el marcado se atribuye a cualquiera de las dos
##   (se prefiere la activa): evita poner dos anomalías sobre el mismo objeto.
## - Si un tipo crea objetos fuera del target (p. ej. las copias de AnomalyDuplicate),
##   sobrescribe _get_extra_owner_distance() para que marcarlos cuente como marcar la anomalía,
##   y get_feedback_nodes() para elegir qué se desvanece al acertar.
##
## CÓMO HEREDAR
## Los tipos concretos NO sobrescriben activate()/deactivate(), sino _on_activate() y
## _on_deactivate(): la base ya lleva el flag is_active, evita activar dos veces y emite señales.
## _on_deactivate() debe dejar el objeto en su estado normal.

## Nombre del contenedor de anomalías de cada planta.
const CONTAINER_NAME: StringName = &"Anomalias"
## Grupo alternativo para marcar un nodo como contenedor de anomalías (por si se renombra).
const CONTAINER_GROUP: StringName = &"anomalias"

## Emitida al activarse la anomalía.
signal activated
## Emitida al desactivarse la anomalía.
signal deactivated

## true = anomalía peligrosa (hay que marcarla); false = inofensiva (marcarla es fallo).
@export var is_dangerous: bool = true
## Objeto afectado. Vacío = el padre de este nodo (salvo que el padre sea "Anomalias").
@export var target: Node3D

## Si la anomalía está activa ahora mismo.
var is_active: bool = false


func _ready() -> void:
	# Resuelve el target por defecto (y avisa si falta) en cuanto el nodo entra en el árbol.
	get_target()


## Devuelve el objeto afectado: el target asignado o, si está vacío, el padre.
## Devuelve null y avisa si no hay un objeto válido.
func get_target() -> Node3D:
	if target != null:
		return target
	var parent: Node = get_parent()
	if parent == null:
		return null
	if parent.name == CONTAINER_NAME or parent.is_in_group(CONTAINER_GROUP):
		push_warning("Anomaly '%s': está en '%s' pero no tiene target asignado." % [name, parent.name])
		return null
	target = parent as Node3D
	if target == null:
		push_warning("Anomaly '%s': no tiene target y su padre no es un Node3D." % name)
	return target


## Cuántos niveles hay entre el objeto de esta anomalía y el nodo indicado
## (0 = es el propio target o este nodo). Devuelve -1 si el nodo no le pertenece.
## Sin target válido no le pertenece ningún nodo.
func get_owner_distance(node: Node) -> int:
	var object: Node3D = get_target()
	if node == null or object == null:
		return -1
	var distance: int = _distance_from(object, node)
	if distance < 0:
		# Hijos del propio nodo Anomaly (p. ej. un sonido o una copia que haya creado).
		distance = _distance_from(self, node)
	if distance < 0:
		# Nodos extra que la anomalía haya creado fuera de su target (p. ej. las copias de
		# AnomalyDuplicate, que cuelgan del padre del target).
		distance = _get_extra_owner_distance(node)
	return distance


## Indica si un nodo (p. ej. el que ha tocado el rayo de marcado) pertenece a esta anomalía.
func owns_node(node: Node) -> bool:
	return get_owner_distance(node) >= 0


## Objetos que se desvanecen al acertar la anomalía (lo usa mark_feedback.gd).
## Por defecto, solo el target. Los tipos que crean objetos nuevos pueden sobrescribirlo.
func get_feedback_nodes() -> Array[Node3D]:
	var result: Array[Node3D] = []
	var object: Node3D = get_target()
	if object != null:
		result.append(object)
	return result


## Activa la anomalía. Si ya está activa no hace nada.
func activate() -> void:
	if is_active:
		return
	is_active = true
	_on_activate()
	activated.emit()


## Desactiva la anomalía y deja el objeto normal. Si ya está desactivada no hace nada.
func deactivate() -> void:
	if not is_active:
		return
	is_active = false
	_on_deactivate()
	deactivated.emit()


## Virtual: aplica el cambio de la anomalía al target. La base no hace nada.
func _on_activate() -> void:
	pass


## Virtual: deshace el cambio y deja el target como estaba. La base no hace nada.
func _on_deactivate() -> void:
	pass


## Virtual: distancia (en niveles) desde un nodo extra de la anomalía hasta node, o -1 si
## node no es ninguno de esos nodos extra ni está dentro de ellos. La base no tiene extras.
## Lo sobrescriben los tipos que crean objetos fuera del target y del propio nodo Anomaly.
func _get_extra_owner_distance(_node: Node) -> int:
	return -1


# Niveles que hay que subir desde node hasta llegar a root; -1 si root no es node ni ancestro suyo.
static func _distance_from(root: Node, node: Node) -> int:
	var distance: int = 0
	var current: Node = node
	while current != null:
		if current == root:
			return distance
		current = current.get_parent()
		distance += 1
	return -1
