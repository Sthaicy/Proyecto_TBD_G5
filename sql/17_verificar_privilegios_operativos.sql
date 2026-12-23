-- PENDIENTE: ejecutar como SYSDBA despues de desplegar las politicas.
-- Falla si las cuentas de aplicacion pueden administrar auditoria o son DBA.
-- Las consultas DBA_* son permitidas para SYSDBA; ORA-41900 en ellas debe fallar la prueba.
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n
  FROM (
    SELECT granted_role
    FROM dba_role_privs
    START WITH grantee IN ('FUEL_APP', 'FUEL_WEB', 'PUBLIC')
    CONNECT BY NOCYCLE PRIOR granted_role = grantee
  )
  WHERE granted_role IN ('DBA', 'AUDIT_ADMIN');
  IF n <> 0 THEN
    RAISE_APPLICATION_ERROR(-20974, 'Una cuenta operativa hereda DBA o AUDIT_ADMIN.');
  END IF;

  SELECT COUNT(*) INTO n
  FROM dba_sys_privs
  WHERE privilege IN ('AUDIT SYSTEM', 'AUDIT ANY')
    AND (
      grantee IN ('FUEL_APP', 'FUEL_WEB', 'PUBLIC')
      OR grantee IN (
        SELECT granted_role
        FROM dba_role_privs
        START WITH grantee IN ('FUEL_APP', 'FUEL_WEB', 'PUBLIC')
        CONNECT BY NOCYCLE PRIOR granted_role = grantee
      )
    );
  IF n <> 0 THEN
    RAISE_APPLICATION_ERROR(-20975, 'Una cuenta operativa hereda privilegios de auditoria.');
  END IF;
  DBMS_OUTPUT.PUT_LINE('OK: FUEL_APP y FUEL_WEB no heredan DBA, AUDIT_ADMIN ni AUDIT SYSTEM/ANY.');
END;
/
