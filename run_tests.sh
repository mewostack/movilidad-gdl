#!/usr/bin/env bash
# Ejecuta todas las pruebas automatizadas de Movilidad GDL.
#   GODOT=/ruta/a/godot ./run_tests.sh
# Las pruebas del pipeline Python se ejecutan si pyarrow y shapely están instalados.
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"

echo "> Importando el proyecto (genera la caché de clases)..."
"$GODOT" --headless --import >/dev/null 2>&1 || true

echo "> Pruebas de Godot (datos, lógica, escena)..."
"$GODOT" --headless -s res://tests/run_tests.gd

if python3 -c "import pyarrow, shapely" >/dev/null 2>&1; then
  echo "> Pruebas del pipeline de datos (Python)..."
  python3 -m unittest discover -s tools/data_pipeline -p "test_*.py"
else
  echo "> (omitidas) pruebas del pipeline: instale pyarrow y shapely"
fi
