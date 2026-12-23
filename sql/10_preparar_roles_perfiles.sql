-- Ejecutar una vez como SYSDBA, despues de revisar 09_auditar_permisos.sql.
-- FUEL_APP permanece como propietario/despliegue; FUEL_WEB es la cuenta runtime.
-- FUEL_WEB_READ_R se asigna aqui; su SELECT sobre AUTH_ACCESS_LOG esta en 11.
-- Este script no crea cuentas ni cambia contrasenas.
-- Requiere ambas cuentas OPEN; no desbloquea ni reactiva cuentas.
SET ECHO OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

PROMPT Confirme y registre los perfiles anteriores antes de continuar:
SELECT username, profile
FROM dba_users
WHERE username IN ('FUEL_APP', 'FUEL_WEB')
ORDER BY username;

DECLARE
  n NUMBER;
  existing_profiles NUMBER;
  existing_roles NUMBER;
BEGIN
  SELECT COUNT(*) INTO n
  FROM dba_users
  WHERE username IN ('FUEL_APP', 'FUEL_WEB')
    AND account_status = 'OPEN';
  IF n <> 2 THEN
    RAISE_APPLICATION_ERROR(-20980, 'FUEL_APP y FUEL_WEB deben existir y estar OPEN; no se desbloquean cuentas.');
  END IF;

  SELECT COUNT(DISTINCT profile) INTO existing_profiles
  FROM dba_profiles
  WHERE profile IN ('FUEL_APP_OWNER_PROFILE', 'FUEL_WEB_RUNTIME_PROFILE');
  SELECT COUNT(*) INTO existing_roles
  FROM dba_roles
  WHERE role IN ('FUEL_WEB_READ_R', 'FUEL_WEB_WRITE_R', 'FUEL_WEB_EXEC_R');
  IF existing_profiles <> 0 OR existing_roles <> 0 THEN
    RAISE_APPLICATION_ERROR(-20981, 'Un perfil o rol ya existe; revise la auditoria antes de continuar.');
  END IF;
END;
/

CREATE PROFILE FUEL_APP_OWNER_PROFILE LIMIT
  FAILED_LOGIN_ATTEMPTS UNLIMITED
  PASSWORD_LIFE_TIME UNLIMITED
  PASSWORD_GRACE_TIME UNLIMITED
  PASSWORD_REUSE_TIME 365
  PASSWORD_REUSE_MAX 10;

CREATE PROFILE FUEL_WEB_RUNTIME_PROFILE LIMIT
  FAILED_LOGIN_ATTEMPTS UNLIMITED
  PASSWORD_LIFE_TIME UNLIMITED
  PASSWORD_GRACE_TIME UNLIMITED
  PASSWORD_REUSE_TIME 365
  PASSWORD_REUSE_MAX 10;

CREATE ROLE FUEL_WEB_READ_R;
CREATE ROLE FUEL_WEB_WRITE_R;
CREATE ROLE FUEL_WEB_EXEC_R;

GRANT FUEL_WEB_READ_R TO FUEL_WEB;
GRANT FUEL_WEB_WRITE_R TO FUEL_WEB;
GRANT FUEL_WEB_EXEC_R TO FUEL_WEB;
PROMPT FUEL_WEB_READ_R asignado; su SELECT sobre AUTH_ACCESS_LOG se concede en 11.

ALTER USER FUEL_APP PROFILE FUEL_APP_OWNER_PROFILE;
ALTER USER FUEL_WEB PROFILE FUEL_WEB_RUNTIME_PROFILE;

PROMPT Roles y perfiles preparados. La cuenta FUEL_WEB conserva CREATE SESSION.
