# Tareas

Las tareas marcadas **[ALEX]** las hace Alex en el editor de Godot. Los agentes se las saltan.

## Reglas de juego
- Plantas en orden: 3 (cuarto, inicio) → 2 → 1 → 0 → -1 (garaje, final). Son 5 niveles.
- Hay 20 anomalías peligrosas y 8 inofensivas repartidas por la casa. Ninguna se repite en la misma partida.
- Al entrar en una planta:
  - Se activan 1 o 2 anomalías peligrosas de esa planta (probabilidad de que sean 2: 35 %, ajustable).
  - Puede activarse además 1 inofensiva (probabilidad: 40 %, ajustable).
- Marcar: el jugador mira un objeto a menos de 6 m (ajustable) y pulsa **E**.
  - Si es una anomalía peligrosa activa → acierto: la anomalía se desvanece con un sonido y la planta queda "superada". Con una basta, aunque haya dos.
  - Si es una anomalía inofensiva o un objeto normal → fallo.
- Bajar las escaleras (o salir por la puerta en el garaje):
  - Con la planta superada → pasa a la siguiente planta.
  - Sin haber marcado ninguna → fallo.
- Fallo → fundido a negro y vuelta al cuarto (planta 3). La partida empieza de cero.
- Superar el garaje (planta -1) y salir por la puerta → victoria.

## Fase 0: preparación
- [x] [ALEX] Instalar Godot 4 (versión estándar, no la .NET).
- [x] [ALEX] Crear el proyecto de Godot dentro de la carpeta `mi-juego` (renderer Forward+) y hacer commit.

## Fase 1: base
- [x] Revisar el `.gitignore` (debe ignorar `.godot/` y `/android/`; los archivos `.import` SÍ se suben; si no existe, crearlo) y crear la estructura de carpetas de CLAUDE.md con un `.gitkeep` en cada una.
- [x] Controlador del jugador en primera persona (`CharacterBody3D`): movimiento WASD, cámara con ratón, gravedad, sin salto. Velocidad y sensibilidad como `@export`. Ratón capturado al jugar, liberado con Escape. Registrar las acciones de input en `project.godot`.
- [x] Punto de mira: un pequeño punto en el centro de la pantalla que cambia de aspecto cuando el jugador apunta a algo marcable dentro de la distancia.
- [x] Escena de prueba `scenes/prototipo/planta_prueba.tscn` hecha con CSG: una habitación con varios muebles simples (cajas y cilindros), escaleras de bajada con un `Area3D` como zona de salida y un `Marker3D` llamado `Inicio`. Incluye al jugador.

## Fase 2: sistema de juego
- [x] `GameManager` como autoload: planta actual, anomalías activas de la planta, si la planta está superada, anomalías ya usadas en la partida; gestiona acierto, fallo, victoria y reinicio. Probabilidades como `@export`.
- [x] Clase base `Anomaly` (`scripts/anomalias/anomaly.gd`) con `activate()`, `deactivate()` y `@export var is_dangerous: bool = true`. Cada planta tiene un nodo `Anomalias` con sus anomalías como hijos; al entrar en la planta, el GameManager elige cuáles activar según las reglas de juego.
- [x] Sistema de marcado: `RayCast3D` desde la cámara del jugador; al pulsar E (registrar la acción `marcar`) detecta qué objeto se marca y avisa al GameManager. Los objetos marcables necesitan colisión: documentar en un comentario cómo preparar un objeto para que se pueda marcar.
- [x] Respuesta al acertar: la anomalía marcada se desvanece (fundido del material o escala a cero) y suena un sonido (que elija Alex; dejar un `@export` para él).
- [x] Zona de salida: script para el `Area3D` de las escaleras de bajada. Al entrar el jugador, el GameManager decide acierto o fallo según si la planta está superada.
- [x] Transición entre plantas: fundido a negro, cargar la escena de la planta siguiente (o la del cuarto si falla) y colocar al jugador en su `Inicio`.
- [x] Cartel de planta: un `Label3D` en cada planta que muestre el número de planta actual (sin HUD en pantalla).

## Fase 3: tipos de anomalía (scripts reutilizables)
Cada uno hereda de `Anomaly`, se aplica a cualquier objeto desde el editor y sirve tanto para peligrosas como para inofensivas (según `is_dangerous`). Todos sus valores como `@export`.
- [x] `anomaly_move`: el objeto aparece desplazado.
- [x] `anomaly_hide`: el objeto desaparece.
  - Nota (revisor): si se oculta todo el target no se puede apuntar a él. Ocultar solo la parte visual y dejar la colisión activa (opción por defecto), con un `@export` opcional `hidden_part: Node3D` para ocultar una pieza de un conjunto. Documentarlo en el script.
- [ ] `anomaly_color`: el objeto cambia de color o de material.
- [ ] `anomaly_rotate`: el objeto aparece girado.
- [ ] `anomaly_scale`: el objeto es más grande o más pequeño.
- [ ] `anomaly_light`: una luz parpadea, cambia de color o se apaga.
- [ ] `anomaly_duplicate`: aparece una copia del objeto.
- [ ] `anomaly_door`: una puerta aparece abierta o cerrada.
- [ ] `anomaly_sound`: suena un sonido (un `AudioStreamPlayer3D`). Como no se puede mirar un sonido, se marca mirando su fuente (radio, tele...).
- [ ] `anomaly_follow`: el objeto gira lentamente para mirar al jugador.
- [ ] `anomaly_float`: el objeto flota y se balancea en el aire.
- [ ] `anomaly_swap`: el objeto se sustituye por otro modelo (Alex elige cuál).
- [ ] Poner en `planta_prueba.tscn` varias anomalías de prueba, peligrosas e inofensivas, para probar el sistema completo.

## Fase 4: menús
- [ ] Menú principal: Jugar y Salir.
- [ ] Pantalla de victoria al salir del garaje, con botón para volver al menú.
- [ ] Menú de pausa con Escape: Continuar, sensibilidad del ratón y Salir al menú.

## Fase 5: la casa (Alex)
- [ ] [ALEX] Construir las 5 plantas en `scenes/casa/` (planta_3, planta_2, planta_1, planta_0, planta_-1) siguiendo la estructura de `planta_prueba.tscn`.
- [ ] [ALEX] Repartir por la casa las 20 anomalías peligrosas y las 8 inofensivas usando los scripts de la Fase 3 (cada planta necesita al menos 2 peligrosas para poder activar 2).
- [ ] [ALEX] Probar el juego entero y apuntar aquí debajo lo que haya que cambiar.
