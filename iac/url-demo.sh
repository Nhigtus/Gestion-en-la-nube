#!/usr/bin/env bash
# Imprime la URL vigente del chat y del panel. La IP publica de la EC2 cambia
# cada vez que se detiene y se enciende, por eso se consulta en vivo y no se
# lee de un Output del stack.
set -euo pipefail
STACK="${1:-gtn-equipo-8}"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"

ID=$(aws cloudformation describe-stacks --region "$REGION" --stack-name "$STACK" \
  --query "Stacks[0].Outputs[?OutputKey=='IdInstancia'].OutputValue" --output text)
ESTADO=$(aws ec2 describe-instances --region "$REGION" --instance-ids "$ID" \
  --query 'Reservations[0].Instances[0].State.Name' --output text)
if [ "$ESTADO" != "running" ]; then
  echo "La instancia $ID esta '$ESTADO'. Enciendela con:" >&2
  echo "  aws ec2 start-instances --instance-ids $ID && aws ec2 wait instance-running --instance-ids $ID" >&2
  exit 1
fi
IP=$(aws ec2 describe-instances --region "$REGION" --instance-ids "$ID" \
  --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
echo "Chat:  http://$IP/"
echo "Panel: http://$IP/admin"
