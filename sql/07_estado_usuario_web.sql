-- Ejecutar en una sesion nueva de SQLcl o SQL*Plus como FUEL_APP en FREEPDB1.
-- Requiere el esquema instalado y la cuenta tecnica FUEL_WEB creada.
-- La aplicacion obtiene p_actor_id de la sesion web autenticada.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK

DECLARE
  v_existe NUMBER;
BEGIN
  IF SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'FUEL_APP'
     OR SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA') <> 'FUEL_APP'
     OR SYS_CONTEXT('USERENV', 'CON_NAME') <> 'FREEPDB1' THEN
    RAISE_APPLICATION_ERROR(-20210, 'Ejecuta el script como FUEL_APP en FREEPDB1.');
  END IF;

  SELECT COUNT(*) INTO v_existe
  FROM all_users
  WHERE username = 'FUEL_WEB';

  IF v_existe = 0 THEN
    RAISE_APPLICATION_ERROR(-20210, 'Se requiere la cuenta tecnica FUEL_WEB.');
  END IF;
END;
/

CREATE OR REPLACE PROCEDURE cambiar_estado_usuario_web (
  p_actor_id IN NUMBER,
  p_usuario_id IN NUMBER,
  p_estado IN VARCHAR2
) AUTHID DEFINER AS
  v_rol_admin rol.id_rol%TYPE;
  v_actor usuario_sistema.id_usuario%TYPE;
  v_estado_anterior usuario_sistema.estado%TYPE;
BEGIN
  IF p_estado IS NULL OR p_estado NOT IN ('ACTIVO', 'INACTIVO') THEN
    RAISE_APPLICATION_ERROR(-20211, 'Estado de cuenta no permitido.');
  END IF;

  BEGIN
    -- Serializa los cambios de estado para validar al administrador tras cada cambio concurrente.
    SELECT id_rol INTO v_rol_admin
    FROM rol
    WHERE nombre = 'ADMINISTRADOR'
    FOR UPDATE;

    SELECT id_usuario INTO v_actor
    FROM usuario_sistema
    WHERE id_usuario = p_actor_id AND id_rol = v_rol_admin AND estado = 'ACTIVO'
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20212, 'Se requiere un administrador activo.');
  END;

  IF v_actor = p_usuario_id THEN
    RAISE_APPLICATION_ERROR(-20213, 'No puedes cambiar el estado de tu propia cuenta.');
  END IF;

  BEGIN
    SELECT estado INTO v_estado_anterior
    FROM usuario_sistema
    WHERE id_usuario = p_usuario_id
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20214, 'La cuenta indicada no existe.');
  END;

  IF v_estado_anterior NOT IN ('ACTIVO', 'INACTIVO') THEN
    RAISE_APPLICATION_ERROR(-20211, 'El estado actual de la cuenta requiere otro procedimiento.');
  END IF;

  IF v_estado_anterior = p_estado THEN
    RETURN;
  END IF;

  SAVEPOINT estado_usuario_web_cambio;
  BEGIN
    UPDATE usuario_sistema
    SET estado = p_estado
    WHERE id_usuario = p_usuario_id;

    INSERT INTO auditoria (
      id_usuario, tabla, operacion, id_registro, valor_anterior, valor_nuevo, fecha_hora
    ) VALUES (
      v_actor, 'USUARIO_SISTEMA', 'UPDATE', TO_CHAR(p_usuario_id),
      v_estado_anterior, p_estado, LOCALTIMESTAMP
    );
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO estado_usuario_web_cambio;
      RAISE;
  END;
END cambiar_estado_usuario_web;
/

SHOW ERRORS PROCEDURE cambiar_estado_usuario_web

DECLARE
  v_valido NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_valido
  FROM user_objects
  WHERE object_name = 'CAMBIAR_ESTADO_USUARIO_WEB'
    AND object_type = 'PROCEDURE'
    AND status = 'VALID';

  IF v_valido <> 1 THEN
    RAISE_APPLICATION_ERROR(-20216, 'El procedimiento de estado no compilo correctamente.');
  END IF;
END;
/

GRANT EXECUTE ON cambiar_estado_usuario_web TO FUEL_WEB;
PROMPT Procedimiento de estado instalado. La cuenta web recibe permiso EXECUTE sobre esta operacion.
