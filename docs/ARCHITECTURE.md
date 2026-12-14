# Arquitectura — Movilidad GDL v0.3

## Objetivos de diseño

1. **Fidelidad geográfica**: ningún dato de infraestructura se escribe a mano;
   todo procede de fuentes verificables y conserva su trazabilidad.
2. **Separación por capas**: la presentación no conoce el formato de los
   archivos y el núcleo no conoce la escena.
3. **Preparado para Rust**: el núcleo de datos es la frontera por la que
   entrará el motor de simulación (GDExtension con godot-rust) sin rehacer
   la interfaz.
4. **Sin dependencias innecesarias**: GDScript puro, sin addons, sin red en
   tiempo de ejecución, sin API keys.

## Capas

| Capa (requisito) | Ubicación | Responsabilidad en v0.3 |
|---|---|---|
| 1. Presentación gráfica | `src/presentation/map/` | Cámara, capas de dibujo, estilo, interacción con el mapa |
| 2. Datos geográficos | `src/core/geo/`, `src/core/map/`, `data/map/` | Proyección, GeoJSON de municipios/vialidad/vías |
| 3. Infraestructura de transporte | `src/core/transport/`, `data/transport/` | Modelo de líneas y estaciones, validación, repositorio |
| 4. Motor de simulación | `src/core/simulation/`, `data/operations/` | Reloj, trazado operativo, flota, programación de salidas y movimiento de trenes |
| 4b. Pasajeros y demanda | `src/core/demand/`, `src/core/transport/vehicle_type*.gd`, `data/demand/`, `data/fleet/` | Escenario de demanda, matriz OD, generación, cohortes, eventos discretos, abordaje e indicadores |
| 5. Economía | *(no existe aún)* | Llega en 0.5 |
| 6. Interfaz de administración | `src/presentation/ui/` | HUD: barra con reloj y controles de tiempo, panel de operación, panel de estación/tren con pasajeros, indicadores del día, estadísticas, diálogo de configuración, leyenda |

`src/app/` contiene la composición (`main.gd`), la configuración
(`app_config.gd`) y `SimulationRunner`, el único nodo que hace avanzar la
simulación con el tiempo real. La capa 5 no se ha creado ni como carpeta
vacía, para no adelantar trabajo.

### Dependencias permitidas

```
app ──► presentation ──► core
 └──────────────────────► core
core: sin dependencias de nodos ni escenas (solo RefCounted + utilidades del motor)
```

- `core/*` no importa nada de `presentation/` ni de `app/`.
- `presentation/map/` no conoce a `presentation/ui/` (salvo `MapStyle`, que la
  leyenda reutiliza para dibujar exactamente igual que el mapa).
- `MapView` y `Hud` sólo se comunican mediante señales que conecta `main.gd`.

## Flujo de datos

```
data/*.json ─► JsonFileLoader ─► Validador ─► Repositorio ─► Modelo (TransportNetwork / MapData)
                                                                 │
                       GeoProjection (lon/lat ─► mundo) ◄────────┤
                                                                 ▼
                                         MapView (capas) + Hud (panel, leyenda)
```

1. `JsonFileLoader` lee y parsea; devuelve un `Result` con error descriptivo
   (archivo inexistente, vacío, JSON inválido con número de línea).
2. `TransportDataValidator` / `GeoJsonValidator` validan estructura, tipos,
   catálogos, rangos geográficos, orden, enlaces anterior/siguiente,
   continuidad del trazado y distancia estación–trazado (≤ 100 m).
3. Los repositorios construyen los modelos. Una línea inválida se descarta y
   se informa, sin bloquear el resto; si faltan datos obligatorios se muestra
   un aviso bloqueante en pantalla (`ErrorOverlay`).
4. La presentación proyecta las coordenadas una sola vez y dibuja.

## Simulación ferroviaria (v0.2)

```
data/operations/linea_1_operacion.json ─► OperationsRepository ─► OperationsConfig
TransitLine (L1, route.tracks) + GeoProjection ─► RailLine (dos LineTrack reales)
                                                     │ configure(config)
                                                     ├─ RunningTrack ×2 (vía de cada sentido,
                                                     │    cantones y señales)
                                                     └─ SpeedProfile ×2 (curvas y tramos)
        RailSimulation (copia configurada de RailLine) ◄─┘
          ├─ SimulationClock   (ms enteros, pasos fijos de 100 ms, multiplicador)
          ├─ ServiceSchedule   (salidas de ambas terminales por intervalo)
          ├─ FleetManager      (unidades, andenes y cochera, asignación por terminal)
          ├─ bloqueo fijo      (ocupación de cantones, autorización de movimiento,
          │                     reserva de andén, salidas retenidas, incidencias)
          └─ TrainMotion       (límites vigentes y futuros, frenado exacto en el punto de parada)
                │ lectura
SimulationRunner (Node, _process) ──señales──► main.gd ─► TrainLayer, OperationsPanel,
                                                          TimeControls, TrainInfoView
```

| Clase | Responsabilidad |
|---|---|
| `SimTime` | Conversión y formato de horas y fechas (`HH:MM:SS`, «lun 4 ene 2027»). |
| `SimulationClock` | Hora simulada, pausa, multiplicadores, acumulador de tiempo real, paso de medianoche. |
| `OperationsConfig` / `OperationsRepository` | Parámetros y composición de la flota (trenes por número de vagones), validación, ajustes del jugador en `user://`. |
| `TrackGeometry` | Una vía real de los datos (lado, paradas por estación, tramos). |
| `LineTrack` | Eje de una vía (o del trazado) en coordenadas de mundo, distancia acumulada, punto kilométrico de cada estación, posición y tangente en cualquier punto. |
| `RailLine` | Las dos vías de la línea, la vía de cada sentido (`running_side`), andenes de terminal y posición de dibujo en los escapes. |
| `RunningTrack` | Una vía en su sentido de marcha (coordenada `x` desde la terminal de origen): paradas, cantones y señales. |
| `SpeedProfile` | Restricciones de velocidad por curvatura (v = √(a·R)) y por tramo configurado; consultas de límite sobre el tren y límites por delante. |
| `TrainMotion` | Integración de un paso con el límite vigente, los límites futuros y el punto de parada (estación o señal), sin rebasarlo. |
| `TrainUnit` | Estado de una unidad (disponible en andén o cochera, en marcha, detenido en estación, en regulación), su vía, cantones ocupados, detención en señal, retención por incidencia y número de vagones. |
| `ServiceSchedule` | Salidas programadas de ambas terminales. |
| `FleetManager` | Creación de la flota según su composición, reparto alterno entre terminales y asignación de unidades. |
| `RailSimulation` | Orquesta un paso: reloj → unidades (autorización, movimiento, ocupación de cantones) → salidas; cálculo de unidades necesarias por sentido, intervalos observados, ETA e incidencias (`hold_unit`). |

La simulación no conoce nodos, escenas ni la interfaz. La presentación lee
`fleet.units` y el reloj, y dibuja con interpolación dentro del paso.

## Pasajeros y demanda (v0.3)

Detalle del modelo y de sus parámetros en [DEMAND.md](DEMAND.md).

```
data/demand/linea_1_demanda.json ─► DemandRepository ─► DemandScenario + DemandConfig
data/fleet/vehicle_types.json    ─► VehicleTypeCatalog ─► VehicleType (capacidad por vagón)
TransitLine ─► ServiceNetwork (paradas + patrones) ─► RouteTable (rutas por tramos)

PassengerSimulation
  ├─ EventQueue        (montículo binario: instante, tipo, secuencia)
  ├─ OdMatrix          (relaciones del día por franja; gravitacional + explícitas)
  ├─ DemandGenerator   (un DeterministicRng por estación, Poisson por intervalo)
  ├─ CohortStore       (cohortes en arreglos paralelos, colas de andén y de vehículo)
  └─ DemandStatistics  (acumuladores por día, hora, estación)
        ▲ vehicle_arrival / vehicle_departure / advance_to
RailDemandAdapter (RailSimulationListener) ◄── avisos de RailSimulation en cada paso,
                                               salida de terminal, llegada y salida de estación
        │ lectura
main.gd ─► PassengerInfo ─► StationInfoPanel, TrainInfoView, StatisticsDialog,
                            StationLayer (halos), TrainLayer (ocupación)
```

| Clase | Responsabilidad |
|---|---|
| `RailSimulationListener` | Interfaz de observador de la simulación ferroviaria (inicio de día, paso, inicio de viaje, llegada y salida de estación). |
| `VehicleType` / `VehicleTypeCatalog` | Capacidad sentada, nominal y máxima por unidad de capacidad (vagón), validación del catálogo. |
| `DemandScenario` / `DemandRepository` / `DemandConfig` | Escenario (franjas, perfiles de día y estación, pesos, relaciones, niveles de servicio), validación contra la red, ajustes del jugador. |
| `ServiceNetwork` | Paradas y patrones de servicio de cualquier modo (secuencia ordenada de paradas y distancias). |
| `RouteTable` | Ruta de cada par origen-destino como tramos (patrón, subida, bajada); un tramo en 0.3. |
| `OdMatrix` | Viajes del día por relación y franja. |
| `DeterministicRng` | xoshiro128** portable (32 bits), uniforme, Poisson. |
| `DemandGenerator` | Viajes de una estación en un intervalo y reparto por destino. |
| `EventQueue` | Cola de prioridad de eventos en arreglos empaquetados. |
| `CohortStore` | Cohortes (estructura de arreglos), listas enlazadas, fusión, división, contadores por estado y auditoría. |
| `DemandStatistics` | Acumuladores de indicadores por día, hora y estación. |
| `PassengerSimulation` | Orquesta los eventos: generación, llegada al andén, descenso, abordaje (FIFO o proporcional), salida, abandono; consultas para la interfaz. |
| `RailDemandAdapter` | Traduce los avisos de `RailSimulation` en eventos de pasajeros (tren = vehículo, sentido = patrón). |
| `PassengerInfo` | (presentación) Textos y valores listos para la interfaz, sin modificar la simulación. |

## Decisiones (ADR resumidos)

**ADR-1. Godot 4.4 + GDScript, sin Rust en v0.1.** La versión 0.1 sólo carga
y muestra datos; un motor en Rust no aportaría nada todavía y añadiría una
cadena de compilación nativa por plataforma. El núcleo (`src/core`) se
escribió como datos puros (`RefCounted`) con una API estrecha
(`TransportNetwork`), que es lo que sustituirá o alimentará el motor Rust.

**ADR-2. Renderizador GL Compatibility.** Máxima compatibilidad (GPUs
integradas, OpenGL 3.3, ejecución en entornos virtualizados). El MSAA 2D no
está disponible en este renderizador, así que las líneas usan antialiasing
propio de `draw_*`.

**ADR-3. Mapa vectorial propio, no teselas.** Se evita depender de servidores
de teselas (con condiciones de uso, red o claves) y se gana control estético.
La geometría se proyecta una vez; al cambiar el zoom sólo se reemiten las
órdenes de dibujo con grosores constantes en pantalla. La vialidad se dibuja
con un único `draw_multiline` por clase (≈31 000 calles en 5 llamadas), y las calles terciarias se ocultan en zooms lejanos.

**ADR-4. Proyección Web Mercator local escalada.** `GeoProjection` usa
EPSG:3857 relativo a un origen en el centro de Guadalajara y escalado por
cos(lat₀): 1 unidad ≈ 1 m (error < 1 % en la ZMG, verificado en pruebas). Los
cálculos se hacen en doble precisión y sólo el resultado relativo se guarda
en `Vector2` (precisión simple), evitando errores con valores ~10⁷ m. Es
compatible con una futura superposición de teselas Mercator.

**ADR-5. Datos versionados + pipeline offline.** El juego lee JSON/GeoJSON del
repositorio; `tools/data_pipeline/build_data.py` los regenera de forma
determinista. Así el juego no necesita red ni Python y cada cambio de datos
queda revisable en Git.

**ADR-6. Esquema de línea extensible.** Cada línea es un archivo
autocontenido registrado en `data/transport/network.json`; el modo
(`tren_ligero`) y los catálogos de tipos viven en `TransportVocabulary`.
Añadir las líneas 2 y 3 o Mi Macro no requiere cambiar el modelo: sólo
nuevos archivos y, para un modo nuevo, una entrada en el vocabulario. Los
identificadores de estación son únicos en toda la red (`L1-09`), lo que
permitirá modelar transbordos como relaciones entre estaciones.

**ADR-7. Pruebas sin dependencias externas.** Runner propio
(`tests/run_tests.gd`, ~100 líneas) en lugar de GUT/gdUnit: menos
mantenimiento y ejecución headless directa en CI. Incluye pruebas de
integración que instancian la escena y simulan clics, rueda y arrastre.

**ADR-8. UI construida en código.** Los componentes de la interfaz son clases
(`TopBar`, `StationInfoPanel`, `LegendPanel`…) que se construyen en código;
la escena principal sólo declara el mapa y la capa de HUD. Esto evita
archivos `.tscn` frágiles de editar a mano y mantiene cada componente
autocontenido y comprobable.

**ADR-9. Simulación en GDScript puro, con paso fijo y tiempo entero.** En
0.2 no se incorpora Rust: una jornada completa (≈ 684 000 pasos) se simula en
≈ 50 s en modo headless con señalización y límites de velocidad, y en juego
a 30x sólo hay 5 pasos por fotograma (≈ 0.4 ms), así que el rendimiento no
lo justifica. El tiempo se guarda en milisegundos
enteros y el tiempo real se acumula en microsegundos enteros. Así el
resultado es idéntico con cualquier tasa de fotogramas, algo que verifican
las pruebas. No se usan números aleatorios.

**ADR-10. Dos vías reales, una por sentido.** La doble vía se extrae de OSM
como dos ejes (`route.tracks`) y cada sentido circula siempre por el suyo
(`running_side`). Cada tren guarda su vía, su punto kilométrico y su
sentido; su posición se deriva siempre de esa vía, así que no puede salirse
de ella. La lógica de marcha trabaja en la coordenada `x` de cada sentido
(`RunningTrack`), lo que simplifica límites y cantones. Los escapes de las
terminales no tienen geometría propia (cambio de vía en la estación) y no
hay vía única temporal: ambos quedan para cuando las incidencias lo pidan.

**ADR-11. Un único nodo hace avanzar el tiempo.** `SimulationRunner` es el
único lugar donde el tiempo real entra en la simulación. Las pruebas no lo
usan: llaman a `RailSimulation.run_until()` y avanzan horas simuladas sin
esperar tiempo real.

**ADR-12. Salidas no cubiertas se cancelan.** Con una flota insuficiente, la
salida sin unidad disponible se cancela y se contabiliza; nunca se crea un
tren extra. Retrasarla exigiría una política de reprogramación que conviene
diseñar junto con las incidencias.

**ADR-13. Bloqueo fijo con ocupación incremental.** Cada vía de circulación
se divide en cantones (señal de salida en cada estación más señales
intermedias). Un tren puede avanzar hasta 10 m antes de la señal del primer
cantón ocupado; la ocupación se actualiza al avanzar cada tren (entra al
rebasar la señal con el frente, libera cuando sale la cola), en lugar de
recalcularse cada paso. Cualquier doble ocupación se cuenta en
`block_conflicts`, que las pruebas exigen a 0. Las terminales tienen un
andén por vía y una cochera; la entrada a la terminal exige reservar andén.

**ADR-14. Límites de velocidad calculados de la geometría.** OSM no aporta
`maxspeed` para la L1 y no se inventan valores: los límites por curva salen
del radio medido sobre la vía real y de un parámetro de juego (aceleración
lateral admisible). Los límites por tramo son configurables.

**ADR-15. Cohortes en lugar de agentes.** Simular un objeto por pasajero
(≈ 145 000 al día) en GDScript costaría memoria y tiempo sin aportar
decisiones individuales que el juego use todavía. Una cohorte agrupa a
quienes son indistinguibles para el modelo (misma ruta, tramo y estado) y
se divide sólo cuando el abordaje lo exige. Los grupos vivos se mantienen
en unos pocos miles en hora punta (ver *Rendimiento*). Los datos viven en
arreglos paralelos (`CohortStore`) y no en objetos, para poder portarlos
tal cual a Rust.

**ADR-16. Eventos discretos acoplados al paso fijo.** Los pasajeros no
avanzan por fotograma: `PassengerSimulation` procesa una cola de eventos
hasta el instante de cada paso de 100 ms de la simulación ferroviaria. Así
el resultado es el mismo a cualquier velocidad y con cualquier tasa de
fotogramas (las pruebas lo verifican a 1x, 2x, 5x, 10x y 30x), y los eventos
del mismo milisegundo tienen un orden fijo (descenso antes que abordaje).

**ADR-17. Aleatoriedad propia y por estación.** No se usa el generador del
motor: `DeterministicRng` (xoshiro128**) sólo usa aritmética de 32 bits,
así que una implementación en Rust da la misma secuencia (las pruebas fijan
valores de referencia, comprobados con una implementación independiente en
Python). Cada estación tiene su flujo, de modo que la demanda de una
estación no depende de la operación ni del orden de los eventos.

**ADR-18. Observador en lugar de dependencia.** La simulación ferroviaria
no conoce a los pasajeros: notifica a `RailSimulationListener`s. El
`RailDemandAdapter` no guarda referencia a la simulación (evita un ciclo de
`RefCounted`). Un BRT o un alimentador se acoplarían con su propio
adaptador al mismo `PassengerSimulation`.

**ADR-19. Demanda como datos.** Franjas, perfiles, pesos, relaciones y
niveles de servicio están en `data/demand/` con validación al cargar. Los
valores son provisionales y lo indica el propio archivo (`status`); sólo
el total diario de un día laborable toma como referencia una cifra
publicada. Una matriz OD real se podría cargar como relaciones explícitas
sin cambiar el motor.

## Integración futura del motor en Rust

`RailSimulation` y sus clases auxiliares son la frontera prevista. El plan
(no implementado) es:

1. Crear `rust/` con un crate `cdylib` usando `godot-rust` (gdext) y un
   archivo `.gdextension` que exponga una clase con la misma API pública que
   `RailSimulation`: `step`, `advance`, `run_until`, `reset_day`,
   `apply_config`, `hold_unit`, `fleet.units`, `clock`, `rail`,
   `required_units` y `eta_to_next_station_s`.
2. El motor lee los mismos JSON (`linea_1.json`, `linea_1_operacion.json`),
   que ya tienen esquema validado y `schema_version`.
3. `SimulationRunner` seguiría llamando a `advance(delta)`. La presentación
   sólo lee unidades y reloj, así que no cambiaría.
4. Las pruebas de `tests/unit/test_rail_simulation.gd`,
   `test_signalling.gd` y `test_speed_profile.gd` sirven como
   especificación ejecutable: la versión Rust debe producir los mismos
   eventos y tiempos.

### Propuesta para el modelo de pasajeros (no implementada)

El núcleo de pasajeros ya está escrito para portarse sin rediseño:

1. `CohortStore`, `EventQueue`, `DemandStatistics` y las tablas de
   `RouteTable`/`OdMatrix` son arreglos paralelos de enteros y flotantes:
   pasan a `Vec<i32>`/`Vec<i64>`/`Vec<f64>` en una estructura Rust.
2. `DeterministicRng` usa sólo aritmética de 32 bits y ya tiene valores de
   referencia: la versión Rust debe reproducirlos bit a bit.
3. Una clase GDExtension `PassengerSimulation` expondría la misma API
   (`set_vehicles`, `reset`, `advance_to`, `vehicle_arrival`,
   `vehicle_departure`, `set_vehicle_pattern` y las consultas que usa
   `PassengerInfo`). `RailDemandAdapter` y la interfaz no cambiarían.
4. Las pruebas de `test_passenger_*.gd` y `test_demand_model.gd` serían la
   especificación ejecutable.

Con las mediciones actuales (ver abajo) la migración no es necesaria para
la Línea 1; lo será cuando la red tenga varias líneas y modos con
transbordos (millones de viajes al día), momento en que conviene migrar
primero los pasajeros, que escalan con la demanda, y después los trenes.

## Rendimiento (referencia)

Mediciones en modo headless, Godot 4.4.1, CPU de servidor (Intel Xeon,
4 núcleos), un hilo. Son de una máquina concreta: repítelas con las
herramientas indicadas.

- Carga y validación de todos los datos (≈5.6 MB de GeoJSON): ≈ 0.6 s.
- Construcción de las dos vías y su curvatura: ≈ 40 ms.
- Simulación ferroviaria de un día completo (04:55 → 24:00, 16 unidades,
  doble vía, límites y bloqueo): ≈ 52 s, ≈ 80 µs por paso en hora punta.

### Pasajeros: día completo con trenes (`tools/benchmark_passengers.gd`)

Un proceso por tamaño (`--sizes=N`); demanda del día laborable escalada
con la intensidad. «Pasajeros» es el tiempo dentro del avance de los
pasajeros en cada paso; «Memoria» es el pico de memoria estática añadida
durante el día (trenes y pasajeros).

| Pasajeros objetivo | Generados | Día completo (s) | Pasajeros (s) | Memoria (MiB) | Grupos activos (pico) | Grupos creados | Eventos |
|---:|---:|---:|---:|---:|---:|---:|---:|
| sólo trenes | — | 52.2 | — | 0.49 | — | — | — |
| 10 000 | 9 937 | 54.4 | 1.56 | 1.02 | 350 | 9 677 | 65 267 |
| 50 000 | 49 644 | 56.0 | 2.32 | 1.15 | 1 063 | 43 843 | 101 501 |
| 100 000 | 100 486 | 56.4 | 3.05 | 1.19 | 1 494 | 80 091 | 138 111 |
| 145 000 | 144 890 | 56.9 | 3.59 | 1.20 | 1 752 | 107 085 | 165 228 |

Con la demanda base (145 000 viajes) los pasajeros cuestan ≈ 3.6 s por
día, unos 5 µs por paso de 100 ms de media: a 30x (5 pasos por fotograma)
son unos 25 µs por fotograma. Los grupos activos crecen mucho más despacio
que los pasajeros (≈ 1 750 en el pico para 145 000 viajes) porque las
llegadas equivalentes se fusionan (≈ 57 000 fusiones al día) y los grupos
completados se liberan.

### Pasajeros sin trenes (`tests/unit/test_passenger_load.gd`)

Servicio sintético (un vehículo cada 6 min por sentido), día completo,
sólo el modelo de pasajeros. Las tres cargas se ejecutan en el mismo
proceso, así que la memoria de las dos últimas refleja la reutilización
del asignador (sólo es una cota del crecimiento).

| Pasajeros objetivo | Generados | Tiempo (ms) | Memoria (MiB) | Grupos activos (pico) | Grupos creados | Eventos |
|---:|---:|---:|---:|---:|---:|---:|
| 10 000 | 9 937 | 700 | 0.95 | 419 | 9 677 | 71 193 |
| 50 000 | 49 644 | 1 348 | 1.10 | 1 260 | 43 843 | 107 430 |
| 100 000 | 100 486 | 1 962 | 1.12 | 1 761 | 80 091 | 144 034 |

### Pruebas

- Suite completa de Godot: ≈ 4 min en headless; la mayor parte son
  jornadas simuladas (las pruebas de integración de pasajeros simulan
  varias mañanas con trenes).
