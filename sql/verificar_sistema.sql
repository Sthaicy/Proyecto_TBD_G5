-- Verificacion de estructura; sirve tanto con tablas vacias como con datos de Azure.
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE n NUMBER;
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20870,'Usar FUEL_APP en FREEPDB1.'); END IF;
 SELECT COUNT(*) INTO n FROM user_tables;
 IF n<>43 THEN RAISE_APPLICATION_ERROR(-20870,'Se requieren 43 tablas.'); END IF;
 SELECT COUNT(*) INTO n FROM user_objects WHERE status='INVALID';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20870,'Hay objetos invalidos; consultar USER_ERRORS.'); END IF;
 SELECT COUNT(*) INTO n FROM user_constraints WHERE status<>'ENABLED' OR validated<>'VALIDATED';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20870,'Hay restricciones deshabilitadas o sin validar.'); END IF;
 SELECT COUNT(*) INTO n FROM user_triggers WHERE status<>'ENABLED';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20870,'Hay triggers deshabilitados.'); END IF;
 SELECT COUNT(*) INTO n FROM user_objects WHERE status='VALID' AND object_name IN
  ('EVALUAR_ALERTAS_VENTA','VALIDAR_PARAMETROS_ALERTA','FN_VOLUMEN_VEHICULO',
   'FN_CUPO_SEMANAL','BLOQUEAR_STOCK_SURTIDOR','CAMBIAR_ESTADO_USUARIO_WEB','TRG_ALERTA_HISTORIAL',
   'V_BALANCE_TANQUE','V_CONCILIACION_TANQUE','V_DESPACHO_ESTACION','V_MOVIMIENTO_TANQUE');
 IF n<>11 THEN RAISE_APPLICATION_ERROR(-20870,'Falta un objeto funcional del sistema.'); END IF;
 DBMS_OUTPUT.PUT_LINE('Modelo final: 43 tablas, objetos validos y restricciones habilitadas.');
END;
/
@@diagnostico/indicadores.sql
SELECT username,estado FROM usuario_sistema ORDER BY username;
SELECT COUNT(*) operaciones,MIN(fecha_hora) primera,MAX(fecha_hora) ultima FROM transaccion;
SELECT COUNT(*) alertas FROM alerta;
PROMPT Revisar cuentas y datos mostrados. La estructura valida no sustituye la prueba del flujo web.
