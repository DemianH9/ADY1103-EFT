#!/usr/bin/env bash
# =====================================================================
# registrar_metricas.sh - Registro en TEXTO (CSV) de los indicadores
# clave cada 30 s mientras corre la simulacion del incidente.
# Es el equivalente en texto de los GIF de los dashboards.
#
# Uso (en una ventana tmux aparte):  bash ~/ADY1103-EFT/scripts/registrar_metricas.sh 70
#   70 = minutos que dura el registro (la simulacion completa dura ~62)
# Salida: ~/registros/metricas_simulacion_<fecha>.csv
# =====================================================================
DURACION_MIN="${1:-70}"
mkdir -p "$HOME/registros"
SALIDA="$HOME/registros/metricas_simulacion_$(date -u +%Y%m%d_%H%M).csv"
FILTRO='route!~"/metrics|/health|/admin.*"'

# Ejecuta una consulta PromQL instantanea y devuelve solo el numero
q() {
  curl -s -G http://localhost:9090/api/v1/query --data-urlencode "query=$1" \
    | python3 -c 'import sys,json
r=json.load(sys.stdin)["data"]["result"]
print(round(float(r[0]["value"][1]),3) if r else "")'
}

# Indicadores (mismas consultas que los dashboards de Grafana)
Q_EXITO_AGENDA='100 * sum(increase(agendamientos_confirmados_total[5m])) / sum(increase(agendamientos_solicitados_total[5m]))'
Q_OPORT_VINC='100 * sum(increase(oportunidades_vinculadas_total[5m])) / sum(increase(oportunidades_creadas_total[5m]))'
Q_PAGOS_NOAPROB='100 * sum(rate(pagos_total{resultado!="aprobado"}[2m])) / sum(rate(pagos_total[2m]))'
Q_P95_MAX="max(histogram_quantile(0.95, sum by (le, servicio) (rate(http_request_duration_seconds_bucket{${FILTRO}}[2m]))))"
Q_P95_PROV='histogram_quantile(0.95, sum by (le) (rate(dependencia_request_duration_seconds_bucket{destino="gateway-externo"}[2m])))'
Q_PERDIDA_MIN='(60 * (sum(rate(agendamientos_solicitados_total[2m])) - sum(rate(agendamientos_confirmados_total[2m]))) * 279720 or vector(0)) + (60 * (sum(rate(oportunidades_creadas_total[2m])) - sum(rate(oportunidades_vinculadas_total[2m]))) * 186480 or vector(0)) + (60 * clamp_min(sum(rate(pagos_total{resultado!="aprobado"}[2m])) - 0.04 * sum(rate(pagos_total[2m])), 0) * 0.22 * 1132200 or vector(0))'

echo "hora_utc,exito_agenda_pct,oportunidades_vinculadas_pct,pagos_no_aprobados_pct,p95_max_plataformas_s,p95_proveedor_s,perdida_clp_por_min" | tee "$SALIDA"
FIN=$(( $(date +%s) + DURACION_MIN * 60 ))
while [ "$(date +%s)" -lt "$FIN" ]; do
  echo "$(date -u '+%Y-%m-%d %H:%M:%S'),$(q "$Q_EXITO_AGENDA"),$(q "$Q_OPORT_VINC"),$(q "$Q_PAGOS_NOAPROB"),$(q "$Q_P95_MAX"),$(q "$Q_P95_PROV"),$(q "$Q_PERDIDA_MIN")" | tee -a "$SALIDA"
  sleep 30
done
echo ">> Registro terminado: $SALIDA"
