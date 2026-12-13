class_name AnomalyLight
extends Anomaly
## Anomalía "luz": al activarse, una luz parpadea, cambia de color o se apaga.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - El target debe ser (o contener) una Light3D (OmniLight3D, SpotLight3D o DirectionalLight3D).
##   Lo normal es que el target sea la LÁMPARA (o la bombilla) con su colisión y que la luz sea
##   un hijo suyo:
##
##     Lampara            (StaticBody3D / CSG con use_collision)  <- target
##     ├── Pantalla       (malla)
##     └── OmniLight3D    <- se encuentra sola
##
##   IMPORTANTE: el jugador marca la anomalía mirando al TARGET (su colisión), no a la luz, que
##   no tiene colisión. Si el target fuera la propia Light3D sin colisión, sería imposible
##   marcarla: en ese caso pon como target la lámpara y asigna la luz en "light".
## - QUÉ LUZ SE USA: la asignada en "light" si la hay; si no, el propio target si es una Light3D;
##   si no, la primera Light3D que haya dentro del target (buscando en todos sus hijos).
##   Si no se encuentra ninguna, se avisa y la anomalía no hace nada.
## - "mode":
##     FLICKER:      la luz parpadea de forma irregular, como un fallo eléctrico.
##     CHANGE_COLOR: la luz toma el color "new_color".
##     TURN_OFF:     la luz se apaga (light_energy = 0). No se usa visible = false porque, si la
##                   luz tuviera hijos (p. ej. la malla de la bombilla), también se ocultarían.
##                   OJO: si la bombilla tiene un material emisivo, seguirá brillando; eso se
##                   cambia aparte (p. ej. con una AnomalyColor en otra lámpara).
## - Peligrosa o inofensiva según "is_dangerous":
##     inofensiva: una lámpara apagada o encendida con otro tono (alguien cambió la bombilla).
##     peligrosa:  una luz que parpadea sola, una lámpara que da luz roja.
##
## Al desactivarse se restauran EXACTAMENTE light_energy, light_color y visible originales
## (se guardan al activar). Activar dos veces seguidas no vuelve a guardar el estado cambiado.
##
## Compatible con mark_feedback.gd: al acertar, este llama a deactivate() (aquí se restaura
## la luz y se para el parpadeo) y después oculta el target, con la luz dentro si es hija suya.

enum Mode { FLICKER, CHANGE_COLOR, TURN_OFF }

## Luz a modificar. Vacío = el target si es una Light3D o la primera Light3D dentro de él.
@export var light: Light3D
## Qué le pasa a la luz al activarse.
@export var mode: Mode = Mode.FLICKER
## Color que toma la luz en el modo CHANGE_COLOR.
@export var new_color: Color = Color(1, 0.1, 0.1)
## Parpadeos por segundo, aproximadamente (modo FLICKER). El ritmo real varía al azar.
@export_range(0.5, 60.0, 0.5) var flicker_speed: float = 12.0
## Energía de la luz en los "apagones" del parpadeo, como fracción de la original (0 = apagada).
@export_range(0.0, 1.0, 0.05) var flicker_min_energy: float = 0.0

# Probabilidad de que, tras un parpadeo, la luz se quede un rato largo estable.
const LONG_PAUSE_CHANCE: float = 0.15

# Luz modificada y su estado original, para restaurarlo tal cual al desactivar.
var _active_light: Light3D = null
var _original_energy: float = 1.0
var _original_color: Color = Color.WHITE
var _original_visible: bool = true
var _has_saved_state: bool = false

# Estado del parpadeo: segundos hasta el siguiente cambio y si ahora está en un "apagón".
var _flicker_timer: float = 0.0
var _is_dim: bool = false


func _ready() -> void:
	super._ready()
	# El parpadeo solo corre mientras la anomalía está activa en modo FLICKER.
	set_process(false)


func _on_activate() -> void:
	# Si ya está aplicada no se vuelve a guardar (se guardaría el estado cambiado como "original").
	if _has_saved_state:
		return
	var found: Light3D = _find_light()
	if found == null:
		push_warning("AnomalyLight '%s': no se ha encontrado ninguna Light3D (asigna 'light' o pon una luz dentro del target)." % name)
		return
	_active_light = found
	_original_energy = found.light_energy
	_original_color = found.light_color
	_original_visible = found.visible
	_has_saved_state = true

	match mode:
		Mode.FLICKER:
			_is_dim = false
			_flicker_timer = 0.0
			set_process(true)
		Mode.CHANGE_COLOR:
			found.light_color = new_color
		Mode.TURN_OFF:
			found.light_energy = 0.0


func _on_deactivate() -> void:
	set_process(false)
	if not _has_saved_state:
		return
	if is_instance_valid(_active_light):
		_active_light.light_energy = _original_energy
		_active_light.light_color = _original_color
		_active_light.visible = _original_visible
	_active_light = null
	_has_saved_state = false
	_is_dim = false


func _process(delta: float) -> void:
	if not is_instance_valid(_active_light):
		# La luz se ha liberado (p. ej. al descargar la planta): no hay nada que parpadear.
		set_process(false)
		return
	_flicker_timer -= delta
	if _flicker_timer > 0.0:
		return
	_flicker_step()


# Cambia entre "encendida" y "apagón" y elige al azar cuánto dura el nuevo estado.
# Los tiempos irregulares (y alguna pausa larga) hacen que parezca un fallo eléctrico.
func _flicker_step() -> void:
	var base: float = 1.0 / maxf(flicker_speed, 0.01)
	_is_dim = not _is_dim
	if _is_dim:
		_active_light.light_energy = _original_energy * flicker_min_energy
		# Los apagones son cortos.
		_flicker_timer = base * randf_range(0.2, 1.0)
	else:
		# Al volver, la intensidad no siempre es la misma.
		_active_light.light_energy = _original_energy * randf_range(0.8, 1.0)
		_flicker_timer = base * randf_range(0.3, 2.0)
		if randf() < LONG_PAUSE_CHANCE:
			# A veces aguanta un rato estable antes de volver a fallar.
			_flicker_timer = base * randf_range(4.0, 12.0)


# Luz a usar: la asignada, el propio target si es una luz o la primera Light3D dentro de él.
func _find_light() -> Light3D:
	if is_instance_valid(light):
		return light
	var object: Node3D = get_target()
	if not is_instance_valid(object):
		return null
	return _find_light_in(object)


# Busca recursivamente la primera Light3D en node y sus hijos (sin entrar en este nodo Anomaly).
func _find_light_in(node: Node) -> Light3D:
	if node == self:
		return null
	if node is Light3D:
		return node as Light3D
	for child: Node in node.get_children():
		var result: Light3D = _find_light_in(child)
		if result != null:
			return result
	return null
