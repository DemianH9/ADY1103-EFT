# Proyección financiera de la observabilidad (AC-7)

EFT ADY1103 · AndysMotors · INC-2026-1114 · Demian Hurtubia

> Costos según el estimate oficial de **AWS Pricing Calculator** (us-east-1, On-Demand):
> exportación CSV [`pricing-calculator-estimate.csv`](pricing-calculator-estimate.csv) · capturas
> [C40 resumen](../evidencias/capturas/C40-pricing-calculator-resumen.png) y
> [C40b servicios](../evidencias/capturas/C40b-pricing-calculator-servicios.png) · enlace público: _pendiente_.
> Tipo de cambio de referencia del post-mortem: **1 USD = CLP 950**.

## 1. Volumen real de logs (registro C40)

| Dato | Valor | Fuente |
|---|---|---|
| Bytes ingeridos en CloudWatch Logs durante la hora de simulación (15:34–16:34 UTC) | 28.660.240 B ≈ **28,7 MB/h** | [C40](../evidencias/registros/C40-volumen-logs.txt) |
| Tamaño local de `/var/log/andysmotors/` al terminar | 63 MB (incluye las pruebas anteriores) | C40 |
| Extrapolación: 28,7 MB/h × 10 h de horario comercial × 30 días | **≈ 8,6 GB/mes** (8,0 GiB) | — |

La simulación genera el tráfico real de un sábado de campaña (6 req/s base + 9 req/s desde el
correo masivo), así que una hora de simulación es una cota alta de una hora comercial normal.
El tramo 14:34–15:34 UTC (1,7 MB) no se usa: incluye el arranque del agente tras reiniciar la
instancia.

## 2. Costo mensual de la solución

| Servicio | Configuración en el estimate | USD/mes | USD 12 meses |
|---|---|---|---|
| Amazon EC2 | 1 × t3.medium Linux, On-Demand 100% del mes, EBS 20 GB | 31,97 | 383,62 |
| Amazon CloudWatch | Logs estándar **8,6 GB** ingeridos/mes (volumen real, C40), 5 métricas personalizadas, 1 alarma estándar, 1 dashboard | 5,94 | 71,26 |
| Amazon SNS (correo) | Capa gratuita (no se incluye en el estimate) | 0,00 | 0,00 |
| **Total** | Sin costo inicial (*upfront* 0) | **37,91** | **454,92** |

| En pesos (1 USD = CLP 950) | Valor |
|---|---|
| Costo mensual | **CLP 36.015** |
| Costo anual | **CLP 432.174** |

Este costo mensual es el que usa el dashboard *Costos y Pérdidas* de Grafana: panel P6
(`vector(36015)`), divisor del panel P7 y umbrales de los paneles de pérdida (amarillo
CLP 36.015 = un mes de observabilidad; rojo CLP 360.150 = diez meses).

La EC2 es el 84% del costo; la parte variable son los logs. La segunda alarma opcional
(`AndysMotors-Pagos-NoAprobados`) agregaría 0,10 USD/mes.

## 3. Tiempos de detección medidos (Fase 8)

Simulación completa del 2026-12-08: inicio 15:30:00 UTC, velocidad ×6 (1 min real = 6 min del
incidente). Encendido según la [bitácora](../evidencias/bitacora/bitacora_incidente_20261208-153000.csv);
detección según el historial de la alarma ([C30](../evidencias/registros/C30-alarma-historial.txt),
confirmado por los correos [ALARM](../evidencias/alarmas_sns/correo-alarma.txt) y
[OK](../evidencias/alarmas_sns/correo-ok.txt)) o la primera fila fuera de umbral del
[CSV de indicadores](../evidencias/registros/metricas_simulacion_20261208_1530.csv) (muestreo cada 30 s).

| Falla | ON (bitácora UTC) | Detectada por | Hora detección (UTC) | MTTD real | MTTD equivalente (×6) | Post-mortem |
|---|---|---|---|---|---|---|
| agenda_silenciosa | 15:42:00 | **Alarma AC-5 + correo SNS** | 15:43:01 | 61 s | **≈ 6 min** | 3 h 08 min |
| agenda_silenciosa | 15:42:00 | N1 < 98% (88,9%) | 15:42:38 | 38 s | ≈ 4 min | 3 h 08 min |
| db_lenta | 15:50:50 | I6 p95 > 2 s (2,07 s) | 15:52:12 | 82 s | ≈ 8 min | No detectada |
| gateway_lento | 15:56:40 | I7 p95 proveedor > 1 s (8,3 s) | 15:57:15 | 35 s | ≈ 3,5 min | Ticket P3 a las 12:45 |
| crm_huerfano | 16:01:40 | N3 < 95% (89,7%) | 16:02:17 | 37 s | ≈ 3,7 min | No detectada |
| gateway_rechazos | 16:05:00 | N5 > 10% (17,4%) | 16:05:49 | 49 s | ≈ 4,9 min | No detectada |

La alarma volvió a OK a las 16:30:01 UTC, 101 s después del rollback simulado de Agenda
(16:28:20). Para `gateway_rechazos` se usa el umbral rojo de N5 (10%): con el bajo volumen de
pagos, la línea base fluctúa entre 2 y 10%.

## 4. Pérdidas evitables

Las pérdidas del post-mortem (4.3) son proporcionales a la duración de cada falla. Con
observabilidad, cada falla dura *D* = MTTD equivalente medido + 30 min de rollback o mitigación:

P_con = P_real × D / T_real  ·  Evitable = P_real − P_con

| Falla | Pérdida real (post-mortem 4.3) | Duración real | MTTD medido (×6) | *D* | Pérdida con observabilidad | Pérdida evitada |
|---|---|---|---|---|---|---|
| Agenda (272 agendamientos) | CLP 76.083.840 | 278 min (10:12–14:50) | 6,1 min | 36,1 min | CLP 9.879.952 | CLP 66.203.888 |
| CRM (65 oportunidades) | CLP 12.121.200 | 145 min (12:10–14:35) | 3,7 min | 33,7 min | CLP 2.817.134 | CLP 9.304.066 |
| Pagos (47 reservas) | CLP 53.213.400 | 160 min (11:40–14:20) | 3,5 min | 33,5 min | CLP 11.141.556 | CLP 42.071.844 |
| **Total ventas** | **CLP 141.418.440** | | | | **CLP 23.838.642** | **CLP 117.579.798** |

En Pagos se usa la detección de `gateway_lento` (11:40), que es cuando empieza la ventana de
pérdida del post-mortem. También bajan los costos operativos (sala de crisis, recontacto,
compensaciones: CLP 13.425.000) y el daño reputacional (38 reseñas de una estrella), que no se
valorizan aquí.

## 5. Indicadores para el directorio

- **Costo por minuto del incidente:** CLP 141.418.440 / 278 min ≈ **CLP 508.700 por minuto**.
- **Punto de equilibrio:** un año de observabilidad (CLP 432.174) equivale a **0,85 minutos
  (≈ 51 segundos)** de un incidente como este.
- **Retorno:** un solo incidente evitado devuelve ≈ **272 veces** el costo anual
  (CLP 117.579.798 / CLP 432.174).
- **Costo de no ver:** el MTTD de la falla principal pasó de **188 min** a **≈ 6 min**
  equivalentes; cada minuto ahorrado vale ≈ CLP 508.700.

## 6. Optimización FinOps

- Retención de 30 días en el log group en vez de "nunca expira".
- Métricas técnicas y de negocio en Prometheus (sin costo por métrica); en CloudWatch solo las
  5 métricas que alimentan alarmas.
- Los logs son el componente variable: con 8,6 GB/mes, filtrar en el agente las líneas
  `peticion atendida` de `/metrics` y `/health` reduciría la ingesta sin perder señal (en
  `pagos.log` son el 45% de las líneas: 4.121 de 9.133 al cierre de la Fase 8).
- Una sola instancia en el lab; en producción, monitoreo separado y Savings Plan o instancia
  reservada (la EC2 es el 84% del costo: USD 31,97 de 37,91).
- Rotación de Prometheus (15 días / 2 GB).
- Etiquetado para atribuir el gasto a `CentroCosto=TI-Observabilidad` ([etiquetado.md](etiquetado.md)).
