class_name FloorLevel
extends Node3D
## Raíz de la escena de una planta. Al cargarse, registra sus anomalías en el GameManager
## para que elija y active las de esta visita.
##
## CÓMO SE USA
## - Poner este script en el nodo raíz de la escena de la planta y ajustar floor_number
##   (3, 2, 1, 0 o -1).
## - La planta debe tener un hijo directo llamado "Anomalias" con los nodos Anomaly
##   (ver scripts/anomalias/anomaly.gd).
##
## Quién llama a enter_floor():
## - En partida normal lo hace el GameManager (start_game() o try_exit()) ANTES de cargar la
##   escena; quien carga las escenas escucha floor_changed y carga esta planta. Aquí NO se
##   vuelve a llamar a enter_floor(), para no emitir floor_changed dos veces.
## - Si la escena se lanza suelta desde el editor (F6), la partida aún no ha empezado: entonces
##   se llama a GameManager.start_game(floor_number), que emite floor_changed una sola vez.
##   El cargador de escenas debe ignorar floor_changed si la planta pedida ya es la escena actual.

## Nombre del nodo hijo que contiene las anomalías de la planta.
const ANOMALIES_NODE: String = "Anomalias"

## Número de esta planta (uno de GameManager.FLOORS: 3, 2, 1, 0, -1).
@export var floor_number: int = 3


func _ready() -> void:
	if not GameManager.is_playing():
		# Escena lanzada directamente para probarla: empieza la partida en esta planta.
		GameManager.start_game(floor_number)
	elif GameManager.current_floor != floor_number:
		push_warning("FloorLevel: la escena es la planta %d pero el GameManager está en la %d." \
				% [floor_number, GameManager.current_floor])

	var anomalies: Node = get_node_or_null(ANOMALIES_NODE)
	if anomalies == null:
		push_warning("FloorLevel: la planta %d no tiene un nodo '%s'." % [floor_number, ANOMALIES_NODE])
		return
	GameManager.register_floor_anomalies_from(anomalies)
