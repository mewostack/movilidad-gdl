# Changelog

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
  separan visualmente unos píxeles. No hay cambios de vía.
- **Sin señalización ni bloqueo de vía**: la separación entre trenes se
  garantiza porque todos siguen el mismo perfil. Hará falta un sistema de
  bloqueo cuando existan retrasos o incidencias.
- **Velocidad uniforme**: no hay límites de velocidad por tramo, curvas ni
  pendientes.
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
