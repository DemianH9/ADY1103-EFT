# ADY1103-EFT
EFT ADY1103 Monitoreo y Observabilidad - Caso AndysMotors INC-2026-1114 - Demian Hurtubia

> El informe técnico completo reemplaza este archivo en la Fase 10.

## Notas de operación del laboratorio

### Cambio de reglas del grupo de seguridad (2026-12-08)

El grupo `andys-motors-eft-sg` (`sg-09099f1c4596dba08`) abre Grafana (3000), Prometheus (9090)
y las estadísticas de HAProxy (8404) **solo a la IP pública del autor** (`/32`). Esa IP cambió
durante la EFT, así que las reglas se actualizaron desde la EC2 con la AWS CLI:

| Momento (UTC) | Acción | Puertos | Origen |
|---|---|---|---|
| 2026-12-08 16:31 | `authorize-security-group-ingress` (descripciones Grafana, Prometheus, HAProxy-stats) | 3000, 9090, 8404 | 181.42.194.45/32 (IP nueva) |
| 2026-12-08 16:38 | `revoke-security-group-ingress`, después de terminar la simulación de la Fase 8 | 3000, 9090, 8404 | 190.215.174.86/32 (IP anterior) |

Las reglas 22 (SSH) y 80 (sitio, HAProxy) siguen abiertas a `0.0.0.0/0`, y 9100 (node_exporter)
nunca se abrió. El registro [C02](evidencias/registros/C02-grupo-seguridad.txt) y su captura
muestran las reglas de la Fase 2, con la IP anterior: son evidencia histórica de ese momento.

### IP pública de la instancia

La EC2 `andys-motors-eft` cambia de IP pública en cada sesión del Learner Lab (3.85.79.255 en
las Fases 2–7; 54.224.210.205 en la Fase 8). Los registros de texto guardan el host privado
(`ip-172-31-36-159.ec2.internal`), que no cambia.
