class_name AnomalyDoor
extends Anomaly
## Anomalía "puerta": al activarse, una puerta (target) aparece abierta, cerrada o entornada
## girando sobre su bisagra.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando a la puerta (ver la cabecera de anomaly.gd).
## - La puerta gira sobre el ORIGEN del target, así que ese origen tiene que estar en la
##   bisagra. Lo más cómodo es montar la puerta así y poner como target el nodo "Puerta":
##
##     Puerta                  (Node3D, colocado justo en la bisagra) <- target
##     └── Hoja                (malla/CSG desplazada media anchura, p. ej. X = 0.45)
##         └── colisión        (StaticBody3D + CollisionShape3D, o CSG con use_collision)
##
##   La colisión debe estar DENTRO del target para que gire con la puerta y el jugador
##   pueda seguir mirándola y marcarla con E esté abierta o cerrada.
## - "hinge_axis" es el eje de la bisagra en los ejes propios de la puerta (normalmente
##   Vector3.UP, una bisagra vertical). Se normaliza; si es cero, avisa y no hace nada.
## - "open_angle_degrees" es cuánto gira la puerta, en grados, desde como está en la escena:
##     "aparece abierta":  en la escena está cerrada y la anomalía la abre (p. ej. 90).
##     "aparece cerrada":  en la escena está abierta y la anomalía la cierra con un ángulo
##                         NEGATIVO (p. ej. -90 si en la escena está abierta 90 grados).
##     El signo decide hacia qué lado gira: si abre hacia el lado que no toca, cambia el signo.
## - Peligrosa o inofensiva según "is_dangerous":
##     inofensiva: puerta entornada, un ángulo pequeño (p. ej. 15).
##     peligrosa:  algo imposible (la puerta del armario abierta de par en par que estaba
##                 cerrada con llave, una puerta girada al revés: 180...).
## - "animate": false = la puerta ya está en su nueva posición al activarse (lo normal, la
##   anomalía se activa al cargar la planta); true = gira suavemente en "open_duration"
##   segundos (útil si la anomalía se activa mientras el jugador mira).
## - Al desactivarse se para cualquier giro en curso y la puerta vuelve EXACTAMENTE a su
##   transform original (se guarda al activar). Activar dos veces seguidas no acumula el giro.

## Grados que gira la puerta sobre la bisagra (negativo = hacia el otro lado / cerrar).
@export var open_angle_degrees: float = 90.0
## Eje de la bisagra en los ejes propios de la puerta (se normaliza).
@export var hinge_axis: Vector3 = Vector3.UP
## true = gira suavemente al activarse; false = cambio instantáneo.
@export var animate: bool = false
## Duración del giro en segundos (solo si "animate" está activado).
@export_range(0.05, 5.0, 0.05) var open_duration: float = 0.4

# Puerta girada y su transform original (relativo a su padre). Se guardan al activar.
var _door: Node3D = null
var _original_transform: Transform3D = Transform3D.IDENTITY
var _has_saved_transform: bool = false
# Giro animado en curso (si lo hay).
var _tween: Tween = null


func _on_activate() -> void:
	# Si ya está girada no se vuelve a guardar ni a girar (evita acumular el giro).
	if _has_saved_transform:
		return
	var object: Node3D = get_target()
	if object == null:
		return
	if hinge_axis.is_zero_approx():
		push_warning("AnomalyDoor '%s': hinge_axis es cero; la puerta no se mueve." % name)
		return
	_door = object
	_original_transform = object.transform
	_has_saved_transform = true

	if animate and object.is_inside_tree():
		# El Tween pertenece a la puerta: si la planta se descarga a mitad, muere con ella.
		_tween = object.create_tween()
		_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tween.tween_method(_apply_progress, 0.0, 1.0, open_duration)
	else:
		_apply_progress(1.0)


func _on_deactivate() -> void:
	_kill_tween()
	if not _has_saved_transform:
		return
	if is_instance_valid(_door):
		_door.transform = _original_transform
	_door = null
	_has_saved_transform = false


# Pone la puerta girada la fracción "progress" (0 = como en la escena, 1 = ángulo completo).
# Solo toca la orientación: el origen (la bisagra) no se mueve y se mantiene la escala ACTUAL
# de la puerta, para no pelearse con otros efectos que la escalen (p. ej. mark_feedback.gd).
func _apply_progress(progress: float) -> void:
	if not is_instance_valid(_door) or not _has_saved_transform:
		_kill_tween()
		return
	var turn: Basis = Basis(hinge_axis.normalized(), deg_to_rad(open_angle_degrees) * progress)
	var orientation: Basis = Basis(_original_transform.basis.get_rotation_quaternion())
	# Giro en los ejes propios de la puerta (multiplicar por la derecha).
	var rotated: Basis = orientation * turn
	# Reaplica la escala en los ejes propios (columnas) para no meter cizalla.
	var axis_scale: Vector3 = _door.transform.basis.get_scale()
	rotated.x *= axis_scale.x
	rotated.y *= axis_scale.y
	rotated.z *= axis_scale.z
	_door.transform.basis = rotated


# Para el giro animado si sigue en marcha.
func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
