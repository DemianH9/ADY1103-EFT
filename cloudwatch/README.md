# Configuración del CloudWatch Agent (AC-4)

| Campo | Valor | Por qué |
|---|---|---|
| run_as_user | root | Los logs de /var/log/andysmotors los escriben contenedores como root |
| file_path | /var/log/andysmotors/<plataforma>.log | Carpeta montada desde los contenedores (docker-compose del caso) |
| log_group_name | /andysmotors/plataformas | Un solo grupo: Logs Insights consulta las 6 plataformas juntas |
| log_stream_name | nombre de la plataforma | Un stream por plataforma: se filtra el origen sin parsear |
| retention_in_days | 30 | Un grupo que nunca expira acumula costo (hallazgo FinOps de la EP4); 30 días cubren el análisis post-incidente y un ciclo de facturación |

Las líneas son JSON (ts, nivel, servicio, mensaje, ...): Logs Insights descubre los campos
automáticamente y los filtros métricos usan la sintaxis { $.campo = valor }.
