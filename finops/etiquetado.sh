#!/usr/bin/env bash
# =====================================================================
# AC-6: etiquetado FinOps de todos los recursos del caso
# EFT ADY1103 - AndysMotors - Demian Hurtubia. Ejecutar en la EC2.
# =====================================================================
export AWS_DEFAULT_REGION=us-east-1
BASE="Key=Proyecto,Value=AndysMotors Key=Entorno,Value=lab-eft Key=CentroCosto,Value=TI-Observabilidad Key=Responsable,Value=de.hurtubia Key=Evaluacion,Value=ADY1103-EFT"

# 1. IDs de la instancia, su volumen y su grupo de seguridad (IMDSv2)
TOKEN=$(curl -s -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 300')
INSTANCE_ID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
VOL_ID=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs.VolumeId' --output text)
SG_ID=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].SecurityGroups[0].GroupId' --output text)

# 2. EC2, volumen EBS y grupo de seguridad -> Componente=monitoreo
aws ec2 create-tags --resources "$INSTANCE_ID" "$VOL_ID" "$SG_ID" --tags $BASE Key=Componente,Value=monitoreo

# 3. Log group -> Componente=logs
aws logs tag-log-group --log-group-name /andysmotors/plataformas \
  --tags Proyecto=AndysMotors,Entorno=lab-eft,CentroCosto=TI-Observabilidad,Componente=logs,Responsable=de.hurtubia,Evaluacion=ADY1103-EFT

# 4. Topico SNS y alarma -> Componente=alertas
TOPIC_ARN=$(aws sns list-topics --query "Topics[?contains(TopicArn,'andysmotors-soporte-alertas')].TopicArn" --output text)
ALARM_ARN=$(aws cloudwatch describe-alarms --alarm-names AndysMotors-AC5-AgendamientosDescartados --query 'MetricAlarms[0].AlarmArn' --output text)
aws sns tag-resource --resource-arn "$TOPIC_ARN" --tags $BASE Key=Componente,Value=alertas
aws cloudwatch tag-resource --resource-arn "$ALARM_ARN" --tags $BASE Key=Componente,Value=alertas

# 5. Dashboard unificado de CloudWatch -> Componente=monitoreo
#    (el Learner Lab lo permite; si no, se identifica por el prefijo AndysMotors-)
DASH_ARN=$(aws cloudwatch get-dashboard --dashboard-name AndysMotors-EFT-Unificado --query DashboardArn --output text)
aws cloudwatch tag-resource --resource-arn "$DASH_ARN" --tags $BASE Key=Componente,Value=monitoreo

echo "Etiquetados: $INSTANCE_ID $VOL_ID $SG_ID /andysmotors/plataformas $TOPIC_ARN $ALARM_ARN $DASH_ARN"
