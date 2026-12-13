# Movilidad GDL

Simulador de gestión del transporte público de la **Zona Metropolitana de
Guadalajara** (Jalisco, México), desarrollado con Godot 4.

> **Versión 0.1.0 — prototipo.** Mapa de la ZMG y Línea 1 de Mi Tren
> (Auditorio ↔ Periférico Sur) con sus 20 estaciones interactivas.
> Aún no hay trenes, pasajeros ni economía (versiones 0.2 en adelante).

![Vista general](docs/screenshots/01_vista_general.png)

## Qué incluye la versión 0.1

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
| Deseleccionar | Clic en una zona vacía del mapa, `Esc` o «Volver a la línea» |
| Zoom | Rueda del ratón (hacia el cursor), botones `+`/`−`, teclas `+`/`−`, pellizco |
| Desplazar | Arrastrar con cualquier botón, flechas o `WASD`, gesto de dos dedos |
| Centrar el mapa | Botón `◎`, teclas `C` o `Inicio` |

## Pruebas automatizadas

```bash
GODOT=/ruta/a/godot ./run_tests.sh
```

Ejecuta 69 pruebas de Godot (validación de JSON, datos de la Línea 1,
geografía, red, lógica de presentación e integración de la escena con clics,
zoom y arrastre simulados) y 5 del pipeline de datos en Python. Para
ejecutar sólo las de Godot:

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
una misma *release* de Overture. Detalles en [docs/DATA.md](docs/DATA.md).

## Estructura

```
project.godot            Configuración del proyecto Godot
scenes/main.tscn         Escena principal
src/
  app/                   Arranque y configuración (main.gd, app_config.gd)
  core/                  Núcleo sin dependencias de escena (futuro límite con Rust)
    geo/                 Proyección y utilidades geográficas
    data/                Carga JSON y validación genérica
    transport/           Modelo de red: líneas, estaciones, validador, repositorio
    map/                 Capas cartográficas GeoJSON
  presentation/
    map/                 Vista del mapa, cámara, capas de dibujo, estilo
    ui/                  HUD: barra superior, panel, leyenda, controles
data/
  transport/network.json             Índice de líneas
  transport/tren_ligero/linea_1.json Línea 1: estaciones y trazado
  map/*.geojson                      Municipios, vialidad, vías férreas
tests/                   Runner propio, pruebas unitarias y de integración
tools/                   Pipeline de datos (Python) y capturas de pantalla
docs/                    Arquitectura, datos, capturas
```

## Documentación

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — arquitectura y decisiones.
- [docs/DATA.md](docs/DATA.md) — fuentes, metodología y modelo de datos.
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
