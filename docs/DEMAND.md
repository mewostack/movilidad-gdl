# Pasajeros y demanda (v0.3)

Este documento describe el modelo de pasajeros de **Movilidad GDL**: cómo se
genera la demanda, cómo viajan los pasajeros y qué parámetros usa. **Todos
los parámetros de demanda son provisionales** (estimaciones de juego
configurables), salvo los que se citan con su fuente. No son estadísticas
oficiales de afluencia.

- Escenario: `data/demand/linea_1_demanda.json`.
- Tipos de vehículo (capacidades): `data/fleet/vehicle_types.json`.
- Código: `src/core/demand/` (lógica pura, `RefCounted`).

## 1. Enfoque: cohortes y eventos discretos

No hay un objeto ni un nodo por pasajero. La unidad de simulación es la
**cohorte** (grupo de pasajeros): personas con el mismo origen, destino,
ruta, tramo y estado que llegaron al andén con poco tiempo de diferencia.
Una cohorte guarda:

| Campo | Significado |
|---|---|
| `ids` | identificador único (no se reutiliza aunque se reutilice la ranura) |
| `route`, `leg` | ruta precalculada y tramo en curso (origen, destino y medio se derivan de la ruta) |
| `count` | número de personas |
| `generated_first/sum` | instante de generación del primero y suma de instantes (para medias exactas al fusionar) |
| `arrival_first/sum` | lo mismo para la llegada al andén |
| `wait_total` | espera acumulada |
| `state` | `Generated`, `Waiting`, `Boarding`, `Traveling`, `Completed`, `Unserved` |
| `list`, `prev`, `next` | cola de andén o vehículo en la que está (lista doblemente enlazada) |

Los datos se guardan en arreglos paralelos (`CohortStore`, estructura de
arreglos), lo que los hace compactos, rápidos de recorrer y fáciles de
portar a Rust. Las ranuras libres se reutilizan.

Operaciones: crear, **fusionar** (sólo cohortes equivalentes: misma ruta,
tramo y estado), **dividir** (abordaje parcial: 350 esperando, suben 200,
quedan 150), cambiar de estado, abordar, descender y eliminar las
completadas. Ninguna operación crea ni pierde pasajeros: en todo momento

```
generados = en camino al andén + esperando + a bordo + completados + no atendidos
```

y `PassengerSimulation.audit()` comprueba además las listas, los contadores
por estado, por parada y por vehículo. Las pruebas lo verifican en cada
escenario.

### Eventos

`PassengerSimulation` procesa eventos en una cola de prioridad (montículo
binario en arreglos) ordenada por instante (ms enteros), tipo y número de
secuencia:

| Orden en el mismo ms | Evento |
|---|---|
| 0 | `DayStart` (cambio de día: nueva matriz OD) |
| 1 | `PassengerGeneration` (demanda de una estación en un intervalo y abandono de quienes superaron la espera máxima) |
| 2 | `PassengerArrival` (una cohorte llega al andén) |
| 3 | `TrainArrival` |
| 4 | `PassengerAlighting` (descenso: siempre antes del abordaje) |
| 5 | `PassengerTripCompletion` |
| 6 | `PassengerBoarding` |
| 7 | `TrainDeparture` (suben los rezagados si hay sitio; se registran los que se quedaron sin lugar) |

El tiempo de los pasajeros es absoluto: `día × 86 400 000 + ms del día`. No
hay generación por fotograma: la simulación ferroviaria (pasos fijos de
100 ms) avisa a un `RailSimulationListener` en cada paso, llegada y salida,
y el `RailDemandAdapter` traduce esos avisos en eventos y adelanta los
pasajeros hasta el instante del paso. Por eso el resultado no depende del
multiplicador de velocidad (1x, 2x, 5x, 10x o 30x) ni de la duración de los
fotogramas: las pruebas comparan el estado completo a todas las
velocidades.

### Independencia del modo de transporte

El modelo de pasajeros no conoce trenes ni vías. Sólo ve:

- `ServiceNetwork`: paradas y **patrones** de servicio (secuencias ordenadas
  de paradas de una línea y sentido, con su modo). La L1 aporta dos patrones;
  un BRT, un alimentador u otra línea aportarían los suyos.
- `RouteTable`: rutas precalculadas entre cada par de paradas, como lista de
  tramos (patrón, parada de subida, parada de bajada). En 0.3 todas las rutas
  tienen un tramo; el formato ya admite transbordos, que **no** se
  implementan todavía.
- Vehículos con capacidad nominal y máxima que llegan a paradas y salen de
  ellas (`vehicle_arrival`, `vehicle_departure`, `set_vehicle_pattern`).

`RailDemandAdapter` es la única pieza que conoce ambos mundos. Las pruebas
usan además un servicio sintético (`tests/framework/synthetic_service.gd`)
sin trenes, lo que demuestra que otros medios pueden conectarse igual.

## 2. Matriz origen-destino

`OdMatrix.build()` produce, para el perfil del día, una lista de relaciones
`(origen, destino, franja, viajes, distribución, fuente)`. Nunca hay viajes
de una estación a sí misma. Con el modelo `gravitacional`, los viajes de
cada franja *b* se reparten así:

```
T_od,b = T_b · G_o,b · A_d,b · f(k) / Σ (G · A · f)
f(k)  = k^α · e^(−β·k)        (k = estaciones recorridas)
T_b   = viajes del día × proporción de la franja × intensidad
G_o,b = peso de generación de la estación × multiplicador de su perfil en la franja
A_d,b = peso de atracción de la estación × multiplicador de su perfil en la franja
```

Las relaciones explícitas del escenario (`od_relations`) se suman a las
del modelo; con el modelo `explicito` sólo se usan ellas. Así la matriz se
puede sustituir por datos reales (encuestas OD) sin tocar el motor.

## 3. Generación

Cada estación tiene su propio flujo pseudoaleatorio (`DeterministicRng`,
xoshiro128** con siembra splitmix32, sólo aritmética de 32 bits: una
implementación en Rust produce la misma secuencia). Cada
`generation_interval_s` (60 s), para cada estación:

1. Λ = Σ viajes de sus relaciones × masa de la distribución temporal de la
   franja en el intervalo.
2. N ~ Poisson(Λ) (Knuth para Λ < 30; PTRS de Hörmann para Λ ≥ 30).
3. El destino de cada pasajero se elige con la distribución de la matriz.
4. Se crea una cohorte por destino con un instante de generación aleatorio
   dentro del intervalo; llega al andén tras el tiempo de acceso.

Distribuciones dentro de una franja (función de distribución acumulada en
x ∈ [0, 1]): `uniforme` x, `creciente` x², `decreciente` 2x − x², `pico`
triangular centrada. Con la misma semilla e iguales parámetros, el día es
idéntico.

## 4. Espera, abordaje y descenso

Al llegar un vehículo a una estación:

1. Se registra la llegada.
2. Descienden los pasajeros con destino en esa estación (completan el viaje).
3. Se actualiza la ocupación.
4. Se calcula el espacio disponible hasta la **capacidad máxima**.
5. Suben los pasajeros que esperan el patrón del vehículo, según la política.
6. Los que no caben siguen esperando (la cohorte se divide).
7. El vehículo sale; quienes llegan durante la parada suben si hay sitio.

Políticas (`boarding_policy`):

- `fifo` (predeterminada): por orden de llegada al andén.
- `proporcional`: el espacio se reparte entre las cohortes en proporción a
  su tamaño (el resto, por orden de llegada).

Nunca se supera la capacidad máxima. Quien espera más de `max_wait_s`
abandona y cuenta como **no atendido**.

### Capacidad

La capacidad pertenece al tipo de unidad (`data/fleet/vehicle_types.json`)
y se multiplica por el número de vagones del tren. La operación indica el
tipo con `vehicle_type` (`data/operations/linea_1_operacion.json`).

| Tipo | Sentados | Nominal | Máxima | Estado |
|---|---:|---:|---:|---|
| `vagon_tren_ligero` (por vagón) | 48 | 200 | 298 | provisional |

- Máxima = 48 sentados + 250 de pie, cifra publicada para los vehículos
  TEG-15; las fuentes no coinciden (entre 250 y más de 300 de pie).
- Nominal = estimación de juego con una densidad de pie cómoda
  (≈ 4 personas/m²).
- No se encontró la capacidad publicada del modelo TEG-90.

La ocupación de un tren se expresa como carga / capacidad nominal (puede
superar el 100 % hasta la máxima).

## 5. Indicadores

Se acumulan durante el día (`DemandStatistics`), sin recorrer pasajeros:

- **Generales**: generados, transportados (subieron a un tren), completados,
  esperando, en tránsito, espera media y máxima, % completados, demanda
  prevista del día, sin lugar al abordar, no atendidos.
- **Por hora**: generados, transportados, completados, no atendidos, espera
  media, ocupación media de los trenes al salir.
- **Por estación**: generados, llegados al andén, subieron, bajaron, sin
  lugar, no atendidos, espera media y máxima, máximo de personas esperando.
- **Por vehículo**: a bordo, capacidad nominal y máxima, % de ocupación,
  subieron y bajaron (en la última parada y en el día).

### Niveles de servicio (configurables en `service_levels`)

| Ocupación del tren (carga / nominal) | Nivel |
|---|---|
| < 0.50 | Baja |
| < 0.85 | Media |
| < 1.00 | Alta |
| ≥ 1.00 | Saturada |

| Saturación de estación (esperando en el andén más cargado / capacidad nominal media de un tren) | Nivel |
|---|---|
| < 0.5 | Normal |
| < 1.0 | Moderada |
| < 2.0 | Alta |
| ≥ 2.0 | Saturada |

En pantalla cada nivel lleva su nombre además del color (verde, ámbar,
naranja, rojo).

## 6. Parámetros del escenario base (provisionales)

| Parámetro | Valor | Origen |
|---|---|---|
| Viajes de un día laborable | 145 000 | Referencia: «≈ 145 000 usuarios por día en la Línea 1» (Publimetro, 10 de diciembre de 2026) |
| Viajes en sábado / domingo | 100 000 / 70 000 | Estimación de juego |
| Franjas horarias y proporciones | ver tabla | Estimación de juego |
| Perfiles de estación y pesos | ver JSON | Estimación de juego según el entorno de cada estación |
| Longitud de los viajes (α, β) | 1.0, 0.2 | Estimación de juego |
| Semilla | 20270104 | — |
| Intensidad | 1.0 (0–5) | Ajustable por el jugador |
| Espera máxima | 45 min | Estimación de juego, ajustable |
| Intervalo de generación | 60 s | Parámetro del modelo |
| Ventana de fusión | 60 s | Parámetro del modelo |
| Tiempo de acceso al andén | 90 s | Estimación de juego |

Proporciones por franja (día laborable): madrugada 0 %, inicio del servicio
5 %, pico matutino 21 %, media mañana 12 %, mediodía 21 %, pico vespertino
25 %, noche 13 %, final del servicio 3 %.

Perfiles de estación: *residencial* (genera en la mañana, atrae en la
tarde), *centro y empleo* (al revés), *servicios y equipamiento*,
*intercambio con otros modos* y *mixto*. Cada estación tiene además un peso
de generación y otro de atracción.

## 7. Cómo modificar la demanda

- **En el juego**: «Configurar servicio» → *Demanda de pasajeros*:
  intensidad (%), semilla, política de abordaje y espera máxima. Se guardan
  en `user://demanda_linea_1.json` y se aplican al reiniciar el día.
- **En los datos**: editar `data/demand/linea_1_demanda.json` (franjas,
  perfiles, pesos, relaciones explícitas, niveles). El juego valida el
  archivo al cargarlo (franjas contiguas de 00:00 a 24:00, proporciones que
  suman 1, cada día de la semana en un solo perfil, estaciones existentes) y
  muestra los errores sin impedir la operación de los trenes.

## 8. Rendimiento

Ver `docs/ARCHITECTURE.md` (sección de rendimiento) para las mediciones y
`tools/benchmark_passengers.gd` para repetirlas.
