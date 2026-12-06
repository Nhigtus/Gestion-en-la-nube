# IaC — CloudFormation

Todo el entorno entregable vive en este directorio y se reproduce desde cero con un comando.

## Convenciones

- YAML de CloudFormation, un template principal (`main.yaml`) y stacks anidados por capa cuando crezca:
  `main.yaml` (orquesta) → `red.yaml` · `datos.yaml` · `computo.yaml` · `frontend.yaml`.
- **Todo lo variable va en `Parameters`**; lo que consumen otras capas, en `Outputs` (con `Export`).
- **Tags obligatorios en todos los recursos**: `Curso: GTN-2026-2`, `Equipo`, `Proyecto`, `Ambiente`.
- `DeletionPolicy: Delete` en recursos de laboratorio para que `delete-stack` no deje basura cobrando.
- Validar antes de cada PR: `cfn-lint iac/*.yaml` (el CI lo corre igual).

## Requisitos

- AWS CLI v2 y credenciales válidas (`aws sts get-caller-identity` debe responder).
- `cfn-lint` (`pipx install cfn-lint` o `pip install --user cfn-lint`).
- Permiso para crear los recursos del stack; el despliegue usa `CAPABILITY_NAMED_IAM`.

## Desplegar

```bash
export AWS_REGION=us-east-1

aws cloudformation deploy \
  --template-file iac/main.yaml \
  --stack-name gtn-equipo-8 \
  --capabilities CAPABILITY_NAMED_IAM \
  --parameter-overrides \
      NombreEquipo=equipo-8 \
      NumeroProyecto=NN \
      TopeGastoUSD=10
```

Ver el progreso y los errores:

```bash
aws cloudformation describe-stack-events --stack-name gtn-equipo-8 \
  --query 'StackEvents[?ResourceStatus==`CREATE_FAILED`].[LogicalResourceId,ResourceStatusReason]' \
  --output table

aws cloudformation describe-stacks --stack-name gtn-equipo-8 \
  --query 'Stacks[0].Outputs' --output table
```

## Actualizar

```bash
aws cloudformation deploy ...   # mismo comando: es idempotente
```

Los cambios de infraestructura entran por PR; el CI corre `cfn-lint` y un `change set` manual antes de aplicar.

> **URL de la demo:** la IP pública cambia cada vez que la EC2 se detiene y se enciende. Antes el
> stack la publicaba en los Outputs `UrlDemo`, `IpPublica` y `PanelAdmin` (`!GetAtt InstanciaApp.PublicIp`),
> pero esos valores solo se refrescan al actualizar el stack: quedaban viejos y, con la instancia
> apagada, el update fallaba con `Attribute 'PublicIp' does not exist`. Desde diciembre de 2026 se
> quitaron y la URL vigente se obtiene en vivo:
>
> ```bash
> ./iac/url-demo.sh            # imprime Chat y Panel con la IP actual
> ```
>
> El Output `ComandoUrlDemo` trae el comando equivalente. Ya se puede desplegar con la EC2 apagada.
> No se usa una Elastic IP porque cobra USD 0,005/h también con la instancia apagada (≈ 3,65/mes) y
> el total pasaría del tope de USD 10.

> La EC2 exige **IMDSv2** (`HttpTokens: required`) con `HttpPutResponseHopLimit: 2`, definido en
> `MetadataOptions`. Es lo que permite que el contenedor de la app obtenga las credenciales de
> `LabRole` para hablar con DynamoDB.

## Tope de gasto y alertas

El presupuesto `gtn-equipo-8-tope10-alertas` tiene dos alertas y **ninguna suscripción de correo**:

| Alerta | Condición | Destino |
|---|---|---|
| Gasto real | `ACTUAL > 80 %` del tope | Topic SNS `gtn-equipo-8-alertas-gasto` (sin suscriptores) |
| Proyección | `FORECASTED > 100 %` del tope | El mismo topic |

```bash
aws budgets describe-notifications-for-budget --account-id <cuenta> \
  --budget-name gtn-equipo-8-tope10-alertas --output table
aws budgets describe-budget --account-id <cuenta> \
  --budget-name gtn-equipo-8-tope10-alertas --query 'Budget.CalculatedSpend'
```

La segunda barrera está en la app: la tabla `Uso` corta el chat al llegar a `TopeGastoUSD` (o a 5 000
consultas) y el rate limit devuelve `429` ante un pico. No hay costo extra: Budgets, SNS y DynamoDB
on-demand entran en la capa gratuita con este volumen.

> **Al cambiar el presupuesto:** CloudFormation **reemplaza** `AWS::Budgets::Budget` cuando cambian
> sus notificaciones. Si el nombre no cambia, el alta choca con el presupuesto anterior
> (`AlreadyExists`). Por eso el nombre incluye el monto (`gtn-equipo-8-tope10-alertas`): al cambiar
> `TopeGastoUSD` se genera un nombre nuevo. Si cambias **solo las alertas**, cambia también el sufijo
> del nombre (por ejemplo `-alertas2`) en `iac/main.yaml` antes de desplegar.


## Panel de administración (token fuera del repo)

La plantilla no contiene ningún token: el contenedor genera uno al azar en el arranque y lo guarda
cifrado (`SecureString`) en SSM, en la ruta del Output `ParametroTokenAdmin`
(`/gtn/equipo-8/admin-token`). Si se borra el parámetro, el siguiente reinicio lo recrea.

```bash
aws ssm get-parameter --name /gtn/equipo-8/admin-token \
  --with-decryption --query Parameter.Value --output text
# abrir la URL del panel que imprime ./iac/url-demo.sh y pegar el token
```

Rotarlo cuando haga falta (el contenedor lo relee al reiniciar):

```bash
aws ssm put-parameter --name /gtn/equipo-8/admin-token --type SecureString \
  --value "$(openssl rand -base64 24)" --overwrite
docker compose -f /opt/gtn/src/app/docker-compose.yml restart app
```

## Evaluación de calidad

El set de 10 preguntas vive en `tests/eval/` y lo corre el job `evaluacion` del CI (mínimo 8/10).
En local, sin modelo:

```bash
python app/eval/evaluar.py
python app/eval/evaluar.py --simular-regresion   # debe salir con código 1
```

## Detener (ahorrar crédito)

La EC2 es el único recurso que cobra por tiempo. Apágala al terminar cada sesión:

```bash
aws ec2 stop-instances --instance-ids <IdInstancia>
aws ec2 start-instances --instance-ids <IdInstancia>
aws ec2 describe-instances --instance-ids <IdInstancia> \
  --query 'Reservations[].Instances[].[State.Name,PublicIpAddress]' --output table
```

> La IP pública cambia al detener/encender: después de arrancar, ejecuta `./iac/url-demo.sh`.
> Los contenedores vuelven solos (`restart: unless-stopped` + Docker habilitado en el arranque),
> pero la app puede tardar 1-2 min y el modelo se recarga en la primera consulta.

## Destruir

```bash
aws cloudformation delete-stack --stack-name gtn-equipo-8
aws cloudformation wait stack-delete-complete --stack-name gtn-equipo-8
```

Comprobar que no quedó nada cobrando:

```bash
aws cloudformation list-stacks --stack-status-filter DELETE_FAILED --output table
aws ec2 describe-instances --filters "Name=tag:Equipo,Values=equipo-8" \
  --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output table
```

> El stack no guarda objetos: la base vive en DynamoDB. No hay bucket ni log group que vaciar
> antes de `delete-stack`.

## Costo estimado

| Fase | Recursos con costo | USD/mes |
|---|---|---|
| Stack completo, EC2 8 h/día | t3.small 240 h (4,99) + EBS 20 GB (1,60) + IPv4 pública 240 h (1,20) + DynamoDB (~0,03) | **≈ 7,82** |
| Stack completo, EC2 24/7 | t3.small 730 h (15,18) + EBS (1,60) + IPv4 (3,65) + DynamoDB (0,03) | ≈ 20,46 |
| Sólo datos (EC2 apagada todo el mes) | DynamoDB | ≈ 0,03 |
| Arquitectura objetivo con Bedrock | Lambda + API Gateway + DynamoDB + Bedrock | ≈ 1,50 |

Tope configurado: `TopeGastoUSD` (10) en AWS Budgets, sin suscripciones ni correos.
El laboratorio tiene además su propio límite de crédito por cuenta.

## Límites del laboratorio (importante)

| Límite | Cómo lo resuelve el template |
|---|---|
| No se pueden crear roles IAM (`iam:CreateRole` denegado) | Parámetro `InstanceProfileName` (default `LabInstanceProfile`) y Lambda con `LabRole` |
| Bedrock denegado | Parámetro `ProveedorLLM=ollama` y modelo en contenedor |
| Sesión de 4 h y crédito limitado | `DeletionPolicy: Delete`, EC2 apagable, sin NAT ni ALB |
| La IP pública cambia | `./iac/url-demo.sh` la consulta en vivo después de cada arranque |
| Sin clave SSH ni puerto 22 | Acceso sólo por SSM Session Manager |
