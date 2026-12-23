-- PENDIENTE: ejecutar cuando Oracle este disponible.
-- Solo lectura. Ejecutar como SYSDBA en el PDB que contiene FUEL_APP.
SET SERVEROUTPUT ON
SET PAGESIZE 100
SET LINESIZE 240

PROMPT Version de Oracle
SELECT version FROM v$instance;

PROMPT Estado de la opcion Unified Auditing (FALSE puede indicar modo mixto)
SELECT value FROM v$option WHERE parameter = 'Unified Auditing';

DECLARE
  version_major NUMBER;
  TYPE cursor_type IS REF CURSOR;
  c cursor_type;
  linea VARCHAR2(4000);
  filas NUMBER;

  PROCEDURE mostrar(titulo VARCHAR2, consulta VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(titulo);
    OPEN c FOR consulta;
    filas := 0;
    LOOP
      FETCH c INTO linea;
      EXIT WHEN c%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(linea);
      filas := filas + 1;
    END LOOP;
    CLOSE c;
    IF filas = 0 THEN
      DBMS_OUTPUT.PUT_LINE('(sin registros)');
    END IF;
  END;
BEGIN
  SELECT TO_NUMBER(REGEXP_SUBSTR(version, '^[0-9]+'))
  INTO version_major
  FROM v$instance;

  IF version_major >= 12 THEN
    mostrar('Politicas Unified existentes',
      'SELECT policy_name||'' | ''||audit_option||'' | ''||' ||
      'NVL(object_schema,''-'')||''.''||NVL(object_name,''-'') ' ||
      'FROM audit_unified_policies ORDER BY policy_name,audit_option');
    mostrar('Politicas Unified habilitadas',
      'SELECT policy_name||'' | ''||enabled_option||'' | ''||entity_name||' ||
      ''' | success=''||success||'' | failure=''||failure ' ||
      'FROM audit_unified_enabled_policies ORDER BY policy_name,entity_name');
    mostrar('Eventos Unified recientes: hora | cuenta | accion | objeto | codigo',
      'SELECT * FROM (SELECT TO_CHAR(event_timestamp,''YYYY-MM-DD HH24:MI:SS TZH:TZM'')||' ||
      ''' | ''||NVL(dbusername,''-'')||'' | ''||action_name||'' | ''||' ||
      'NVL(object_schema,''-'')||''.''||NVL(object_name,''-'')||'' | ''||return_code ' ||
      'FROM unified_audit_trail WHERE event_timestamp>=SYSTIMESTAMP-INTERVAL ''30'' DAY ' ||
      'ORDER BY event_timestamp DESC) WHERE ROWNUM<=20');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unified Auditing no esta disponible antes de Oracle 12c.');
  END IF;
END;
/

PROMPT Opciones tradicionales de auditoria por sentencia y privilegio
SELECT user_name, audit_option, success, failure
FROM dba_stmt_audit_opts
ORDER BY user_name, audit_option;
SELECT user_name, privilege, success, failure
FROM dba_priv_audit_opts
ORDER BY user_name, privilege;

PROMPT Opciones tradicionales en objetos FUEL_APP
SELECT owner, object_name, object_type, alt, aud, com, del, gra, ins, sel, upd, exe
FROM dba_obj_audit_opts
WHERE owner = 'FUEL_APP'
ORDER BY object_name;

PROMPT Roles directos y privilegios de sistema de las cuentas operativas
SELECT grantee, granted_role, admin_option, default_role
FROM dba_role_privs
WHERE grantee IN ('FUEL_APP', 'FUEL_WEB')
ORDER BY grantee, granted_role;
SELECT grantee, privilege, admin_option
FROM dba_sys_privs
WHERE grantee IN ('FUEL_APP', 'FUEL_WEB')
ORDER BY grantee, privilege;

