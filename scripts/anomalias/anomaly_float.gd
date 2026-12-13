class_name AnomalyFloat
extends Anomaly
## Anomalía "objeto flotando": al activarse, el objeto (target) sube despacio, se queda
## suspendido en el aire subiendo y bajando un poco (bob) y balanceándose sobre sí mismo.
##
## CÓMO SE USA
## - Como cualquier Anomaly: un nodo con este script dentro de "Anomalias" de la planta,
##   con "target" apuntando al objeto (ver la cabecera de anomaly.gd).
## - "float_height": metros que sube. La subida es vertical en el MUNDO (arriba es arriba
##   aunque el objeto esté girado o su padre esté rotado/escalado). Tarda "rise_time" segundos,
##   con arranque y frenada suaves.
## - "bob_amplitude" / "bob_speed": sube y baja "bob_amplitude" metros, "bob_speed" veces por
##   segundo (Hz = ciclos por segundo).
## - "sway_degrees" / "sway_speed": balanceo máximo en grados para cada eje LOCAL del objeto
##   (X, Y, Z) y ciclos por segundo. Cada eje usa una fase y un ritmo un poco distintos para que
##   el movimiento no parezca mecánico. Pon 0 en un eje para que no gire en él.
## - "random_phase": cada objeto empieza el ciclo en un punto al azar, así varios objetos
##   flotando no se mueven sincronizados.
## - Peligrosa o inofensiva según "is_dangerous":
##     peligrosa:  una silla, un libro o una taza flotando en el aire.
##     inofensiva: casi nunca es creíble; como mucho un globo de helio que la familia dejó
##                 suelto (y aun así conviene que sea un objeto que de verdad flote).
##
## COLISIÓN Y MARCADO
## El objeto se mueve cambiando su transform, así que todo lo que cuelga de él (su StaticBody3D
## con su CollisionShape3D, o la colisión de un CSG con use_collision) se mueve con él y el
## rayo de marcado lo sigue encontrando en el aire. Si la colisión NO es hija del objeto (está en
## otro sitio de la escena) se quedaría abajo: ponla dentro del target. No usar con un
## RigidBody3D como target: la física y este script se pelearían por su posición.
##
## Al desactivarse el objeto vuelve EXACTAMENTE a su transform original (se guarda al activar).
## Activar dos veces seguidas no vuelve a guardarlo.
##
## Compatible con mark_feedback.gd: mientras encoge el objeto, este script sigue moviéndolo
## leyendo la escala ACTUAL en cada paso (no pisa el encogido); al terminar, mark_feedback llama
## a deactivate(), que para el movimiento y restaura el transform original.

# Desfase (radianes) y ritmo relativo de cada eje del balanceo, para que no vayan a la par.
const SWAY_PHASE_OFFSETS: Vector3 = Vector3(0.0, 2.1, 4.2)
const SWAY_RATE_FACTORS: Vector3 = Vector3(1.0, 0.77, 1.13)

## Metros que sube el objeto (en vertical del mundo).
@export_range(0.0, 5.0, 0.05) var float_height: float = 0.6
## Segundos que tarda en subir hasta float_height (0 = aparece ya arriba).
@export_range(0.0, 10.0, 0.1) var rise_time: float = 1.0
## Metros que sube y baja mientras flota.
@export_range(0.0, 1.0, 0.01) var bob_amplitude: float = 0.08
## Ciclos de subir y bajar por segundo (Hz).
@export_range(0.0, 10.0, 0.05) var bob_speed: float = 1.5
## Balanceo máximo en grados para cada eje local del objeto (X, Y, Z).
@export var sway_degrees: Vector3 = Vector3(5.0, 0.0, 5.0)
## Ciclos de balanceo por segundo (Hz).
@export_range(0.0, 10.0, 0.05) var sway_speed: float = 1.0
## true = cada objeto empieza el ciclo en un punto al azar (no flotan sincronizados).
@export var random_phase: bool = true

# Objeto que flota y su transform original (relativo a su padre). Se guardan al activar.
var _floating_target: Node3D = null
var _original_transform: Transform3D = Transform3D.IDENTITY
var _original_rotation: Quaternion = Quaternion.IDENTITY
var _has_saved_transform: bool = false

# Segundos desde la activación y fase inicial (radianes) del ciclo.
var _elapsed: float = 0.0
var _phase: float = 0.0


func _ready() -> void:
	super._ready()
	# El movimiento solo corre mientras la anomalía está activa.
	set_process(false)


func _on_activate() -> void:
	# Si ya está aplicada no se vuelve a guardar (se guardaría un transform ya movido).
	if _has_saved_transform:
		return
	var object: Node3D = get_target()
	if not is_instance_valid(object):
		return
	_floating_target = object
	_original_transform = object.transform
	_original_rotation = object.transform.basis.get_rotation_quaternion()
	_has_saved_transform = true
	_elapsed = 0.0
	_phase = randf() * TAU if random_phase else 0.0
	set_process(true)


func _on_deactivate() -> void:
	set_process(false)
	if not _has_saved_transform:
		return
	if is_instance_valid(_floating_target):
		_floating_target.transform = _original_transform
	_floating_target = null
	_has_saved_transform = false


func _process(delta: float) -> void:
	if not is_instance_valid(_floating_target) or not _floating_target.is_inside_tree():
		# El objeto se ha liberado o ha salido del árbol: no hay nada que mover.
		set_process(false)
		return
	_elapsed += delta

	# 0 → 1 durante la subida, con arranque y frenada suaves. También suaviza la entrada del
	# bob y del balanceo, para que no den un salto al activarse.
	var rise: float = 1.0
	if rise_time > 0.0:
		rise = smoothstep(0.0, 1.0, _elapsed / rise_time)

	# Altura en metros del mundo: subida + bob (seno de bob_speed ciclos por segundo).
	var bob: float = sin(TAU * bob_speed * _elapsed + _phase) * bob_amplitude * rise
	var height: float = float_height * rise + bob

	# Balanceo: un seno por eje, con desfase y ritmo distintos, en grados → radianes.
	var sway: Vector3 = Vector3(
		_sway_angle(0, sway_degrees.x),
		_sway_angle(1, sway_degrees.y),
		_sway_angle(2, sway_degrees.z)
	) * rise
	# Se compone por la derecha: el balanceo es sobre los ejes propios del objeto.
	var rotation_now: Quaternion = (_original_rotation * Quaternion.from_euler(sway)).normalized()

	# Escala actual (no la guardada): mark_feedback puede estar encogiéndolo. Se reaplica en los
	# ejes propios (columnas) para no deformar el objeto.
	var axis_scale: Vector3 = _floating_target.scale
	var new_basis: Basis = Basis(rotation_now)
	new_basis.x *= axis_scale.x
	new_basis.y *= axis_scale.y
	new_basis.z *= axis_scale.z

	_floating_target.transform = Transform3D(
		new_basis, _original_transform.origin + _world_up_in_parent_space(height)
	)


# Ángulo (radianes) del balanceo para un eje: 0 = X, 1 = Y, 2 = Z.
func _sway_angle(axis: int, max_degrees: float) -> float:
	var rate: float = TAU * sway_speed * SWAY_RATE_FACTORS[axis]
	return deg_to_rad(max_degrees) * sin(rate * _elapsed + _phase + SWAY_PHASE_OFFSETS[axis])


# Desplazamiento de "height" metros hacia arriba del mundo, expresado en el espacio del padre
# (que es en el que está transform.origin). Así sube en vertical aunque el padre esté girado,
# y la distancia es en metros reales aunque el padre esté escalado.
func _world_up_in_parent_space(height: float) -> Vector3:
	var world_offset: Vector3 = Vector3.UP * height
	if _floating_target.top_level:
		# top_level: su transform ya está en espacio del mundo.
		return world_offset
	var parent: Node3D = _floating_target.get_parent_node_3d()
	if parent == null:
		return world_offset
	# Solo dirección (sin traslación): la inversa de la base del padre lleva del mundo a su espacio.
	return parent.global_basis.inverse() * world_offset
