#!/usr/bin/env bash
set -euo pipefail
# Ejecutar expresamente en la VM cuando DNS/NSG y la migracion esten listos.
tbd_repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$tbd_repo"
tbd_compose=(docker compose -f docker-compose.yml -f compose.azure.yml)
"${tbd_compose[@]}" config --quiet
if [[ "$(docker inspect --format '{{.State.Health.Status}}' fuel-oracle-oficial)" != healthy ]]; then
  echo 'Oracle debe estar healthy antes de publicar la web.' >&2
  exit 1
fi
"${tbd_compose[@]}" build backend
"${tbd_compose[@]}" up -d --no-deps --wait --wait-timeout 180 backend
"${tbd_compose[@]}" up -d --no-deps --wait --wait-timeout 60 proxy
tbd_dominio="$("${tbd_compose[@]}" exec -T proxy printenv WEB_DOMAIN)"
if [[ ! "$tbd_dominio" =~ ^[A-Za-z0-9][A-Za-z0-9.-]+$ ]]; then
  echo 'El dominio configurado no es valido.' >&2
  exit 1
fi
curl --fail --silent --show-error --retry 5 --retry-delay 5 --max-time 20 "https://$tbd_dominio/api/health"
echo "Web publicada y HTTPS comprobado en https://$tbd_dominio"
echo 'Falta comprobar acceso desde una red externa.'
