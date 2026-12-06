# Respuestas reales de la demo (3 buenas y 1 fallida con mejora)

Capturadas el **6 de diciembre de 2026** contra la instancia desplegada (`http://3.227.18.191/`, instancia `i-02569431925a36c13` del stack `gtn-equipo-8`; ese mismo día el primer deploy desde Jenkins reemplazó la instancia, ver `iac/main.yaml` → `AmiId`),
con `POST /api/chat` en la sesión `demo-sustentacion-20261206`. Son las salidas **reales** del modelo
(qwen2.5:1.5b-instruct en Ollama), copiadas del JSON sin editar. El mismo turno queda en el
historial: `GET /api/historial/demo-sustentacion-20261206` devuelve los 8 mensajes (4 preguntas y 4 respuestas).

## Respuesta buena 1 — fechas de inscripción

**Pregunta:** ¿Hasta cuándo puedo inscribirme?

**Respuesta:** La inscripción para el semestre 2026-2 abre el 15 de abril y cierra el 30 de mayo.

| Campo | Valor |
|---|---|
| Fuentes recuperadas | faq-016, faq-001, faq-002 |
| Puntaje de recuperación | 0.5485 |
| Proveedor | `ollama` |
| Latencia | 25.8 s |
| Tokens (entrada/salida) | 412 / 33 |

**Por qué es buena:** responde solo con datos de la FAQ recuperada, sin agregar fechas ni montos que no estén en la base.

## Respuesta buena 2 — costo del semestre (paráfrasis vale → cuesta)

**Pregunta:** ¿Cuánto vale el semestre?

**Respuesta:** El semestre ordinario para pregrado cuesta 4.850.000 pesos y para posgrado, 6.200.000 pesos.

| Campo | Valor |
|---|---|
| Fuentes recuperadas | faq-003, faq-001, faq-004, faq-005, faq-007 |
| Puntaje de recuperación | 1.0 |
| Proveedor | `ollama` |
| Latencia | 21.0 s |
| Tokens (entrada/salida) | 638 / 41 |

**Por qué es buena:** responde solo con datos de la FAQ recuperada, sin agregar fechas ni montos que no estén en la base.

## Respuesta buena 3 — homologación (variante homologo → homologación)

**Pregunta:** ¿Cómo homologo materias de otro programa?

**Respuesta:** Para homologar materias de otro programa, debes presentar el certificado de notas y los programas de las materias aprobadas en la secretaría académica. El comité de homologación responde en un plazo de 10 días hábiles.

| Campo | Valor |
|---|---|
| Fuentes recuperadas | faq-006, faq-008, faq-018, faq-007, faq-010 |
| Puntaje de recuperación | 1.0 |
| Proveedor | `ollama` |
| Latencia | 23.2 s |
| Tokens (entrada/salida) | 628 / 60 |

**Por qué es buena:** responde solo con datos de la FAQ recuperada, sin agregar fechas ni montos que no estén en la base.

## Respuesta fallida y su mejora — cafetería (fuera de la base)

**Pregunta:** ¿Tienen cafetería en el campus?

**Respuesta:** No tengo esa información en la base del programa. Escríbenos a admisiones@programa.edu.co y te respondemos.

| Campo | Valor |
|---|---|
| Fuentes recuperadas | — (guardarraíl: no se llamó al modelo) |
| Puntaje de recuperación | 0.0 |
| Proveedor | `ninguno` |
| Latencia | 0.0 s |
| Tokens (entrada/salida) | 0 / 0 |

**Por qué fue una falla y cómo se mejoró.** En la primera versión (antes del PR #17) la palabra
*campus* aparecía en la **respuesta** de otra FAQ, el recuperador le daba un puntaje ≈ 1,0, se llamaba al
modelo y este inventaba una cafetería. La mejora fue exigir que, si la consulta trae vocabulario que no
existe en la base, la coincidencia toque la **pregunta** de la FAQ. Resultado real de hoy: puntaje 0,0,
no se invoca el modelo (42 ms frente a unos 20–26 s), se devuelve el mensaje fijo y la pregunta
queda en `SinRespuesta` para que el asistente la convierta en FAQ desde `/admin`.

## JSON crudo

```json
{"costo_usd": 0.0, "fuentes": [{"id": "faq-016", "pregunta": "¿Cuándo salen los resultados de admisión?"}, {"id": "faq-001", "pregunta": "¿Cuándo abre la inscripción?"}, {"id": "faq-002", "pregunta": "¿Cuáles son los requisitos de admisión?"}], "latencia_ms": 25757, "proveedor": "ollama", "puntaje": 0.5485, "respuesta": "La inscripción para el semestre 2026-2 abre el 15 de abril y cierra el 30 de mayo.", "sesion": "demo-sustentacion-20261206", "tokens": {"entrada": 412, "salida": 33}, "pregunta": "¿Hasta cuándo puedo inscribirme?"}
{"costo_usd": 0.0, "fuentes": [{"id": "faq-003", "pregunta": "¿Cuánto cuesta el semestre?"}, {"id": "faq-001", "pregunta": "¿Cuándo abre la inscripción?"}, {"id": "faq-004", "pregunta": "¿Hay becas o descuentos?"}, {"id": "faq-005", "pregunta": "¿Cuál es el calendario académico?"}, {"id": "faq-007", "pregunta": "¿Cuánto dura el programa?"}], "latencia_ms": 20967, "proveedor": "ollama", "puntaje": 1.0, "respuesta": "El semestre ordinario para pregrado cuesta 4.850.000 pesos y para posgrado, 6.200.000 pesos.", "sesion": "demo-sustentacion-20261206", "tokens": {"entrada": 638, "salida": 41}, "pregunta": "¿Cuánto vale el semestre?"}
{"costo_usd": 0.0, "fuentes": [{"id": "faq-006", "pregunta": "¿Cómo hago la homologación de materias?"}, {"id": "faq-008", "pregunta": "¿Qué modalidad tiene el programa?"}, {"id": "faq-018", "pregunta": "¿Qué pasa si pierdo una materia?"}, {"id": "faq-007", "pregunta": "¿Cuánto dura el programa?"}, {"id": "faq-010", "pregunta": "¿Cómo contacto al coordinador del programa?"}], "latencia_ms": 23182, "proveedor": "ollama", "puntaje": 1.0, "respuesta": "Para homologar materias de otro programa, debes presentar el certificado de notas y los programas de las materias aprobadas en la secretaría académica. El comité de homologación responde en un plazo de 10 días hábiles.", "sesion": "demo-sustentacion-20261206", "tokens": {"entrada": 628, "salida": 60}, "pregunta": "¿Cómo homologo materias de otro programa?"}
{"costo_usd": 0.0, "fuentes": [], "latencia_ms": 42, "proveedor": "ninguno", "puntaje": 0.0, "respuesta": "No tengo esa información en la base del programa. Escríbenos a admisiones@programa.edu.co y te respondemos.", "sesion": "demo-sustentacion-20261206", "tokens": {"entrada": 0, "salida": 0}, "pregunta": "¿Tienen cafetería en el campus?"}
```
