# Hoja de ruta — Movilidad GDL

Plan general de versiones. Cada versión se desarrolla sólo tras aprobar la
anterior. **No se adelantan funcionalidades de versiones posteriores.**

| Versión | Alcance | Estado |
|---|---|---|
| 0.1 | Mapa simplificado de la ZMG y estaciones de la Línea 1 | ✅ Entregada |
| 0.2 | Trenes, horarios y frecuencias (operación de la Línea 1) | ✅ Entregada, pendiente de aprobación |
| 0.3 | Simulación de pasajeros y demanda | ⏸ No iniciada (requiere aprobación) |
| 0.4 | Macrobús y transbordos | Pendiente |
| 0.5 | Finanzas: ingresos, gastos y mantenimiento | Pendiente |
| 0.6 | Líneas 2 y 3 | Pendiente |
| 1.0 | Red metropolitana completa y posibilidad de expansión | Pendiente |

## 0.1 — Mapa y Línea 1 (entregada)

- Mapa vectorial de cinco municipios, vialidad jerarquizada y vías férreas de
  contexto (OpenStreetMap vía Overture Maps).
- Línea 1 con trazado real y 20 estaciones interactivas.
- Pipeline de datos reproducible y pruebas automatizadas.

## 0.2 — Operación ferroviaria (entregada)

- Núcleo de simulación determinista e independiente de los FPS
  (`src/core/simulation/`).
- Trenes que circulan por el trazado real en ambos sentidos, con parada en
  cada estación, regulación e inversión de sentido en las terminales.
- Programación automática de salidas por intervalo y gestión de flota sin
  crear unidades extra (aviso de flota insuficiente).
- Reloj simulado con pausa, reinicio y velocidades 1x–30x.
- Interfaz: controles de tiempo, panel de operación, selección de trenes con
  datos en vivo y diálogo de configuración del servicio.
- Parámetros fuera del código y clasificados como referencia secundaria o
  estimación ([OPERATIONS.md](OPERATIONS.md)).

### Pendiente técnico que conviene resolver antes o durante 0.3

Estos puntos no amplían el alcance de 0.2, pero limitan su fidelidad:

- Sustituir los parámetros estimados por datos oficiales de SITEUR cuando
  estén disponibles (sólo hay que cambiar el JSON).
- Modelar la doble vía como dos ejes reales (hoy hay un solo eje con un
  desplazamiento visual).
- Límites de velocidad por tramo y señalización/bloqueo de vía, necesarios
  en cuanto existan retrasos o incidencias.

## 0.3 — Pasajeros y demanda (no iniciada)

Pendiente de definición y aprobación. Puntos de enganche ya disponibles en
0.2: eventos de llegada y salida por estación (`RailSimulation.events`),
reloj simulado con fecha y posición/estado de cada unidad.
