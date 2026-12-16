#!/usr/bin/env bash
set -euo pipefail

ENV_NAME="$1"; IMAGE="$2"

echo "Déploiement de ${IMAGE} sur ${ENV_NAME}"

# Déploiement sur le Raspberry Pi 5 via SSH
# Les credentials SSH sont fournis via les secrets GitHub Actions :
#   DEPLOY_SSH_KEY  : clé privée Ed25519
#   DEPLOY_SSH_HOST : ryoshufan.freeboxos.fr
#   DEPLOY_SSH_PORT : 31111
#   DEPLOY_SSH_USER : pi

PI_HOST="${DEPLOY_SSH_HOST:-ryoshufan.freeboxos.fr}"
PI_PORT="${DEPLOY_SSH_PORT:-31111}"
PI_USER="${DEPLOY_SSH_USER:-pi}"

ssh -p "${PI_PORT}" -o StrictHostKeyChecking=no "${PI_USER}@${PI_HOST}" bash <<EOF
set -euo pipefail
echo "==> Connexion à GHCR"
echo "\${GHCR_TOKEN}" | docker login ghcr.io -u "\${GHCR_USER}" --password-stdin

echo "==> Pull de l'image ${IMAGE}"
docker pull "${IMAGE}"

echo "==> Arrêt de l'ancien conteneur vincitasks-${ENV_NAME}"
docker rm -f "vincitasks-${ENV_NAME}" >/dev/null 2>&1 || true

echo "==> Lancement du nouveau conteneur"
docker run -d \
  --name "vincitasks-${ENV_NAME}" \
  --restart unless-stopped \
  -p 8000:8000 \
  "${IMAGE}"

echo "==> Déploiement terminé"
EOF
