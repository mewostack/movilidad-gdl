# Operación ferroviaria — modelo y parámetros (v0.3)

Este documento describe cómo funciona la operación de la Línea 1 en el juego
y qué parámetros la gobiernan. Todos se pueden cambiar desde *Configurar
servicio* (salvo los marcados como «sólo JSON»).

El trazado, las dos vías, las estaciones, su orden y sus puntos de parada
proceden de OpenStreetMap vía Overture Maps (ver
[DATA_SOURCES.md](DATA_SOURCES.md)). Los límites por curva se calculan de esa
geometría.

## Parámetros

Archivo: `data/operations/linea_1_operacion.json` (`schema_version` 4).

| Parámetro | Clave | Valor por defecto | Rango admitido | Descripción |
|---|---|---|---|---|
| Inicio del servicio | `service_start` | 05:00 | 00:00–23:59 | Primera salida desde ambas terminales. |
| Última salida | `service_end` | 23:00 | posterior al inicio | Última salida programada desde las terminales. |
| Intervalo entre trenes | `headway_s` | 360 s (6 min) | 60–3600 s | Tiempo entre salidas consecutivas de una terminal. |
| Composición de la flota | `fleet_composition` | 10 trenes de 2 vagones y 6 de 3 | 1–60 trenes en total | Cuántos trenes hay de cada número de vagones. |
| Vagones máximos por tren | `max_cars_per_train` | 3 | 1–10 | Límite de la composición; corresponde a la longitud de los andenes. Sólo JSON. |
| Longitud de un vagón | `car_length_m` | 30 m | 5–60 | Longitud de un tren = vagones × longitud de vagón. Sólo JSON. |
| Velocidad máxima | `max_speed_kmh` | 70 km/h | 10–120 | Tope de la unidad; la de crucero no puede superarlo. |
| Velocidad operativa | `operating_speed_kmh` | 45 km/h | 5–120, ≤ máxima | Velocidad de crucero entre estaciones. |
| Aceleración | `acceleration_mps2` | 0.9 m/s² | 0.1–2.0 | Sólo JSON. |
| Deceleración | `deceleration_mps2` | 0.9 m/s² | 0.1–2.0 | Sólo JSON. |
| Tiempo de parada | `dwell_time_s` | 25 s | 0–300 | Permanencia en cada estación intermedia. |
| Regulación en terminal | `terminal_layover_s` | 240 s (4 min) | 0–1800 | Tiempo mínimo antes del viaje de regreso. |
| Circulación | `running_side` | `derecha` | `derecha`, `izquierda` | Vía por la que circula cada sentido, mirando en su sentido de marcha. |
| Aceleración lateral en curva | `lateral_acceleration_mps2` | 0.8 m/s² | 0.3–1.5 | Fija el límite de cada curva: v = √(a·R). |
| Longitud máxima de cantón | `max_block_length_m` | 500 m | 100–5000 | Las interestaciones más largas se dividen con señales intermedias. |
| Límites por tramo | `section_speed_limits` | ninguno | 5–120 km/h | Lista `{from, to, max_speed_kmh}` entre dos estaciones; se aplica en ambas vías. Sólo JSON. |
| Tipo de vehículo | `vehicle_type` | `vagon_tren_ligero` | id de `data/fleet/vehicle_types.json` | Tipo de unidad de la flota; fija la capacidad de pasajeros por vagón (ver [DEMAND.md](DEMAND.md)). Sólo JSON. |

Además, `clock.start_date` (fecha inicial, 2027-01-04) y
`clock.day_start_time` (04:55:00, cinco minutos antes del servicio) fijan el
arranque del reloj.

### Composición de la flota (trenes y vagones)

La flota se define por grupos de trenes con el mismo número de vagones:

```json
"fleet_composition": [
  { "cars": 2, "trains": 10 },
  { "cars": 3, "trains": 6 }
]
```

- En *Configurar servicio* hay una fila por composición posible (trenes de 1,
  2 y 3 vagones, hasta `max_cars_per_train`) y se muestra el total de trenes
  y de vagones.
- Los trenes se numeran de menos a más vagones (`L1-T01`…`L1-T10` de 2
  vagones y `L1-T11`…`L1-T16` de 3 con los valores por defecto) y se reparten
  alternadamente entre las dos terminales, de modo que ambas reciben trenes
  de cada composición.
- Cada tren conserva su número de vagones todo el día. La ficha del tren
  muestra su composición y longitud; en el mapa se dibuja con su longitud
  real y con la separación entre vagones.
- En esta versión el número de vagones no cambia la velocidad ni los
  tiempos. Será relevante para la capacidad cuando haya pasajeros (0.3).

### Dónde se guardan

- **Valores por defecto**: `data/operations/linea_1_operacion.json`
  (versionado en Git, validado al cargar).
- **Ajustes del jugador**: `user://operacion_linea_1.json`. Se escriben al
  pulsar *Aplicar y reiniciar el día* y se borran con *Restaurar
  predeterminados*. Si el archivo es inválido se ignora con un aviso y se
  usan los valores por defecto.

Un ajuste guardado por el jugador con una versión anterior conserva sus
valores; las claves nuevas toman el valor por defecto.

### Límites de velocidad por tramo

```json
"section_speed_limits": [
  { "from": "L1-04", "to": "L1-05", "max_speed_kmh": 25 }
]
```

El tramo va del punto de parada de una estación al de la otra (en cualquier
orden) y se aplica a las dos vías. Una estación inexistente es un error; si
viene de los ajustes del jugador, se ignoran esos ajustes con un aviso.

### Resultado con los valores por defecto

| Magnitud | Valor |
|---|---|
| Longitud de las vías (OSM) | 15 956 m cada una |
| Viaje hacia Periférico Sur | 33:41 min |
| Viaje hacia Auditorio | 33:39 min |
| Velocidad comercial | 28.4 km/h |
| Restricciones por curva | 13 (hacia Periférico Sur) y 12 (hacia Auditorio), de 30 a 40 km/h |
| Cantones de bloqueo | 43 por vía |
| Salidas por sentido | 181 |
| Trenes necesarios para 6 min | 14 (hay 16) |

## Modelo de operación

### Reloj

- Tiempo de juego en **milisegundos enteros**, avanzado en **pasos fijos de
  100 ms** (`SimulationClock.STEP_MS`).
- El tiempo real se acumula en microsegundos enteros y se multiplica por la
  velocidad (1x, 2x, 5x, 10x, 30x). Cada paso completo ejecuta exactamente la
  misma lógica, así que el resultado **no depende de los FPS** ni de la
  irregularidad de los fotogramas. Las pruebas comparan 32 FPS, 128 FPS y
  fotogramas irregulares contra una ejecución de referencia.
- Para no congelar el juego tras un bloqueo largo, un fotograma ejecuta como
  máximo 3000 pasos (5 min de juego). El tiempo acumulado sobrante se
  descarta; con un rendimiento normal (30x a 60 FPS son 5 pasos por
  fotograma) este límite nunca se alcanza.
- La presentación interpola la posición dentro del paso (`alpha`) sólo para
  dibujar; el estado de la simulación no se interpola.
- Medianoche: el reloj pasa al día siguiente y se recalcula la programación.

### Doble vía

La Línea 1 tiene dos vías reales (`route.tracks` en
`data/transport/tren_ligero/linea_1.json`, extraídas de OSM): **V1** a la
derecha y **V2** a la izquierda, mirando de Auditorio a Periférico Sur. Cada
una es un `LineTrack`: polilínea continua con la distancia acumulada
(haversine) de cada vértice; cada estación se sitúa en **su punto de parada
de esa vía**. Ambas miden unos 15 956 m.

Cada sentido circula siempre por su vía (`RunningTrack`, una por sentido):
con `running_side = derecha`, los trenes hacia Periférico Sur usan V1 y los
de vuelta V2. Un tren guarda su vía, su punto kilométrico y su sentido; su
posición en el mapa siempre se obtiene de esa vía, así que **no puede
salirse de ella**. En el mapa, con poco zoom cada tren se desplaza unos
píxeles hacia el exterior de su vía para que los dos sentidos se
distingan; con zoom alto (desde 1×) se dibujan las dos vías y los trenes van
exactamente sobre la suya, centrados detrás de su frente.

### Límites de velocidad

`SpeedProfile` guarda, por sentido, las restricciones por debajo de la
velocidad de crucero:

- **Curvas**: cada 5 m se mide el cambio de rumbo a lo largo de 40 m de vía;
  el radio es R = 40 m / ángulo y el límite v = √(a·R) con `a` =
  `lateral_acceleration_mps2`, redondeado hacia abajo a múltiplos de 5 km/h
  (mínimo 15 km/h). La restricción se extiende 20 m a cada lado para cubrir
  la entrada y la salida de la curva; los escalones de menos de 20 m se
  funden con el vecino más restrictivo. Con 0.8 m/s², las curvas más
  cerradas de la L1 (radio ≈ 100 m) quedan a 30 km/h.
- **Tramos** configurados (`section_speed_limits`).

El límite rige mientras **cualquier parte del tren** (de la cola al frente)
esté dentro de la restricción.

### Cinemática

`TrainMotion.step_constrained` integra cada paso con tres restricciones:

1. La velocidad permitida ahora: la de crucero (mínimo entre la operativa y
   la máxima) o el límite vigente sobre el tren, si es menor.
2. Los límites que empiezan más adelante: el tren frena con antelación para
   llegar a cada uno a su velocidad.
3. El punto de parada: la próxima estación o, si está antes, el final de su
   autorización de movimiento (señal en rojo). Frena con la deceleración
   exacta para detenerse en él sin rebasarlo.

El tiempo de viaje de cada sentido se calcula con el mismo integrador, los
mismos límites y el tren más largo de la flota.

### Señalización y bloqueo fijo

Cada vía de circulación se divide en **cantones**. Cada cantón empieza en una
señal:

- una **señal de salida** 10 m por delante del punto de parada de cada
  estación intermedia;
- **señales intermedias** que dividen cada interestación en partes iguales
  de como máximo `max_block_length_m`;
- el primer cantón sale de la terminal de origen y el último termina en los
  andenes de la terminal de destino (su señal es la **señal de entrada**).

Un tren ocupa todos los cantones entre su cola y su frente. Su
**autorización de movimiento** termina 10 m antes de la señal del primer
cantón ocupado por otro tren; las señales más allá de su distancia de
frenado aún no le limitan. Así **dos trenes nunca comparten un cantón** (la
simulación lo verifica en cada paso: `block_conflicts` debe ser 0). Un tren
detenido ante una señal en rojo aparece como **«Detenido en señal»**.

### Terminales: andenes y cochera

- Cada terminal tiene **dos andenes, uno por vía**, y una **cochera** sin
  límite de capacidad. Los trenes en andén se dibujan; los de cochera no.
- Al llegar, el tren necesita un andén reservado para entrar en el último
  cantón. Primero el de su propia vía; si está ocupado, el de la otra vía,
  siempre que el primer cantón de salida de esa vía esté libre (el escape
  lo atraviesa, así que queda reservado hasta que el tren llega). Si los dos
  andenes tienen trenes ya listos, el que quedó disponible más tarde pasa a
  cochera. Si los dos están en regulación, el tren espera en la señal de
  entrada.
- Un tren que entra o sale por el andén de la otra vía se dibuja en la vía
  del andén hasta el escape, situado a la longitud del tren más largo más
  20 m del andén.
- Al inicio del día los dos primeros trenes de cada terminal ocupan los
  andenes (primero el de la vía de salida) y el resto queda en cochera.

### Estados de una unidad

```
DISPONIBLE ──(salida programada)──► EN MARCHA ──(llega a estación)──► DETENIDO EN ESTACIÓN
(andén o cochera)                   ▲   │  ▲                                   │
     ▲                              │   │  └────(fin del tiempo de parada)─────┘
     │                              │   └──(señal en rojo)──► detenido en señal (sigue EN MARCHA)
     │                              │
     │                 (llega a la terminal de destino, a su andén)
     │                              ▼
     └──(fin de la regulación)── EN REGULACIÓN (sentido ya invertido)
```

- En la terminal de destino el viaje termina, el sentido se invierte y la
  unidad queda **en regulación** en su andén durante `terminal_layover_s`.
  Después pasa a **disponible** en esa terminal y puede cubrir una salida en
  el nuevo sentido. Un tren nunca invierte el sentido fuera de una terminal.
- **Incidencia**: desde la ficha de un tren en viaje, *Retener 2 min* lo
  detiene (frena con la deceleración de servicio) y no reanuda la marcha ni
  sale de la estación hasta que pasa el tiempo
  (`RailSimulation.hold_unit`). Los trenes que lo siguen se detienen ante
  las señales y las salidas desde la terminal esperan.

### Programación de salidas

- Las salidas se calculan automáticamente desde `service_start` hasta
  `service_end` (inclusive) cada `headway_s`, **desde ambas terminales a la
  vez**. Con los valores por defecto son 181 salidas por sentido (362 en
  total).
- Cada salida se asigna a una unidad disponible en esa terminal: primero
  las que esperan en andén y después las de cochera; dentro de cada grupo,
  la que lleva más tiempo esperando (en empate, por identificador). La
  asignación es determinista.
- Si el primer cantón de salida está ocupado, la salida **espera** en la
  terminal hasta que quede libre (las siguientes del mismo sentido esperan
  detrás). El panel cuenta las salidas retenidas.
- **Nunca se crean trenes extra.** Si no hay ninguna unidad disponible en la
  terminal a la hora programada, la salida **no se cubre**: se contabiliza y
  el panel de operación avisa al jugador. En esta versión las salidas no
  cubiertas se cancelan, no se retrasan.
- Al inicio del día la flota se reparte alternadamente entre las
  terminales: la mitad en Auditorio y el resto (la mitad más el tren impar)
  en Periférico Sur, con trenes de cada composición en ambas.

### Trenes necesarios

```
T₁, T₂ = tiempo de viaje de cada sentido (s), medido con el integrador
R      = regulación en terminal (s)
H      = intervalo entre salidas (s)

trenes necesarios = ⌈(T₁ + R) / H⌉ + ⌈(T₂ + R) / H⌉
```

Cada terminal necesita un tren listo cada `H` segundos. Un tren que sale de
una terminal vuelve a estar disponible en la otra tras `T + R` del sentido
que recorrió. Si la flota
es menor, el panel muestra «Flota insuficiente» y, durante el día, el número
de salidas no cubiertas.

### Seguridad entre trenes

Sin incidencias, todos los trenes de un sentido usan el mismo perfil de
velocidad y los mismos tiempos de parada y mantienen la separación de su
salida. Con retrasos, la separación la garantiza el bloqueo fijo: las
pruebas retienen trenes en plena línea y a la salida de una terminal y
comprueban, paso a paso, que ningún cantón tiene dos trenes, que los
seguidores se detienen a 10 m de la señal y que la línea se recupera.

## Extensibilidad prevista

La arquitectura deja puntos de entrada para:

- **Más tipos de incidencia** (averías largas, vía cortada): hoy sólo existe
  la retención temporal de un tren; la señalización ya protege a los
  demás.
- **Averías**: un estado nuevo en `TrainUnit.State` que retire la unidad de
  `FleetManager.take_available`.
- **Cambios de frecuencia por franja**: `ServiceSchedule.build` es la única
  pieza que produce salidas; puede recibir varias franjas en lugar de un
  único intervalo.
- **Suspensiones de servicio**: marcar salidas como canceladas en la
  programación sin tocar la flota.
- **Salidas retrasadas por falta de tren** en lugar de canceladas: la cola
  de salidas pendientes ya existe para las salidas retenidas por señal.

## Limitaciones conocidas

- El escape de las terminales no tiene geometría propia: el cambio de vía se
  dibuja como un salto lateral de unos metros a la distancia del escape.
- Cada vía se recorre en un solo sentido; no hay circulación en sentido
  contrario por la otra vía (vía única temporal).
- No hay pendientes: OSM no las aporta y no se inventan.
- OSM no etiqueta qué vía usa cada sentido: lo fija `running_side`.
