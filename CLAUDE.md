# Anomalías

Juego de anomalías en primera persona 3D, hecho en **Godot 4** con **GDScript**.

## El juego
- Escenario: una casa de 5 plantas. El jugador empieza en su cuarto (planta 3) y tiene que llegar al garaje (planta -1) y salir.
- Cada planta es un nivel: 3 → 2 → 1 → 0 → -1 (garaje).
- En cada planta SIEMPRE hay 1 o 2 anomalías peligrosas, y puede haber también una inofensiva.
  - **Peligrosa:** algo imposible (un cuadro que te mira, un objeto flotando, una sombra sin dueño).
  - **Inofensiva:** un cambio que la familia podría haber hecho (taza movida, tele encendida, puerta entornada).
- El jugador mira un objeto y pulsa **E** para marcarlo como anomalía peligrosa.
- Para pasar de planta basta con marcar UNA anomalía peligrosa y bajar las escaleras.
- Pierde si marca algo que no es peligroso (un objeto normal o una anomalía inofensiva) o si baja sin haber marcado ninguna.
- Si pierde, vuelve a su cuarto (planta 3) y la partida empieza de cero.
- Gana si sale por la puerta del garaje.
- Las reglas exactas y los números están en la sección "Reglas de juego" de TAREAS.md.

## Estructura del proyecto
- `scripts/` → todo el código GDScript.
- `scripts/anomalias/` → un script por TIPO de anomalía (mover, ocultar, color...). Se reutilizan: las 20 anomalías del juego son objetos de la casa con uno de estos scripts.
- `scenes/prototipo/` → escenas de prueba hechas con formas simples (CSG). Las crean los agentes.
- `scenes/casa/` → la casa de verdad. **La hace Alex a mano en el editor. Los agentes NO tocan nada de esta carpeta.**
- `assets/` → modelos, texturas y sonidos. Los pone Alex.

## Normas de código
- GDScript con tipado estático (`var velocidad: float = 5.0`).
- Nombres de variables y funciones en inglés con snake_case; comentarios en español.
- Un script = una responsabilidad. Nada de scripts gigantes.
- Los valores ajustables (velocidad, sensibilidad, probabilidades, distancias) van como `@export` para que Alex pueda tocarlos desde el editor.
- No crees ni modifiques `project.godot` a mano salvo para registrar autoloads o acciones de input, y explica el cambio.
- Godot 4.8 está en el PATH como `Godot_v4.8-stable_win64_console.exe` (usa la versión `_console` para ver la salida). Antes de dar una tarea por terminada, comprueba que no hay errores de script con:
  `Godot_v4.8-stable_win64_console.exe --headless --path . --quit`

## Flujo de trabajo (obligatorio)
Para cada tarea de TAREAS.md, en orden:
1. Si la tarea está marcada **[ALEX]**, sáltala: la hace Alex. Si una tarea depende de una tarea [ALEX] que no está hecha, para y avisa.
2. Delega la tarea al subagente `creador`.
3. Pasa el resultado al subagente `revisor`.
4. Si responde CAMBIOS, devuelve la lista al `creador` y repite (máximo 3 vueltas; si no se aprueba, para y deja una nota en TAREAS.md).
5. Si responde APROBADO, llama al subagente `subidor`.
6. Marca la tarea como hecha en TAREAS.md (cambia `[ ]` por `[x]`) y pasa a la siguiente.

Nunca escribas código tú directamente: delega siempre.
