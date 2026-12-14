class_name AimRay
extends RayCast3D
## Rayo que sale del centro de la cámara y detecta a qué objeto marcable apunta el jugador.
## Lo usan el punto de mira (para cambiar de aspecto) y el sistema de marcado.
##
## Cómo preparar un objeto para que se pueda marcar:
## 1. Necesita colisión: un StaticBody3D (o cualquier CollisionObject3D) con su CollisionShape3D.
## 2. Ese cuerpo, o cualquier nodo padre suyo (p. ej. la raíz del mueble), debe estar
##    en el grupo "marcable" (Inspector > Nodo > Grupos).
## 3. La colisión tiene que estar en una capa incluida en la "collision_mask" de este rayo.
## 4. Si es una anomalía, en el nodo "Anomalias" de la planta debe haber un nodo Anomaly
##    (scripts/anomalias/anomaly.gd o un tipo derivado) con "target" apuntando a ese objeto
##    (o a un padre de la colisión). Un objeto sin Anomaly se puede marcar igual, pero es fallo.
## Ejemplo:
##   Cocina
##   └── Taza                (Node3D/MeshInstance3D, en el grupo "marcable")
##       └── StaticBody3D
##           └── CollisionShape3D
##   Anomalias
##   └── TazaFlotando        (Anomaly, target = Cocina/Taza)
## Ojo: el rayo da en CUALQUIER colisión (paredes, suelo, muebles normales) y el marcado la
## envía al GameManager; marcar algo que no es anomalía peligrosa es fallo.

## Grupo que identifica a los objetos marcables.
const MARKABLE_GROUP: StringName = &"marcable"

## Distancia máxima a la que se puede marcar un objeto, en metros.
@export var max_distance: float = 6.0:
	set(value):
		max_distance = maxf(value, 0.0)
		# El rayo apunta hacia delante de la cámara (-Z).
		target_position = Vector3(0.0, 0.0, -max_distance)


func _ready() -> void:
	target_position = Vector3(0.0, 0.0, -max_distance)
	# El rayo cuelga de la cámara, no del cuerpo: hay que excluir al jugador a mano
	# para que no se detecte a sí mismo.
	var node: Node = get_parent()
	while node != null:
		if node is CollisionObject3D:
			add_exception(node as CollisionObject3D)
		node = node.get_parent()


## Devuelve el nodo marcable al que se apunta (el que está en el grupo "marcable"),
## o null si no se apunta a nada marcable dentro de la distancia.
func get_markable() -> Node:
	if not is_colliding():
		return null
	var node: Node = get_collider() as Node
	while node != null:
		if node.is_in_group(MARKABLE_GROUP):
			return node
		node = node.get_parent()
	return null


## Devuelve el objeto alcanzado por el rayo tal cual (el collider), sea marcable o no,
## o null si no se apunta a nada dentro de la distancia.
## Lo usa el sistema de marcado: marcar un objeto normal también cuenta (como fallo).
func get_hit_object() -> Node:
	if not is_colliding():
		return null
	return get_collider() as Node


## Indica si ahora mismo se apunta a algo marcable.
func is_aiming_at_markable() -> bool:
	return get_markable() != null
