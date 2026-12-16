#!/usr/bin/env bash
set -euo pipefail

EXPECTED="$1"
ENV_NAME="${2:-production}"

PI_HOST="${DEPLOY_SSH_HOST:-ryoshufan.freeboxos.fr}"
PI_PORT="${DEPLOY_SSH_PORT:-31111}"
PI_USER="${DEPLOY_SSH_USER:-pi}"

# Port hôte par environnement : production=8000, recette=8001
case "${ENV_NAME}" in
  production) APP_PORT=8000 ;;
  recette)    APP_PORT=8001 ;;
  *)          APP_PORT=8000 ;;
esac

echo "Smoke test : version attendue = ${EXPECTED} sur ${PI_HOST} port ${APP_PORT}"

for i in $(seq 1 20); do
  BODY=$(ssh -p "${PI_PORT}" -o StrictHostKeyChecking=no "${PI_USER}@${PI_HOST}" \
    "curl -fsS http://localhost:${APP_PORT}/health" 2>/dev/null) && true

  if [ -n "${BODY}" ]; then
    echo "Réponse : ${BODY}"
    if echo "${BODY}" | grep -q "\"version\":\"${EXPECTED}\""; then
      echo "✓ Smoke test réussi (tentative ${i})"
      exit 0
    fi
    echo "Version inattendue : ${BODY}"
    exit 1
  fi

  echo "Tentative ${i}/20 — pas de réponse, nouvelle tentative dans 2 s..."
  sleep 2
done

echo "L'application ne répond pas après 20 tentatives"
exit 1
