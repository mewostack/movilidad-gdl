# Changelog

## [0.2.0] — 2026-12-13

Operación ferroviaria de la Línea 1: trenes, horarios y frecuencias.

### Añadido
- Núcleo de simulación determinista en `src/core/simulation/` (sin nodos):
  reloj simulado (ms enteros, pasos fijos de 100 ms), eje operativo de la
  línea con el punto kilométrico de cada estación, cinemática con frenado
  exacto en estación, unidades con estados (disponible, en marcha, detenido
  en estación, en regulación), programación de salidas y gestión de flota.
- Trenes en ambos sentidos sobre el trazado real: parada en las 20
  estaciones, regulación e inversión de sentido en las terminales.
- Salidas automáticas desde ambas terminales por intervalo. No se crean
  unidades extra: las salidas sin unidad disponible se cancelan, se cuentan y
  se avisa al jugador («Flota insuficiente»).
- Parámetros operativos en `data/operations/linea_1_operacion.json`, cada uno
  con su clasificación (`oficial_verificado`, `referencia_secundaria`,
  `estimado`) y una nota. Ajustes del jugador en `user://`.
- Interfaz: reloj y fecha simulados, estado de la simulación,
  iniciar/pausar/reiniciar, velocidades 1x–30x (también `Espacio` y `1`–`5`),
  panel de operación, selección de trenes con datos en vivo, diálogo
  *Configurar servicio* con cálculo de unidades necesarias, trenes en la
  leyenda.
- `SimulationRunner`: el único nodo que hace avanzar la simulación con el
  tiempo real.
- 54 pruebas nuevas (123 en Godot en total): reloj, multiplicadores,
  cinemática, eje de la línea, configuración, ambos sentidos, llegadas,
  tiempos de parada, inversión en terminales, salidas por frecuencia, gestión
  de unidades, flota insuficiente, ausencia de duplicados, independencia de
  los FPS e integración de la escena.
- Documentación: `docs/OPERATIONS.md`, `docs/ROADMAP.md` y `CLAUDE.md`.

### Cambiado
- `docs/DATA.md` pasa a llamarse `docs/DATA_SOURCES.md`.
- Capturas de `docs/screenshots/` actualizadas a la interfaz de operación.
- Pista de controles del pie de pantalla y leyenda ampliadas con los trenes.

### Corregido
- La validación de fechas ya no provoca errores del motor con días
  inexistentes.

### Limitaciones conocidas
- **Parámetros no oficiales**: ningún valor operativo está verificado con
  SITEUR. El horario 05:00–23:00 y la velocidad máxima de 70 km/h son
  referencias secundarias; el intervalo de 6 min, la flota de 16 unidades,
  la velocidad operativa de 45 km/h, la aceleración, el tiempo de parada
  (25 s) y la regulación (4 min) son estimaciones.
- **Doble vía simplificada**: un solo eje por línea; los dos sentidos se
  separan visualmente unos píxeles. No hay cambios de vía.
- **Sin señalización ni bloqueo de vía**: la separación entre trenes se
  garantiza porque todos siguen el mismo perfil. Hará falta un sistema de
  bloqueo cuando existan retrasos o incidencias.
- **Velocidad uniforme**: no hay límites de velocidad por tramo, curvas ni
  pendientes. El tiempo de viaje (33:08 min) es una calibración, no una
  medición.
- **Salidas no cubiertas** por falta de unidades se cancelan, no se retrasan.
- **Sin cocheras ni maniobras nocturnas**: al empezar un día nuevo la flota
  se redistribuye en las terminales. Las unidades no se guardan ni salen de
  un depósito.
- **Una sola línea simulada** (L1), un único intervalo para todo el día (sin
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
