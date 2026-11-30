#!/usr/bin/env bash
# "Este commit ya tiene imagen?" Evita reconstruir lo que ya existe: una imagen por commit.
#
# Uso: image_exists.sh <sha>   -> imprime true|false ojo aqui
#
# Modos (IMAGE_CHECK):
#   runs (por defecto, dummy)  hay un run de gitflow.cicd.yaml con ese head_sha cuyo job "Build + push imagen"
#                              termino en success (cualquier intento). Requiere gh (GH_TOKEN, GITHUB_REPOSITORY).
#   acr  (real)                existe el tag sha-<sha7> en el ACR. Requiere az, ACR_NAME y APP.
# Si la consulta falla, el llamador debe tratarlo como false (ante la duda, se construye).
set -euo pipefail
SHA="${1:?uso: image_exists.sh <sha>}"

if [[ "${IMAGE_CHECK:-runs}" == "acr" ]]; then
  if az acr manifest show -r "${ACR_NAME:?}" -n "${APP:?}:sha-${SHA:0:7}" >/dev/null 2>&1; then echo true; else echo false; fi
  exit 0
fi

REPO="${GITHUB_REPOSITORY:?}"
WF="${WORKFLOW_FILE:-gitflow.cicd.yaml}"
BUILD_JOB="${BUILD_JOB_NAME:-Build + push imagen}"

while read -r run; do
  [[ -n "$run" ]] || continue
  # filter=all incluye los intentos anteriores (un re-run no pierde el build previo)
  if [[ "$(gh api "repos/$REPO/actions/runs/$run/jobs?filter=all&per_page=100" 2>/dev/null \
        | jq -r --arg n "$BUILD_JOB" 'any(.jobs[]; (.name | startswith($n)) and .conclusion == "success")' 2>/dev/null || echo false)" == "true" ]]; then
    echo true; exit 0
  fi
done < <(gh api "repos/$REPO/actions/workflows/$WF/runs?head_sha=$SHA&per_page=50" --jq '.workflow_runs[].id')
echo false
