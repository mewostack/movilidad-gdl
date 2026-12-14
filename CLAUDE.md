# CLAUDE.md — guía para asistentes de código

Convenciones de **Movilidad GDL** (Godot 4.4, GDScript). Lee también
`README.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`,
`docs/DATA_SOURCES.md`, `docs/OPERATIONS.md` y `docs/DEMAND.md`.

## Reglas del proyecto

- **Idioma**: interfaz, documentación, comentarios y mensajes de commit en
  español. Identificadores de código en inglés.
- **Datos geográficos reales**: no inventes coordenadas, estaciones ni
  trazados; proceden de OpenStreetMap.
- **Interfaz y textos**: no menciones operadores reales ni añadas avisos
  sobre el origen de los parámetros de operación: son valores de juego
  configurables por el jugador.
- **Demanda y capacidad**: no inventes estadísticas oficiales. Los valores
  estimados se marcan como provisionales en los datos (`status`) y en
  `docs/DEMAND.md`, y las cifras publicadas se citan en `references`. El
  panel de estadísticas identifica el escenario como provisional.
- **Alcance**: no adelantes funcionalidades de versiones futuras
  (`docs/ROADMAP.md`). Cada versión espera la aprobación del responsable.
- **Datos fuera del código**: infraestructura en `data/transport/`,
  cartografía en `data/map/`, operación y flota (trenes por número de
  vagones) en `data/operations/`, demanda en `data/demand/` y tipos de
  vehículo (capacidad) en `data/fleet/`. Los datos
  geográficos se regeneran con `tools/data_pipeline/build_data.py`; no se
  editan a mano.
- **Licencias**: código MIT (`LICENSE`); datos ODbL (`data/LICENSE.md`). La
  atribución de OpenStreetMap debe seguir visible en pantalla.

## Arquitectura

- `src/core/` es lógica pura (`RefCounted`, sin nodos ni escenas): no
  importa nada de `presentation/` ni de `app/`. Es la frontera para un
  futuro motor en Rust (GDExtension).
- `src/core/simulation/` debe ser **determinista**: tiempo en ms enteros,
  pasos fijos de 100 ms, sin `randf()` ni dependencias del reloj real. La
  presentación sólo lee el estado.
- `src/core/demand/` (pasajeros) también es determinista: la aleatoriedad
  sale sólo de `DeterministicRng` (un flujo por estación, semilla de
  `DemandConfig`), nunca de `randf()`. No hay objetos por pasajero: usa las
  cohortes de `CohortStore` y mantén la conservación
  (`PassengerSimulation.conservation_gap() == 0`, `audit()` vacío).
- Los pasajeros no conocen los trenes: se acoplan con
  `RailSimulationListener` / `RailDemandAdapter`. Las mutaciones de los
  arreglos de `CohortStore` se hacen dentro de sus métodos (escribir un
  `Packed*Array` a través de la propiedad de otro objeto modifica una copia).
- Doble vía: cada sentido circula por una vía real (`RailLine`,
  `RunningTrack`); la lógica de marcha usa la coordenada `x` del sentido.
  Ningún cambio puede dejar `RailSimulation.block_conflicts` por encima de 0.
- `src/presentation/` dibuja y recoge la entrada; la UI se construye en
  código. `MapView` y `Hud` sólo se comunican mediante señales conectadas en
  `src/app/main.gd`.
- Sin addons ni dependencias nuevas sin justificación.

## Pruebas

```bash
GODOT=/ruta/a/godot ./run_tests.sh
```

```bash
godot --headless --path . -s res://tests/run_tests.gd -- --filter=rail
```

- Runner propio (`tests/run_tests.gd`); cada archivo `tests/unit/test_*.gd`
  extiende `TestCase` y define métodos `test_*` (pueden usar `await`).
- Las pruebas de simulación usan `RailSimulation.run_until()`: sin esperas
  reales largas.
- Las pruebas de escena fijan `main.operations_override_path` y
  `main.demand_override_path` a rutas de prueba para no leer ni escribir los
  ajustes del jugador.
- Un `SCRIPT ERROR` interrumpe una prueba sin registrar el fallo en el
  runner: `run_tests.sh` lo detecta en la salida y falla. Al usar
  `--filter`, revisa la salida.
- Rendimiento del modelo de pasajeros: `tools/benchmark_passengers.gd`
  (un proceso por tamaño para medir memoria).
- Tras crear clases nuevas (`class_name`) ejecuta antes
  `godot --headless --import`.

## Particularidades de GDScript detectadas

- Los `Packed*Array` guardados en un `Dictionary` se copian al leerlos:
  después de `append`, vuelve a asignarlos al diccionario.
- No nombres métodos `_set` o `_get`: son virtuales de `Object`.
- No uses `seed` ni `scale` como nombres de variables o parámetros: ocultan
  una función global o una propiedad de `Control`.
- Dos `RefCounted` que se referencian mutuamente no se liberan nunca (fuga
  al salir): evita ciclos (p. ej. un observador no guarda a quien observa).
- `signal` es palabra reservada: no la uses como nombre de variable.
- Un `Packed*Array` pasado a una función se modifica en una copia: para
  tablas que se actualizan desde otras funciones usa `Array`.
- La inferencia `:=` falla con valores `Variant` (p. ej. propiedades de un
  `Node` sin tipo): declara el tipo explícitamente.
- El renderizador es GL Compatibility: no hay MSAA 2D.
