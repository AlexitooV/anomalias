class_name Crosshair
extends Control
## Punto de mira: un punto pequeño en el centro de la pantalla.
## Cambia de tamaño y color cuando el AimRay apunta a algo marcable.

## Rayo de la cámara que dice si se apunta a algo marcable.
@export var aim_ray: AimRay
## Radio del punto en reposo, en píxeles.
@export var normal_radius: float = 2.5
## Color del punto en reposo.
@export var normal_color: Color = Color(1.0, 1.0, 1.0, 0.6)
## Radio del punto al apuntar a algo marcable, en píxeles.
@export var highlight_radius: float = 4.5
## Color del punto al apuntar a algo marcable.
@export var highlight_color: Color = Color(1.0, 1.0, 1.0, 1.0)

var _is_highlighted: bool = false


func _ready() -> void:
	# El punto de mira no debe robar clics del ratón.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	var highlighted: bool = aim_ray != null and aim_ray.is_aiming_at_markable()
	# Solo se redibuja cuando cambia el estado.
	if highlighted != _is_highlighted:
		_is_highlighted = highlighted
		queue_redraw()


func _draw() -> void:
	var radius: float = highlight_radius if _is_highlighted else normal_radius
	var color: Color = highlight_color if _is_highlighted else normal_color
	draw_circle(size / 2.0, radius, color, true, -1.0, true)
