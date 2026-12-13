# Movilidad GDL

Simulador de gestión del transporte público de la **Zona Metropolitana de
Guadalajara** (Jalisco, México), desarrollado con Godot 4.

> **Versión 0.2.0 — prototipo.** Mapa de la ZMG y operación de la Línea 1
> de Mi Tren (Auditorio ↔ Periférico Sur): trenes en ambos sentidos,
> horarios, frecuencias y gestión de la flota. Aún no hay pasajeros ni
> economía (versiones 0.3 en adelante, ver [docs/ROADMAP.md](docs/ROADMAP.md)).
>
> Los parámetros operativos (horario, intervalo, velocidades, tiempos, flota)
> son **estimaciones o referencias secundarias no verificadas, no datos
> oficiales de SITEUR**. Ver [docs/OPERATIONS.md](docs/OPERATIONS.md).

![Operación de la Línea 1](docs/screenshots/01_operacion_vista_general.png)

## Qué incluye la versión 0.2

- **Trenes** que circulan por el trazado real de la Línea 1 en **ambos
  sentidos**, se detienen en cada estación durante el tiempo de parada,
  regulan en la terminal, invierten el sentido y regresan.
- **Programación automática de salidas** desde ambas terminales según inicio,
  fin e intervalo, con una **flota limitada**: nunca se crean unidades extra.
  Si la flota no alcanza, el juego lo avisa y cuenta las salidas no
  cubiertas.
- **Reloj simulado** independiente del tiempo real: iniciar, pausar,
  reanudar, reiniciar el día y velocidades 1x, 2x, 5x, 10x y 30x. El
  resultado es determinista e independiente de los FPS.
- **Panel de operación**: unidades totales, en circulación, detenidas y
  disponibles; frecuencia configurada, intervalo promedio observado, salidas
  realizadas y unidades necesarias.
- **Selección de trenes** (clic en el mapa) con datos en vivo: identificador,
  sentido, estado, estaciones anterior y siguiente, velocidad, llegada
  estimada, viaje y origen → destino.
- **Configurar servicio**: horario, intervalo, unidades, velocidad máxima y
  operativa, tiempo de parada y regulación, con la clasificación de cada
  valor (referencia no verificada / estimado) y el cálculo en vivo de las
  unidades necesarias.

| Tren hacia Periférico Sur | Tren hacia Auditorio |
|---|---|
| ![Tren hacia Periférico Sur](docs/screenshots/02_tren_hacia_periferico_sur.png) | ![Tren hacia Auditorio](docs/screenshots/03_tren_hacia_auditorio.png) |

| Estación | Configuración del servicio |
|---|---|
| ![Estación Juárez](docs/screenshots/04_estacion_juarez.png) | ![Configurar servicio](docs/screenshots/05_configurar_servicio.png) |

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
| Configurar el servicio | Botón «Configurar servicio» del panel de operación |
| Deseleccionar | Clic en una zona vacía del mapa, `Esc` o «Volver a la línea» |
| Zoom | Rueda del ratón (hacia el cursor), botones `+`/`−`, teclas `+`/`−`, pellizco |
| Desplazar | Arrastrar con cualquier botón, flechas o `WASD`, gesto de dos dedos |
| Centrar el mapa | Botón `◎`, teclas `C` o `Inicio` |

## Pruebas automatizadas

```bash
GODOT=/ruta/a/godot ./run_tests.sh
```

Ejecuta 123 pruebas de Godot y 5 del pipeline de datos en Python. Las de
Godot cubren la validación de JSON, los datos de la Línea 1, la geografía,
la red, el reloj, la cinemática, la programación de salidas, la flota, la
simulación ferroviaria (ambos sentidos, paradas, inversión en terminales,
independencia de los FPS) y la integración de la escena con clics, teclas y
controles simulados. Las pruebas de simulación avanzan horas simuladas sin
esperas reales. Para ejecutar sólo las de Godot:

```bash
godot --headless --path . -s res://tests/run_tests.gd
```

El código de salida es 0 si todo pasa. `--filter=texto` limita la ejecución.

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
  presentation/
    map/                 Vista del mapa, cámara, capas de dibujo (incl. trenes), estilo
    ui/                  HUD: barra con reloj, paneles, leyenda, configuración
data/
  transport/network.json             Índice de líneas
  transport/tren_ligero/linea_1.json Línea 1: estaciones y trazado
  map/*.geojson                      Municipios, vialidad, vías férreas
  operations/linea_1_operacion.json  Parámetros de servicio (clasificados)
tests/                   Runner propio, pruebas unitarias y de integración
tools/                   Pipeline de datos (Python) y capturas de pantalla
docs/                    Arquitectura, datos, operación, hoja de ruta, capturas
CLAUDE.md                Convenciones para asistentes de código
```

## Documentación

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — arquitectura y decisiones.
- [docs/DATA_SOURCES.md](docs/DATA_SOURCES.md) — fuentes, metodología y modelo de datos.
- [docs/OPERATIONS.md](docs/OPERATIONS.md) — modelo de operación, parámetros y su clasificación.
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

La Línea 1 se representa en rojo, su color de identificación en SITEUR
(el tono exacto del juego, `#E1251B`, es aproximado). Este es un proyecto no oficial, sin relación con SITEUR
ni con el Gobierno de Jalisco.
