# Movilidad GDL

Simulador de gestión del transporte público de la **Zona Metropolitana de
Guadalajara** (Jalisco, México), desarrollado con Godot 4.

> **Versión 0.3.0 — prototipo.** Mapa de la ZMG y operación de la Línea 1
> de Mi Tren (Auditorio ↔ Periférico Sur) con **pasajeros**: demanda por
> franja horaria y estación, espera en andén, abordaje según la capacidad de
> cada tren, indicadores y estadísticas. Aún no hay transbordos, otras
> líneas ni economía (ver [docs/ROADMAP.md](docs/ROADMAP.md)).

![Pasajeros en la Línea 1](docs/screenshots/09_pasajeros_hora_pico.png)

## Qué incluye la versión 0.3

- **Pasajeros** generados a lo largo del día según un escenario de demanda
  (8 franjas horarias, perfiles de día laborable, sábado y domingo, y
  perfiles y pesos de cada estación). La demanda del escenario base es
  **provisional**: estimaciones de juego, salvo el total diario de un día
  laborable, que toma como referencia una cifra publicada
  ([docs/DEMAND.md](docs/DEMAND.md)).
- **Modelo híbrido**: grupos de pasajeros (cohortes) y eventos discretos;
  sin un objeto por pasajero. Se conservan siempre: generados = en camino +
  esperando + a bordo + completados + no atendidos.
- **Espera y abordaje**: los pasajeros esperan en el andén de su sentido,
  primero bajan los que llegan a su destino y después suben los que caben
  (capacidad **nominal** y **máxima** por vagón); el resto espera el
  siguiente tren y, tras la espera máxima, desiste.
- **Indicadores**: generados, transportados, completados, esperando, en
  tránsito, espera media, % completados y demanda del día; por estación
  (esperando por sentido y destino, esperas, atendidos, sin lugar,
  saturación) y por tren (a bordo, ocupación, lugares libres, suben y
  bajan).
- **Mapa**: halo de personas esperando en cada estación (tamaño y color
  según la saturación) y medidor de ocupación sobre cada tren.
- **Estadísticas**: demanda y pasajeros transportados por hora, ocupación
  media de los trenes, espera media, estaciones con más demanda y
  acumulación, viajes completados y pendientes.
- **Configurar servicio → Demanda de pasajeros**: intensidad, semilla,
  política de abordaje y espera máxima.
- Determinista: con la misma semilla el día se repite exactamente, a
  cualquier velocidad de simulación.

| Estación con pasajeros | Ocupación de un tren |
|---|---|
| ![Estación Juárez](docs/screenshots/10_estacion_pasajeros.png) | ![Ocupación del tren](docs/screenshots/11_tren_ocupacion.png) |

| Estadísticas de pasajeros |
|---|
| ![Estadísticas](docs/screenshots/12_estadisticas.png) |

## Incluido desde la versión 0.2

![Operación de la Línea 1](docs/screenshots/01_operacion_vista_general.png)

- **Trenes** que circulan por la **doble vía real** de la Línea 1 (dos ejes
  de OpenStreetMap, uno por sentido), se detienen en cada estación durante
  el tiempo de parada, regulan en un andén de la terminal, invierten el
  sentido y regresan.
- **Límites de velocidad** en las curvas (calculados del radio de la vía
  real) y por tramos configurables: los trenes frenan antes y los respetan
  con toda su longitud.
- **Señalización de bloqueo fijo**: cantones con señales; un tren se
  detiene ante la señal de un cantón ocupado y nunca comparte cantón con
  otro. Terminales con dos andenes y cochera. Desde la ficha de un tren se
  puede **retenerlo dos minutos** (incidencia) y ver cómo se detienen los
  que lo siguen.
- **Programación automática de salidas** desde ambas terminales según inicio,
  fin e intervalo, con una **flota limitada**: nunca se crean trenes extra.
  Si la flota no alcanza, el juego lo avisa y cuenta las salidas no
  cubiertas.
- **Trenes con vagones**: el jugador define cuántos trenes hay de cada
  composición (p. ej. 10 trenes de 2 vagones y 6 de 3). Cada tren se dibuja
  con su longitud y la separación entre vagones.
- **Reloj de juego** independiente del tiempo real: iniciar, pausar,
  reanudar, reiniciar el día y velocidades 1x, 2x, 5x, 10x y 30x. El
  resultado es determinista e independiente de los FPS.
- **Panel de operación**: unidades totales, composición, vagones, en circulación, detenidas y
  disponibles; frecuencia configurada, intervalo promedio observado, salidas
  realizadas y unidades necesarias.
- **Selección de trenes** (clic en el mapa) con datos en vivo: identificador,
  sentido, composición, estado (incluido «Detenido en señal»), vía,
  estaciones anterior y siguiente, velocidad, límite vigente, llegada
  estimada, viaje y origen → destino.
- **Configurar servicio**: horario, intervalo, trenes por número de vagones,
  velocidad máxima y operativa, tiempo de parada y regulación, con el
  cálculo en vivo de los trenes necesarios.

| Tren hacia Periférico Sur | Tren hacia Auditorio |
|---|---|
| ![Tren hacia Periférico Sur](docs/screenshots/02_tren_hacia_periferico_sur.png) | ![Tren hacia Auditorio](docs/screenshots/03_tren_hacia_auditorio.png) |

| Estación | Configuración del servicio |
|---|---|
| ![Estación Juárez](docs/screenshots/04_estacion_juarez.png) | ![Configurar servicio](docs/screenshots/05_configurar_servicio.png) |

| Tren de 3 vagones sobre su vía (detalle) | Doble vía en Periférico Sur |
|---|---|
| ![Detalle de vagones](docs/screenshots/06_detalle_vagones.png) | ![Doble vía en la terminal](docs/screenshots/07_doble_via_terminal.png) |

| Incidencia: tren detenido en señal |
|---|
| ![Detenido en señal](docs/screenshots/08_detenido_en_senal.png) |

## Incluido desde la versión 0.1

- Mapa de los cinco municipios: Guadalajara, Zapopan, San Pedro Tlaquepaque,
  Tonalá y Tlajomulco de Zúñiga (límites oficiales de OpenStreetMap).
- Vialidad jerarquizada (autopistas, avenidas principales y secundarias;
  calles terciarias al acercarse) y otras vías férreas como contexto.
- **Línea 1** con su trazado real continuo (15.9 km), diferenciando tramos
  **en superficie**, **subterráneos** y **deprimidos**.
- **20 estaciones** en su posición geográfica real y en el orden oficial.
- Selección de estaciones (clic en el mapa o en la lista) con panel de
  información: nombre, línea, sistema, operador, orden, tipo, coordenadas,
  estaciones anterior y siguiente (navegables) y referencia OSM.
- Zoom (rueda, botones, teclado, gesto de trackpad), desplazamiento
  (arrastrar, flechas/WASD), botón para centrar, barra de escala,
  coordenadas del cursor, leyenda y atribución de datos.

## Requisitos

- **Godot 4.4** (probado con 4.4.1 estable; edición estándar, sin .NET).
  Descarga: <https://godotengine.org/download>.
- Nada más para jugar: los datos ya están incluidos en `data/`.
- Solo para regenerar los datos: Python 3.10+ con `pyarrow` y `shapely`.

## Cómo ejecutarlo

Desde el editor: abrir Godot → *Importar* → seleccionar `project.godot` →
*Ejecutar* (F5).

Desde la terminal, en la raíz del proyecto:

```bash
godot --headless --path . --import
```

```bash
godot --path .
```

El primer comando (solo la primera vez) genera la caché del proyecto.

### Controles

| Acción | Control |
|---|---|
| Seleccionar estación | Clic izquierdo sobre la estación o en la lista del panel |
| Seleccionar tren | Clic izquierdo sobre el tren (ámbar: hacia Periférico Sur; cian: hacia Auditorio) |
| Iniciar / pausar la simulación | Botones ▶ / ❚❚ de la barra superior, o `Espacio` |
| Velocidad de simulación | Botones `1x`…`30x`, o teclas `1`–`5` |
| Reiniciar el día | Botón ↻ de la barra superior |
| Configurar el servicio y la demanda | Botón «Configurar servicio» del panel de operación |
| Estadísticas de pasajeros | Botón «Estadísticas» del panel lateral (sin selección) |
| Deseleccionar | Clic en una zona vacía del mapa, `Esc` o «Volver a la línea» |
| Zoom | Rueda del ratón (hacia el cursor), botones `+`/`−`, teclas `+`/`−`, pellizco |
| Desplazar | Arrastrar con cualquier botón, flechas o `WASD`, gesto de dos dedos |
| Centrar el mapa | Botón `◎`, teclas `C` o `Inicio` |

## Pruebas automatizadas

```bash
GODOT=/ruta/a/godot ./run_tests.sh
```

Ejecuta 215 pruebas de Godot y 7 del pipeline de datos en Python. Las de
Godot cubren la validación de JSON, los datos de la Línea 1, la geografía,
la red, el reloj, la cinemática, la programación de salidas, la flota y sus
vagones, la doble vía, los límites de velocidad, la señalización, la
simulación ferroviaria (ambos sentidos, paradas, inversión en terminales,
independencia de los FPS), los pasajeros (cohortes, conservación, matriz
OD, generación determinista, abordaje, capacidad, políticas, abandono,
orden de los eventos, equivalencia entre velocidades 1x–30x y carga con
10 000, 50 000 y 100 000 pasajeros) y la integración de la escena con
clics, teclas y controles simulados. Las pruebas de simulación avanzan
horas simuladas sin esperas reales. `run_tests.sh` también falla si
aparece algún `SCRIPT ERROR` en la salida. Para ejecutar sólo las de Godot:

```bash
godot --headless --path . -s res://tests/run_tests.gd
```

El código de salida es 0 si todo pasa. `--filter=texto` limita la ejecución.

Para medir el rendimiento del modelo de pasajeros (un día completo con
trenes; un proceso por tamaño para medir la memoria):

```bash
godot --headless --path . -s res://tools/benchmark_passengers.gd -- --sizes=0,145000
```

## Regenerar los datos geográficos

```bash
pip install pyarrow shapely
```

```bash
python3 tools/data_pipeline/build_data.py --refresh
```

Descarga los datos de OpenStreetMap distribuidos por Overture Maps (S3
público, sin claves) y reescribe `data/`. El resultado es determinista para
una misma *release* de Overture. Detalles en [docs/DATA_SOURCES.md](docs/DATA_SOURCES.md).

## Estructura

```
project.godot            Configuración del proyecto Godot
scenes/main.tscn         Escena principal
src/
  app/                   Arranque, configuración y SimulationRunner
  core/                  Núcleo sin dependencias de escena (futuro límite con Rust)
    geo/                 Proyección y utilidades geográficas
    data/                Carga JSON y validación genérica
    transport/           Modelo de red: líneas, estaciones, validador, repositorio
    map/                 Capas cartográficas GeoJSON
    simulation/          Reloj, trazado operativo, flota, salidas, trenes
    demand/              Pasajeros: escenario, matriz OD, cohortes, eventos, abordaje
  presentation/
    map/                 Vista del mapa, cámara, capas de dibujo (incl. trenes), estilo
    ui/                  HUD: barra con reloj, paneles, leyenda, configuración
data/
  transport/network.json             Índice de líneas
  transport/tren_ligero/linea_1.json Línea 1: estaciones y trazado
  map/*.geojson                      Municipios, vialidad, vías férreas
  operations/linea_1_operacion.json  Parámetros de servicio y flota
  demand/linea_1_demanda.json        Escenario de demanda (provisional)
  fleet/vehicle_types.json           Tipos de vehículo y capacidad
tests/                   Runner propio, pruebas unitarias y de integración
tools/                   Pipeline de datos (Python), capturas y medición de rendimiento
docs/                    Arquitectura, datos, operación, demanda, hoja de ruta, capturas
CLAUDE.md                Convenciones para asistentes de código
```

## Documentación

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — arquitectura y decisiones.
- [docs/DATA_SOURCES.md](docs/DATA_SOURCES.md) — fuentes, metodología y modelo de datos.
- [docs/OPERATIONS.md](docs/OPERATIONS.md) — modelo de operación y parámetros.
- [docs/DEMAND.md](docs/DEMAND.md) — modelo de pasajeros y demanda, parámetros provisionales.
- [docs/ROADMAP.md](docs/ROADMAP.md) — plan de versiones.
- [CHANGELOG.md](CHANGELOG.md) — cambios por versión y limitaciones conocidas.

## Licencia

El **código** se distribuye bajo la [licencia MIT](LICENSE). Los **datos** de
`data/` se rigen por la ODbL (ver [data/LICENSE.md](data/LICENSE.md)).

## Datos y licencias

Los datos cartográficos y de infraestructura provienen de
**© OpenStreetMap contributors**, publicados bajo la
[Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/),
y se obtuvieron a través de **Overture Maps Foundation** (release
2026-11-18.0). La atribución se muestra en pantalla de forma permanente.
Los archivos de `data/` son una base de datos derivada y se rigen por la ODbL.

La Línea 1 se representa en rojo (`#E1251B`). Movilidad GDL es un proyecto
independiente.
