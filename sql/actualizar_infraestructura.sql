-- Aplicar sobre la base existente como FUEL_APP, sin reemplazar los datos.
SET DEFINE OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
@@06_indicadores_estaciones.sql
@@03_permisos_web.sql
@@07_verificar_infraestructura.sql
PROMPT Actualizacion de infraestructura e indicadores terminada, sin borrar datos.
