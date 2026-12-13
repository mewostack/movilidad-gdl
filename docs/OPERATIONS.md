# Operación ferroviaria — modelo y parámetros (v0.2)

Este documento describe cómo se simula la operación de la Línea 1, qué
parámetros la gobiernan y **qué grado de confianza tiene cada valor**.

> **Aviso importante.** Ningún parámetro operativo de esta versión es un dato
> oficial verificado de SITEUR. Horarios, frecuencias, velocidades, tiempos y
> flota son **referencias secundarias no verificadas** o **estimaciones de
> simulación**. Ni el juego ni esta documentación deben citarse como fuente
> de la operación real.

## Clasificación de los datos

Cada parámetro de `data/operations/linea_1_operacion.json` declara su
`classification`. El diálogo *Configurar servicio* y el panel de operación la
muestran al jugador.

| Clasificación | Significado |
|---|---|
| `oficial_verificado` | Dato oficial de SITEUR contrastado con una fuente primaria. **Ningún parámetro tiene esta clasificación en v0.2.** |
| `referencia_secundaria` | Valor publicado por prensa, guías o enciclopedias; no contrastado con SITEUR. |
| `estimado` | Valor provisional elegido para que el modelo sea razonable. **No es un dato real.** |

La infraestructura (trazado, estaciones, orden, longitud) sí procede de datos
reales: OpenStreetMap vía Overture Maps (ver [DATA_SOURCES.md](DATA_SOURCES.md)).

## Parámetros configurables

| Parámetro | Clave | Valor por defecto | Clasificación | Rango admitido | Nota |
|---|---|---|---|---|---|
| Inicio del servicio | `service_start` | 05:00 | referencia secundaria | 00:00–23:59 | Primera salida desde ambas terminales. |
| Última salida | `service_end` | 23:00 | referencia secundaria | posterior al inicio | Última salida programada desde las terminales. |
| Intervalo entre trenes | `headway_s` | 360 s (6 min) | **estimado** | 60–3600 s | Ilustrativo; no es la frecuencia oficial. |
| Unidades disponibles | `fleet_size` | 16 | **estimado** | 1–60 | No es la flota real asignada a la línea. |
| Velocidad máxima | `max_speed_kmh` | 70 km/h | referencia secundaria | 10–120 | Tope de la unidad; la de crucero no puede superarlo. |
| Velocidad operativa | `operating_speed_kmh` | 45 km/h | **estimado** | 5–120, ≤ máxima | Velocidad de crucero entre estaciones. |
| Aceleración | `acceleration_mps2` | 0.9 m/s² | **estimado** | 0.1–2.0 | Sólo editable en el JSON. |
| Deceleración | `deceleration_mps2` | 0.9 m/s² | **estimado** | 0.1–2.0 | Sólo editable en el JSON. |
| Tiempo de parada | `dwell_time_s` | 25 s | **estimado** | 0–300 | Permanencia en cada estación intermedia. |
| Regulación en terminal | `terminal_layover_s` | 240 s (4 min) | **estimado** | 0–1800 | Tiempo mínimo antes del viaje de regreso. |
| Longitud del tren | `train_length_m` | 90 m | **estimado** | 10–200 | Sólo para dibujar el tren. |

Además, `simulation.start_date` (fecha simulada inicial, 2027-01-04) y
`simulation.day_start_time` (04:55:00, cinco minutos antes del servicio)
fijan el arranque del reloj.

### Dónde se guardan

- **Valores por defecto**: `data/operations/linea_1_operacion.json`
  (versionado en Git, validado al cargar).
- **Ajustes del jugador**: `user://operacion_linea_1.json`. Se escriben al
  pulsar *Aplicar y reiniciar el día* y se borran con *Restaurar
  predeterminados*. Si el archivo es inválido se ignora con un aviso y se
  usan los valores por defecto.

### Calibración de la velocidad operativa

Con 45 km/h de crucero, 0.9 m/s² de aceleración y frenado y 25 s de parada,
el modelo da:

| Magnitud (modelo) | Valor |
|---|---|
| Longitud del recorrido (trazado OSM) | 15 956 m |
| Viaje terminal a terminal | 33:08 min |
| Velocidad comercial | 28.9 km/h |
| Unidades necesarias para 6 min | 14 |

La velocidad comercial se acerca a los ~30 km/h que mencionan fuentes
secundarias. Es una **calibración**, no una medición: el tiempo de viaje real
de la Línea 1 no se ha verificado.

## Fuentes secundarias consultadas

No fue posible acceder a una fuente primaria de SITEUR desde el entorno de
desarrollo. Los valores clasificados como `referencia_secundaria` se apoyan
en:

- Horario 05:00–23:00: guías de terceros ([El Congresista](https://elcongresista.mx/horarios-tren-ligero-guadalajara),
  [TV Azteca](https://www.tvazteca.com/aztecanoticias/tren-ligero-guadalajara-cuanto-cuesta-cuantas-lineas-tiene),
  [mapa-metro.com](https://mapa-metro.com/es/Mexico/Guadalajara/Guadalajara-Metro-mapa.htm)).
- Velocidad máxima de 70 km/h y velocidad media de ~30 km/h: ficha
  enciclopédica de la Línea 1 ([Wikipedia](https://www.wikipedia.org/wiki/Line_1_of_the_Guadalajara_light_rail_system)).
- Andenes de 90 m para trenes triples (2018):
  [Portal Automotriz](https://www.portalautomotriz.com/print/noticias/transporte/opera-la-linea-1-del-tren-ligero-de-guadalajara-con-trenes-triples).
- Llegada de 11 trenes nuevos para las líneas 1 y 2 a partir de marzo de
  2027 (contexto; no se usa como parámetro):
  [Crónica Jalisco](https://www.cronica.com.mx/jalisco/guadalajara/2026/12/11/presenta-lemus-siete-de-los-11-nuevos-trenes-para-las-lineas-1-y-2-operaran-en-marzo-de-2027/),
  [Publimetro](https://www.publimetro.com.mx/jalisco/2026/12/10/nuevos-trenes-de-las-lineas-1-y-2-de-guadalajara/).

Cuando se disponga de datos oficiales, basta con cambiar `value` y
`classification` en el JSON. El código no necesita cambios.

## Modelo de simulación

### Reloj

- Tiempo simulado en **milisegundos enteros**, avanzado en **pasos fijos de
  100 ms** (`SimulationClock.STEP_MS`).
- El tiempo real se acumula en microsegundos enteros y se multiplica por la
  velocidad (1x, 2x, 5x, 10x, 30x). Cada paso completo ejecuta exactamente la
  misma lógica, así que el resultado **no depende de los FPS** ni de la
  irregularidad de los fotogramas. Las pruebas comparan 32 FPS, 128 FPS y
  fotogramas irregulares contra una ejecución de referencia.
- Para no congelar el juego tras un bloqueo largo, un fotograma ejecuta como
  máximo 3000 pasos (5 min simulados). El tiempo acumulado sobrante se
  descarta; con un rendimiento normal (30x a 60 FPS son 5 pasos por
  fotograma) este límite nunca se alcanza.
- La presentación interpola la posición dentro del paso (`alpha`) sólo para
  dibujar; el estado de la simulación no se interpola.
- Medianoche: el reloj pasa al día siguiente y se recalcula la programación.

### Trazado y posición

`LineTrack` une las secciones del trazado de la Línea 1 en una polilínea
continua y calcula la distancia acumulada (haversine) de cada vértice y el
punto kilométrico (*chainage*) de cada estación por proyección sobre el
trazado. Un tren sólo guarda su punto kilométrico y su sentido. Su posición
en el mapa siempre se obtiene del trazado, así que **no puede salirse de la
vía**.

### Cinemática

Entre estaciones, `TrainMotion` aplica un perfil trapezoidal: acelera hasta la
velocidad de crucero (mínimo entre la operativa y la máxima) y frena con la
deceleración exacta necesaria para detenerse en el punto de la estación. Si
el tramo es corto, el perfil es triangular. El tiempo de cada tramo se
calcula con el mismo integrador que usa la simulación.

### Estados de una unidad

```
DISPONIBLE ──(salida programada)──► EN MARCHA ──(llega a estación)──► DETENIDO EN ESTACIÓN
     ▲                                  ▲                                     │
     │                                  └──────(fin del tiempo de parada)─────┘
     │                                  │
     │                     (llega a la terminal de destino)
     │                                  ▼
     └─────(fin de la regulación)── EN REGULACIÓN (sentido ya invertido)
```

- En la terminal de destino el viaje termina, el sentido se invierte y la
  unidad queda **en regulación** durante `terminal_layover_s`. Después pasa a
  **disponible** en esa terminal y puede cubrir una salida en el nuevo
  sentido. Un tren nunca invierte el sentido fuera de una terminal.

### Programación de salidas

- Las salidas se calculan automáticamente desde `service_start` hasta
  `service_end` (inclusive) cada `headway_s`, **desde ambas terminales a la
  vez**. Con los valores por defecto son 181 salidas por sentido (362 en
  total).
- Cada salida se asigna a la unidad disponible en esa terminal que lleva más
  tiempo esperando (FIFO; en empate, por identificador). La asignación es
  determinista.
- **Nunca se crean trenes extra.** Si no hay ninguna unidad disponible en la
  terminal a la hora programada, la salida **no se cubre**: se contabiliza y
  el panel de operación avisa al jugador. En esta versión las salidas no
  cubiertas se cancelan, no se retrasan.
- Al inicio del día la flota se reparte entre las terminales: la mitad en
  Auditorio y el resto (la mitad más la unidad impar) en Periférico Sur.

### Unidades necesarias

```
T  = tiempo de viaje terminal a terminal (s), medido con el integrador
R  = regulación en terminal (s)
H  = intervalo entre salidas (s)

unidades necesarias = 2 · ⌈(T + R) / H⌉
```

Cada terminal necesita un tren listo cada `H` segundos. Un tren que sale de
una terminal vuelve a estar disponible en la otra tras `T + R`. Si la flota
es menor, el panel muestra «Flota insuficiente» y, durante el día, el número
de salidas no cubiertas.

### Seguridad entre trenes

Todos los trenes usan el mismo perfil de velocidad y los mismos tiempos de
parada. Así, dos trenes del mismo sentido mantienen la separación de su
salida (≥ intervalo programado) y no se alcanzan. Una prueba muestrea 2.5 h de
servicio y verifica que ningún viaje se asigna a dos unidades y que la
separación entre trenes del mismo sentido supera siempre los 300 m.
**No hay señalización ni bloqueo de vía**, que serán necesarios cuando
existan retrasos o incidencias.

## Extensibilidad prevista

La arquitectura deja puntos de entrada para:

- **Retrasos e incidencias**: un modificador por unidad sobre la velocidad o
  el tiempo de parada (`TrainUnit` ya separa velocidad actual y máxima).
- **Averías**: un estado nuevo en `TrainUnit.State` que retire la unidad de
  `FleetManager.take_available`.
- **Cambios de frecuencia por franja**: `ServiceSchedule.build` es la única
  pieza que produce salidas; puede recibir varias franjas en lugar de un
  único intervalo.
- **Suspensiones de servicio**: marcar salidas como canceladas en la
  programación sin tocar la flota.
- **Salidas retrasadas** en lugar de canceladas: la cola de salidas ya está
  ordenada por hora.
