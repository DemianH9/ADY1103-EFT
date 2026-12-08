# Taxonomía de etiquetado FinOps (AC-6)

Todos los recursos del caso llevan las mismas 6 etiquetas. Se aplican con
[`etiquetado.sh`](etiquetado.sh) y se verifican en *Tag Editor* (captura C24) y en los
registros [C24](../evidencias/registros/C24-recursos-etiquetados.txt) y
[C25](../evidencias/registros/C25-etiquetas-ec2.txt).

| Clave | Valor | Para qué sirve |
| --- | --- | --- |
| `Proyecto` | `AndysMotors` | Agrupa todo el gasto del caso |
| `Entorno` | `lab-eft` | Separa laboratorio de producción |
| `CentroCosto` | `TI-Observabilidad` | Presupuesto al que se carga la inversión AC-1 a AC-7 |
| `Componente` | `monitoreo`, `logs` o `alertas` | Costo por capa de la solución |
| `Responsable` | `de.hurtubia` | Quién responde por el recurso |
| `Evaluacion` | `ADY1103-EFT` | Trazabilidad académica y limpieza final |

## `Componente` por recurso

| Recurso | Componente |
| --- | --- |
| Instancia EC2 `andys-motors-eft`, volumen EBS y grupo de seguridad `andys-motors-eft-sg` | `monitoreo` (en el lab la instancia aloja plataforma y stack; en producción se separarían) |
| Dashboard de CloudWatch `AndysMotors-EFT-Unificado` | `monitoreo` |
| Log group `/andysmotors/plataformas` | `logs` |
| Tópico SNS `andysmotors-soporte-alertas` y alarma `AndysMotors-AC5-AgendamientosDescartados` | `alertas` |

## Limitaciones del Learner Lab

- **Tag Editor no se puede usar:** el rol del Learner Lab no tiene permiso para Resource
  Explorer, así que la búsqueda `Proyecto=AndysMotors` en *Resource Groups & Tag Editor* falla.
  La evidencia C24 se obtuvo con la API equivalente (`aws resourcegroupstaggingapi get-resources
  --tag-filters Key=Proyecto,Values=AndysMotors`, registro C24) y la foto C24 es esa salida en
  forma de tabla: 7 recursos con las 6 etiquetas.
- Las *etiquetas de asignación de costos* no se pueden activar en Billing desde el Learner Lab.
  En producción se activan `Proyecto`, `CentroCosto` y `Componente` para ver el gasto por
  etiqueta en Cost Explorer.
