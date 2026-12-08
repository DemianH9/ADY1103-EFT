#!/usr/bin/env bash
# =====================================================================
# AC-5: alarma de negocio + notificacion automatica a soporte (SNS)
# EFT ADY1103 - AndysMotors - Demian Hurtubia. Ejecutar en la EC2.
# =====================================================================
export AWS_DEFAULT_REGION=us-east-1
CORREO="de.hurtubia@duocuc.cl"
TAGS="Key=Proyecto,Value=AndysMotors Key=Entorno,Value=lab-eft Key=CentroCosto,Value=TI-Observabilidad Key=Componente,Value=alertas Key=Responsable,Value=de.hurtubia Key=Evaluacion,Value=ADY1103-EFT"

# 1. Topico SNS de soporte, con etiquetas FinOps
TOPIC_ARN=$(aws sns create-topic --name andysmotors-soporte-alertas --tags $TAGS \
  --query TopicArn --output text)
echo "Topico: $TOPIC_ARN"

# 2. Suscripcion por correo (hay que confirmarla desde el correo)
aws sns subscribe --topic-arn "$TOPIC_ARN" --protocol email --notification-endpoint "$CORREO"

# 3. Alarma sobre la metrica personalizada creada por el filtro metrico
aws cloudwatch put-metric-alarm \
  --alarm-name AndysMotors-AC5-AgendamientosDescartados \
  --alarm-description "AC-5 post-mortem INC-2026-1114: agendamientos confirmados al cliente (201) pero no guardados en BD. Normal = 0. SLO exito de negocio >= 99%. Accion: revisar el ultimo despliegue de Agenda y hacer rollback." \
  --namespace AndysMotors --metric-name AgendamientosDescartados \
  --statistic Sum --period 60 \
  --evaluation-periods 1 --datapoints-to-alarm 1 \
  --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions "$TOPIC_ARN" --ok-actions "$TOPIC_ARN" \
  --tags $TAGS

aws cloudwatch describe-alarms --alarm-names AndysMotors-AC5-AgendamientosDescartados \
  --query 'MetricAlarms[0].[AlarmName,StateValue,Threshold,ComparisonOperator]' --output table
