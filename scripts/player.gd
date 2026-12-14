class_name Player
extends CharacterBody3D
## Controlador del jugador en primera persona: WASD, cámara con ratón y gravedad (sin salto).

## Velocidad de movimiento en m/s.
@export var move_speed: float = 3.5
## Sensibilidad del ratón (radianes por píxel movido).
@export var mouse_sensitivity: float = 0.0025
## Ángulo máximo para mirar arriba/abajo, en grados.
@export_range(0.0, 89.0) var max_pitch_degrees: float = 85.0
## Rapidez con la que acelera y frena (más alto = más brusco).
@export var acceleration: float = 12.0

## Grupo en el que se registra el jugador (lo usan el menú de pausa y anomaly_follow).
const GROUP: StringName = &"player"

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	add_to_group(GROUP)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	# Escape lo gestiona el menú de pausa (autoload PauseMenu): libera el ratón al pausar y lo
	# captura al continuar. Mientras está en pausa el jugador no recibe input.
	# Si el ratón se ha soltado por otro motivo (p. ej. al cambiar de ventana), un clic lo
	# vuelve a capturar.
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		# screen_relative no depende del escalado de la ventana.
		rotate_y(-motion.screen_relative.x * mouse_sensitivity)
		camera.rotate_x(-motion.screen_relative.y * mouse_sensitivity)
		var max_pitch: float = deg_to_rad(max_pitch_degrees)
		camera.rotation.x = clampf(camera.rotation.x, -max_pitch, max_pitch)


func _physics_process(delta: float) -> void:
	# Gravedad (no hay salto).
	if not is_on_floor():
		velocity += get_gravity() * delta

	var input_dir: Vector2 = Input.get_vector(
		"mover_izquierda", "mover_derecha", "mover_adelante", "mover_atras")
	# Dirección relativa a hacia dónde mira el jugador (solo en el plano horizontal).
	var direction: Vector3 = transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
	direction.y = 0.0
	direction = direction.normalized()

	var target: Vector3 = direction * move_speed
	var weight: float = clampf(acceleration * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)

	move_and_slide()
