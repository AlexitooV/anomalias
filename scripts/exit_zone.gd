class_name ExitZone
extends Area3D
## Zona de salida de una planta: al entrar el jugador, avisa al GameManager con try_exit(),
## que decide si pasa de planta (planta superada), si falla (no ha marcado ninguna anomalía
## peligrosa) o si gana (planta -1, el garaje).
##
## CÓMO SE USA (en las plantas de Alex)
## - Añadir un Area3D al final de las escaleras de bajada, con un CollisionShape3D hijo que
##   cubra el paso (el jugador tiene que atravesarlo sí o sí para bajar).
## - Asignarle este script. No hace falta conectar señales a mano.
## - En la planta -1 (garaje) se pone igual, pero en la puerta de salida del garaje:
##   el GameManager sabe que es la última planta y, si está superada, da la victoria.
## - El jugador está en la capa de colisión 1; player_layer debe coincidir con ella.
##
## Solo se dispara una vez por instancia: al cambiar de planta se carga otra escena con su
## propia zona de salida.

## Capa de colisión (1-32) en la que está el jugador. Se añade a la máscara de esta zona.
@export_range(1, 32) var player_layer: int = 1

## Si ya se ha avisado al GameManager (evita llamar a try_exit() más de una vez).
var _triggered: bool = false


func _ready() -> void:
	monitoring = true
	set_collision_mask_value(player_layer, true)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _triggered or not (body is Player):
		return
	_triggered = true
	# Diferido: try_exit() emite floor_changed (o game_failed/game_won) en el acto, y quien
	# cambie de escena al recibirlo no puede hacerlo dentro de una señal de física.
	GameManager.try_exit.call_deferred()
