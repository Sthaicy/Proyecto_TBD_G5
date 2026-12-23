-- PENDIENTE: ejecutar cuando Oracle este disponible.
-- Solo lectura. Ejecutar como SYSDBA antes de aplicar cambios.
SET PAGESIZE 100
SET LINESIZE 220

PROMPT Cuentas y perfiles actuales
SELECT username, account_status, profile
FROM dba_users
WHERE username IN ('FUEL_APP', 'FUEL_WEB')
ORDER BY username;

PROMPT Privilegios de sistema directos
SELECT grantee, privilege, admin_option
FROM dba_sys_privs
WHERE grantee IN ('FUEL_APP', 'FUEL_WEB', 'PUBLIC')
   OR grantee IN (
     SELECT granted_role
     FROM dba_role_privs
     WHERE grantee IN ('FUEL_APP', 'FUEL_WEB')
   )
ORDER BY grantee, privilege;

PROMPT Roles concedidos directamente
SELECT grantee, granted_role, admin_option, default_role
FROM dba_role_privs
WHERE grantee IN ('FUEL_APP', 'FUEL_WEB')
ORDER BY grantee, granted_role;

PROMPT Privilegios de objeto directos y de roles tecnicos
SELECT grantee, grantor, owner, table_name, privilege, grantable
FROM dba_tab_privs
WHERE owner = 'FUEL_APP'
  AND (grantee IN ('FUEL_APP', 'FUEL_WEB', 'PUBLIC')
       OR grantee IN (
         SELECT granted_role
         FROM dba_role_privs
         WHERE grantee IN ('FUEL_APP', 'FUEL_WEB')
       ))
ORDER BY grantee, table_name, privilege;

PROMPT Permisos de auth_access_log para FUEL_WEB y sus roles tecnicos
SELECT grantee, grantor, owner, table_name, privilege, grantable
FROM dba_tab_privs
WHERE owner = 'FUEL_APP'
  AND table_name = 'AUTH_ACCESS_LOG'
  AND grantee IN ('FUEL_WEB', 'FUEL_WEB_READ_R', 'FUEL_WEB_WRITE_R')
ORDER BY grantee, privilege;

PROMPT Parametros de los perfiles asignados actualmente
SELECT p.profile, p.resource_name, p.limit
FROM dba_profiles p
WHERE p.profile IN (
  SELECT u.profile
  FROM dba_users u
  WHERE u.username IN ('FUEL_APP', 'FUEL_WEB')
)
ORDER BY p.profile, p.resource_name;
