# Changelog

## [0.3.0] — 2026-12-14

Pasajeros y demanda en la Línea 1: modelo híbrido de cohortes y eventos
discretos, preparado para una red multimodal. Detalle en
[docs/DEMAND.md](docs/DEMAND.md).

### Añadido
- **Núcleo de pasajeros** (`src/core/demand/`, lógica pura): cohortes en
  arreglos paralelos (`CohortStore`) con estados *Generated*, *Waiting*,
  *Boarding*, *Traveling*, *Completed* y *Unserved*; fusión sólo de grupos
  equivalentes, división en abordajes parciales y conservación verificada
  (generados = en camino + esperando + a bordo + completados + no atendidos).
- **Simulación por eventos discretos** (`PassengerSimulation`, `EventQueue`):
  generación, llegada al andén, llegada del tren, descenso, fin del viaje,
  abordaje y salida, con orden fijo dentro del mismo milisegundo; acoplada al
  paso fijo de 100 ms, con resultados idénticos a 1x, 2x, 5x, 10x y 30x.
- **Demanda como datos** (`data/demand/linea_1_demanda.json`, provisional):
  8 franjas horarias, perfiles de día laborable, sábado y domingo, perfiles
  y pesos de generación y atracción por estación, modelo gravitacional por
  franja más relaciones origen-destino explícitas, niveles de servicio.
- **Generación determinista** con semilla (`DeterministicRng`, xoshiro128**
  portable, un flujo por estación; Poisson exacto) e intensidad ajustable.
- **Rutas** sobre patrones de servicio independientes del modo
  (`ServiceNetwork`, `RouteTable`), con formato de varios tramos para los
  transbordos futuros.
- **Capacidad por tipo de vehículo** (`data/fleet/vehicle_types.json`,
  `VehicleType`): nominal y máxima por vagón (provisionales); la capacidad de
  cada tren = vagones × capacidad del vagón.
- **Abordaje**: descenso antes del abordaje, nunca por encima de la
  capacidad máxima, políticas *por orden de llegada* y *proporcional*, «sin
  lugar al abordar» y abandono tras la espera máxima.
- **Indicadores** acumulados por día, hora, estación y tren.
- `RailSimulationListener` y `RailDemandAdapter`: la simulación ferroviaria
  notifica sin conocer a los pasajeros.
- **Interfaz**: indicadores de pasajeros del día en el panel general;
  personas esperando y saturación en la lista de estaciones; sección
  *Pasajeros* en la ficha de estación (por sentido, por destino, esperas,
  atendidos) y de tren (ocupación con capacidad nominal y máxima, lugares
  libres, suben y bajan); halos de espera en las estaciones y medidor de
  ocupación sobre cada tren en el mapa; panel de **Estadísticas** (demanda y
  transportados por hora, ocupación media, espera media, estaciones con más
  demanda y acumulación, viajes completados y pendientes); sección *Demanda
  de pasajeros* en *Configurar servicio* (intensidad, semilla, política,
  espera máxima; se guardan en `user://demanda_linea_1.json`); leyenda.
- `tools/benchmark_passengers.gd`: medición de un día completo con trenes y
  pasajeros.
- 49 pruebas nuevas en Godot (215 en total; 7 en Python): cohortes
  (creación, división 350 → 200 + 150, fusión sólo de equivalentes, listas,
  auditoría), escenario y matriz OD, RNG con valores de referencia, Poisson,
  demanda por franja, flujo de pasajeros (abordaje, descenso antes del
  abordaje, capacidad máxima, FIFO, proporcional, espera, abandono, orden de
  los eventos), integración con los trenes (conservación, capacidad,
  equivalencia 1x–30x, semilla, independencia de la operación, sin
  regresiones en la operación de 0.1/0.2), carga (10 000, 50 000 y
  100 000 pasajeros) y escena.
- `run_tests.sh` falla si aparece un `SCRIPT ERROR` en la salida (antes una
  prueba interrumpida por un error de script podía contarse como superada).

### Cambiado
- `linea_1_operacion.json` pasa a `schema_version` 4 (nueva clave
  `vehicle_type`).
- Las fichas de estación y de tren se desplazan si no caben en la pantalla.
- README: corregido el número de pruebas (decía 127 y 5; eran 166 y 7).
- Capturas actualizadas y nuevas (09–12: pasajeros, estación, tren,
  estadísticas). *Configurar servicio* pasa a dos columnas.

### Limitaciones conocidas
- Sin transbordos ni rutas multimodales (sólo la Línea 1).
- La ruta es la única posible en la línea: no hay elección según tiempos.
- La demanda es un escenario provisional, no una matriz origen-destino
  medida.
- Los pasajeros que esperan al terminar el servicio desisten al superar la
  espera máxima.

## [0.2.1] — 2026-12-13

Doble vía real, límites de velocidad y señalización de bloqueo de la
Línea 1 (pendientes técnicos de 0.2 antes de empezar 0.3).

### Añadido
- **Doble vía con dos ejes reales**: el pipeline extrae de OSM las dos vías
  de la Línea 1 (`route.tracks`: V1 a la derecha y V2 a la izquierda, mirando
  hacia Periférico Sur) como los dos caminos sin tramos comunes de longitud
  mínima entre las terminales, con el punto de parada de cada estación en
  cada vía. El validador comprueba las dos vías y sus paradas.
- Cada sentido circula por su vía (`running_side`: por la derecha o por la
  izquierda, configurable). En el mapa los trenes van sobre su vía; con zoom
  alto se dibujan las dos vías.
- **Límites de velocidad por tramo**: por curvatura de la vía real
  (v = √(a·R), con aceleración lateral configurable) y por tramos entre
  estaciones configurables en JSON. Los trenes frenan antes de cada
  restricción y la respetan con toda su longitud.
- **Señalización de bloqueo fijo**: cantones con señal de salida en cada
  estación y señales intermedias (longitud máxima configurable). Un tren se
  detiene 10 m antes de la señal de un cantón ocupado («Detenido en señal»);
  dos trenes nunca comparten un cantón.
- **Terminales con dos andenes (uno por vía) y cochera**: el tren reserva
  andén antes de entrar; si ambos están ocupados por trenes en regulación,
  espera en la señal de entrada; los trenes listos pasan a cochera para
  liberar andén. Las salidas esperan si el primer cantón está ocupado.
- **Incidencias**: *Retener 2 min* en la ficha de un tren en viaje
  (`RailSimulation.hold_unit`).
- Interfaz: vía, límite vigente y estado de señal en la ficha del tren;
  detenidas en señal, andén/cochera, cantones y límites en el panel de
  operación; sección «Vía y señalización» en *Configurar servicio* con el
  tiempo de viaje de cada sentido.
- 39 pruebas nuevas en Godot (166 en total) y 2 en Python (7): vías reales, sentido por
  vía, validación, perfiles de velocidad, cumplimiento de límites, frenado
  ante restricciones, disposición de señales, bloqueo con incidencias,
  salidas retenidas, andenes, cochera, cruce entre andenes y determinismo
  con incidencias.

### Cambiado
- `linea_1_operacion.json` pasa a `schema_version` 3 (nuevas claves; los
  ajustes guardados antes conservan sus valores).
- Trenes necesarios = ⌈(T₁ + R)/H⌉ + ⌈(T₂ + R)/H⌉, con el tiempo de cada
  sentido. Con los valores por defecto: 33:41 y 33:39 min, 28.4 km/h, 14
  trenes.
- Los trenes se dibujan con el cuerpo detrás de su frente (antes, centrados
  en él).
- Al inicio del día dos trenes por terminal esperan en andén (visibles) y el
  resto en cochera.

### Limitaciones conocidas
- Los escapes de las terminales no tienen geometría propia: el cambio de vía
  se dibuja como un salto lateral de pocos metros.
- No hay vía única temporal ni circulación a contravía.
- Sin pendientes (OSM no las aporta).

## [0.2.0] — 2026-12-13

Operación ferroviaria de la Línea 1: trenes, horarios y frecuencias.

### Añadido
- Núcleo de simulación determinista en `src/core/simulation/` (sin nodos):
  reloj simulado (ms enteros, pasos fijos de 100 ms), eje operativo de la
  línea con el punto kilométrico de cada estación, cinemática con frenado
  exacto en estación, unidades con estados (disponible, en marcha, detenido
  en estación, en regulación), programación de salidas y gestión de flota.
- Trenes con vagones: la flota se define por composición (trenes de 1, 2 o 3
  vagones; por defecto 10 de 2 y 6 de 3). Se configura en *Configurar
  servicio*, se muestra en el panel de operación y en la ficha del tren, y el
  mapa dibuja cada tren con su longitud y la separación entre vagones.
- Trenes en ambos sentidos sobre el trazado real: parada en las 20
  estaciones, regulación e inversión de sentido en las terminales.
- Salidas automáticas desde ambas terminales por intervalo. No se crean
  trenes extra: las salidas sin unidad disponible se cancelan, se cuentan y
  se avisa al jugador («Flota insuficiente»).
- Parámetros de operación en `data/operations/linea_1_operacion.json`;
  ajustes del jugador en `user://`.
- Interfaz: reloj y fecha de juego, estado (en marcha / en pausa),
  iniciar/pausar/reiniciar, velocidades 1x–30x (también `Espacio` y `1`–`5`),
  panel de operación, selección de trenes con datos en vivo, diálogo
  *Configurar servicio* con cálculo de trenes necesarios, trenes en la
  leyenda.
- `SimulationRunner`: el único nodo que hace avanzar la simulación con el
  tiempo real.
- 58 pruebas nuevas (127 en Godot en total): reloj, multiplicadores,
  cinemática, eje de la línea, configuración, composición de la flota,
  ambos sentidos, llegadas,
  tiempos de parada, inversión en terminales, salidas por frecuencia, gestión
  de unidades, flota insuficiente, ausencia de duplicados, independencia de
  los FPS e integración de la escena.
- Documentación: `docs/OPERATIONS.md`, `docs/ROADMAP.md` y `CLAUDE.md`.

### Cambiado
- `docs/DATA.md` pasa a llamarse `docs/DATA_SOURCES.md`.
- Capturas de `docs/screenshots/` actualizadas a la interfaz de operación.
- Pista de controles del pie de pantalla y leyenda ampliadas con los trenes.
- Se elimina el campo «operador» de los datos de línea y de la ficha de
  estación.

### Corregido
- La validación de fechas ya no provoca errores del motor con días
  inexistentes.

### Limitaciones conocidas
- **Doble vía simplificada**: un solo eje por línea; los dos sentidos se
  separan visualmente unos píxeles. No hay cambios de vía. *(Resuelto en
  0.2.1.)*
- **Sin señalización ni bloqueo de vía**: la separación entre trenes se
  garantiza porque todos siguen el mismo perfil. *(Resuelto en 0.2.1.)*
- **Velocidad uniforme**: no hay límites de velocidad por tramo, curvas ni
  pendientes. *(Límites por curva y por tramo en 0.2.1.)*
- **Salidas no cubiertas** por falta de unidades se cancelan, no se retrasan.
- **Sin cocheras ni maniobras nocturnas**: al empezar un día nuevo la flota
  se redistribuye en las terminales. Las unidades no se guardan ni salen de
  un depósito.
- **Vagones sin efecto dinámico**: el número de vagones cambia la longitud
  del tren, pero no su aceleración ni sus tiempos; la composición de cada
  tren es fija durante el día.
- **Una sola línea en operación** (L1), un único intervalo para todo el día (sin
  franjas horarias) y el mismo tiempo de parada en todas las estaciones.
- **Aplicar una configuración reinicia el día simulado.**
- **Límite de recuperación**: tras una pausa larga del motor (> 5 min
  simulados en un fotograma), el tiempo sobrante se descarta.

## [0.1.0] — 2026-12-13

Primer prototipo jugable: mapa de la ZMG y Línea 1 de Mi Tren.

### Añadido
- Proyecto Godot 4.4 (renderizador GL Compatibility) con arquitectura por
  capas: núcleo de datos (`src/core`), presentación (`src/presentation`) y
  composición (`src/app`).
- Mapa vectorial de Guadalajara, Zapopan, San Pedro Tlaquepaque, Tonalá y
  Tlajomulco de Zúñiga: límites municipales, vialidad jerarquizada y vías
  férreas de contexto (datos de OpenStreetMap vía Overture Maps).
- Línea 1 (Auditorio ↔ Periférico Sur): 20 estaciones en orden oficial y
  posición OSM, trazado continuo de 15.9 km con tramos en superficie,
  subterráneos y deprimidos.
- Interacción: selección por clic o lista, panel de información (línea,
  sistema, operador, orden, tipo, coordenadas, anterior/siguiente navegables,
  referencia OSM), zoom hacia el cursor, desplazamiento, centrado animado.
- Interfaz: barra superior con título y versión, panel lateral, leyenda
  plegable generada desde los datos, controles de zoom/centrado, barra de
  escala, coordenadas del cursor y atribución permanente.
- Validación de JSON/GeoJSON con mensajes descriptivos y aviso en pantalla.
- Pipeline de datos reproducible (`tools/data_pipeline/build_data.py`).
- 69 pruebas automatizadas en Godot (unitarias e integración) y 5 en Python.

### Limitaciones conocidas
- **Color de la Línea 1**: rojo (`#E1251B`); los datos fuente no incluyen
  el código de color.
- **Tipo de estación**: 11 estaciones tienen la etiqueta explícita de OSM; las
  9 restantes (Santa Filomena → Periférico Sur) se clasifican por el nivel de
  la vía en OSM. Periférico Sur aparece como «deprimida» únicamente porque la
  vía tiene `level=-1` en OSM.
- **Trazado de doble vía**: se representa una sola polilínea que sigue una
  de las dos vías; en los cambios de vía hay desplazamientos laterales de
  pocos metros visibles con mucho zoom.
- **Coordenadas**: corresponden al punto medio de las posiciones de parada en
  vía, no a accesos ni edificios de la estación.
- **Instantánea de datos**: OSM a la fecha de la release de Overture
  2026-11-18.0; la calidad depende de la completitud de OSM.
- **Cartografía**: sin cuerpos de agua, usos de suelo ni calles locales; los
  límites municipales están simplificados (~30 m). Las etiquetas no evitan
  colisiones entre sí.
- **Otras vías férreas** (líneas 2, 3, 4 y ferrocarril) se dibujan sólo como
  contexto, sin identificar ni modelar.
- **Exportación**: no se incluyen presets de exportación. Al exportar, añadir
  `*.json, *.geojson` a «Filtros para exportar archivos que no son recursos».
- La primera ejecución desde terminal requiere `godot --headless --import`
  para generar la caché de clases.
