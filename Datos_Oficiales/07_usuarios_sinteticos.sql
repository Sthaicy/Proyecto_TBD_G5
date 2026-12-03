-- Ejecutar en SQL*Plus, en el esquema de pruebas, despues de 02 y 06.
-- Conserva las dos cuentas base y completa 1000 cuentas de aplicacion.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DECLARE
  v_base NUMBER;
  v_total NUMBER;
  v_operador rol.id_rol%TYPE;
  v_persona persona.id_persona%TYPE;
  v_estacion estacion_servicio.id_estacion%TYPE;
  v_ci persona.ci%TYPE;
  v_username usuario_sistema.username%TYPE;
  v_codigo estacion_servicio.codigo_anh%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_base
  FROM usuario_sistema
  WHERE username IN ('operador.cbba', 'auditor.demo');

  IF v_base <> 2 THEN
    RAISE_APPLICATION_ERROR(-20071, 'Faltan las dos cuentas de 02_datos_ficticios.sql.');
  END IF;

  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c');

  IF v_total <> 20 THEN
    RAISE_APPLICATION_ERROR(-20072, 'Ejecuta primero 06_estaciones_sinteticas.sql.');
  END IF;

  SELECT id_rol INTO v_operador FROM rol WHERE nombre = 'OPERADOR_ESTACION';

  FOR n IN 1 .. 998 LOOP
    v_ci := 'CI-FICT-USR-' || TO_CHAR(n, 'FM0000');
    v_username := 'operador.fict.' || TO_CHAR(n, 'FM0000');
    v_codigo := 'ANH-FICT-' || TO_CHAR(MOD(n - 1, 20) + 1, 'FM000');

    SELECT id_estacion INTO v_estacion
    FROM estacion_servicio WHERE codigo_anh = v_codigo;

    MERGE INTO persona p
    USING (SELECT v_ci ci, 'Persona ' || TO_CHAR(n, 'FM0000') nombres FROM dual) s
    ON (p.ci = s.ci)
    WHEN NOT MATCHED THEN
      INSERT (ci, nombres, apellidos)
      VALUES (s.ci, s.nombres, 'Prueba Sintetica');

    SELECT id_persona INTO v_persona FROM persona WHERE ci = v_ci;

    MERGE INTO usuario_sistema u
    USING (SELECT v_username username FROM dual) s
    ON (u.username = s.username)
    WHEN NOT MATCHED THEN
      INSERT (id_persona, id_rol, id_estacion, username, password_hash, estado, fecha_creacion)
      VALUES (v_persona, v_operador, v_estacion, s.username,
              'HASH_FICTICIO_NO_UTILIZABLE', 'ACTIVO', DATE '2026-01-01');

    SELECT COUNT(*) INTO v_total
    FROM usuario_sistema
    WHERE username = v_username
      AND id_persona = v_persona
      AND id_rol = v_operador
      AND id_estacion = v_estacion;

    IF v_total <> 1 THEN
      RAISE_APPLICATION_ERROR(-20073, 'Cuenta existente con otra asignacion: ' || v_username);
    END IF;
  END LOOP;

  SELECT COUNT(*) INTO v_total
  FROM usuario_sistema
  WHERE REGEXP_LIKE(username, '^operador[.]fict[.](000[1-9]|00[1-9][0-9]|0[1-8][0-9]{2}|09[0-8][0-9]|099[0-8])$', 'c');

  IF v_total <> 998 THEN
    RAISE_APPLICATION_ERROR(-20074, 'Se esperaban 998 cuentas generadas.');
  END IF;

  DBMS_OUTPUT.PUT_LINE('Cuentas base: ' || v_base);
  DBMS_OUTPUT.PUT_LINE('Cuentas generadas verificadas: ' || v_total);
  DBMS_OUTPUT.PUT_LINE('Total del conjunto sintetico: ' || (v_base + v_total));
END;
/

SELECT COUNT(*) AS total_usuarios_del_esquema FROM usuario_sistema;

SELECT e.codigo_anh, COUNT(*) AS operadores_generados
FROM usuario_sistema u
JOIN estacion_servicio e ON e.id_estacion = u.id_estacion
WHERE REGEXP_LIKE(u.username, '^operador[.]fict[.](000[1-9]|00[1-9][0-9]|0[1-8][0-9]{2}|09[0-8][0-9]|099[0-8])$', 'c')
GROUP BY e.codigo_anh
ORDER BY e.codigo_anh;

COMMIT;
