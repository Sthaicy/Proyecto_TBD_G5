#!/usr/bin/env bash
set -euo pipefail
# Respaldo frio del volumen completo. No elimina ni restaura datos.
tbd_repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tbd_contenedor="${1:-fuel-oracle-oficial}"
tbd_estado="$(docker container inspect --format '{{.State.Status}}' "$tbd_contenedor")"
if [[ "$tbd_estado" != "exited" ]]; then
  echo 'Primero detiene Oracle de forma limpia: docker compose stop oracle' >&2
  exit 1
fi
tbd_volumen="$(docker container inspect --format '{{range .Mounts}}{{if and (eq .Destination "/opt/oracle/oradata") (eq .Type "volume")}}{{.Name}}{{end}}{{end}}' "$tbd_contenedor")"
if [[ -z "$tbd_volumen" ]]; then
  echo 'No se identifico un volumen Docker en /opt/oracle/oradata. No se realizo respaldo.' >&2
  exit 1
fi
tbd_imagen="$(docker container inspect --format '{{.Image}}' "$tbd_contenedor")"
tbd_salida="$tbd_repo/backups"
mkdir -p -- "$tbd_salida"
tbd_archivo="oracle_pre_reemplazo_$(date -u +%Y%m%dT%H%M%SZ).tar.gz"
if [[ -e "$tbd_salida/$tbd_archivo" ]]; then
  echo 'El archivo de destino ya existe. No se sobrescribio.' >&2
  exit 1
fi
docker run --rm --pull never --network none --user 0 --entrypoint /bin/bash \
  --mount "type=volume,source=$tbd_volumen,target=/opt/oracle/oradata,readonly" \
  --mount "type=bind,source=$tbd_salida,target=/backup" \
  --env "TBD_BACKUP_FILE=$tbd_archivo" \
  "$tbd_imagen" -c 'set -eu; tar -czf "/backup/$TBD_BACKUP_FILE.partial" -C /opt/oracle/oradata .; tar -tzf "/backup/$TBD_BACKUP_FILE.partial" >/dev/null; mv "/backup/$TBD_BACKUP_FILE.partial" "/backup/$TBD_BACKUP_FILE"'
sha256sum "$tbd_salida/$tbd_archivo" > "$tbd_salida/$tbd_archivo.sha256"
printf 'Respaldo creado y archivo comprobado: %s\n' "$tbd_salida/$tbd_archivo"
printf 'Conserva tambien la imagen exacta para restaurar: %s\n' "$tbd_imagen"
echo 'La comprobacion del archivo no sustituye una prueba de restauracion en un volumen separado.'
