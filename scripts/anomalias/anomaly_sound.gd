class_name AnomalySound
extends Anomaly
## Anomalía "sonido": al activarse, suena un sonido desde un objeto (radio, tele, armario...).
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - El target es la FUENTE del sonido y es lo que el jugador marca con E: un sonido no se
##   puede mirar, así que se mira la radio, la tele, etc. Por eso el target DEBE tener colisión
##   (StaticBody3D con CollisionShape3D, o CSG con use_collision).
## - Al activarse se crea por código un AudioStreamPlayer3D como hijo del target: el sonido sale
##   de su posición y se mueve con él. Antes de activarse no existe; al desactivarse se para y
##   se libera.
## - "sound" lo elige Alex. Si se deja vacío, se avisa y la anomalía no hace nada (no suena).
## - Bucle: con "loop" activo, el sonido se reinicia al terminar (señal finished). No se toca la
##   propiedad loop del recurso de audio (es compartido con otros nodos); si el recurso ya tiene
##   loop propio, simplemente nunca termina y suena igual en bucle.
##   Sin "loop": suena una vez; si "repeat_interval" > 0, vuelve a sonar cada N segundos
##   (contados desde que termina).
## - "autoplay_delay": segundos de silencio tras activarse antes de que empiece a sonar.
## - Peligrosa o inofensiva según "is_dangerous":
##     peligrosa:  una radio que suena sin estar enchufada, susurros dentro de un armario.
##     inofensiva: la tele encendida, una radio con música (alguien la dejó puesta).
##
## Compatible con mark_feedback.gd: al acertar, este llama a deactivate() (aquí se para y se
## libera el reproductor) y después oculta el target. El reproductor ya no está para entonces.

## Sonido que se reproduce (lo elige Alex). Vacío = la anomalía no hace nada.
@export var sound: AudioStream
## Si se repite sin fin (se reinicia al terminar).
@export var loop: bool = true
## Volumen en decibelios.
@export_range(-40.0, 12.0, 0.5) var volume_db: float = 0.0
## Distancia máxima (en metros) a la que se oye. 0 = sin límite.
@export_range(0.0, 100.0, 0.5) var max_distance: float = 15.0
## Escala de atenuación con la distancia: más alto = se oye fuerte desde más lejos.
@export_range(0.1, 100.0, 0.1) var unit_size: float = 10.0
## Segundos de espera tras activarse antes de que empiece a sonar.
@export_range(0.0, 60.0, 0.1) var autoplay_delay: float = 0.0
## Sin loop: si es > 0, vuelve a sonar cada N segundos después de terminar. 0 = solo una vez.
@export_range(0.0, 120.0, 0.1) var repeat_interval: float = 0.0
## Bus de audio por el que suena.
@export var audio_bus: StringName = &"Master"

const PLAYER_NAME: StringName = &"AnomalySoundPlayer"

# Reproductor creado al activar (hijo del target). null si no está sonando.
var _player: AudioStreamPlayer3D = null
# Temporizador para el retraso inicial y las repeticiones (hijo de este nodo).
var _timer: Timer = null


func _ready() -> void:
	super._ready()
	_timer = Timer.new()
	_timer.name = "SoundTimer"
	_timer.one_shot = true
	_timer.timeout.connect(_on_timer_timeout)
	add_child(_timer)


func _notification(what: int) -> void:
	# Si este nodo se libera estando activo, que no quede un reproductor huérfano en el target.
	if what == NOTIFICATION_PREDELETE:
		_free_player()


func _on_activate() -> void:
	# Sin acumular: si ya hay reproductor, no se crea otro.
	if is_instance_valid(_player):
		return
	if sound == null:
		push_warning("AnomalySound '%s': no tiene 'sound' asignado; no sonará nada." % name)
		return
	var object: Node3D = get_target()
	if not is_instance_valid(object):
		push_warning("AnomalySound '%s': no tiene un target válido donde poner el sonido." % name)
		return

	_player = AudioStreamPlayer3D.new()
	_player.name = PLAYER_NAME
	_player.stream = sound
	_player.volume_db = volume_db
	_player.max_distance = max_distance
	_player.unit_size = unit_size
	if AudioServer.get_bus_index(audio_bus) == -1:
		push_warning("AnomalySound '%s': el bus '%s' no existe; se usa Master." % [name, audio_bus])
		_player.bus = &"Master"
	else:
		_player.bus = audio_bus
	_player.finished.connect(_on_player_finished)
	object.add_child(_player)

	if autoplay_delay > 0.0:
		_start_timer(autoplay_delay)
	else:
		_play()


func _on_deactivate() -> void:
	if is_instance_valid(_timer):
		_timer.stop()
	_free_player()


# Empieza a sonar (desde el principio). Si aún no está en el árbol, sonará al entrar.
func _play() -> void:
	if not is_active or not is_instance_valid(_player):
		return
	if _player.is_inside_tree():
		_player.play()
	else:
		_player.autoplay = true


func _on_player_finished() -> void:
	if not is_active:
		return
	if loop:
		_play()
	elif repeat_interval > 0.0:
		_start_timer(repeat_interval)


func _on_timer_timeout() -> void:
	# Guarda: el temporizador pudo dispararse justo tras desactivar.
	if not is_active:
		return
	_play()


func _start_timer(seconds: float) -> void:
	if is_instance_valid(_timer) and _timer.is_inside_tree():
		_timer.start(seconds)
	else:
		# Sin temporizador utilizable (nodo fuera del árbol): suena ya, sin esperar.
		_play()


# Para y libera el reproductor si existe (el target puede haberse liberado ya).
func _free_player() -> void:
	if is_instance_valid(_player):
		_player.stop()
		if _player.finished.is_connected(_on_player_finished):
			_player.finished.disconnect(_on_player_finished)
		_player.queue_free()
	_player = null
