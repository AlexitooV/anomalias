\# Anomalías



Juego de anomalías. Motor y lenguaje: POR DECIDIR (se completará aquí).



\## Flujo de trabajo (obligatorio)

Para cada tarea de TAREAS.md, en orden:

1\. Delega la tarea al subagente `creador`.

2\. Pasa el resultado al subagente `revisor`.

3\. Si responde CAMBIOS, devuelve la lista al `creador` y repite (máximo 3 vueltas; si no se aprueba, para y deja una nota en TAREAS.md).

4\. Si responde APROBADO, llama al subagente `subidor`.

5\. Marca la tarea como hecha en TAREAS.md y pasa a la siguiente.



Nunca escribas código tú directamente: delega siempre.

