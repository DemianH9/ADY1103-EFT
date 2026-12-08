#!/usr/bin/env bash
# =====================================================================
# registrar.sh - Evidencias en TEXTO para el repositorio (no fotos)
# EFT ADY1103 - AndysMotors - Demian Hurtubia
#
# Se carga en la EC2 con:   source ~/ADY1103-EFT/scripts/registrar.sh
# (la Fase 2 lo agrega a ~/.bashrc para que quede siempre disponible)
#
# Funciones:
#   registrar <ID> <nombre> "<descripcion>"   guarda lo que recibe por la
#        tuberia en ~/registros/<ID>-<nombre>.txt con fecha UTC y host.
#        Ej.: docker ps 2>&1 | registrar C08 contenedores "Contenedores en ejecucion"
#   promq "<consulta PromQL>"                 ejecuta una consulta instantanea
#        contra Prometheus (localhost:9090) y la muestra en JSON legible.
#
# Los archivos quedan FUERA del repositorio clonado en la EC2 (~/registros)
# para que un "git pull" nunca choque con ellos. Desde el PC se copian con
# scp a evidencias/registros/ y se suben con git commit + git push.
# =====================================================================

registrar() {
  local id="$1" nombre="$2" desc="${3:-}"
  if [ -z "$id" ] || [ -z "$nombre" ]; then
    echo "Uso: <comando> 2>&1 | registrar <ID> <nombre> \"<descripcion>\"" >&2
    return 1
  fi
  local dir="$HOME/registros"
  mkdir -p "$dir"
  local archivo="$dir/${id}-${nombre}.txt"
  {
    echo "# Evidencia ${id} - ${desc}"
    echo "# Fecha (UTC): $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "# Host: $(hostname)"
    echo "# ------------------------------------------------------------"
    cat
  } | tee "$archivo"
  echo ">> Registro guardado en ${archivo}" >&2
}

promq() {
  curl -s -G http://localhost:9090/api/v1/query --data-urlencode "query=$1" \
    | python3 -m json.tool
}
