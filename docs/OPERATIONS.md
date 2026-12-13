# Operación ferroviaria — modelo y parámetros (v0.2)

Este documento describe cómo funciona la operación de la Línea 1 en el juego
y qué parámetros la gobiernan. Todos se pueden cambiar desde *Configurar
servicio* (salvo los marcados como «sólo JSON»).

El trazado, las estaciones, su orden y la longitud de la línea proceden de
OpenStreetMap vía Overture Maps (ver [DATA_SOURCES.md](DATA_SOURCES.md)).

## Parámetros

Archivo: `data/operations/linea_1_operacion.json` (`schema_version` 2).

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

### Resultado con los valores por defecto

| Magnitud | Valor |
|---|---|
| Longitud del recorrido (trazado OSM) | 15 956 m |
| Viaje terminal a terminal | 33:08 min |
| Velocidad comercial | 28.9 km/h |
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
calcula con el mismo integrador que mueve los trenes.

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
- Al inicio del día la flota se reparte alternadamente entre las
  terminales: la mitad en Auditorio y el resto (la mitad más el tren impar)
  en Periférico Sur, con trenes de cada composición en ambas.

### Trenes necesarios

```
T  = tiempo de viaje terminal a terminal (s), medido con el integrador
R  = regulación en terminal (s)
H  = intervalo entre salidas (s)

trenes necesarios = 2 · ⌈(T + R) / H⌉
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
