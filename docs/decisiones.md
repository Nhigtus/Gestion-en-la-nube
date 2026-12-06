# Decisiones de arquitectura (Nota 2)

Cada decisión nace de una historia o requisito no funcional. Se revisa contra los 6 pilares al final.

| # | Decisión | Alternativas | Elegida | Por qué | Pilar asociado | Historia |
|---|---|---|---|---|---|---|
| 1 | Cómputo de la API | ECS Fargate 24/7 · EC2 24/7 · Lambda | **Lambda + API Gateway HTTP API** | Pago por invocación (~USD 0 con 10k consultas), escala sola y no hay servidor que parchear. 24/7 en EC2 cuesta ~USD 7,6/mes sólo de instancia | Optimización de costos · Excelencia operativa | HU-01, HU-03 |
| 2 | Modelo de lenguaje | Bedrock (Nova Micro / Claude Haiku) · contenedor con modelo local | **Ollama + qwen2.5:1.5b-instruct en la EC2**, con `PROVEEDOR_LLM` intercambiable | Bedrock está **denegado** en la cuenta del laboratorio (`bedrock:InvokeModel` → `AccessDeniedException`, comprobado por CLI y por Lambda con `LabRole`). El enunciado permite “modelo en contenedor para la demo”. El código queda listo para volver a Bedrock cambiando un parámetro | Costos · Rendimiento | HU-01, HU-03 |
| 2b | Dónde corre el modelo | Lambda + Bedrock 24/7 · contenedor en EC2 · contenedor en ECS | **Contenedor en EC2 (hoy)**, serverless como objetivo | El contenedor obliga a tener una instancia encendida: 8 h/día ≈ USD 7,13 (cumple), 24/7 ≈ USD 17,32 (no cumple). Se documenta la diferencia en vez de esconderla | Costos · Fiabilidad | HU-03 |
| 3 | Base de conocimiento | RDS MySQL · S3 + JSON · DynamoDB | **DynamoDB on-demand** | Sin servidor, sin costo fijo, escritura desde el panel de administración y lecturas de un dígito en ms | Costos · Fiabilidad | HU-02 |
| 4 | Recuperación de contexto | Embeddings + vector DB (OpenSearch/pgvector) · TF-IDF en la Lambda | **TF-IDF en la Lambda sobre las 50 FAQ** | Con 50 documentos el puntaje por términos es suficiente y cabe en el prompt; evita costo de embeddings y una pieza más | Costos · Simplicidad | HU-01 |
| 5 | Historial de conversación | Sólo navegador · RDS · DynamoDB | **DynamoDB**: PK `sesion`, SK `timestamp`; TTL 30 días | Persistente para la demo, barato y con expiración automática | Costos · Seguridad | HU-01 |
| 6 | Control de gasto | Confiar en el panel de AWS · sólo Budgets · varias capas | **2 capas**: Budgets con el tope de 10 USD (sin suscripciones) + contador de tokens en DynamoDB que corta al llegar al tope | El enunciado exige tope configurado; no se envian correos ni se crean suscripciones | Costos · Seguridad | HU-03 |
| 7 | Administración de FAQ | Panel propio con token · Cognito · editar el JSON en el repo | **Panel propio con token en SSM Parameter Store** (endurecer en hito 13–14) | “Sin programar” sin pagar Cognito; se audita después | Seguridad · Costos | HU-02 |
| 8 | CI/CD | Solo Jenkins · solo GitHub Actions · ambos | **Jenkins** como pipeline oficial del curso (`Jenkinsfile`: cfn-lint, tests, build, evaluación, deploy y verificación en línea) + **GitHub Actions** como chequeo gratuito de cada PR | El curso exige Jenkins con cfn-lint y despliegue; Actions da retroalimentación en el PR sin credenciales de AWS | Excelencia operativa · Seguridad | RNF-IaC |
| 9 | Entrega de la infraestructura | Consola · CLI suelta · CloudFormation | **CloudFormation** con stacks por capa, Parámetros y Outputs | Requisito del curso; reproducible desde cero y destruible | Excelencia operativa | RNF-IaC |
| 10 | Servidor propio (hito 6–7) | Sólo serverless desde el inicio | **EC2 t3.small con Docker Compose** (app + Ollama), apagada fuera de clase | El hito pide servidor propio y app dockerizada, y el modelo en contenedor necesita 2 GB de RAM | Costos | HU-01 |
| 11 | Acceso operativo a la EC2 | SSH con puerto 22 y llave · SSM Session Manager | **SSM Session Manager** | Sin puerto abierto, sin llaves que rotar y con auditoría de sesiones en CloudTrail | Seguridad | RNF-03 |
| 12 | Roles IAM | Roles propios por función · rol del laboratorio | **`LabRole` y `LabInstanceProfile` existentes**, parametrizados | `iam:CreateRole` está denegado en la cuenta; el template no crea IAM y documenta el límite | Seguridad · Excelencia operativa | RNF-03 |

## Restricciones verificadas del laboratorio

Comprobadas contra la cuenta `287834270100` (rol `voclabs`) antes de diseñar, no supuestas:

| Prueba | Resultado | Consecuencia |
|---|---|---|
| `bedrock:ListFoundationModels` y `bedrock-runtime:Converse` | `AccessDeniedException` | Modelo en contenedor |
| Lambda con `bedrock:InvokeModel` ejecutándose con `LabRole` | `AccessDeniedException` | No hay Bedrock ni siquiera desde el rol amplio |
| `iam:CreateRole` | `AccessDenied` | El stack referencia `LabRole` / `LabInstanceProfile` |
| `lambda:CreateFunction` con `LabRole` + `dynamodb:ListTables` | OK | La ruta serverless es viable si se habilita Bedrock |
| `ec2:RunInstances` con `LabInstanceProfile` | OK (`DryRunOperation`) | EC2 + SSM disponibles |
| `budgets`, `sns`, `s3`, `logs`, `apigatewayv2` | OK | Alertas y despliegue completo |

## Límite de gasto (cómo se aplica)

1. **AWS Budgets** con monto = `TopeGastoUSD` (10). Sin suscriptores: el laboratorio ya tiene su propio tope de crédito y no se envian correos.
2. **Contador de uso** en la tabla `Uso`: cada consulta suma tokens de entrada/salida; si el costo acumulado del mes supera el tope, la Lambda responde con un mensaje de mantenimiento y no llama al modelo.
3. **Throttling** del HTTP API (rate/burst) para que un pico no dispare el consumo.

## Revisión 6 pilares (Well-Architected)

| Pilar | Cómo lo cumple el diseño | Riesgo detectado |
|---|---|---|
| Excelencia operativa | Todo en CloudFormation; CI con cfn-lint; logs del contenedor en el host; un solo comando para crear/destruir | Falta automatizar el despliegue (hito 11–12) |
| Seguridad | Sin credenciales en el repo; IAM de mínimo privilegio por función; token de administración en SSM; sin puerto 22 abierto | El panel de administración con token compartido debe endurecerse (Cognito o firma) |
| Fiabilidad | Lambda y DynamoDB on-demand con reintentos; Bedrock con modelo de respaldo; mensaje claro si se agota el tope | Dependencia de la cuota de Bedrock en la cuenta del laboratorio |
| Eficiencia de rendimiento | Contexto acotado a 5 FAQ + `num_predict` 300; guardarraíl que evita llamar al modelo sin evidencia | Latencia de inferencia en CPU (~20 s por consulta) |
| Optimización de costos | Serverless, on-demand, TTL en historial, EC2 sólo 8 h/día, tope de gasto en 3 capas | Si se habilita un modelo grande, el costo por consulta sube 10× |
| Sostenibilidad | Escala a cero, sin instancias encendidas 24/7, sin servicios de almacenamiento o logs sin uso | La EC2 del hito 6–7 consume aunque esté ociosa: apagarla |

## Decisiones del hito 6–7 (implementadas)

| # | Decisión | Alternativa descartada | Por qué |
|---|---|---|---|
| 5 | Modelo en contenedor (Ollama `qwen2.5:1.5b-instruct`) con proveedor intercambiable | Bedrock Nova Micro | Bedrock está denegado en la cuenta del laboratorio (probado por CLI y desde Lambda) |
| 6 | Recuperación TF-IDF con stemming y sinónimos, umbral 0.34 | Embeddings + base vectorial | 26 FAQ caben en el prompt; cero costo y menos piezas |
| 7 | Sin llamada al modelo si el puntaje no alcanza: mensaje fijo y registro en `SinRespuesta` | Dejar que el modelo decida | Evita alucinaciones (las 3 preguntas fuera de tema puntúan 0.00) |
| 8 | Token del panel en SSM SecureString, generado al azar en el arranque | Token en `.env` o en la plantilla | Cero secretos en el repo; el CI no lo necesita |
| 9 | Evaluación de calidad offline en el CI + modo `--url` para la EC2 | Evaluar con el modelo en cada PR | Determinista, rápido y sin descargar 1 GB en el runner; el modo real se corre en la demo |
| 10 | Tope en dos capas: AWS Budgets (avisa) + contador en DynamoDB (corta) | Sólo confiar en Budgets | Budgets no detiene el servicio; el contador responde `429` sin llamar al modelo |
| 11 | Alertas de presupuesto a un topic SNS sin suscriptores | Enviar correos al director | Cumple las alertas 80 %/100 % sin suscribir a nadie y sin costo |
| 12 | Rate limit en memoria por IP (30/min) | Contador en DynamoDB o WAF | Cero piezas y cero costo; con 2 workers el límite efectivo es ~60/min, aceptable para el laboratorio |

## Pendientes de decisión

- Mecanismo de autenticación del panel: token compartido (implementado) vs. Cognito si el proyecto crece.
- Migrar a Bedrock cuando el laboratorio lo permita: ya existe `PROVEEDOR_LLM=bedrock`; falta probar la cuota.
- Despliegue automático desde el CI (hito 11–12): hoy se hace con SSM Session Manager.
