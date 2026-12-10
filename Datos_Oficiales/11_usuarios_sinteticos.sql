-- Oracle SQL*Plus. Ejecutar en una sesion dedicada de pruebas.
-- Solo genera personas, cuentas y los roles de aplicacion que falten.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  TYPE lista_texto IS TABLE OF VARCHAR2(40);
  TYPE lista_ids IS TABLE OF estacion_servicio.id_estacion%TYPE;

  nombres lista_texto := lista_texto(
    'Andrea Sofia', 'Jose Maria', 'Daniela Luz', 'Gabriela Isabel',
    'Lucia Elena', 'Emiliana Ines', 'Paola Fernanda', 'Natalia Alejandra',
    'Elena Victoria', 'Mariana Paz', 'Carolina Irene', 'Claudia Beatriz',
    'Marcela Julia', 'Ana Maria', 'Veronica Ana', 'Diego Andres',
    'Mateo Nicolas', 'Luis Alberto', 'Jorge Eduardo', 'Marco Antonio',
    'Victor Hugo', 'Carlos Daniel', 'Rafael Miguel', 'Pablo Javier',
    'Bruno David'
  );

  paternos lista_texto := lista_texto(
    'Rojas', 'Mendoza', 'Cortez', 'Vargas',
    'Quispe', 'Lopez', 'Torrico', 'Aguilar'
  );

  maternos lista_texto := lista_texto(
    'Arce', 'Rios', 'Salazar', 'Cabrera', 'Mercado', 'Torrejon'
  );

  estaciones lista_ids;
  v_total NUMBER;
  v_indice NUMBER;
  v_nombres persona.nombres%TYPE;
  v_apellidos persona.apellidos%TYPE;
  v_ci persona.ci%TYPE;
  v_email persona.email%TYPE;
  v_persona persona.id_persona%TYPE;
  v_usuario usuario_sistema.username%TYPE;
  v_estacion estacion_servicio.id_estacion%TYPE;
  v_rol rol.id_rol%TYPE;
  v_admin rol.id_rol%TYPE;
  v_supervisor rol.id_rol%TYPE;
  v_analista rol.id_rol%TYPE;
  v_operador rol.id_rol%TYPE;
  v_prefijo VARCHAR2(12);
  v_secuencia VARCHAR2(4);

  FUNCTION obtener_rol(
    p_nombre rol.nombre%TYPE,
    p_descripcion rol.descripcion%TYPE
  ) RETURN NUMBER IS
    v_id rol.id_rol%TYPE;
  BEGIN
    SELECT id_rol INTO v_id
    FROM rol
    WHERE nombre = p_nombre;
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      SELECT NVL(MAX(id_rol), 0) + 1 INTO v_id FROM rol;
      INSERT INTO rol (id_rol, nombre, descripcion)
      VALUES (v_id, p_nombre, p_descripcion);
      RETURN v_id;
  END obtener_rol;

  PROCEDURE comprobar_rol(
    p_rol NUMBER,
    p_cantidad NUMBER,
    p_nombre VARCHAR2
  ) IS
    v_cantidad NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cantidad
    FROM usuario_sistema
    WHERE id_rol = p_rol
      AND (
        (p_rol = v_operador AND id_estacion IS NOT NULL)
        OR (p_rol <> v_operador AND id_estacion IS NULL)
      );

    IF v_cantidad <> p_cantidad THEN
      RAISE_APPLICATION_ERROR(-20303, 'Conteo incorrecto: ' || p_nombre);
    END IF;
  END comprobar_rol;

BEGIN
  SELECT COUNT(*) INTO v_total FROM usuario_sistema;
  IF v_total <> 0 THEN
    RAISE_APPLICATION_ERROR(
      -20301, 'usuario_sistema ya contiene datos. No se modificaron las cuentas.'
    );
  END IF;

  SELECT id_estacion BULK COLLECT INTO estaciones
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$')
  ORDER BY codigo_anh;

  IF estaciones.COUNT <> 20 THEN
    RAISE_APPLICATION_ERROR(
      -20302, 'Primero deben existir las 20 estaciones ANH-FICT-001 a ANH-FICT-020.'
    );
  END IF;

  v_admin := obtener_rol(
    'ADMINISTRADOR', 'Gestiona usuarios, roles y configuraciones'
  );
  v_supervisor := obtener_rol(
    'SUPERVISOR', 'Revisa operaciones sospechosas y gestiona alertas'
  );
  v_analista := obtener_rol(
    'ANALISTA', 'Consulta historiales, estadisticas y dashboard'
  );
  v_operador := obtener_rol(
    'OPERADOR_ESTACION', 'Registra abastecimientos en su estacion'
  );

  FOR n IN 1 .. 1000 LOOP
    -- Permuta las 1000 combinaciones sin repetir nombres completos.
    v_indice := MOD((n - 1) * 317 + 153, 1000);
    v_nombres := nombres(MOD(v_indice, 25) + 1);
    v_apellidos :=
      paternos(MOD(TRUNC(v_indice / 25), 8) + 1)
      || ' ' || maternos(TRUNC(v_indice / 200) + 1);

    -- Documento de prueba, no corresponde a un CI oficial.
    v_ci := 'SIM-' || TO_CHAR(6000000 + n * 7919, 'FM00000000');
    v_secuencia := TO_CHAR(n, 'FM0000');
    v_estacion := NULL;

    IF n <= 3 THEN
      v_rol := v_admin;
      v_prefijo := 'admin';
    ELSIF n <= 6 THEN
      v_rol := v_supervisor;
      v_prefijo := 'supervisor';
    ELSIF n <= 9 THEN
      v_rol := v_analista;
      v_prefijo := 'analista';
    ELSE
      v_rol := v_operador;
      v_prefijo := 'operador';
      v_estacion := estaciones(MOD(n - 10, 20) + 1);
    END IF;

    v_usuario := v_prefijo || '.fict.' || v_secuencia;
    v_email := v_usuario || '@example.invalid';

    INSERT INTO persona (ci, nombres, apellidos, email)
    VALUES (v_ci, v_nombres, v_apellidos, v_email)
    RETURNING id_persona INTO v_persona;

    INSERT INTO usuario_sistema (
      id_persona, id_rol, id_estacion, username,
      password_hash, estado, fecha_creacion
    )
    VALUES (
      v_persona, v_rol, v_estacion, v_usuario,
      'HASH_FICTICIO_NO_UTILIZABLE', 'ACTIVO', DATE '2026-05-25'
    );
  END LOOP;

  comprobar_rol(v_admin, 3, 'ADMINISTRADOR');
  comprobar_rol(v_supervisor, 3, 'SUPERVISOR');
  comprobar_rol(v_analista, 3, 'ANALISTA');
  comprobar_rol(v_operador, 991, 'OPERADOR_ESTACION');

  SELECT COUNT(DISTINCT p.nombres || ' ' || p.apellidos)
  INTO v_total
  FROM usuario_sistema u
  JOIN persona p ON p.id_persona = u.id_persona;

  IF v_total <> 1000 THEN
    RAISE_APPLICATION_ERROR(-20304, 'No hay 1000 nombres completos distintos.');
  END IF;
END;
/

COMMIT;
PROMPT CARGA DE USUARIOS CONFIRMADA

SELECT r.nombre AS rol, COUNT(*) AS usuarios
FROM usuario_sistema u
JOIN rol r ON r.id_rol = u.id_rol
GROUP BY r.nombre
ORDER BY r.nombre;