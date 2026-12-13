# Changelog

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
- **Color de la Línea 1**: rojo, como en SITEUR; el tono exacto (`#E1251B`)
  es aproximado, porque los datos fuente no incluyen el código de color.
- **Tipo de estación**: 11 estaciones tienen la etiqueta explícita de OSM; las
  9 restantes (Santa Filomena → Periférico Sur) se clasifican por el nivel de
  la vía en OSM. Periférico Sur aparece como «deprimida» únicamente porque la
  vía tiene `level=-1` en OSM; no se ha contrastado con documentación de
  SITEUR.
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
