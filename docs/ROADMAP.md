# Hoja de ruta — Movilidad GDL

Plan general de versiones. Cada versión se desarrolla sólo tras aprobar la
anterior. **No se adelantan funcionalidades de versiones posteriores.**

| Versión | Alcance | Estado |
|---|---|---|
| 0.1 | Mapa simplificado de la ZMG y estaciones de la Línea 1 | ✅ Entregada |
| 0.2 | Trenes, horarios y frecuencias (operación de la Línea 1) | ✅ Entregada (0.2.1: doble vía, límites y señalización) |
| 0.3 | Simulación de pasajeros y demanda | ✅ Entregada, pendiente de aprobación |
| 0.4 | Macrobús y transbordos | ⏸ No iniciada (requiere aprobación) |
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
  crear trenes extra (aviso de flota insuficiente).
- Trenes con vagones: el jugador define cuántos trenes hay de cada
  composición (1, 2 o 3 vagones).
- Reloj de juego con pausa, reinicio y velocidades 1x–30x.
- Interfaz: controles de tiempo, panel de operación, selección de trenes con
  datos en vivo y diálogo de configuración del servicio.
- Parámetros fuera del código ([OPERATIONS.md](OPERATIONS.md)).

### 0.2.1 — Pendiente técnico resuelto antes de 0.3

- ✅ Doble vía modelada como dos ejes reales de OSM, uno por sentido.
- ✅ Límites de velocidad por tramo (curvas de la vía real y tramos
  configurables) y señalización de bloqueo fijo con andenes de terminal,
  cochera, salidas retenidas e incidencias (retención de un tren).

Quedan fuera (no forman parte de 0.2): geometría de los escapes, vía única
temporal y pendientes.

## 0.3 — Pasajeros y demanda (entregada)

Detalle del modelo en [DEMAND.md](DEMAND.md).

- Modelo híbrido micro-macro: **cohortes de pasajeros** (grupos con el mismo
  origen, destino, ruta y estado) y **simulación por eventos discretos** con
  cola de prioridad, acoplada al reloj de 0.2. Sin un objeto por pasajero.
- Conservación verificada: generados = en camino + esperando + a bordo +
  completados + no atendidos, en todo momento.
- Matriz origen-destino por franja horaria (modelo gravitacional con perfiles
  de estación, más relaciones explícitas), 8 franjas y perfiles por día de la
  semana. Datos en `data/demand/` (provisionales, modificables sin tocar el
  motor).
- Generación determinista por estación (semilla, Poisson) e intensidad
  ajustable.
- Rutas precalculadas por patrones de servicio (preparadas para transbordos,
  que no se implementan todavía).
- Espera, descenso, abordaje con capacidad nominal y máxima por tipo de
  vehículo, políticas *por orden de llegada* y *proporcional*, división de
  grupos y abandono tras la espera máxima.
- Indicadores por tren, estación, hora y día; halos de espera y ocupación de
  los trenes en el mapa; fichas con pasajeros; panel de estadísticas;
  sección de demanda en *Configurar servicio*.
- Pruebas de conservación, capacidad, equivalencia 1x–30x, reproducibilidad
  y carga (10 000, 50 000 y 100 000 pasajeros).

Quedan fuera (no forman parte de 0.3): transbordos y rutas multimodales,
otras líneas y modos, elección de ruta según tiempos, tarifas e ingresos.

## 0.4 — Macrobús y transbordos (no iniciada)

Pendiente de definición y aprobación. Puntos de enganche ya disponibles en
0.3: patrones de servicio y paradas independientes del modo
(`ServiceNetwork`), rutas con varios tramos (`RouteTable`), interfaz
`RailSimulationListener` y adaptador por medio de transporte, y catálogo de
tipos de vehículo con capacidad.
