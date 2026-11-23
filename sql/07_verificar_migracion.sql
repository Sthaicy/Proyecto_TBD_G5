SET SERVEROUTPUT ON
SET LINESIZE 240
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
DECLARE n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM version_esquema WHERE version_num=1;
  IF n<>1 THEN RAISE_APPLICATION_ERROR(-20191,'Falta el registro de migracion 001.'); END IF;
  SELECT COUNT(*) INTO n FROM user_objects WHERE status='INVALID';
  IF n<>0 THEN RAISE_APPLICATION_ERROR(-20192,'Hay objetos invalidos. Revisar USER_ERRORS.'); END IF;
  SELECT COUNT(*) INTO n FROM user_constraints WHERE status<>'ENABLED' OR validated<>'VALIDATED';
  IF n<>0 THEN RAISE_APPLICATION_ERROR(-20193,'Hay restricciones deshabilitadas o sin validar.'); END IF;
  DBMS_OUTPUT.PUT_LINE('CORRECTO: migracion registrada, objetos validos y restricciones validadas.');
END;
/
SELECT * FROM version_esquema ORDER BY version_num;
SELECT COUNT(*) AS total_tablas FROM user_tables;
SELECT COUNT(*) AS transacciones FROM transaccion;
SELECT COUNT(*) AS detalles FROM detalle_transaccion;
SELECT COUNT(*) AS alertas FROM alerta;
SELECT estado_despacho,COUNT(*) AS cantidad FROM transaccion GROUP BY estado_despacho;
SELECT origen_capacidad,COUNT(*) AS cantidad FROM carga_vehicular GROUP BY origen_capacidad;
SELECT tipo_evento,COUNT(*) AS cantidad FROM historial_alerta GROUP BY tipo_evento;
SELECT id_transaccion,estado,estado_despacho FROM transaccion WHERE estado_despacho='POR_CONFIRMAR';
SELECT * FROM v_balance_tanque ORDER BY id_tanque;
SELECT * FROM v_conciliacion_tanque ORDER BY id_tanque;
