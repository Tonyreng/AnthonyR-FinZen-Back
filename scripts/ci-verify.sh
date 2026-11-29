#!/usr/bin/env bash
set -euo pipefail

backend=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
component=$1
args=(--component "$component")
if [[ ${FINZEN_BASE_SHA:-} =~ ^[0-9a-f]{40}$ && $FINZEN_BASE_SHA != 0000000000000000000000000000000000000000 ]]; then
  args+=(--base "$FINZEN_BASE_SHA")
fi
if [[ ${GITHUB_EVENT_NAME:-} == pull_request ]]; then
  if [[ ${#args[@]} -ne 4 ]]; then
    printf '%s\n' 'CI pendiente: no se conoce la revisión base del PR.' >&2
    exit 1
  fi
  args+=(--pr)
  spec=$(printf '%s\n' "${FINZEN_PR_BODY:-}" | tr -d '\r' | sed -nE 's/^Spec: ([A-Z][A-Z0-9]*-[0-9]{3,})[[:space:]]*$/\1/p')
  if [[ -n $spec && ! $spec =~ ^[A-Z][A-Z0-9]*-[0-9]{3,}$ ]]; then
    printf '%s\n' 'Indica una sola línea Spec: ID en el PR.' >&2
    exit 1
  fi
  if [[ -n $spec ]]; then args+=(--spec "$spec"); fi
fi
python3 "$backend/scripts/check-specs.py" "${args[@]}"
python3 "$backend/scripts/test-check-specs.py"
"$backend/scripts/verify.sh" --smoke
