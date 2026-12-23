-- PENDIENTE: ejecutar sin privilegios SYSDBA, por separado como FUEL_APP y FUEL_WEB.
-- Las operaciones usan WHERE 1=0: no alteran filas aunque un permiso sea excesivo.
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  PROCEDURE exigir_rechazo(sql_texto VARCHAR2, descripcion VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE sql_texto;
    RAISE_APPLICATION_ERROR(-20976, 'FALLO: se permitio ' || descripcion);
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE IN (-1031, -942, -1732, -41900) THEN
        DBMS_OUTPUT.PUT_LINE('OK: ' || descripcion || ' rechazado');
      ELSE
        RAISE;
      END IF;
  END;
BEGIN
  IF USER NOT IN ('FUEL_APP', 'FUEL_WEB') THEN
    RAISE_APPLICATION_ERROR(-20977, 'Ejecute como FUEL_APP o FUEL_WEB, no como SYSDBA.');
  END IF;

  exigir_rechazo(
    'UPDATE UNIFIED_AUDIT_TRAIL SET ACTION_NAME = ACTION_NAME WHERE 1 = 0',
    'UPDATE de la bitacora Unified');
  exigir_rechazo(
    'DELETE FROM UNIFIED_AUDIT_TRAIL WHERE 1 = 0',
    'DELETE de la bitacora Unified');

  IF USER = 'FUEL_WEB' THEN
    exigir_rechazo(
      'UPDATE FUEL_APP.AUTH_ACCESS_LOG SET EVENT_TYPE = EVENT_TYPE WHERE 1 = 0',
      'UPDATE del registro de accesos web');
    exigir_rechazo(
      'DELETE FROM FUEL_APP.AUTH_ACCESS_LOG WHERE 1 = 0',
      'DELETE del registro de accesos web');
  END IF;
END;
/
ROLLBACK;
