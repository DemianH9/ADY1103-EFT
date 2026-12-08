#!/usr/bin/env bash
# =====================================================================
# Filtros metricos (AC-4/AC-5): convierten eventos de log en metricas
# personalizadas del namespace AndysMotors. Ejecutar en la EC2.
# =====================================================================
export AWS_DEFAULT_REGION=us-east-1
LG=/andysmotors/plataformas

# 1) AC-5: agendamiento respondido 201 pero NO guardado (falla agenda_silenciosa)
aws logs put-metric-filter --log-group-name "$LG" --filter-name agenda-descartados \
  --filter-pattern '{ $.mensaje = "agendamiento descartado sin persistir" }' \
  --metric-transformations metricName=AgendamientosDescartados,metricNamespace=AndysMotors,metricValue=1,defaultValue=0,unit=Count

# 2) Oportunidad creada sin cliente (falla crm_huerfano)
aws logs put-metric-filter --log-group-name "$LG" --filter-name crm-oportunidades-sin-cliente \
  --filter-pattern '{ $.mensaje = "oportunidad creada sin cliente asociado" }' \
  --metric-transformations metricName=OportunidadesSinCliente,metricNamespace=AndysMotors,metricValue=1,defaultValue=0,unit=Count

# 3) Pagos respondidos con 4xx/5xx (fallas gateway_rechazos y gateway_lento)
aws logs put-metric-filter --log-group-name "$LG" --filter-name pagos-no-aprobados \
  --filter-pattern '{ $.servicio = "pagos" && $.mensaje = "peticion atendida" && $.status >= 400 }' \
  --metric-transformations metricName=PagosNoAprobados,metricNamespace=AndysMotors,metricValue=1,defaultValue=0,unit=Count

# 4) Peticiones que superan el SLO de latencia de 2 s (falla db_lenta)
aws logs put-metric-filter --log-group-name "$LG" --filter-name peticiones-lentas \
  --filter-pattern '{ $.mensaje = "peticion atendida" && $.duracion_ms > 2000 }' \
  --metric-transformations metricName=PeticionesLentasSLO,metricNamespace=AndysMotors,metricValue=1,defaultValue=0,unit=Count

# 5) Errores de aplicacion de cualquier plataforma (timeouts, proveedor, BD)
aws logs put-metric-filter --log-group-name "$LG" --filter-name errores-aplicacion \
  --filter-pattern '{ $.nivel = "error" }' \
  --metric-transformations metricName=ErroresAplicacion,metricNamespace=AndysMotors,metricValue=1,defaultValue=0,unit=Count

aws logs describe-metric-filters --log-group-name "$LG" \
  --query 'metricFilters[].[filterName,filterPattern,metricTransformations[0].metricName]' --output table
