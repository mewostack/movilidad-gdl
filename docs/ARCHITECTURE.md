# Arquitectura — Movilidad GDL v0.2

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

| Capa (requisito) | Ubicación | Responsabilidad en v0.2 |
|---|---|---|
| 1. Presentación gráfica | `src/presentation/map/` | Cámara, capas de dibujo, estilo, interacción con el mapa |
| 2. Datos geográficos | `src/core/geo/`, `src/core/map/`, `data/map/` | Proyección, GeoJSON de municipios/vialidad/vías |
| 3. Infraestructura de transporte | `src/core/transport/`, `data/transport/` | Modelo de líneas y estaciones, validación, repositorio |
| 4. Motor de simulación | `src/core/simulation/`, `data/operations/` | Reloj, trazado operativo, flota, programación de salidas y movimiento de trenes |
| 5. Economía | *(no existe aún)* | Llega en 0.5 |
| 6. Interfaz de administración | `src/presentation/ui/` | HUD: barra con reloj y controles de tiempo, panel de operación, panel de estación/tren, diálogo de configuración, leyenda |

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
TransitLine (L1) + GeoProjection ─────► LineTrack (eje continuo, km de estaciones)
                                              │
        RailSimulation ◄──────────────────────┘
          ├─ SimulationClock   (ms enteros, pasos fijos de 100 ms, multiplicador)
          ├─ ServiceSchedule   (salidas de ambas terminales por intervalo)
          ├─ FleetManager      (unidades, asignación FIFO por terminal)
          └─ TrainMotion       (perfil trapezoidal, frenado exacto en estación)
                │ lectura
SimulationRunner (Node, _process) ──señales──► main.gd ─► TrainLayer, OperationsPanel,
                                                          TimeControls, TrainInfoView
```

| Clase | Responsabilidad |
|---|---|
| `SimTime` | Conversión y formato de horas y fechas (`HH:MM:SS`, «lun 4 ene 2027»). |
| `SimulationClock` | Hora simulada, pausa, multiplicadores, acumulador de tiempo real, paso de medianoche. |
| `OperationsConfig` / `OperationsRepository` | Parámetros y composición de la flota (trenes por número de vagones), validación, ajustes del jugador en `user://`. |
| `LineTrack` | Eje de la línea en coordenadas de mundo, distancia acumulada, punto kilométrico de cada estación, posición y tangente en cualquier punto. |
| `TrainMotion` | Integración de un paso: acelera, navega y frena para parar exactamente en la estación; tiempo analítico de un tramo. |
| `TrainUnit` | Estado de una unidad (disponible, en marcha, detenido en estación, en regulación) y su número de vagones. |
| `ServiceSchedule` | Salidas programadas de ambas terminales. |
| `FleetManager` | Creación de la flota según su composición, reparto alterno entre terminales y asignación de unidades. |
| `RailSimulation` | Orquesta un paso: reloj → unidades → salidas; cálculo de unidades necesarias, intervalos observados y ETA. |

La simulación no conoce nodos, escenas ni la interfaz. La presentación lee
`fleet.units` y el reloj, y dibuja con interpolación dentro del paso.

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
0.2 no se incorpora Rust: una jornada completa (≈ 648 000 pasos) se simula en
≈ 20 s en modo headless, y en juego a 30x sólo hay 5 pasos por fotograma, así
que el rendimiento no lo justifica. El tiempo se guarda en milisegundos
enteros y el tiempo real se acumula en microsegundos enteros. Así el
resultado es idéntico con cualquier tasa de fotogramas, algo que verifican
las pruebas. No se usan números aleatorios.

**ADR-10. Un eje por línea, sentido como signo.** Cada tren guarda su punto
kilométrico sobre el eje continuo de la Línea 1 y su sentido (+1/−1). La
posición se deriva siempre del trazado, así que un tren no puede salirse de la
vía. La doble vía se representa sólo visualmente, desplazando cada tren unos
píxeles a la derecha de su sentido de marcha. Un modelo con dos vías
independientes queda para cuando haga falta (cambios de vía, vía única
temporal).

**ADR-11. Un único nodo hace avanzar el tiempo.** `SimulationRunner` es el
único lugar donde el tiempo real entra en la simulación. Las pruebas no lo
usan: llaman a `RailSimulation.run_until()` y avanzan horas simuladas sin
esperar tiempo real.

**ADR-12. Salidas no cubiertas se cancelan.** Con una flota insuficiente, la
salida sin unidad disponible se cancela y se contabiliza; nunca se crea un
tren extra. Retrasarla exigiría una política de reprogramación que conviene
diseñar junto con las incidencias.

## Integración futura del motor en Rust

`RailSimulation` y sus clases auxiliares son la frontera prevista. El plan
(no implementado) es:

1. Crear `rust/` con un crate `cdylib` usando `godot-rust` (gdext) y un
   archivo `.gdextension` que exponga una clase con la misma API pública que
   `RailSimulation`: `step`, `advance`, `run_until`, `reset_day`,
   `apply_config`, `fleet.units`, `clock`, `required_units` y
   `eta_to_next_station_s`.
2. El motor lee los mismos JSON (`linea_1.json`, `linea_1_operacion.json`),
   que ya tienen esquema validado y `schema_version`.
3. `SimulationRunner` seguiría llamando a `advance(delta)`. La presentación
   sólo lee unidades y reloj, así que no cambiaría.
4. La batería de pruebas de `tests/unit/test_rail_simulation.gd` sirve como
   especificación ejecutable: la versión Rust debe producir los mismos
   eventos y tiempos.

## Rendimiento (referencia)

- Carga y validación de todos los datos (≈5.6 MB de GeoJSON): ≈ 0.6 s (medido en headless, CPU de servidor).
- Simulación de un día completo de la Línea 1 (04:55 → 24:00, 16 unidades):
  ≈ 20 s en headless, ≈ 22 µs por paso.
- Ejecución completa de las 127 pruebas de Godot: ≈ 50 s (headless); la
  mayor parte son jornadas simuladas.
