#!/usr/bin/env bash
set -euo pipefail
# Compatible con el comando anterior; Oracle debe estar detenido.
tbd_repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
exec python3 "$tbd_repo/scripts/operacion_oracle.py" respaldo --contenedor "${1:-fuel-oracle-oficial}"
