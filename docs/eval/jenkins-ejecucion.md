# Evidencia: ejecución real del pipeline Jenkins

Build **#4** del job `gtn-equipo-8` (Jenkins LTS en Docker), 6 de diciembre de 2026, con `DESPLEGAR=true`.
Resultado: **SUCCESS**. Las credenciales del laboratorio quedaron enmascaradas por `withCredentials`.

| Etapa | Resultado |
|---|---|
| Lint CloudFormation | cfn-lint sin hallazgos |
| Tests | 21 passed |
| Build + smoke test | imagen construida, /health OK |
| Evaluación offline | Resultado: 10/10 aciertos · alucinaciones: 0 · mínimo: 8 |
| Desplegar en AWS | Successfully created/updated stack - gtn-equipo-8 |
| Actualizar app (SSM) | Success (la etapa esperó el arranque de la EC2 nueva) |
| Verificación en línea | Resultado: 10/10 aciertos · alucinaciones: 0 · mínimo: 8 contra http://50.17.132.214/ |

Historial de builds del mismo día: #1 (CI sin deploy) SUCCESS · #2 deploy OK, SSM falló porque la EC2
había sido reemplazada (AMI) y seguía arrancando · #3 rollback por el parámetro de la AMI · #4 SUCCESS.
Los fallos de #2 y #3 dieron lugar a las correcciones de `AmiId` y de la espera del bootstrap.

## Extracto del log

```
[Pipeline] { (Preparar entorno)
[Pipeline] { (Lint CloudFormation)
[Pipeline] { (Tests)
[2026-12-06T15:21:52.036Z] 21 passed in 1.41s
[Pipeline] { (Build + smoke test)
[2026-12-06T15:22:02.119Z] + echo smoke test OK
[2026-12-06T15:22:02.119Z] smoke test OK
[Pipeline] { (Evaluación de calidad (offline))
[2026-12-06T15:22:03.624Z] Resultado: 10/10 aciertos · alucinaciones: 0 · mínimo: 8
[2026-12-06T15:22:03.624Z] APROBADO
[Pipeline] { (Desplegar en AWS)
[2026-12-06T15:22:54.289Z] Successfully created/updated stack - gtn-equipo-8
[Pipeline] { (Actualizar app en la EC2 (SSM))
[2026-12-06T15:36:21.208Z] + test Success = Success
[Pipeline] { (Verificación post-despliegue)
[2026-12-06T15:36:27.653Z] + echo URL de la demo: http://50.17.132.214/
[2026-12-06T15:36:27.653Z] URL de la demo: http://50.17.132.214/
[2026-12-06T15:38:33.963Z] Resultado: 10/10 aciertos · alucinaciones: 0 · mínimo: 8
[2026-12-06T15:38:33.963Z] APROBADO
Finished: SUCCESS
```
