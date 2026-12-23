-- PENDIENTE: ejecutar cuando Unified Auditing este habilitado.
-- Ejecutar como SYSDBA o con el rol de consulta de auditoria autorizado.
-- No selecciona SQL_TEXT ni SQL_BINDS para evitar exponer valores sensibles.
SET PAGESIZE 100
SET LINESIZE 240
SET VERIFY OFF
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ACCEPT dias NUMBER DEFAULT 30 PROMPT 'Consultar ultimos dias (1-365): '

BEGIN
  IF &dias < 1 OR &dias > 365 THEN
    RAISE_APPLICATION_ERROR(-20978, 'El numero de dias debe estar entre 1 y 365.');
  END IF;
END;
/

SELECT event_timestamp AS cuando,
       dbusername AS quien,
       userhost AS origen,
       action_name AS accion,
       object_schema AS esquema_objeto,
       object_name AS objeto,
       CASE WHEN return_code = 0 THEN 'EXITO'
            ELSE 'FALLO' END AS resultado,
       return_code AS codigo_oracle,
       unified_audit_policies AS politica
FROM unified_audit_trail
WHERE event_timestamp >= SYSTIMESTAMP - NUMTODSINTERVAL(&dias, 'DAY')
ORDER BY event_timestamp DESC
FETCH FIRST 500 ROWS ONLY;

UNDEFINE dias
