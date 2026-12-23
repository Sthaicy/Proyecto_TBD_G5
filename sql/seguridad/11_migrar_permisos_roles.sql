-- Aplicar como FUEL_APP despues de preparar los roles con 10.
-- Un solo contrato de permisos: ../03_permisos_web.sql. No cambia cuentas ni perfiles.
-- Revisar antes el inventario 09; los privilegios adicionales no cubiertos se conservan.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
-- Estos tres grants establecen el modo roles para el instalador compartido.
GRANT SELECT ON FUEL_APP.rol TO FUEL_WEB_READ_R;
GRANT INSERT ON FUEL_APP.auditoria TO FUEL_WEB_WRITE_R;
GRANT EXECUTE ON FUEL_APP.validar_parametros_alerta TO FUEL_WEB_EXEC_R;
@@../03_permisos_web.sql
DECLARE
BEGIN
 -- Revocar solo un permiso directo que ya tenga cobertura completa en un rol.
 -- Oracle revoca privilegios por objeto; no admite REVOKE UPDATE(columna).
 FOR p IN (
  SELECT DISTINCT d.table_name,d.privilege
  FROM user_tab_privs_made d
  WHERE d.grantee='FUEL_WEB'
    AND EXISTS(SELECT 1 FROM user_tab_privs_made r
      WHERE r.grantee IN ('FUEL_WEB_READ_R','FUEL_WEB_WRITE_R','FUEL_WEB_EXEC_R')
        AND r.table_name=d.table_name AND r.privilege=d.privilege)
 ) LOOP
  EXECUTE IMMEDIATE 'REVOKE '||p.privilege||' ON FUEL_APP.'||p.table_name||' FROM FUEL_WEB';
 END LOOP;
 FOR p IN (
  SELECT DISTINCT d.table_name,d.privilege FROM user_col_privs_made d
  WHERE d.grantee='FUEL_WEB'
    AND NOT EXISTS(SELECT 1 FROM user_tab_privs_made t WHERE t.grantee='FUEL_WEB'
      AND t.table_name=d.table_name AND t.privilege=d.privilege)
    AND NOT EXISTS(
      SELECT 1 FROM user_col_privs_made c WHERE c.grantee='FUEL_WEB'
        AND c.table_name=d.table_name AND c.privilege=d.privilege
        AND NOT EXISTS(SELECT 1 FROM user_col_privs_made r
          WHERE r.grantee IN ('FUEL_WEB_READ_R','FUEL_WEB_WRITE_R','FUEL_WEB_EXEC_R')
            AND r.table_name=c.table_name AND r.privilege=c.privilege AND r.column_name=c.column_name)
        AND NOT EXISTS(SELECT 1 FROM user_tab_privs_made r
          WHERE r.grantee IN ('FUEL_WEB_READ_R','FUEL_WEB_WRITE_R','FUEL_WEB_EXEC_R')
            AND r.table_name=c.table_name AND r.privilege=c.privilege)
    )
 ) LOOP
  EXECUTE IMMEDIATE 'REVOKE '||p.privilege||' ON FUEL_APP.'||p.table_name||' FROM FUEL_WEB';
 END LOOP;
END;
/
PROMPT Contrato final aplicado a roles; directos cubiertos retirados. Revisar con 09 y 13.
