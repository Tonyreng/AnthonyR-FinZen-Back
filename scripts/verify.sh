#!/usr/bin/env bash
set -euo pipefail

backend=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
mode=backend
suite=(./mvnw --batch-mode --no-transfer-progress -Pharness verify)
frontend="$backend/../finzen-frontend"

case "${1:-}" in
  '') [[ $# -eq 0 ]] ;;
  --test)
    if [[ $# -ne 2 || ! $2 =~ ^[[:alpha:]_][[:alnum:]_]*IT$ ]]; then
      printf '%s\n' 'Indica una clase de integración, por ejemplo IsolatedDatabaseIT.' >&2
      exit 2
    fi
    suite+=("-Dit.test=$2")
    ;;
  --smoke)
    if [[ $# -gt 2 ]]; then exit 2; fi
    mode=smoke
    frontend=${2:-$frontend}
    if [[ ! -f $frontend/Dockerfile || ! -f $frontend/pnpm-lock.yaml ]]; then
      printf '%s\n' 'El smoke requiere un checkout del frontend con su harness.' >&2
      exit 2
    fi
    frontend=$(cd -- "$frontend" && pwd -P)
    ;;
  *) printf '%s\n' 'Uso: verify.sh [--test ClaseIT | --smoke [ruta-frontend]]' >&2; exit 2 ;;
esac

unset COMPOSE_PROFILES COMPOSE_COMPATIBILITY
FINZEN_HARNESS_ID=$(openssl rand -hex 12)
[[ $FINZEN_HARNESS_ID =~ ^[0-9a-f]{24}$ ]]
FINZEN_HARNESS_PROJECT="finzen-harness-$FINZEN_HARNESS_ID"
FINZEN_TEMPLATE_FINGERPRINT=$(python3 "$backend/scripts/template-fingerprint.py")
FINZEN_FRONTEND_DIR=$frontend
export FINZEN_HARNESS_ID FINZEN_HARNESS_PROJECT FINZEN_TEMPLATE_FINGERPRINT FINZEN_FRONTEND_DIR
project=$FINZEN_HARNESS_PROJECT
compose=(docker compose --env-file /dev/null -p "$project" -f "$backend/deploy/harness/compose.yaml")
if [[ $mode == smoke ]]; then compose+=(--profile smoke); fi

report=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/finzen-evidence-XXXXXXXX")
test_log="$report/runner.log"
browser="$project-browser-run"
filter="label=com.docker.compose.project=$project"

remaining_resources() {
  docker ps -aq --filter "$filter" || return
  docker network ls -q --filter "$filter" || return
  docker volume ls -q --filter "$filter"
}

existing=$(remaining_resources)
if [[ -n $existing ]]; then
  printf 'El proyecto %s ya existe. Se cancela antes de modificar recursos.\n' "$project" >&2
  exit 1
fi
for image in api suite web browser; do
  if docker image inspect "$project-$image" >/dev/null 2>&1; then
    printf 'La imagen %s-%s ya existe. Se cancela la ejecución.\n' "$project" "$image" >&2
    exit 1
  fi
done

cleanup() {
  local status=$? cleanup_failed=0 image resources
  trap - EXIT
  set +e
  if (( status != 0 )); then
    "${compose[@]}" logs --no-color > "$report/compose.log" 2>&1
    if docker container inspect "$browser" >/dev/null 2>&1; then
      docker cp "$browser:/app/test-results" "$report/" 2>/dev/null
    fi
  fi

  "${compose[@]}" down --volumes --remove-orphans > "$report/cleanup.log" 2>&1 || cleanup_failed=1
  for image in api suite web browser; do
    if docker image inspect "$project-$image" >/dev/null 2>&1; then
      docker image rm "$project-$image" >> "$report/cleanup.log" 2>&1 || cleanup_failed=1
    fi
  done
  resources=$(remaining_resources) || cleanup_failed=1
  if [[ -n $resources ]]; then
    printf 'Quedaron recursos de %s: %s\n' "$project" "$resources" >&2
    cleanup_failed=1
  fi

  if (( cleanup_failed == 0 )); then
    printf 'Limpieza OK: %s sin contenedores, red, volumen ni imágenes de ejecución.\n' "$project"
  elif (( status == 0 )); then
    status=1
  fi

  if (( status == 0 )); then
    rm -rf -- "$report"
  else
    printf 'Harness falló para %s. Evidencia: %s\n' "$project" "$report" >&2
    cat "$report/cleanup.log" >&2
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

run() {
  "$@" 2>&1 | tee -a "$test_log"
}

printf 'Proyecto: %s\nPlantilla SHA-256: %s\n' "$project" "$FINZEN_TEMPLATE_FINGERPRINT" | tee "$test_log"
services=(api suite)
if [[ $mode == smoke ]]; then services+=(web browser); fi
run "${compose[@]}" build "${services[@]}"
run "${compose[@]}" up -d --wait --wait-timeout 120 db template-api
run "${compose[@]}" stop template-api
"${compose[@]}" exec -T db sh -ec \
  'PGPASSWORD="$SPRING_FLYWAY_PASSWORD" exec psql -X -h 127.0.0.1 -U finzen_migrator -d finzen_template -v ON_ERROR_STOP=1 -v fingerprint="$1" --single-transaction' \
  _ "$FINZEN_TEMPLATE_FINGERPRINT" < "$backend/deploy/harness/fixtures.sql" 2>&1 | tee -a "$test_log"

"${compose[@]}" exec -T db psql -X -U finzen_admin -d postgres -v ON_ERROR_STOP=1 \
  -v clone="finzen_test_$FINZEN_HARNESS_ID" 2>&1 <<'SQL' | tee -a "$test_log"
CREATE DATABASE :"clone" TEMPLATE finzen_template;
SQL
"${compose[@]}" exec -T db psql -X -U finzen_admin -d "finzen_test_$FINZEN_HARNESS_ID" \
  -v ON_ERROR_STOP=1 2>&1 <<'SQL' | tee -a "$test_log"
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM flyway_history.flyway_schema_history WHERE version IS NOT NULL AND success)
        OR EXISTS (SELECT 1 FROM flyway_history.flyway_schema_history WHERE NOT success) THEN
        RAISE EXCEPTION 'Historial Flyway inválido';
    END IF;
END $$;
SQL

run "${compose[@]}" run --rm -T suite "${suite[@]}"
printf '%s\n' 'Backend OK: suite ejecutada sobre el clon con el rol de aplicación.' | tee -a "$test_log"

if [[ $mode == smoke ]]; then
  run "${compose[@]}" up -d --wait --wait-timeout 120 api web
  run "${compose[@]}" run -T --name "$browser" browser
  printf '%s\n' 'Smoke OK: disponibilidad y resultado visible en Chromium de escritorio y móvil.' | tee -a "$test_log"
fi
