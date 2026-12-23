-- Actualización de la entrega; conserva cuentas, contraseñas e historial.
-- Ejecutar como FUEL_APP en FREEPDB1, con clientes detenidos y respaldo previo.
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
@@actualizar_sistema.sql
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_objects WHERE status='VALID' AND object_name IN
 ('EVALUAR_ALERTAS_VENTA','VALIDAR_PARAMETROS_ALERTA','FN_VOLUMEN_VEHICULO',
  'BLOQUEAR_STOCK_SURTIDOR','TRG_ALERTA_HISTORIAL','V_CONCILIACION_TANQUE');
 IF n<>6 THEN RAISE_APPLICATION_ERROR(-20870,'Falta un objeto válido del flujo. Revisar USER_ERRORS.'); END IF;
 DBMS_OUTPUT.PUT_LINE('Flujo de alertas actualizado. No se reemplazaron datos ni cuentas.');
END;
/
