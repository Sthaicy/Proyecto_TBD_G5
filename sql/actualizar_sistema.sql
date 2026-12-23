-- Actualizacion integrada sobre FUEL_APP existente. No borra datos ni cuentas.
-- Detener los backends y crear un respaldo antes de instalar.
-- El seguimiento (08) recalcula la severidad de las alertas calculadas existentes.
SET ECHO OFF
SET DEFINE OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20860,'Usar FUEL_APP en FREEPDB1.');
 END IF;
END;
/
@@08_seguimiento_alertas.sql
@@02_logica_negocio.sql
@@06_registro_accesos.sql
@@07_idempotencia_ventas.sql
@@actualizar_infraestructura.sql
@@20_unificar_signo_conciliacion.sql
COMMIT;
PROMPT Actualizacion integrada terminada. Se conservaron datos y cuentas.
