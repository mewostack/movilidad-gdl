# Datos — fuentes, metodología y modelo

> Este documento cubre los datos **geográficos y de infraestructura**
> (OpenStreetMap). Los parámetros de **operación** (horarios, frecuencias,
> velocidades, flota y vagones) se documentan en
> [OPERATIONS.md](OPERATIONS.md), y los de **demanda y capacidad** de
> pasajeros, en [DEMAND.md](DEMAND.md).

## Fuentes

| Dato | Fuente | Identificación |
|---|---|---|
| Estaciones de la Línea 1 | OpenStreetMap: objetos `railway=halt/station` y nodos `public_transport=stop_position` con `network=Mi Tren`, `light_rail=yes` | IDs OSM en `source` de cada estación |
| Trazado de la Línea 1 | OpenStreetMap: vías `railway=light_rail` con nombre «Línea 1 del Tren Eléctrico Urbano», incluidas sus etiquetas `tunnel`, `layer`/`level` | Overture `transportation/segment` |
| Municipios | OpenStreetMap: relaciones de límites administrativos municipales | r5605820, r5606660, r5606276, r5606543, r5606517 |
| Vialidad | OpenStreetMap: `highway=motorway…tertiary` | Overture `transportation/segment` |
| Otras vías férreas | OpenStreetMap: resto de `railway=*` | Overture `transportation/segment` |

Todo se obtiene a través de **Overture Maps Foundation**, release
`2026-11-18.0`, del bucket público `s3://overturemaps-us-west-2` (sin
credenciales). Overture redistribuye estos temas de OSM bajo ODbL.
Atribución: «© OpenStreetMap contributors · Overture Maps Foundation».

El **orden oficial** de las estaciones y sus nombres de juego están en
`tools/data_pipeline/linea_1_config.json`, junto con el nombre que tiene cada
una en OSM. Todos los nombres coinciden con OSM; la estación 19 usa su
nombre oficial, «Santuario Mártires de Cristo Rey» (antes «Tesoro»).

## Metodología

**Coordenadas de estación.** Promedio de los nodos `stop_position` de OSM
de la estación (normalmente uno por vía; están sobre los rieles). Se usa en
lugar del centroide del edificio para que el marcador quede sobre el
trazado. El pipeline falla si una estación no tiene objeto estación o
`stop_position`, o si queda a más de 20 m de la vía.

**Trazado.** Se construye un grafo con los segmentos OSM de la Línea 1 (nodos
= conectores de Overture más un nodo virtual por estación y vía). La línea
es de doble vía, así que cada estación tiene un nodo por vía; se elige la
secuencia de nodos que minimiza la longitud total (programación dinámica +
Dijkstra), lo que evita retrocesos entre vías. Resultado: una polilínea
continua de 15 950 m. Se usa para dibujar la línea.

**Las dos vías (`route.tracks`).** Cada estación tiene exactamente dos
`stop_position`, una por vía. Se toman como extremos las paradas de las
terminales y se buscan los **dos caminos sin segmentos comunes de longitud
total mínima** entre ellas (flujo de coste mínimo de 2 unidades sobre el
grafo de segmentos OSM), lo que evita usar los escapes entre vías. Cada
vía recibe su lado (`derecha` o `izquierda`) mirando de la primera a la
última estación; el pipeline comprueba que las vías nunca se acercan a
menos de 1 m y que cada una queda de su lado en ≥ 98 % de las muestras.
Cada estación se sitúa en cada vía en la proyección de su `stop_position`
de ese lado (algunas paradas de túnel están desplazadas hasta 4 m de su
eje en OSM; sólo se usa su posición longitudinal). Resultado: V1 (derecha)
y V2 (izquierda), de 15 955 m cada una, separadas entre 1.8 y 8.3 m
(mediana 4.2 m). OSM no indica qué vía usa cada sentido: lo decide el
parámetro de operación `running_side`.

**Nivel del trazado.** Para cada tramo: `subterraneo` si OSM lo marca como
túnel; `deprimido` si tiene nivel negativo sin túnel (trinchera); `elevado`
si es puente o nivel positivo; `superficie` en otro caso. Los tramos
consecutivos del mismo nivel se fusionan.

**Tipo de estación.** Si la estación tiene la etiqueta OSM `location`
(`underground`/`overground`) se usa directamente (11 de 20). Si no, se toma
el nivel de la vía en ese punto (9 de 20). `source.type_source` indica el
método. En las 11 estaciones con etiqueta explícita ambos métodos coinciden
(comprobado en pruebas).

**Simplificación.** Vialidad simplificada a ≈5 m y redondeada a 5
decimales (≈1 m); municipios a ≈30 m; estaciones y trazado sin simplificar
(6 decimales, ≈0.1 m).

## Modelo de datos

### `data/transport/network.json`

```json
{ "schema_version": 1,
  "lines": [ { "id": "L1", "file": "tren_ligero/linea_1.json" } ] }
```

### Archivo de línea (`linea_1.json`)

```jsonc
{
  "schema_version": 1,
  "line": {
    "id": "L1", "name": "Línea 1",
    "system_id": "mi_tren", "system_name": "Mi Tren (Tren Ligero)",
    "mode": "tren_ligero",
    "color": "#E1251B",          // rojo de la Línea 1
    "route_length_m": 15950
  },
  "stations": [ {
    "id": "L1-09",               // identificador único en toda la red
    "name": "Juárez",
    "order": 9,                  // 1..N, la lista va en este orden
    "lat": 20.67503, "lon": -103.35472,
    "type": "subterranea",       // superficial | subterranea | deprimida | elevada
    "line_id": "L1",
    "previous_station_id": "L1-08",   // null en la terminal
    "next_station_id": "L1-10",       // null en la terminal
    "source": {                  // trazabilidad (opcional para el validador)
      "osm_name": "Juárez", "osm_station": "w839533943",
      "osm_stop_positions": ["n9499989145", "n9499989146"],
      "type_source": "osm_location_tag", "track_level": "subterraneo"
    }
  } ],
  "route": {
    "sections": [ { "level": "subterraneo",      // superficie | subterraneo | deprimido | elevado
                    "coordinates": [[-103.350789, 20.735328], ...] } ],
    "tracks": [ {                // opcional; si existe, exactamente dos vías
      "id": "V1", "side": "derecha",           // derecha | izquierda, mirando hacia la última estación
      "length_m": 15955.3,
      "stops": [ { "station_id": "L1-01", "osm_stop_position": "n9499989121",
                   "lon": -103.350815, "lat": 20.735336 } ],   // una por estación, en orden
      "sections": [ { "level": "subterraneo", "coordinates": [...] } ]
    } ]
  },
  "source": { "provider": "Overture Maps Foundation", "release": "2026-11-18.0", ... }
}
```

Reglas que aplica el validador (`TransportDataValidator`):

- Campos obligatorios y tipos; catálogos cerrados para `mode`, `type`, `level`.
- `id` de estación único; `order` = 1..N en el orden de la lista.
- `previous_station_id`/`next_station_id` coherentes con el orden.
- Coordenadas dentro de la envolvente de la ZMG (lon −103.70…−103.10,
  lat 20.30…21.05).
- Tramos del trazado continuos (fin de uno = inicio del siguiente).
- Cada estación a ≤ 100 m del trazado.
- Vías (si existen): exactamente dos, con `id` distinto y una a cada lado;
  tramos continuos; una parada por estación, en el orden de las estaciones,
  a ≤ 1 m de su vía.

### Operación (`data/operations/linea_1_operacion.json`)

Parámetros de servicio de la Línea 1 (horario, intervalo, composición de la
flota por vagones, velocidades, tiempos, vía de cada sentido, aceleración
lateral en curva, longitud de cantón y límites por tramo). Lo valida
`OperationsConfig.validate_document`. El esquema completo está en
[OPERATIONS.md](OPERATIONS.md).

### Demanda (`data/demand/linea_1_demanda.json`)

Escenario de demanda de pasajeros: franjas horarias, perfiles por día de la
semana (viajes y proporción por franja), perfiles y pesos de generación y
atracción por estación, modelo de distribución, relaciones origen-destino
explícitas y niveles de servicio. Lo valida `DemandScenario.validate_document`
(y `network_errors` contra la red cargada). **Es un escenario provisional**
(`"status": "provisional"`): sólo el total de un día laborable toma como
referencia una cifra publicada (≈ 145 000 usuarios por día en la Línea 1,
Publimetro, 10 de diciembre de 2026, citada en `references`); el resto son
estimaciones de juego. Detalle en [DEMAND.md](DEMAND.md).

### Tipos de vehículo (`data/fleet/vehicle_types.json`)

Capacidad por unidad de capacidad (vagón): sentados, nominal y máxima, con
`status` y notas sobre su origen. Valores provisionales: la máxima toma la
cifra publicada para los vehículos TEG-15 (48 sentados + 250 de pie; las
fuentes no coinciden) y la nominal es una estimación de juego. Lo valida
`VehicleTypeCatalog.validate_document`.

### Capas cartográficas (`data/map/*.geojson`)

GeoJSON `FeatureCollection` con un campo extra `source` (procedencia y
atribución):

- `municipalities.geojson`: `MultiPolygon`; propiedades `id`, `name`,
  `osm_id`, `label_lon`, `label_lat` (punto interior para la etiqueta).
- `roads.geojson`: `LineString`; propiedades `class`
  (`motorway|trunk|primary|secondary|tertiary`) y `name` opcional.
- `railways.geojson`: `LineString`; propiedad `category`
  (`mainline|urban_rail`). Sólo contexto visual: no incluye la Línea 1.

## Cómo añadir una línea (versiones futuras)

1. Generar `data/transport/<modo>/<línea>.json` con el esquema anterior
   (idealmente ampliando el pipeline con una configuración como
   `linea_1_config.json`).
2. Registrarla en `data/transport/network.json`.
3. Si es un modo nuevo, añadirlo a `TransportVocabulary.MODES`.

No hace falta tocar el modelo, los repositorios ni la presentación.
