#!/usr/bin/env bash
set -euo pipefail

backend=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
frontend=${1:-"$backend/../finzen-frontend"}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/finzen-proof-XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT

python3 - "$frontend" "$scratch/finzen-frontend" <<'PY'
from pathlib import Path
import shutil
import sys

source, target = map(Path, sys.argv[1:])
shutil.copytree(source, target, ignore=shutil.ignore_patterns(
    ".git", "node_modules", "dist", ".env*", "test-results", "playwright-report"))
page = target / "src/app/main.tsx"
text = page.read_text()
expected = "setStatus('API conectada a PostgreSQL.')"
if text.count(expected) != 1:
    raise SystemExit("Actualiza la mutación de prueba: cambió el estado visible de la aplicación.")
page.write_text(text.replace(expected, "setStatus('Fallo controlado del harness.')"))
PY

if "$backend/scripts/verify.sh" --smoke "$scratch/finzen-frontend" > "$scratch/negative.log" 2>&1; then
  cat "$scratch/negative.log" >&2
  printf '%s\n' 'La regresión controlada pasó de forma inesperada.' >&2
  exit 1
fi
if ! grep -q 'Fallo controlado del harness' "$scratch/negative.log" || ! grep -q '2 failed' "$scratch/negative.log"; then
  cat "$scratch/negative.log" >&2
  printf '%s\n' 'El fallo debe ser la aserción visual en ambos tamaños.' >&2
  exit 1
fi

project=$(sed -n 's/^Proyecto: //p' "$scratch/negative.log")
[[ $project =~ ^finzen-harness-[0-9a-f]{24}$ ]]
filter="label=com.docker.compose.project=$project"
containers=$(docker ps -aq --filter "$filter")
networks=$(docker network ls -q --filter "$filter")
volumes=$(docker volume ls -q --filter "$filter")
images=$(docker image ls --format '{{.Repository}}' --filter "reference=$project-*")
if [[ -n $containers$networks$volumes$images ]]; then
  printf 'La ejecución fallida dejó recursos de %s.\n' "$project" >&2
  exit 1
fi
evidence=$(sed -n 's/^Harness falló para .*\. Evidencia: //p' "$scratch/negative.log")
if [[ ! -d $evidence/test-results ]] || ! find "$evidence/test-results" -name trace.zip | grep -q .; then
  printf '%s\n' 'Falta la traza de navegador para diagnosticar la regresión.' >&2
  exit 1
fi
printf 'Evidencia del fallo: %s\n' "$evidence"
printf '%s\n' 'Fallo controlado OK: dos aserciones detectaron la regresión y la ejecución se limpió.'

cp "$frontend/src/app/main.tsx" "$scratch/finzen-frontend/src/app/main.tsx"
"$backend/scripts/verify.sh" --smoke "$scratch/finzen-frontend"
