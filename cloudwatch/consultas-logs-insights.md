# Consultas de CloudWatch Logs Insights (dashboard AndysMotors-EFT-Unificado)

Log group: `/andysmotors/plataformas` (un stream por plataforma). Las líneas de log son JSON,
por eso Logs Insights descubre solos los campos `servicio`, `nivel`, `mensaje`, `ruta`,
`duracion_ms`, `sucursal`, `destino` y `request_id`.

## Consulta A – Eventos de advertencia y error por plataforma (widget W2)

Muestra qué plataforma empieza a emitir `warn`/`error` y en qué minuto. Con `agenda_silenciosa`
la agenda emite `warn` aunque responda 201; con `gateway_lento` pagos emite errores de timeout.

```sql
-- Consulta A: eventos de advertencia y error por plataforma
fields @timestamp, servicio, nivel
| filter nivel = "warn" or nivel = "error"
| stats count(*) as eventos by servicio, bin(1m)
```

## Consulta B – Agendamientos descartados por sucursal (widget W3, falla agenda_silenciosa)

Cuántas visitas se confirmaron al cliente sin guardarse, por sucursal. Es la pista que el
post-mortem no miró (el incidente se detectó recién a las 13:20, cuando la sucursal Maipú
reportó clientes sin agenda).

```sql
-- Consulta B: agendamientos descartados por sucursal (falla agenda_silenciosa)
filter mensaje = "agendamiento descartado sin persistir"
| stats count(*) as descartados by sucursal
| sort descartados desc
```

## Consulta C – Latencia p95 por plataforma a partir de los logs (widget W4)

Misma señal que el panel I6 de Grafana, pero calculada desde el campo `duracion_ms` de cada
línea `peticion atendida`. Excluye los scrapes y health checks.

```sql
-- Consulta C: latencia p95 por plataforma a partir de los logs
filter mensaje = "peticion atendida" and ruta != "/metrics" and ruta != "/health"
| stats pct(duracion_ms, 95) as p95_ms by servicio, bin(1m)
```

## Consulta D – Trazabilidad de errores (widget W5)

Últimos 20 errores con su `request_id`: permite seguir una petición fallida entre plataformas
(web → pagos → gateway externo).

```sql
-- Consulta D: trazabilidad de errores
fields @timestamp, servicio, mensaje, destino, request_id
| filter nivel = "error"
| sort @timestamp desc
| limit 20
```
