#!/usr/bin/env bash
set -euo pipefail
# Retira solamente las rutas sustituidas; no toca bases, credenciales ni respaldos.
tbd_raiz="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tbd_retirados=(
 sql/02_datos_ficticios.sql sql/03_consultas_prueba.sql
 sql/04_pruebas_integridad.sql sql/05_pruebas_modelo.sql sql/06_usuario_web.sql
 sql/07_estado_usuario_web.sql sql/08_administracion_web.sql sql/09_operador_despacho.sql
 sql/10_cupo_subvencionado.sql sql/11_motor_alertas.sql
 Datos_Oficiales/06_estaciones_referencia.sql Datos_Oficiales/06_estaciones_sinteticas.sql
 Datos_Oficiales/07_usuarios_sinteticos.sql Datos_Oficiales/09_carga_integral.sql
 Datos_Oficiales/11_usuarios_sinteticos.sql Datos_Oficiales/12_vehiculos_sinteticos.sql
 Datos_Oficiales/12_demo_motor_alertas.sql Datos_Oficiales/13_historial_aleatorio_2026.sql
)
for tbd_ruta in "${tbd_retirados[@]}"; do
 if [[ -f "$tbd_raiz/$tbd_ruta" ]]; then
  rm -- "$tbd_raiz/$tbd_ruta"
  printf 'Retirado: %s\n' "$tbd_ruta"
 fi
done
printf 'Archivos obsoletos retirados. No se modificaron datos de Oracle.\n'
