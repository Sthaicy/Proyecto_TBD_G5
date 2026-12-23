-- PENDIENTE: Oracle esta apagado; no se han ejecutado estas pruebas.
-- Ejecutar conectado como FUEL_WEB despues de los scripts 10 y 11.
-- Las sentencias de escritura afectan cero filas y no simulan datos.
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

PROMPT Prueba permitida: lectura de transaccion
SELECT 1 FROM FUEL_APP.transaccion WHERE 1 = 0;
PROMPT OK - SELECT permitido
PROMPT Prueba permitida: lectura de auth_access_log, cero filas
SELECT 1 FROM FUEL_APP.auth_access_log WHERE 1 = 0;
PROMPT OK - SELECT de auth_access_log permitido
PROMPT Prueba permitida: INSERT autorizado, cero filas
INSERT INTO FUEL_APP.auth_access_log (event_type, event_at)
SELECT 'LOGIN_FAILURE', SYSTIMESTAMP FROM dual WHERE 1 = 0;
PROMPT OK - INSERT permitido sin insertar filas
PROMPT Prueba permitida: UPDATE autorizado, cero filas
UPDATE FUEL_APP.alerta SET estado = estado WHERE 1 = 0;
PROMPT OK - UPDATE permitido sin modificar filas

PROMPT Prueba rechazada: DELETE no concedido en transaccion
DECLARE
BEGIN
  EXECUTE IMMEDIATE 'DELETE FROM FUEL_APP.transaccion WHERE 1 = 0';
  RAISE_APPLICATION_ERROR(-20991, 'FALLO: DELETE fue permitido');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE IN (-1031, -41900) THEN
      DBMS_OUTPUT.PUT_LINE('OK: DELETE rechazado por falta de privilegio');
    ELSE
      RAISE;
    END IF;
END;
/
ROLLBACK;
PROMPT Pruebas finalizadas; revise las sentencias permitidas y rechazadas.
