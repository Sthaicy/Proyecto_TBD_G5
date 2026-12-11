-- Solo sobre datos operativos vacios, conservando las cuatro cuentas. No repetible sobre una carga existente.
SET TIMING ON
SET SERVEROUTPUT ON
SET DEFINE OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET TIME_ZONE='-04:00';
@@00_catalogos.sql
@@01_estaciones.sql
@@02_titulares_vehiculos.sql
@@03_historial.sql
@@04_operacion_actual.sql
@@05_estadisticas.sql
@/workspace/sql/05_verificar_sistema.sql
PROMPT Carga definitiva finalizada. Las contrasenas de las cuatro cuentas no cambiaron.
