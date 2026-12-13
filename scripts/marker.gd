class_name PlayerMarker
extends Node
## Sistema de marcado: al pulsar E (acción "marcar") avisa al GameManager del objeto
## al que apunta el jugador. El GameManager decide si es acierto o fallo.
##
## - Si el rayo no toca nada dentro de su distancia, no pasa nada (no es fallo).
## - Si toca algo, se envía el collider tal cual, sea marcable o no: marcar un objeto
##   normal (o una anomalía inofensiva) es fallo según las reglas.
## Cómo preparar un objeto para que se pueda marcar: ver el comentario de scripts/aim_ray.gd.

## Rayo de la cámara (AimRay) que indica a qué se apunta.
@export var aim_ray: AimRay


func _ready() -> void:
	if aim_ray == null:
		push_warning("PlayerMarker: no tiene aim_ray asignado; no se podrá marcar.")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("marcar"):
		return
	if aim_ray == null:
		return
	# El rayo se actualiza en cada frame de física; se fuerza para usar la mira actual.
	aim_ray.force_raycast_update()
	var hit: Node = aim_ray.get_hit_object()
	if hit == null:
		return
	get_viewport().set_input_as_handled()
	GameManager.on_anomaly_marked(hit)
