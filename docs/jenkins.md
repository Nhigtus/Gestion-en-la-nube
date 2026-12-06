# Pipeline Jenkins

El curso exige un pipeline **Jenkins con cfn-lint y despliegue**. Está en el `Jenkinsfile` de la raíz.
GitHub Actions (`.github/workflows/ci.yml`) se mantiene como chequeo rápido de cada PR, sin
credenciales de AWS.

## Etapas

| # | Etapa | Qué hace | Falla si |
|---|---|---|---|
| 1 | Preparar entorno | venv con `requirements.txt`, `pytest` y `cfn-lint` | no se instalan dependencias |
| 2 | Lint CloudFormation | `cfn-lint iac/*.yaml` | hay cualquier error de plantilla |
| 3 | Tests | `pytest` con mocks y reporte JUnit | algún test falla |
| 4 | Build + smoke test | `docker build` de `app/` y `GET /health` dentro del contenedor | la imagen no arranca |
| 5 | Evaluación de calidad (offline) | `app/eval/evaluar.py` (10 preguntas, mínimo 8/10, 0 alucinaciones); archiva `eval-offline.json` | la calidad baja del mínimo |
| 6 | Desplegar en AWS | `aws cloudformation deploy --template-file iac/main.yaml --stack-name gtn-equipo-8 --capabilities CAPABILITY_NAMED_IAM` | el change set falla |
| 7 | Actualizar app en la EC2 | `ssm send-command`: `git fetch` de `RAMA_APP` + `docker compose up -d --build app` + `/health` (sin SSH) | el comando SSM no termina en `Success` |
| 8 | Verificación post-despliegue | Obtiene la IP vigente, `curl /health` y `evaluar.py --url` contra la instancia real; archiva `eval-en-linea.json` | la demo no responde o baja del mínimo |

Las etapas 6 a 8 solo corren en `main` o con el parámetro `DESPLEGAR=true`. Si la EC2 está
apagada, el deploy igual funciona (el stack ya no tiene Outputs con `PublicIp`) y las etapas 7 y 8
se omiten con un mensaje.

## Configuración en Jenkins

1. Plugins: *Pipeline*, *Git*, *Credentials Binding*, *Timestamper*, *JUnit*.
2. Agente con `python3` (+venv), `docker`, `aws` CLI v2 y `curl`.
3. Credenciales **Secret text** (se actualizan en cada sesión del Learner Lab, porque expiran a las 4 h):
   - `aws-lab-access-key-id`
   - `aws-lab-secret-access-key`
   - `aws-lab-session-token`
4. Job tipo *Pipeline* (o *Multibranch*) → *Pipeline script from SCM* → este repositorio, `Jenkinsfile`.

Las credenciales nunca se escriben en el repositorio ni en el log: `withCredentials` las enmascara.

## Evidencia

Ver `docs/eval/jenkins-ejecucion.md` (salida de una ejecución real con despliegue).
