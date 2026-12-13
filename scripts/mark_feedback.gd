class_name MarkFeedback
extends Node
## Respuesta al acertar: cuando el jugador marca una anomalía peligrosa, su objeto se
## desvanece (encoge hasta desaparecer) y suena un sonido.
##
## CÓMO SE USA
## - Está como hijo del jugador (nodo "MarkFeedback" en scenes/prototipo/player.tscn).
##   Alex elige el sonido en "success_sound" desde el inspector; si se deja vacío no suena nada.
## - Escucha GameManager.anomaly_marked_correct; no hay que llamarlo desde ningún otro sitio.
##
## QUÉ LE PASA AL OBJETO
## - Se encoge con un Tween (vale para CSG, mallas y escenas importadas, sin tocar materiales).
##   No se llega a escala cero exacta: una escala nula rompe la base del Transform3D y la física
##   da errores, así que se usa una escala mínima y luego se oculta.
## - Al terminar: se le devuelve la escala que tenía, se llama a anomaly.deactivate() (el objeto
##   vuelve a su estado normal, así la anomalía no puede "reaparecer") y se oculta
##   (visible = false). También se desactivan sus colisiones para que el jugador no choque con
##   un objeto invisible. Volver a marcarlo ya no es posible y, si lo fuera, el GameManager lo ignora.
## - No se restaura después: la planta queda superada y, al cambiar de planta o reiniciar, la
##   escena de la planta se vuelve a cargar con todos sus objetos en estado original.

## Escala final del encogido (casi cero; ver comentario arriba).
const MIN_SCALE: float = 0.001

## Sonido al acertar (lo elige Alex). Vacío = sin sonido.
@export var success_sound: AudioStream
## Volumen del sonido en decibelios.
@export_range(-40.0, 12.0, 0.5) var volume_db: float = 0.0
## Bus de audio por el que suena.
@export var audio_bus: StringName = &"Master"
## Duración del desvanecimiento en segundos.
@export_range(0.05, 5.0, 0.05) var fade_duration: float = 0.6

# Reproductor no espacial: se oye igual esté donde esté el objeto.
var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "SuccessSound"
	add_child(_player)
	GameManager.anomaly_marked_correct.connect(_on_anomaly_marked_correct)


func _on_anomaly_marked_correct(anomaly: Node) -> void:
	_play_sound()
	if not is_instance_valid(anomaly):
		return

	var object: Node3D = null
	if anomaly is Anomaly:
		object = (anomaly as Anomaly).get_target()
	elif anomaly is Node3D:
		object = anomaly as Node3D
	if object == null or not object.is_inside_tree():
		_finish(anomaly, null, Vector3.ONE)
		return

	var original_scale: Vector3 = object.scale
	# El Tween pertenece al objeto: si la planta se descarga a mitad, muere con él sin errores.
	var tween: Tween = object.create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(object, "scale", original_scale * MIN_SCALE, fade_duration)
	tween.tween_callback(_finish.bind(anomaly, object, original_scale))


# Deja la anomalía en estado seguro tras el desvanecimiento.
func _finish(anomaly: Node, object: Node3D, original_scale: Vector3) -> void:
	if is_instance_valid(object):
		# Primero la escala original; deactivate() puede cambiarla después si su tipo la tocaba.
		object.scale = original_scale
	if is_instance_valid(anomaly) and anomaly.has_method(&"deactivate"):
		anomaly.call(&"deactivate")
	if is_instance_valid(object):
		# Después de deactivate(): algunos tipos podrían volver a mostrar el objeto.
		object.visible = false
		_disable_collisions(object)


# Desactiva las colisiones del objeto y de todo lo que tenga dentro.
func _disable_collisions(node: Node) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).set_deferred(&"disabled", true)
	elif node is CollisionPolygon3D:
		(node as CollisionPolygon3D).set_deferred(&"disabled", true)
	elif node is CSGShape3D and (node as CSGShape3D).is_root_shape():
		(node as CSGShape3D).use_collision = false
	for child: Node in node.get_children():
		_disable_collisions(child)


func _play_sound() -> void:
	if success_sound == null:
		return
	_player.stream = success_sound
	_player.volume_db = volume_db
	_player.bus = audio_bus
	_player.play()
