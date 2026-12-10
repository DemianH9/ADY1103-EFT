# AndysMotors · Plan de mejora de observabilidad tras el incidente INC-2026-1114

| | |
|---|---|
| **Asignatura** | ADY1103 – Monitoreo y Observabilidad · Evaluación Final Transversal (encargo 30% + presentación 70%) |
| **Estudiante** | Demian Hurtubia · de.hurtubia@duocuc.cl · GitHub `DemianH9` |
| **Docente** | Andrés Patricio Sánchez Ossandón |
| **Institución** | Duoc UC · Diciembre de 2026 |
| **Rol asumido** | Ingeniero de Observabilidad e Infraestructura |
| **Material del caso** | [Post-mortem, script de simulación y entorno del docente](https://github.com/asanchezo-duoc/ADY1103-Activities/tree/main/Casos/AndysMotors/eft) |

---

## Declaración de uso de Inteligencia Artificial

En esta evaluación **sí se usaron herramientas de IA**. El detalle es el siguiente:

| Herramienta | Propósito específico |
|---|---|
| **Claude** (Anthropic, claude.ai, modelo Claude Opus) | redactar una guía paso a paso de la EFT a partir del PDF de instrucciones, el post-mortem y el correo del docente; proponer los archivos de configuración (`docker-compose.yml`, `prometheus.yml`, agente de CloudWatch, filtros métricos, alarma, etiquetado), las consultas PromQL y los scripts de registro de evidencias en texto; redactar el borrador de este informe y de la presentación a partir de las evidencias del repositorio. |

**Prompts utilizados** (texto literal; los prompts anteriores del encargo están en [`ia/prompts.md`](ia/prompts.md)):

1. Claude (claude.ai), con el PDF de instrucciones y el correo del docente adjuntos: *"Entrega me los pasos a seguir detalladamente de lo que pide la rubrica. Separadas por sección como VS code, Paginas web (Lab, github, AWS.) Indicame tambien a que debo de sacarle captura de pantalla"*.
2. Claude (claude.ai):*"Te entregaré el informe para que lo analices y verifiques que este todo realizado. Finalizando el analisis y verificación del informe genera una presentación adjuntando las imagenes y el diagrama."*.

---

## Índice

- [Resumen ejecutivo](#resumen-ejecutivo)
- [1. Introducción](#1-introducción)
- [2. Planteamiento del problema](#2-planteamiento-del-problema)
- [3. Objetivos de la observabilidad](#3-objetivos-de-la-observabilidad)
- [4. Desarrollo de la solución](#4-desarrollo-de-la-solución)
- [5. Conclusiones](#5-conclusiones)
- [6. Índice de evidencias](#6-índice-de-evidencias)
- [7. Estructura del repositorio](#7-estructura-del-repositorio)
- [Anexo A. Notas de operación del laboratorio](#anexo-a-notas-de-operación-del-laboratorio)

---

## Resumen ejecutivo

El sábado 14 de noviembre, AndysMotors perdió **CLP 154.843.440** en un incidente de Nivel 1 que nadie vio durante **3 h 08 min**. Cuatro fallas encadenadas pasaron inadvertidas porque el monitoreo solo miraba la infraestructura, y la infraestructura estaba sana.

Este plan implementa las acciones correctivas AC-1 a AC-7 del post-mortem. La solución recolecta métricas técnicas y de negocio con Prometheus, las muestra en tres dashboards de Grafana (Infraestructura, Negocio y Costos y Pérdidas) y centraliza los logs en CloudWatch. Además, convierte los descartes de Agenda en una métrica personalizada con alarma y aviso por correo (SNS) y etiqueta todos los recursos para atribuir su costo.

Se reprodujo el incidente completo con el script del docente el 8 de diciembre (15:30–16:31 UTC). **La falla principal se notificó por correo a soporte 61 segundos después de encenderse**, y las otras cuatro aparecieron en los dashboards en 35 a 82 segundos. La solución cuesta **CLP 36.015 al mes** (USD 37,91, AWS Pricing Calculator) y, en un incidente como el del 14 de noviembre, habría evitado del orden de **CLP 117,6 millones** en ventas perdidas.

---

## 1. Introducción

**AndysMotors** es un concesionario de vehículos nuevos y usados con cinco sucursales: Santiago Centro, Providencia, Maipú, Concepción y Viña del Mar. Su sitio web no vende: permite consultar el catálogo y **agendar visitas**. La venta la cierra un ejecutivo en el **CRM**, y la reserva (o el pie) se cobra en la plataforma de **Pagos**, que autoriza cada transacción con un **proveedor externo**.

Es un negocio de ticket alto y margen acotado: venta promedio de CLP 14.800.000, margen bruto del 9% (CLP 1.332.000 por venta). Cada evento digital vale dinero esperado:

| Evento perdido | Cálculo (margen × conversión) | Valor esperado |
|---|---|---|
| 1 agendamiento no guardado | 1.332.000 × 21% | **CLP 279.720** |
| 1 oportunidad sin cliente en el CRM | 1.332.000 × 14% | **CLP 186.480** |
| 1 reserva que no se pudo pagar | 1.332.000 × 85% | **CLP 1.132.200** |

Por eso, en este rubro la **tolerancia a fallas silenciosas es prácticamente cero**: una visita agendada que no queda guardada es un cliente que llega a la sucursal y no tiene reserva. La plataforma corre en AWS: seis servicios detrás de HAProxy, una base de datos central y la dependencia del proveedor de pagos.

---

## 2. Planteamiento del problema

### 2.1 El incidente INC-2026-1114 ("Sábado de agendas fantasma")

Durante la **Feria de Usados Certificados**, la campaña más importante del semestre, cuatro fallas se encadenaron sin que se disparara ninguna alerta:

| Hora (Chile) | Evento | Falla del simulador |
|---|---|---|
| 10:12 | Despliegue de Agenda 2.3.0: responde `201 Created` en ~30 ms, pero **no guarda** el agendamiento | `agenda_silenciosa` |
| 10:30 | Correo masivo de la campaña: el tráfico sube ~2,5 veces | — |
| 11:05 | Reporte de Marketing sin índice en la base de datos primaria: +300 a 900 ms por consulta | `db_lenta` |
| 11:40 | El proveedor externo de pagos pasa de ~250 ms a 3–8 s por autorización | `gateway_lento` |
| 12:10 | Se desactiva la vinculación cliente-oportunidad del CRM para "aliviar" la base de datos | `crm_huerfano` |
| 12:30 | El antifraude del proveedor rechaza ~45% de los pagos (lo normal es 4%) | `gateway_rechazos` |
| 12:45 | Las cajas reportan "pagos lentos": ticket P3, no se escala | — |
| **13:20** | **Detección: la sucursal Maipú reporta clientes con confirmación que no aparecen en la agenda** | — |
| 13:35 | Se declara Nivel 1 | — |
| 13:50 – 14:50 | Mitigaciones y *rollback* de Agenda a 2.2.4 | OFF |

**Indicadores de respuesta:** MTTD de **3 h 08 min**, MTTR de **4 h 38 min** y **0 alertas automáticas**.

### 2.2 Impacto

| Concepto | CLP |
|---|---|
| 272 agendamientos perdidos definitivamente × 279.720 | 76.083.840 |
| 65 oportunidades nunca recontactadas × 186.480 | 12.121.200 |
| 47 reservas perdidas por pagos fallidos × 1.132.200 | 53.213.400 |
| **Ventas perdidas** | **141.418.440** |
| Sala de crisis, recontacto y compensaciones | 13.425.000 |
| **Impacto directo total** | **154.843.440** (≈ USD 163.000) |

A esto se suman **38 reseñas de una estrella** en 48 horas ("llegué a mi hora y no tenían mi reserva").

### 2.3 Acuerdos e indicadores de nivel de servicio afectados

| SLI (indicador) | Definición | SLO (objetivo interno) | SLA (compromiso) | Observado el 14/11 | Resultado |
|---|---|---|---|---|---|
| Disponibilidad técnica | Respuestas no-5xx / respuestas totales | ≥ 99,5% | ≥ 99,0% | 98,6% (Pagos: **85,9%**) | **Incumplido** (SLO y SLA) |
| Latencia p95 – Pagos | Percentil 95 del tiempo de respuesta | ≤ 2 s | ≤ 3 s | **7,4 s** | **Incumplido** (SLO y SLA) |
| Latencia p95 – Sitio web | Percentil 95 del tiempo de respuesta | ≤ 2 s | ≤ 3 s | 1,9 s | Al límite |
| Éxito de negocio – Agenda | Agendamientos guardados / solicitados | ≥ 99% | ≥ 98% | **0%** entre 10:12 y 14:50 | **Incumplido** (SLO y SLA) |

El **presupuesto de error mensual** de los tres SLO se consumió en un solo día, y la empresa congeló los despliegues hasta fin de mes. El SLI más afectado, el éxito de negocio, **no lo medía nadie**: la disponibilidad técnica de Agenda siguió en 100% porque cada respuesta era un `201`.

### 2.4 Por qué no se detectó: la "ceguera técnica"

| Lo que se miraba | Lo que mostraba | Lo que realmente pasaba |
|---|---|---|
| CPU de EC2 (única alarma: > 80%) | Máximo 46% | La carga no era el problema |
| *Health checks* `/health` | `200 OK` en las seis plataformas | `/health` dice que el proceso vive, no que el negocio funcione |
| Balanceador HAProxy | Todos los *backends* en verde | Agenda respondía `201` sin guardar |
| Logs JSON de Agenda | Cientos de `"agendamiento descartado sin persistir"` | Nadie los leía: estaban en archivos locales |
| Métricas `/metrics` de negocio | `agendamientos_confirmados_total` plana desde las 10:12 | Las aplicaciones las exponían, pero **nadie las recolectaba** |

**Causa raíz:** la observabilidad se diseñó desde la infraestructura (CPU, memoria, proceso vivo) y no desde los resultados del negocio. Las fallas técnicas eran inevitables; **que duraran casi cinco horas, no**.

### 2.5 Comportamiento anómalo reproducido con el script del docente

El 8 de diciembre de 2026 se ejecutó `simular_incidente.py` completo, a velocidad ×6 (1 minuto real = 6 minutos del incidente), entre las 15:30:00 y las 16:31:40 UTC. La [bitácora](evidencias/bitacora/bitacora_incidente_20261208-153000.csv) registró la hora real de cada falla:

| Falla | ON (UTC) | OFF (UTC) | Hora equivalente del incidente |
|---|---|---|---|
| `agenda_silenciosa` | 15:42:00 | 16:28:20 | 10:12 – 14:50 |
| `db_lenta` | 15:50:50 | 16:18:20 | 11:05 – 13:50 |
| `gateway_lento` | 15:56:40 | 16:20:50 | 11:40 – 14:05 |
| `crm_huerfano` | 16:01:40 | 16:25:50 | 12:10 – 14:35 |
| `gateway_rechazos` | 16:05:00 | 16:23:20 | 12:30 – 14:20 |

Durante la simulación, el script [`registrar_metricas.sh`](scripts/registrar_metricas.sh) guardó cada 30 segundos los indicadores de los dashboards en un [CSV](evidencias/registros/metricas_simulacion_20261208_1530.csv). El comportamiento anómalo se ve completo:

![Indicadores de la simulación](evidencias/graficos/G-indicadores-simulacion.png)

- Las **visitas guardadas** cayeron de 100% a 0% y se recuperaron solo después del *rollback*.
- Las **oportunidades con cliente** cayeron a 0% mientras `crm_huerfano` estuvo encendida.
- La **latencia p95 del proveedor** saltó de ~0,47 s a ~9,6 s.
- Los **pagos no aprobados** subieron de ~4% a ~45–52%.

En CloudWatch Logs Insights, el incidente dejó **1.787 eventos** de agendamiento descartado y **1.272** de oportunidades sin cliente al minuto 43 ([C34](evidencias/registros/C34-eventos-incidente.txt)).

---

## 3. Objetivos de la observabilidad

| # | Objetivo | Cómo se mide | Acción del post-mortem |
|---|---|---|---|
| O1 | **Detectar cada una de las cinco fallas en minutos**, no en horas (MTTD objetivo < 5 min reales) | Hora de detección contra la bitácora del script | AC-1, AC-2, AC-5 |
| O2 | **Medir el negocio, no solo los servidores**: comparar solicitados vs. guardados, oportunidades vinculadas vs. creadas y pagos por resultado | Dashboard de Negocio con umbrales según SLO/SLA | AC-2 |
| O3 | **Aislar la causa técnica**: separar base de datos lenta, plataforma lenta y proveedor lento | Consultas PromQL I5–I8 en el dashboard de Infraestructura | AC-1 |
| O4 | **Notificar automáticamente a soporte** sin depender de una sucursal | Alarma CloudWatch sobre métrica personalizada + correo SNS | AC-4, AC-5 |
| O5 | **Responder "¿cuánto dinero perdemos por minuto?"** en tiempo real | Dashboard de Costos y Pérdidas en CLP | AC-3 |
| O6 | **Atribuir y justificar el costo** de la propia observabilidad | Etiquetado FinOps + proyección con AWS Pricing Calculator | AC-6, AC-7 |

---

## 4. Desarrollo de la solución

### 4.1 Arquitectura propuesta

![Arquitectura AWS de la solución de observabilidad de AndysMotors](evidencias/graficos/arquitectura-aws.png)

*Diagrama elaborado con el paquete oficial de íconos de arquitectura de AWS (Asset Package 07312025). Los números siguen el recorrido de los datos:*

| # | Flujo | Detalle |
|---|---|---|
| 1 | Clientes → HAProxy → plataformas → PostgreSQL | Tráfico del sitio, la agenda y los pagos de las 5 sucursales (puerto 80) |
| 2 | Plataformas → Prometheus | Scrape de `/metrics` (métricas RED y de negocio) cada 10 s; node_exporter aporta CPU, memoria y disco |
| 3 | Prometheus → Grafana | Consultas PromQL de los 3 dashboards |
| 4 | Equipo técnico → Grafana | Acceso al puerto 3000 solo desde la IP del autor (/32) |
| 5 | Plataformas → logs JSON | Cada evento con `servicio`, `mensaje`, `sucursal` y `request_id` en `/var/log/andysmotors/` |
| 6 | CloudWatch Agent → CloudWatch Logs | 6 archivos → 6 streams del log group `/andysmotors/plataformas` (30 días) |
| 7 | CloudWatch Logs → filtros métricos | 5 métricas personalizadas en el namespace `AndysMotors` y dashboard unificado |
| 8 | Alarma AC-5 → Amazon SNS | Con ≥ 1 agendamiento descartado en 1 minuto se publica en `andysmotors-soporte-alertas` |
| 9 | SNS → correo de soporte | Notificación ALARM y OK a de.hurtubia@duocuc.cl |

**Justificación de cada componente:**

| Componente | Por qué este y no otro |
|---|---|
| **Prometheus** + **node_exporter** | Las aplicaciones **ya exponían** las métricas de negocio en `/metrics` (post-mortem, sección 2.2); faltaba recolectarlas. Prometheus las toma cada 10 s **sin costo por métrica**, y node_exporter entrega CPU, memoria y disco de la EC2 (AC-1). |
| **Grafana** | Permite un dashboard por audiencia (técnica, comercial y financiera) con umbrales por color sobre los mismos datos (AC-1, AC-2, AC-3). |
| **CloudWatch Logs** + **CloudWatch Agent** | Los logs con la evidencia (`agendamiento descartado sin persistir`, sucursal y `request_id`) estaban en archivos locales. CloudWatch los centraliza, los conserva aunque la instancia se pierda y los consulta con Logs Insights (AC-4). |
| **Filtros métricos + alarma CloudWatch + SNS** | La alarma de soporte vive en un servicio administrado de AWS: **sigue funcionando aunque se caiga la EC2 de monitoreo**, y SNS notifica sin intervención humana (AC-5). |
| **Etiquetas + AWS Pricing Calculator** | Atribuyen el gasto al centro de costo y permiten proyectarlo frente a las pérdidas (AC-6, AC-7). |

**Decisiones técnicas:**

- **Red `host` en el stack de monitoreo.** Las 6 plataformas y HAProxy publican `/metrics` en puertos del host, así que Prometheus las alcanza como `localhost` sin unirse a la red Docker del caso.
- **Exposición mínima.** Grafana (3000), Prometheus (9090) y HAProxy stats (8404) se abren **solo a la IP del autor** (`/32`). node_exporter (9100) **nunca se abrió** ([C02](evidencias/registros/C02-grupo-seguridad.txt)).
- **Instancia t3.medium** (4 GB) para 11 contenedores en el laboratorio ([C08](evidencias/registros/C08-contenedores.txt)). En producción, el monitoreo iría en una instancia separada o en un servicio administrado.
- Evidencia del despliegue: instancia [C01](evidencias/capturas/C01-instancia.png), entorno del caso [C03](evidencias/capturas/C03-entorno-caso.png), salud y logs [C04](evidencias/capturas/C04-salud-y-logs.png). Cada una tiene también su [registro de texto](evidencias/registros/).

![Instancia EC2](evidencias/capturas/C01-instancia.png)

### 4.2 Plan de mejora: los tres tipos de monitoreo y cómo se correlacionan

La solución integra **monitoreo de infraestructura, de aplicación/negocio y de costos**, y cada falla del incidente queda cubierta por al menos uno:

| Falla | Infraestructura (técnico) | Aplicación / negocio (comercial) | Costos (gerencia) |
|---|---|---|---|
| `agenda_silenciosa` | **No la ve** (201, CPU baja): esa es la lección | N1 visitas guardadas, N2 solicitadas vs. guardadas, N6 por sucursal, **alarma AC-5** | P1 pérdida por visitas, P5 ritmo CLP/min |
| `db_lenta` | I6 latencia p95 por plataforma | — | Indirecto (más abandono) |
| `gateway_lento` | I7 latencia p95 del proveedor, I6 en Pagos | N5 pagos no aprobados | P3 |
| `crm_huerfano` | **No la ve** | N3 oportunidades con cliente | P2 |
| `gateway_rechazos` | I8 errores 402 por plataforma | N4 pagos por resultado, N5 | P3 |

**Correlación.** El dashboard técnico explica el *por qué* (qué componente se degradó). El de negocio muestra el *qué* (qué deja de pasarle al cliente) y el de costos, el *cuánto* (cuánto cuesta cada minuto). Las tres capas leen las mismas series de Prometheus, así que una caída en N1 y su pérdida en P1 ocurren en el mismo instante. El dashboard unificado de CloudWatch cruza además los logs: los `request_id` del evento llevan del panel al cliente afectado.

### 4.3 Métricas de infraestructura: exporters, Prometheus y PromQL

**Configuración** (archivos comentados línea por línea):

- [`infraestructura/docker-compose.yml`](infraestructura/docker-compose.yml): Prometheus v2.53.0 con **rotación de datos** por tiempo (15 días) y por tamaño (2 GB), node_exporter v1.8.1 y Grafana 11.1.0. La contraseña de Grafana va en un `.env` excluido de Git.
- [`prometheus/prometheus.yml`](prometheus/prometheus.yml): 4 *jobs* y 9 *targets*. Las plataformas se recolectan cada **10 s** (menor intervalo = menor tiempo de detección) con `scrape_timeout` de 5 s y etiquetas `capa` y `criticidad` (`alta` para Agenda, CRM, Pagos y el proveedor).
- [`grafana/provisioning/datasources/datasource.yml`](grafana/provisioning/datasources/datasource.yml): datasource declarado como código, con `uid` fijo para que los dashboards exportados lo encuentren.

Validación: `promtool check config` → **SUCCESS** ([C05](evidencias/registros/C05-promtool.txt)). Los **9 targets quedaron UP** ([C06](evidencias/registros/C06-prometheus-targets.txt)) durante toda la simulación, sin pérdida de muestras: el CSV cada 30 s tiene datos continuos de 15:30 a 16:33 UTC.

![Targets de Prometheus](evidencias/capturas/C06-prometheus-targets.png)

**Consultas PromQL orientadas a aislar fallas** (todas en [`prometheus/consultas_promql.txt`](prometheus/consultas_promql.txt), con su explicación):

**I5 · Disponibilidad técnica por plataforma (%)** — aísla la plataforma que devuelve 5xx. Evidencia: [foto C09](evidencias/capturas/C09-promql-disponibilidad.png) · [registro C09](evidencias/registros/C09-promql-disponibilidad.txt).

```promql
100 * sum by (servicio) (rate(http_requests_total{route!~"/metrics|/health|/admin.*", status_code!~"5.."}[2m]))
    / sum by (servicio) (rate(http_requests_total{route!~"/metrics|/health|/admin.*"}[2m]))
```

**I6 · Latencia p95 por plataforma (s)** — aísla `db_lenta` (suben stock, agenda, crm y pagos). Evidencia: [foto C10](evidencias/capturas/C10-promql-latencia-p95.png) · [registro C10](evidencias/registros/C10-promql-latencia-p95.txt).

```promql
histogram_quantile(0.95,
  sum by (le, servicio) (rate(http_request_duration_seconds_bucket{route!~"/metrics|/health|/admin.*"}[2m])))
```

**I7 · Latencia p95 del proveedor externo de pagos (s)** — separa "Pagos está lento" de "el tercero está lento". Evidencia: [foto C11](evidencias/capturas/C11-promql-proveedor.png) · [registro C11](evidencias/registros/C11-promql-proveedor.txt).

```promql
histogram_quantile(0.95,
  sum by (le) (rate(dependencia_request_duration_seconds_bucket{destino="gateway-externo"}[2m])))
```

**I8 · Respuestas con error por plataforma y código (req/min)** — aísla los 402 de `gateway_rechazos` y los 502 por *timeout*.

```promql
60 * sum by (servicio, status_code) (
  rate(http_requests_total{status_code=~"4..|5..", route!~"/metrics|/health|/admin.*"}[2m]))
```

**Por qué están optimizadas:**

- `rate()` sobre ventanas de 2 min (12 muestras) da la velocidad actual y corrige reinicios de contadores.
- `sum by (le, servicio)` **antes** de `histogram_quantile` agrega los buckets conservando `le`. Promediar percentiles ya calculados sería matemáticamente incorrecto.
- El filtro `route!~"/metrics|/health|/admin.*"` excluye el tráfico del propio monitoreo, que de otro modo diluye los errores reales.
- Cada consulta responde a una pregunta distinta: errores, latencia propia, latencia del tercero y códigos. No hay lógica repetida.

![Consulta I6 durante db_lenta](evidencias/capturas/C10-promql-latencia-p95.png)

### 4.4 Instrumentación y logs centralizados (CloudWatch)

- **Agente:** [`cloudwatch/amazon-cloudwatch-agent.json`](cloudwatch/amazon-cloudwatch-agent.json), explicado campo por campo en [`cloudwatch/README.md`](cloudwatch/README.md). Envía los 6 logs JSON al log group `/andysmotors/plataformas`, con un stream por plataforma y **retención de 30 días** ([C16](evidencias/registros/C16-log-group.txt)).
- **Métricas personalizadas de negocio:** los logs se convierten en métricas del namespace `AndysMotors` con 5 filtros métricos ([`cloudwatch/filtros-metricos.sh`](cloudwatch/filtros-metricos.sh), [C18](evidencias/registros/C18-filtros-metricos.txt)):

| Filtro | Patrón | Métrica | Falla que revela |
|---|---|---|---|
| `agenda-descartados` | `{ $.mensaje = "agendamiento descartado sin persistir" }` | `AgendamientosDescartados` | `agenda_silenciosa` |
| `crm-oportunidades-sin-cliente` | `{ $.mensaje = "oportunidad creada sin cliente asociado" }` | `OportunidadesSinCliente` | `crm_huerfano` |
| `pagos-no-aprobados` | `{ $.servicio = "pagos" && $.mensaje = "peticion atendida" && $.status >= 400 }` | `PagosNoAprobados` | `gateway_rechazos`, `gateway_lento` |
| `peticiones-lentas` | `{ $.mensaje = "peticion atendida" && $.duracion_ms > 2000 }` | `PeticionesLentasSLO` | `db_lenta` |
| `errores-aplicacion` | `{ $.nivel = "error" }` | `ErroresAplicacion` | Todas |

- **Dashboard unificado `AndysMotors-EFT-Unificado`** ([JSON](cloudwatch/dashboard-unificado.json), [C20](evidencias/registros/C20-dashboard-unificado.txt)), con 7 widgets que procesan los logs del incidente:
  - **W1:** las 5 métricas personalizadas por minuto.
  - **W2:** eventos warn/error por plataforma (Logs Insights).
  - **W3:** agendamientos descartados por sucursal.
  - **W4:** latencia p95 calculada desde los logs.
  - **W5:** últimos 20 errores con su `request_id`.
  - **W6:** estado de la alarma AC-5.
  - **W7:** CPU de la EC2, que se mantuvo baja (lo que se miraba el 14 de noviembre).
- **Logs Insights** ([consultas](cloudwatch/consultas-logs-insights.md)): en la prueba controlada, los descartes se repartieron entre las 5 sucursales, de 105 a 125 cada una ([C19](evidencias/registros/C19-logs-insights-sucursal.txt)). Eso permite avisar a cada sucursal, como debió hacerse con Maipú.

### 4.5 Umbrales de alerta fundamentados en los SLA/SLO

Criterio general: **verde = cumple el SLO; amarillo = incumple el SLO pero respeta el SLA (se está gastando el presupuesto de error); rojo = incumple el SLA (compromiso con el cliente)**. Los umbrales reales configurados en Grafana están en el registro [C12](evidencias/registros/C12-umbrales-paneles.txt).

| Señal | Verde | Amarillo | Rojo | Fundamento en el SLA y en el rubro |
|---|---|---|---|---|
| I5 Disponibilidad por plataforma | ≥ 99,5% | 99 – 99,5% | < 99% | SLO 99,5% / SLA 99%. Pagos cayó a 85,9% el 14/11 |
| I6 Latencia p95 por plataforma | < 2 s | 2 – 3 s | ≥ 3 s | SLO ≤ 2 s / SLA ≤ 3 s. Pagos llegó a 7,4 s |
| I7 Latencia p95 del proveedor | < 1 s | 1 – 3 s | ≥ 3 s | Lo normal es ~0,25 s. Desde 1 s el proveedor ya se come la mitad del SLO de Pagos |
| N1 Visitas guardadas | ≥ 99% | 98 – 99% | < 98% | SLI de éxito de negocio: SLO 99% / SLA 98% |
| N3 Oportunidades con cliente | ≥ 99% | 95 – 99% | < 95% | Cada oportunidad sin dueño vale CLP 186.480 y el 40% no se recontacta |
| N5 Pagos no aprobados | < 6% | 6 – 10% | ≥ 10% | Tasa normal de rechazo: 4%. Por sobre ese valor, cada fallo en exceso cuesta 22% × CLP 1.132.200 |
| P1–P5 Pérdida estimada | < 1 mes de observabilidad | ≥ CLP 36.015 | ≥ CLP 360.150 | Amarillo: la falla ya costó más que un mes del monitoreo. Rojo: más que 10 meses |
| I2 CPU EC2 | < 70% | 70 – 85% | ≥ 85% | Capacidad de la t3.medium. **No es alarma de negocio:** la CPU no superó el 46% el 14/11 |
| **Alarma AC-5** | 0 | — | **≥ 1 descarte en 1 minuto** | Ver 4.6 |

**Tolerancia del rubro.** En un concesionario, cada visita agendada vale CLP 279.720 de margen esperado y una visita fantasma genera además reseñas negativas. Por eso los indicadores de negocio tienen umbrales más estrictos que la infraestructura. Los paneles de pérdida usan el umbral financiero de la Fase 9 (el registro C12 muestra 35.700, el valor previo al estimate oficial; el dashboard final usa 36.015).

### 4.6 Alarma operativa y notificación a soporte (AC-5)

Configuración ([`cloudwatch/alarma-sns.sh`](cloudwatch/alarma-sns.sh), [C22](evidencias/registros/C22-alarma-config.txt)):

| Parámetro | Valor | Por qué |
|---|---|---|
| Alarma | `AndysMotors-AC5-AgendamientosDescartados` | Nombre con la acción del post-mortem |
| Métrica | `AndysMotors/AgendamientosDescartados` (**personalizada**, creada por filtro métrico) | Mide directamente el síntoma de negocio que nadie vio |
| Estadística / período | Suma / 60 s | Un minuto es la granularidad mínima estándar |
| Umbral | **≥ 1**, 1 de 1 puntos | En operación normal la métrica vale **0**. A 1,7 clientes perdidos por minuto (486 en 278 min), esperar más de un minuto ya consume presupuesto de error |
| Datos faltantes | `notBreaching` | Sin logs no hay descartes: evita falsas alarmas |
| Acciones | SNS `andysmotors-soporte-alertas` en **ALARM y en OK** | Soporte sabe cuándo empieza la falla y cuándo se confirma la recuperación |
| Descripción | Incluye la acción: *"revisar el último despliegue de Agenda y hacer rollback"* | Convierte la alerta en un *runbook* |

**Suscripción confirmada** a de.hurtubia@duocuc.cl ([C21](evidencias/registros/C21-sns-suscripcion.txt), [foto](evidencias/capturas/C21-sns-suscripcion.png), [correo de confirmación](evidencias/alarmas_sns/correo-confirmacion-suscripcion.txt)). Antes de la simulación se hizo una prueba de notificación ([prueba ALARM](evidencias/alarmas_sns/C22b-correo-prueba-alarma.png), [prueba OK](evidencias/alarmas_sns/C22c-correo-prueba-ok.png)).

**Notificación real durante la simulación:**

![Correo de la alarma](evidencias/alarmas_sns/alerta_correo.png)

- **ALARM a las 15:43:01 UTC**, con motivo *"Threshold Crossed: 1 out of the last 1 datapoints [22.0 (08/12/26 15:42:00)]"* ([texto del correo](evidencias/alarmas_sns/correo-alarma.txt)).
- **OK a las 16:30:01 UTC**, 101 s después del *rollback* de Agenda ([texto del correo](evidencias/alarmas_sns/correo-ok.txt), [foto C35](evidencias/capturas/C35-correo-ok.png)).
- Historial completo de la alarma: [C30](evidencias/registros/C30-alarma-historial.txt).

**Cómo previene la recurrencia.** Con esta alarma, un despliegue que deja de guardar agendamientos se detecta **en el primer minuto con descartes**, y la descripción indica la acción: *rollback*. El correo de OK confirma que el *rollback* funcionó. Así, la falla que el 14/11 duró 4 h 38 min queda acotada al tiempo de reacción del equipo. Además, como la alarma vive en CloudWatch y no en la EC2, sigue funcionando aunque se caiga el stack de monitoreo.

### 4.7 Trazabilidad de la métrica personalizada (del log al correo)

| # | Etapa | Hora UTC | Evidencia |
|---|---|---|---|
| 1 | Se enciende `agenda_silenciosa` | 15:42:00 | [Bitácora del script](evidencias/bitacora/bitacora_incidente_20261208-153000.csv) |
| 2 | Agenda escribe el log JSON `"agendamiento descartado sin persistir"` con sucursal y `request_id` | desde 15:42:00 | [C17](evidencias/registros/C17-evento-descartado.txt) |
| 3 | El CloudWatch Agent lo envía al log group `/andysmotors/plataformas`, stream `agenda` | segundos después | [C16](evidencias/registros/C16-log-group.txt) |
| 4 | El filtro métrico `agenda-descartados` suma +1 por evento | continuo | [C18](evidencias/registros/C18-filtros-metricos.txt) |
| 5 | La métrica `AgendamientosDescartados` registra **22 en el minuto 15:42** (umbral ≥ 1) | 15:42:00 | [C32](evidencias/registros/C32-metrica-alarma.txt) |
| 6 | La alarma pasa de **OK a ALARM** | **15:43:01** | [C30](evidencias/registros/C30-alarma-historial.txt) |
| 7 | SNS envía el correo a soporte | **15:43:01** | [Correo](evidencias/alarmas_sns/correo-alarma.txt) · [foto](evidencias/alarmas_sns/alerta_correo.png) |
| 8 | *Rollback* → la métrica vuelve a 0 → OK y correo | 16:28:20 → 16:30:01 | [C30](evidencias/registros/C30-alarma-historial.txt) · [correo OK](evidencias/alarmas_sns/correo-ok.txt) |

**Del encendido de la falla al correo de soporte: 61 segundos.**

![Métrica de la alarma minuto a minuto](evidencias/graficos/G-trazabilidad-metrica-alarma.png)

### 4.8 Dashboards de Grafana

Los tres dashboards se exportaron como JSON: [Infraestructura](grafana/dashboards/infraestructura.json), [Negocio](grafana/dashboards/negocio.json) y [Costos y Pérdidas](grafana/dashboards/costos-perdidas.json). Todos cumplen los requisitos mínimos de la pauta: más de 3 paneles con tipos distintos de visualización, títulos con unidades, ejes rotulados y semaforización según SLO/SLA ([C12](evidencias/registros/C12-umbrales-paneles.txt)).

| Dashboard | Audiencia y lenguaje | Paneles y tipos |
|---|---|---|
| **Infraestructura** | Equipo técnico / SRE · jerga técnica | I1 targets (*state timeline*), I2 CPU (serie de tiempo), I3 memoria (*gauge*), I4 disco (*bar gauge*), I5 disponibilidad (*stat*), I6 latencia p95, I7 latencia del proveedor, I8 errores por código |
| **Negocio** | Gerencia comercial · lenguaje ejecutivo | N1 "¿Qué % de las visitas agendadas queda realmente guardado?" (*gauge*), N2 solicitadas vs. guardadas por minuto, N3 oportunidades con cliente (*stat*), N4 resultado de los pagos (*pie*), N5 pagos no aprobados vs. 4% normal, N6 visitas perdidas por sucursal (*bar gauge*), N7 monto aprobado |
| **Costos y Pérdidas** | Gerencia general y finanzas · pesos chilenos | P0 supuestos del cálculo (texto), P1–P3 pérdida por Agenda, CRM y Pagos, P4 pérdida total, P5 ritmo de pérdida en CLP/min (apilado), P6 costo mensual de la observabilidad, P7 "¿Cuántos meses de observabilidad paga la pérdida del período?" (*gauge*) |

Línea base antes de las fallas: [Infraestructura C27](evidencias/capturas/C27-linea-base-infraestructura.png), [Negocio C28](evidencias/capturas/C28-linea-base-negocio.png) y [Costos C29](evidencias/capturas/C29-linea-base-costos.png). Estado al final de la simulación: [C36](evidencias/capturas/C36-final-infraestructura.png), [C37](evidencias/capturas/C37-final-negocio.png) y [C38](evidencias/capturas/C38-final-costos.png).

### 4.9 Evidencias dinámicas y tiempos de detección

**Negocio en rojo mientras la infraestructura sigue en verde.** Esta es la ceguera técnica del 14 de noviembre, ahora visible:

| Negocio (G01): N1 cae de 100% a 88,9% en 38 s | Infraestructura en el mismo minuto (G02): todo verde |
|---|---|
| ![G01 Negocio](evidencias/dashboards_dinamicos/negocio.gif) | ![G02 Infraestructura en verde](evidencias/dashboards_dinamicos/G02-infra-ceguera.gif) |

| Infraestructura (G03): `db_lenta`, I6 cruza 2 s | Infraestructura (G04): `gateway_lento`, I7 sube a 8,3 s |
|---|---|
| ![G03](evidencias/dashboards_dinamicos/infraestructura.gif) | ![G04](evidencias/dashboards_dinamicos/G04-gateway-lento.gif) |

| Negocio y Costos (G05): `gateway_rechazos` y `crm_huerfano` | Costos y Pérdidas (G06): pérdida acumulando en CLP |
|---|---|
| ![G05](evidencias/dashboards_dinamicos/G05-pagos-crm.gif) | ![G06](evidencias/dashboards_dinamicos/costos_finops.gif) |

Recuperación (G07): ![G07](evidencias/dashboards_dinamicos/G07-recuperacion.gif)

**Tiempos de detección medidos** (encendido según la bitácora; detección según el historial de la alarma o la primera muestra fuera de umbral en el CSV cada 30 s):

| Falla | ON (UTC) | Detectada por | Detección (UTC) | MTTD real | Equivalente al incidente (×6) | Post-mortem |
|---|---|---|---|---|---|---|
| `agenda_silenciosa` | 15:42:00 | **Alarma AC-5 + correo SNS** | 15:43:01 | **61 s** | ≈ 6 min | 3 h 08 min |
| `agenda_silenciosa` | 15:42:00 | N1 < 98% (88,9%) | 15:42:38 | 38 s | ≈ 4 min | 3 h 08 min |
| `db_lenta` | 15:50:50 | I6 p95 > 2 s (2,07 s) | 15:52:12 | 82 s | ≈ 8 min | No detectada |
| `gateway_lento` | 15:56:40 | I7 p95 > 1 s (8,3 s) | 15:57:15 | 35 s | ≈ 3,5 min | Ticket P3 sin escalar |
| `crm_huerfano` | 16:01:40 | N3 < 95% (89,7%) | 16:02:17 | 37 s | ≈ 3,7 min | No detectada |
| `gateway_rechazos` | 16:05:00 | N5 > 10% (17,4%) | 16:05:49 | 49 s | ≈ 4,9 min | No detectada |

![Tiempos de detección](evidencias/graficos/G-tiempos-deteccion.png)

### 4.10 Estrategia FinOps

#### Etiquetado de recursos (AC-6)

Los 7 recursos del caso llevan la misma taxonomía de 6 etiquetas ([`finops/etiquetado.md`](finops/etiquetado.md), [`finops/etiquetado.sh`](finops/etiquetado.sh), [C24](evidencias/registros/C24-recursos-etiquetados.txt), [C25](evidencias/registros/C25-etiquetas-ec2.txt)):

| Clave | Valor | Uso en el análisis de costos |
|---|---|---|
| `Proyecto` | `AndysMotors` | Agrupa todo el gasto del caso |
| `Entorno` | `lab-eft` | Separa laboratorio de producción |
| `CentroCosto` | `TI-Observabilidad` | Presupuesto que financia AC-1 a AC-7 |
| `Componente` | `monitoreo` · `logs` · `alertas` | Costo por capa de la solución |
| `Responsable` | `de.hurtubia` | Dueño del recurso |
| `Evaluacion` | `ADY1103-EFT` | Trazabilidad y limpieza |

Recursos etiquetados: instancia EC2, volumen EBS, grupo de seguridad, log group, tópico SNS, alarma y dashboard de CloudWatch. En el Learner Lab, *Tag Editor* y las etiquetas de asignación de costos de Billing están bloqueados, así que la verificación se hizo con la API equivalente (`resourcegroupstaggingapi get-resources`). En producción se activarían `Proyecto`, `CentroCosto` y `Componente` en Cost Explorer.

![Recursos etiquetados](evidencias/capturas/C24-recursos-etiquetados.png)

#### Proyección financiera (AC-7)

Detalle completo en [`finops/proyeccion-financiera.md`](finops/proyeccion-financiera.md). Estimate oficial: [CSV](finops/pricing-calculator-estimate.csv), [resumen C40](evidencias/capturas/C40-pricing-calculator-resumen.png) y [servicios C40b](evidencias/capturas/C40b-pricing-calculator-servicios.png).

**Costo de la solución** (us-east-1, On-Demand, 1 USD = CLP 950):

| Servicio | Configuración | USD/mes |
|---|---|---|
| Amazon EC2 | 1 × t3.medium Linux 730 h + EBS 20 GB | 31,97 |
| Amazon CloudWatch | **8,6 GB/mes** de logs (volumen real medido: 28,7 MB/h × 10 h × 30 días, [C40](evidencias/registros/C40-volumen-logs.txt)), 5 métricas personalizadas, 1 alarma, 1 dashboard | 5,94 |
| Amazon SNS (correo) | Capa gratuita | 0,00 |
| **Total** | | **37,91 USD = CLP 36.015/mes = CLP 432.174/año** |

**Pérdidas evitables.** Las pérdidas del post-mortem son proporcionales a la duración de cada falla. Con la solución, cada falla dura *D* = MTTD medido (equivalente al incidente) + 30 min de *rollback* o mitigación:

> P_con = P_real × D / T_real  ·  Evitable = P_real − P_con

| Falla | Pérdida real | Duración real | *D* | Pérdida con observabilidad | **Pérdida evitada** |
|---|---|---|---|---|---|
| Agenda | CLP 76.083.840 | 278 min | 36,1 min | CLP 9.879.952 | **CLP 66.203.888** |
| CRM | CLP 12.121.200 | 145 min | 33,7 min | CLP 2.817.134 | **CLP 9.304.066** |
| Pagos | CLP 53.213.400 | 160 min | 33,5 min | CLP 11.141.556 | **CLP 42.071.844** |
| **Total** | **CLP 141.418.440** | | | **CLP 23.838.642** | **CLP 117.579.798** |

**Indicadores para la gerencia:**

| Indicador | Valor |
|---|---|
| Costo por minuto del incidente | CLP 141.418.440 / 278 min ≈ **CLP 508.700/min** |
| Punto de equilibrio | Un año de observabilidad (CLP 432.174) = **0,85 min (≈ 51 s)** de incidente |
| Retorno de un solo incidente evitado | CLP 117.579.798 / CLP 432.174 ≈ **272 veces** el costo anual |
| MTTD de la falla principal | De **188 min** a **≈ 6 min** equivalentes |

**Optimización FinOps:**

- La EC2 es el 84% del costo: en producción conviene un Savings Plan o una instancia reservada.
- Los logs son el componente variable. Filtrar en el agente las líneas de `/metrics` y `/health` (el 45% de `pagos.log`) reduce la ingesta sin perder señal.
- Retención de 30 días en vez de "nunca expira".
- Las métricas técnicas y de negocio quedan en Prometheus, sin costo por serie. En CloudWatch solo hay 5 métricas, las que alimentan alarmas.
- Rotación de Prometheus: 15 días o 2 GB.

**Sobre el panel P4 en la simulación.** P4 acumuló CLP 794 millones al minuto 43 ([C33](evidencias/registros/C33-perdida-al-hito.txt), [foto](evidencias/capturas/C33-perdida-al-hito.png)). La cifra es mayor que la del post-mortem porque la simulación comprime 6 horas en 1 y genera ~60 descartes por minuto. **El panel demuestra que la valorización funciona en tiempo real**; para la proyección financiera se usan las cifras del post-mortem, como indica el material del docente.

---

## 5. Conclusiones

**La observabilidad implementada habría convertido un incidente de cinco horas en uno de minutos.** En la reproducción completa del incidente, la solución detectó las cinco fallas entre 35 y 82 segundos después de encenderse, y la falla más costosa llegó por correo a soporte en **61 segundos**. El 14 de noviembre la detectó, 3 h 08 min después, un cliente en el mesón de la sucursal Maipú. Ninguna de las cinco fallas necesitó que alguien estuviera mirando una pantalla.

**La causa raíz del incidente no era técnica, era de enfoque.** Las señales existían: las aplicaciones exponían métricas de negocio y escribían cada descarte en sus logs. Lo que faltaba era recolectarlas, compararlas contra un objetivo y alertar. Por eso la pieza central del plan no es un dashboard de CPU, sino el indicador "visitas solicitadas vs. guardadas" y una alarma sobre los descartes. El dashboard de Infraestructura siguió en verde durante `agenda_silenciosa` (G02) y confirma la lección: medir solo servidores sanos no protege al negocio.

**Las tres capas se complementan.** Infraestructura explica *por qué* (base de datos o proveedor), Negocio muestra *qué* le pasa al cliente y Costos dice *cuánto* cuesta cada minuto. Esa última respuesta faltó el día del incidente y dejó el problema de pagos como un ticket P3 durante una hora.

**Es una inversión, no un gasto.** CLP 36.015 al mes (CLP 432.174 al año) equivalen a 51 segundos del incidente. Un solo evento como el del 14 de noviembre evitado devuelve unas 272 veces el costo anual. El etiquetado permite atribuir ese gasto al centro de costo `TI-Observabilidad` y defenderlo cada mes.

**Siguientes pasos recomendados:**

- Llevar la solución a producción con el monitoreo en una instancia separada, Grafana con HTTPS y SSO, y una alarma adicional para pagos no aprobados.
- Aplicar las acciones de proceso del post-mortem: no desplegar en días de campaña (AC-8), mover los reportes a una réplica de lectura (AC-9) y agregar pruebas de despliegue que verifiquen la persistencia en la base de datos, no solo el código HTTP (AC-10).

---

## 6. Índice de evidencias

Cada evidencia tiene una **foto** (o GIF) y, cuando corresponde, un **registro de texto** con fecha UTC, obtenido con la AWS CLI o la API de Prometheus y Grafana desde la EC2.

| ID | Qué demuestra | Foto / GIF | Registro de texto | Sección |
|---|---|---|---|---|
| C01 | Instancia t3.medium con LabInstanceProfile | [foto](evidencias/capturas/C01-instancia.png) | [txt](evidencias/registros/C01-instancia.txt) | 4.1 |
| C02 | Reglas del grupo de seguridad | [foto](evidencias/capturas/C02-grupo-seguridad.png) | [txt](evidencias/registros/C02-grupo-seguridad.txt) | 4.1 |
| C03 | 8 contenedores del caso | [foto](evidencias/capturas/C03-entorno-caso.png) | [txt](evidencias/registros/C03-entorno-caso.txt) | 4.1 |
| C04 | Health de las 6 plataformas y logs | [foto](evidencias/capturas/C04-salud-y-logs.png) | [txt](evidencias/registros/C04-salud-y-logs.txt) | 4.4 |
| C05 | `prometheus.yml` válido | [foto](evidencias/capturas/C05-promtool.png) | [txt](evidencias/registros/C05-promtool.txt) | 4.3 |
| C06 | 9 targets UP | [foto](evidencias/capturas/C06-prometheus-targets.png) | [txt](evidencias/registros/C06-prometheus-targets.txt) | 4.3 |
| C07 | Datasource de Grafana | [foto](evidencias/capturas/C07-grafana-datasource.png) | [txt](evidencias/registros/C07-grafana-datasource.txt) | 4.3 |
| C08 | 11 contenedores y memoria | [foto](evidencias/capturas/C08-contenedores.png) | [txt](evidencias/registros/C08-contenedores.txt) | 4.1 |
| C09–C11 | Consultas PromQL I5, I6 e I7 | [C09](evidencias/capturas/C09-promql-disponibilidad.png) · [C10](evidencias/capturas/C10-promql-latencia-p95.png) · [C11](evidencias/capturas/C11-promql-proveedor.png) | [C09](evidencias/registros/C09-promql-disponibilidad.txt) · [C10](evidencias/registros/C10-promql-latencia-p95.txt) · [C11](evidencias/registros/C11-promql-proveedor.txt) | 4.3 |
| C12 | Umbrales de color de los paneles | [foto](evidencias/capturas/C12-umbrales-paneles.png) | [txt](evidencias/registros/C12-umbrales-paneles.txt) | 4.5 |
| C13–C15 | Los 3 dashboards | [C13](evidencias/capturas/C13-dashboard-infraestructura.png) · [C14](evidencias/capturas/C14-dashboard-negocio.png) · [C15](evidencias/capturas/C15-dashboard-costos.png) | [JSON](grafana/dashboards/) | 4.8 |
| C16 | Log group, 30 días, 6 streams | — | [txt](evidencias/registros/C16-log-group.txt) | 4.4 |
| C17 | Evento JSON de agendamiento descartado | — | [txt](evidencias/registros/C17-evento-descartado.txt) | 4.7 |
| C18 | 5 filtros métricos | — | [txt](evidencias/registros/C18-filtros-metricos.txt) | 4.4 |
| C19 | Logs Insights por sucursal | — | [txt](evidencias/registros/C19-logs-insights-sucursal.txt) | 4.4 |
| C20 | Dashboard unificado | — | [txt](evidencias/registros/C20-dashboard-unificado.txt) · [JSON](cloudwatch/dashboard-unificado.json) | 4.4 |
| C21 | Suscripción SNS confirmada | [foto](evidencias/capturas/C21-sns-suscripcion.png) | [txt](evidencias/registros/C21-sns-suscripcion.txt) | 4.6 |
| C22 | Configuración de la alarma | [prueba ALARM](evidencias/alarmas_sns/C22b-correo-prueba-alarma.png) · [prueba OK](evidencias/alarmas_sns/C22c-correo-prueba-ok.png) | [txt](evidencias/registros/C22-alarma-config.txt) | 4.6 |
| C23 | Correo de confirmación | [foto](evidencias/capturas/C23-correo-confirmacion.png) | [txt](evidencias/alarmas_sns/correo-confirmacion-suscripcion.txt) | 4.6 |
| C24–C25 | Recursos etiquetados | [C24](evidencias/capturas/C24-recursos-etiquetados.png) · [C25](evidencias/capturas/C25-etiquetas-ec2.png) | [C24](evidencias/registros/C24-recursos-etiquetados.txt) · [C25](evidencias/registros/C25-etiquetas-ec2.txt) | 4.10 |
| C27–C29 | Línea base de los 3 dashboards | [C27](evidencias/capturas/C27-linea-base-infraestructura.png) · [C28](evidencias/capturas/C28-linea-base-negocio.png) · [C29](evidencias/capturas/C29-linea-base-costos.png) | [txt](evidencias/registros/C27-linea-base.txt) | 4.8 |
| C30 | Alarma OK → ALARM → OK | — | [txt](evidencias/registros/C30-alarma-historial.txt) | 4.6–4.7 |
| C31 | Correo SNS de la alarma | [foto](evidencias/alarmas_sns/alerta_correo.png) | [txt](evidencias/alarmas_sns/correo-alarma.txt) | 4.6–4.7 |
| C32 | Métrica personalizada por minuto | [gráfico](evidencias/graficos/G-trazabilidad-metrica-alarma.png) | [txt](evidencias/registros/C32-metrica-alarma.txt) | 4.7 |
| C33 | Pérdida acumulada al hito (P4) | [foto](evidencias/capturas/C33-perdida-al-hito.png) | [txt](evidencias/registros/C33-perdida-al-hito.txt) | 4.10 |
| C34 | Eventos del incidente en Logs Insights | — | [txt](evidencias/registros/C34-eventos-incidente.txt) | 2.5 |
| C35 | Correo de vuelta a OK | [foto](evidencias/capturas/C35-correo-ok.png) | [txt](evidencias/alarmas_sns/correo-ok.txt) | 4.6 |
| C36–C38 | Dashboards al final de la simulación | [C36](evidencias/capturas/C36-final-infraestructura.png) · [C37](evidencias/capturas/C37-final-negocio.png) · [C38](evidencias/capturas/C38-final-costos.png) | [JSON](grafana/dashboards/) | 4.8 |
| C40 | Estimate de Pricing Calculator y volumen de logs | [C40](evidencias/capturas/C40-pricing-calculator-resumen.png) · [C40b](evidencias/capturas/C40b-pricing-calculator-servicios.png) | [CSV](finops/pricing-calculator-estimate.csv) · [txt](evidencias/registros/C40-volumen-logs.txt) | 4.10 |
| G01–G07 | Dashboards reaccionando al incidente | [carpeta de GIF](evidencias/dashboards_dinamicos/) | [CSV cada 30 s](evidencias/registros/metricas_simulacion_20261208_1530.csv) | 4.9 |
| Bitácora | Hora real de cada falla | — | [CSV](evidencias/bitacora/bitacora_incidente_20261208-153000.csv) | 2.5 |

C16–C20, C30, C32 y C34 no tienen foto porque la consola de CloudWatch no cargaba en el navegador del autor (ver Anexo A). Están respaldadas por registros de texto obtenidos con la AWS CLI, con hora UTC.

---

## 7. Estructura del repositorio

```
ADY1103-EFT/
├── README.md                         ← este informe
├── app/README.md                     ← enlace al entorno AndysMotors del docente
├── infraestructura/docker-compose.yml← Prometheus + node_exporter + Grafana (comentado)
├── prometheus/
│   ├── prometheus.yml                ← 4 jobs, 9 targets (comentado)
│   └── consultas_promql.txt          ← consultas I5–I8 y de los dashboards, explicadas
├── grafana/
│   ├── provisioning/datasources/datasource.yml
│   └── dashboards/                   ← infraestructura.json · negocio.json · costos-perdidas.json
├── cloudwatch/                       ← agente, filtros métricos, alarma SNS, dashboard unificado, Logs Insights
├── finops/                           ← etiquetado, proyección financiera, estimate CSV
├── scripts/                          ← registrar.sh · registrar_metricas.sh (evidencias en texto)
├── ia/prompts.md                     ← prompts de IA utilizados
├── evidencias/
│   ├── capturas/                     ← fotos C01–C40
│   ├── dashboards_dinamicos/         ← GIF G01–G07
│   ├── alarmas_sns/                  ← correos SNS (foto y texto)
│   ├── registros/                    ← evidencias en texto con fecha UTC + CSV de indicadores
│   ├── graficos/                     ← gráficos generados desde los registros
│   └── bitacora/                     ← bitácora del script de simulación
└── presentacion/                     ← presentación ejecutiva (PPTX y PDF)
```

---

## Anexo A. Notas de operación del laboratorio

### Cambio de reglas del grupo de seguridad (2026-12-08)

El grupo `andys-motors-eft-sg` (`sg-09099f1c4596dba08`) abre Grafana (3000), Prometheus (9090) y las estadísticas de HAProxy (8404) **solo a la IP pública del autor** (`/32`). Esa IP cambió durante la EFT, así que las reglas se actualizaron desde la EC2 con la AWS CLI:

| Momento (UTC) | Acción | Puertos | Origen |
|---|---|---|---|
| 2026-12-08 16:31 | `authorize-security-group-ingress` (Grafana, Prometheus, HAProxy-stats) | 3000, 9090, 8404 | 181.42.194.45/32 (IP nueva) |
| 2026-12-08 16:38 | `revoke-security-group-ingress`, después de la simulación de la Fase 8 | 3000, 9090, 8404 | 190.215.174.86/32 (IP anterior) |

Las reglas 22 (SSH) y 80 (sitio, HAProxy) siguen abiertas a `0.0.0.0/0`, y 9100 (node_exporter) nunca se abrió. El registro [C02](evidencias/registros/C02-grupo-seguridad.txt) y su captura muestran las reglas de la Fase 2, con la IP anterior.

### Evidencias de la Fase 8 (simulación del 2026-12-08, 15:30:00–16:31:42 UTC)

- **G07 (recuperación)** se grabó a las 16:33 UTC, con el sistema ya recuperado. La IP del autor cambió durante la simulación y el acceso a Grafana se cortó hasta actualizar el grupo de seguridad. La recuperación minuto a minuto queda respaldada por el [CSV de indicadores](evidencias/registros/metricas_simulacion_20261208_1530.csv) (filas 16:18–16:31 UTC) y por el historial de la alarma.
- **C30, C32 y C34 no tienen foto** porque la consola de CloudWatch no cargaba en el navegador del autor. Quedan cubiertas por sus registros de texto, obtenidos con la AWS CLI y con hora UTC, y por los correos SNS, que confirman las mismas horas. Por el mismo motivo faltan las fotos C16–C20 y C22.

### IP pública de la instancia

La EC2 `andys-motors-eft` cambia de IP pública en cada sesión del Learner Lab (3.85.79.255 en las Fases 2–7; 54.224.210.205 en la Fase 8). Los registros de texto guardan el host privado (`ip-172-31-36-159.ec2.internal`), que no cambia.
