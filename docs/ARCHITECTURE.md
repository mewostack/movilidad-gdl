# Arquitectura — Movilidad GDL v0.1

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

| Capa (requisito) | Ubicación | Responsabilidad en v0.1 |
|---|---|---|
| 1. Presentación gráfica | `src/presentation/map/` | Cámara, capas de dibujo, estilo, interacción con el mapa |
| 2. Datos geográficos | `src/core/geo/`, `src/core/map/`, `data/map/` | Proyección, GeoJSON de municipios/vialidad/vías |
| 3. Infraestructura de transporte | `src/core/transport/`, `data/transport/` | Modelo de líneas y estaciones, validación, repositorio |
| 4. Motor de simulación | *(no existe aún)* | Llega en 0.2 (trenes, horarios) |
| 5. Economía | *(no existe aún)* | Llega en 0.5 |
| 6. Interfaz de administración | `src/presentation/ui/` | HUD: barra, panel de estación, leyenda, controles |

`src/app/` contiene la composición (`main.gd`) y la configuración
(`app_config.gd`). Las capas 4 y 5 no se han creado ni como carpetas vacías
para no adelantar trabajo; su punto de entrada está descrito abajo.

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
autocontenido y probable.

## Integración futura del motor en Rust

Plan previsto (no implementado en 0.1):

1. Crear `rust/` con un crate `cdylib` usando `godot-rust` (gdext) y un
   archivo `.gdextension` que exponga, p. ej., `SimulationEngine`.
2. El motor recibe la red mediante la misma API (`TransportNetwork`) o leyendo
   directamente los JSON de `data/` (el esquema ya está validado y versionado
   con `schema_version`).
3. Un nodo `SimulationBridge` en `src/simulation/` avanzará el motor por
   *tick* y publicará el estado (posiciones de trenes, ocupación) mediante
   señales; `MapView` añadirá una capa `VehicleLayer` sin tocar las demás.
4. La UI sigue dependiendo sólo de señales y modelos, no del lenguaje del
   motor.

## Rendimiento (referencia)

- Carga y validación de todos los datos (≈5.6 MB de GeoJSON): ≈ 0.6 s (medido en headless, CPU de servidor).
- Ejecución completa de las 69 pruebas de Godot: ≈ 13 s (headless).
