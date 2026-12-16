-- REEMPLAZO DE DATOS: preparar respaldo y detener la web primero. Ver documentacion/flujo_alertas.md.
-- Ejecutar como FUEL_APP; FUEL_WEB ya debe existir. No crea otra base ni cambia contrasenas.
SET ECHO OFF
SET DEFINE OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
@@08_seguimiento_alertas.sql
@@02_logica_negocio.sql
@@06_registro_accesos.sql
@@07_idempotencia_ventas.sql
@@03_permisos_web.sql
@@reemplazar_datos.sql
@/workspace/Datos_Oficiales/cargar_todo.sql
