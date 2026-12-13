class_name FloorSign
extends Label3D
## Cartel 3D que muestra el número de la planta actual (no hay HUD en pantalla).
##
## CÓMO SE USA
## - Añadir un Label3D con este script en cualquier parte de la escena de la planta,
##   normalmente pegado a una pared (separado unos centímetros para evitar z-fighting).
## - El número se toma del FloorLevel ancestro (su floor_number). Si no hay ninguno,
##   se usa GameManager.current_floor y se refresca con la señal floor_changed.
## - Tamaño, nitidez y orientación se ajustan con las propiedades propias de Label3D
##   (font_size, pixel_size, billboard, modulate...) desde el inspector.

## Formato del texto; %d se sustituye por el número de planta.
@export var text_format: String = "Planta %d"
## Texto para el garaje (planta -1). Si se deja vacío, se usa text_format también ahí.
@export var garage_text: String = ""

## Número de la planta del garaje.
const GARAGE_FLOOR: int = -1


func _ready() -> void:
	var floor_level: FloorLevel = _find_floor_level()
	if floor_level != null:
		_update_text(floor_level.floor_number)
		return

	# Sin FloorLevel: se sigue al GameManager. Este nodo puede estar listo antes de que
	# se llame a enter_floor(), así que también se escucha floor_changed para refrescar.
	_update_text(GameManager.current_floor)
	GameManager.floor_changed.connect(_update_text)


## Pone en el cartel el texto de la planta indicada.
func _update_text(floor_number: int) -> void:
	if floor_number == GARAGE_FLOOR and not garage_text.is_empty():
		text = garage_text
	elif text_format.contains("%d"):
		text = text_format % floor_number
	else:
		# Formato sin %d: se añade el número al final para no dar error.
		text = "%s %d" % [text_format, floor_number]


# Busca el FloorLevel más cercano subiendo por el árbol; null si no hay ninguno.
func _find_floor_level() -> FloorLevel:
	var node: Node = get_parent()
	while node != null:
		if node is FloorLevel:
			return node as FloorLevel
		node = node.get_parent()
	return null
