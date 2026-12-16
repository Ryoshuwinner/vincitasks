#!/usr/bin/env bash
set -euo pipefail

ENV_NAME="$1"; IMAGE="$2"

PI_HOST="${DEPLOY_SSH_HOST:-ryoshufan.freeboxos.fr}"
PI_PORT="${DEPLOY_SSH_PORT:-31111}"
PI_USER="${DEPLOY_SSH_USER:-pi}"

# Port hôte par environnement : production=8000, recette=8001
case "${ENV_NAME}" in
  production) HOST_PORT=8000 ;;
  recette)    HOST_PORT=8001 ;;
  *)          HOST_PORT=8000 ;;
esac

echo "Déploiement de ${IMAGE} sur ${ENV_NAME} (${PI_USER}@${PI_HOST}:${PI_PORT} → port ${HOST_PORT})"

ssh -p "${PI_PORT}" -o StrictHostKeyChecking=no "${PI_USER}@${PI_HOST}" \
  IMAGE="${IMAGE}" ENV_NAME="${ENV_NAME}" HOST_PORT="${HOST_PORT}" bash <<'REMOTE'
set -euo pipefail

echo "==> Pull de l'image ${IMAGE}"
docker pull "${IMAGE}"

echo "==> Arrêt de l'ancien conteneur vincitasks-${ENV_NAME}"
docker rm -f "vincitasks-${ENV_NAME}" >/dev/null 2>&1 || true

echo "==> Lancement du nouveau conteneur sur le port ${HOST_PORT}"
docker run -d \
  --name "vincitasks-${ENV_NAME}" \
  --restart unless-stopped \
  -p "${HOST_PORT}:8000" \
  "${IMAGE}"

echo "==> Déploiement terminé"
REMOTE
