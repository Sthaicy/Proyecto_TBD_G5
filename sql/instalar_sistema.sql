-- INSTALACION NUEVA: FUEL_APP en FREEPDB1, esquema vacio y FUEL_WEB ya creado.
-- No ejecutar sobre Azure existente. No elimina tablas, cuentas ni volumenes.
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
@@01_schema.sql
@@reinstalar_logica.sql
PROMPT Estructura y funcionalidad instaladas. Crear cuentas web con python -m web.run init-accounts.
PROMPT Luego cargar el historial con /workspace/Datos_Oficiales/cargar_todo.sql.
