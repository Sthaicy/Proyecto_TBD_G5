-- Oracle SQL*Plus. Ejecutar en una sesion dedicada de pruebas.
-- Crea 1000 titulares sin cuenta web y 1500 vehiculos. Requiere estaciones y catalogos.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  TYPE lista_personas IS TABLE OF persona.id_persona%TYPE;
  TYPE lista_numeros IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE lista_texto IS TABLE OF VARCHAR2(30);

  titulares lista_personas;
  catalogo_fichas lista_numeros;
  catalogo_comb lista_numeros;
  catalogo_cap lista_numeros;
  catalogo_anio lista_numeros;
  catalogo_uso lista_numeros;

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

  indice_persona NUMBER;

  colores lista_texto := lista_texto(
    'BLANCO', 'GRIS', 'PLATA', 'NEGRO', 'AZUL', 'ROJO', 'VERDE'
  );

  v_total NUMBER;
  v_existente NUMBER;
  v_gas combustible.id_combustible%TYPE;
  v_diesel combustible.id_combustible%TYPE;
  v_marca marca.id_marca%TYPE;
  v_tipo tipo_vehiculo.id_tipo_vehiculo%TYPE;
  v_uso tipo_uso.id_tipo_uso%TYPE;
  v_comb combustible.id_combustible%TYPE;
  v_id_vehiculo vehiculo.id_vehiculo%TYPE;
  v_placa vehiculo.placa%TYPE;
  v_color vehiculo.color%TYPE;
  v_titular persona.id_persona%TYPE;
  v_fecha DATE;
  v_sufijo VARCHAR2(4);
  v_prefijo VARCHAR2(15);
  v_perfil PLS_INTEGER;

  FUNCTION aleatorio(p_min PLS_INTEGER, p_max PLS_INTEGER)
    RETURN PLS_INTEGER IS
  BEGIN
    RETURN TRUNC(DBMS_RANDOM.VALUE(p_min, p_max + 1));
  END;

  FUNCTION tomar_caracter(p_bolsa IN OUT VARCHAR2)
    RETURN VARCHAR2 IS
    v_pos PLS_INTEGER;
    v_caracter VARCHAR2(1);
  BEGIN
    v_pos := aleatorio(1, LENGTH(p_bolsa));
    v_caracter := SUBSTR(p_bolsa, v_pos, 1);
    p_bolsa := SUBSTR(p_bolsa, 1, v_pos - 1)
               || SUBSTR(p_bolsa, v_pos + 1);
    RETURN v_caracter;
  END;

  FUNCTION nueva_placa RETURN VARCHAR2 IS
    v_letras VARCHAR2(26);
    v_digitos VARCHAR2(10);
    v_candidata VARCHAR2(6);
    v_n NUMBER;
  BEGIN
    FOR intento IN 1 .. 100 LOOP
      v_letras := 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
      v_digitos := '0123456789';
      v_candidata := NULL;

      FOR j IN 1 .. 3 LOOP
        v_candidata := v_candidata || tomar_caracter(v_letras);
      END LOOP;

      FOR j IN 1 .. 3 LOOP
        v_candidata := v_candidata || tomar_caracter(v_digitos);
      END LOOP;

      SELECT COUNT(*) INTO v_n FROM vehiculo WHERE placa = v_candidata;
      IF v_n = 0 THEN
        RETURN v_candidata;
      END IF;
    END LOOP;

    RAISE_APPLICATION_ERROR(-20501, 'No se encontro una placa disponible.');
  END;

  PROCEDURE verificar_tipo(p_tipo VARCHAR2, p_esperado NUMBER) IS
    v_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n
    FROM vehiculo v
    JOIN ficha_aduana f ON f.id_ficha = v.id_ficha
    JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo = f.id_tipo_vehiculo
    WHERE v.nro_chasis LIKE 'SIM26-V-%' AND tv.nombre = p_tipo;

    IF v_n <> p_esperado THEN
      RAISE_APPLICATION_ERROR(-20505, 'Cantidad incorrecta para: ' || p_tipo);
    END IF;
  END;

BEGIN
  SELECT COUNT(*) INTO v_existente
  FROM vehiculo
  WHERE nro_chasis LIKE 'SIM26-V-%';

  IF v_existente <> 0 THEN
    RAISE_APPLICATION_ERROR(-20502, 'Este lote de vehiculos ya existe.');
  END IF;

  -- Mil titulares independientes de las cuatro cuentas de acceso.
  FOR n IN 1..1000 LOOP
    indice_persona:=MOD((n-1)*317+153,1000);
    INSERT INTO persona(ci,nombres,apellidos,email)
    VALUES('SIM-'||TO_CHAR(6000000+n*7919,'FM00000000'),
      nombres(MOD(indice_persona,25)+1),
      paternos(MOD(TRUNC(indice_persona/25),8)+1)||' '||maternos(TRUNC(indice_persona/200)+1),NULL);
  END LOOP;
  SELECT id_persona BULK COLLECT INTO titulares FROM persona
  WHERE REGEXP_LIKE(ci,'^SIM-[0-9]{8}$','c') ORDER BY id_persona;
  IF titulares.COUNT<>1000 THEN
    RAISE_APPLICATION_ERROR(-20503,'Se requieren exactamente 1000 titulares sinteticos.');
  END IF;

  SELECT id_combustible INTO v_gas
  FROM combustible WHERE nombre = 'GASOLINA';

  SELECT id_combustible INTO v_diesel
  FROM combustible WHERE nombre = 'DIESEL';

  -- Misma semilla y mismos datos de partida: misma simulacion.
  DBMS_RANDOM.SEED(20260612);

  -- Cada fila define un perfil coherente. La seleccion del perfil es aleatoria.
  FOR r IN (
    SELECT 1 n, 'AUTOMOVIL' tipo, 'Toyota' fabricante, 'Corolla' modelo,
           2021 anio, 1800 cc, '4X2' traccion, 50 cap,
           'GASOLINA' combustible, 'PARTICULAR' uso FROM dual UNION ALL
    SELECT 2, 'AUTOMOVIL', 'Nissan', 'Versa', 2022, 1600, '4X2', 41,
           'GASOLINA', 'PARTICULAR' FROM dual UNION ALL
    SELECT 3, 'AUTOMOVIL', 'Hyundai', 'Accent', 2019, 1600, '4X2', 45,
           'GASOLINA', 'PARTICULAR' FROM dual UNION ALL
    SELECT 4, 'AUTOMOVIL', 'Suzuki', 'Swift', 2023, 1200, '4X2', 37,
           'GASOLINA', 'PARTICULAR' FROM dual UNION ALL

    SELECT 5, 'MOTO', 'Honda', 'CB125F', 2022, 125, 'CADENA', 11,
           'GASOLINA', 'PARTICULAR' FROM dual UNION ALL
    SELECT 6, 'MOTO', 'Yamaha', 'FZ-S FI', 2024, 149, 'CADENA', 13,
           'GASOLINA', 'PARTICULAR' FROM dual UNION ALL
    SELECT 7, 'MOTO', 'Bajaj', 'Pulsar 150', 2020, 149, 'CADENA', 15,
           'GASOLINA', 'PARTICULAR' FROM dual UNION ALL

    SELECT 8, 'CAMIONETA', 'Toyota', 'Hilux', 2023, 2800, '4X4', 80,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL
    SELECT 9, 'CAMIONETA', 'Nissan', 'Frontier', 2021, 2500, '4X4', 80,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL
    SELECT 10, 'CAMIONETA', 'Mitsubishi', 'L200', 2020, 2400, '4X4', 75,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL

    SELECT 11, 'CAMION', 'Isuzu', 'NPR', 2022, 5200, '4X2', 100,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL
    SELECT 12, 'CAMION', 'Hino', 'Serie 300', 2018, 4000, '4X2', 100,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL
    SELECT 13, 'CAMION', 'Mercedes-Benz', 'Atego', 2020, 6400, '4X2', 180,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL

    SELECT 14, 'TRACTOCAMION', 'Volvo', 'FH 460', 2021, 12800, '6X2', 450,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL
    SELECT 15, 'TRACTOCAMION', 'Scania', 'R 450', 2023, 12700, '6X2', 500,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL
    SELECT 16, 'TRACTOCAMION', 'Mercedes-Benz', 'Actros 1845', 2019, 12800, '4X2', 400,
           'DIESEL', 'TRANSPORTE DE CARGA' FROM dual UNION ALL

    SELECT 17, 'MINIBUS', 'Toyota', 'Hiace', 2022, 2800, '4X2', 70,
           'DIESEL', 'TRANSPORTE PUBLICO' FROM dual UNION ALL
    SELECT 18, 'MINIBUS', 'Nissan', 'Urvan', 2020, 2500, '4X2', 65,
           'GASOLINA', 'TRANSPORTE PUBLICO' FROM dual UNION ALL
    SELECT 19, 'MINIBUS', 'Mercedes-Benz', 'Sprinter', 2024, 2000, '4X2', 75,
           'DIESEL', 'TRANSPORTE PUBLICO' FROM dual
  ) LOOP
    MERGE INTO marca m
    USING (SELECT r.fabricante nombre FROM dual) x
    ON (UPPER(m.nombre) = UPPER(x.nombre))
    WHEN NOT MATCHED THEN INSERT (nombre) VALUES (x.nombre);

    SELECT id_marca INTO v_marca
    FROM marca WHERE UPPER(nombre) = UPPER(r.fabricante);

    MERGE INTO tipo_vehiculo t
    USING (SELECT r.tipo nombre FROM dual) x
    ON (t.nombre = x.nombre)
    WHEN NOT MATCHED THEN INSERT (nombre) VALUES (x.nombre);

    SELECT id_tipo_vehiculo INTO v_tipo
    FROM tipo_vehiculo WHERE nombre = r.tipo;

    MERGE INTO tipo_uso u
    USING (SELECT r.uso nombre FROM dual) x
    ON (u.nombre = x.nombre)
    WHEN NOT MATCHED THEN INSERT (nombre) VALUES (x.nombre);

    SELECT id_tipo_uso INTO v_uso
    FROM tipo_uso WHERE nombre = r.uso;

    v_comb := CASE r.combustible
                WHEN 'GASOLINA' THEN v_gas
                ELSE v_diesel
              END;

    INSERT INTO ficha_aduana (
      id_marca, id_tipo_vehiculo, id_combustible, modelo,
      anio_modelo, cilindrada_cc, traccion, capacidad_tanque_lt
    )
    VALUES (
      v_marca, v_tipo, v_comb, r.modelo,
      r.anio, r.cc, r.traccion, r.cap
    )
    RETURNING id_ficha INTO catalogo_fichas(r.n);

    catalogo_comb(r.n) := v_comb;
    catalogo_cap(r.n)  := r.cap;
    catalogo_anio(r.n) := r.anio;
    catalogo_uso(r.n)  := v_uso;
  END LOOP;

  -- Cuotas por tipo; modelo, placa, color y titular se hacen variar.
  FOR n IN 1 .. 1500 LOOP
    IF n <= 600 THEN
      v_perfil := aleatorio(1, 4);
    ELSIF n <= 850 THEN
      v_perfil := aleatorio(5, 7);
    ELSIF n <= 1070 THEN
      v_perfil := aleatorio(8, 10);
    ELSIF n <= 1250 THEN
      v_perfil := aleatorio(11, 13);
    ELSIF n <= 1370 THEN
      v_perfil := aleatorio(14, 16);
    ELSE
      v_perfil := aleatorio(17, 19);
    END IF;

    v_placa := nueva_placa;
    v_color := colores(aleatorio(1, colores.COUNT));
    v_sufijo := TO_CHAR(n, 'FM0000');
    v_prefijo := 'SIM26-V-' || v_sufijo;

    -- El factor 613 permuta los 1000 titulares sin repetirlos
    -- en las primeras 1000 vueltas; 500 reciben un segundo vehiculo.
    v_titular := titulares(MOD((n - 1) * 613 + 41, 1000) + 1);
    v_fecha := DATE '2026-05-01' + aleatorio(0, 30);

    INSERT INTO vehiculo (
      id_ficha, id_tipo_uso, placa, nro_chasis,
      nro_motor, color, anio, tag_rfid, estado
    )
    VALUES (
      catalogo_fichas(v_perfil), catalogo_uso(v_perfil), v_placa,
      v_prefijo || '-' || v_placa, 'SIM26-M-' || v_sufijo,
      v_color, catalogo_anio(v_perfil), 'SIM26-RFID-' || v_sufijo, 'ACTIVO'
    )
    RETURNING id_vehiculo INTO v_id_vehiculo;

    INSERT INTO vehiculo_combustible (
      id_vehiculo, id_combustible, capacidad_lt, origen_instalacion
    )
    VALUES (
      v_id_vehiculo, catalogo_comb(v_perfil), catalogo_cap(v_perfil), 'FABRICA'
    );

    INSERT INTO registro_ruat (
      id_persona, id_vehiculo, nro_inscripcion, fecha_inicio
    )
    VALUES (
      v_titular, v_id_vehiculo, 'SIM26-RUAT-' || v_sufijo, v_fecha
    );
  END LOOP;

  verificar_tipo('AUTOMOVIL', 600);
  verificar_tipo('MOTO', 250);
  verificar_tipo('CAMIONETA', 220);
  verificar_tipo('CAMION', 180);
  verificar_tipo('TRACTOCAMION', 120);
  verificar_tipo('MINIBUS', 130);

  SELECT COUNT(*) INTO v_total
  FROM vehiculo v
  JOIN vehiculo_combustible vc ON vc.id_vehiculo = v.id_vehiculo
  JOIN registro_ruat rr ON rr.id_vehiculo = v.id_vehiculo
  WHERE v.nro_chasis LIKE 'SIM26-V-%'
    AND REGEXP_LIKE(v.placa, '^[A-Z]{3}[0-9]{3}$', 'c');

  IF v_total <> 1500 THEN
    RAISE_APPLICATION_ERROR(-20504, 'No hay 1500 vehiculos completos.');
  END IF;
END;
/

COMMIT;
PROMPT CARGA DE 1500 VEHICULOS CONFIRMADA

SELECT tv.nombre AS tipo, COUNT(*) AS cantidad
FROM vehiculo v
JOIN ficha_aduana f ON f.id_ficha = v.id_ficha
JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo = f.id_tipo_vehiculo
WHERE v.nro_chasis LIKE 'SIM26-V-%'
GROUP BY tv.nombre
ORDER BY tv.nombre;

SELECT v.placa, m.nombre AS marca, f.modelo, v.anio, v.color,
       c.nombre AS combustible, vc.capacidad_lt,
       p.nombres || ' ' || p.apellidos AS titular
FROM vehiculo v
JOIN ficha_aduana f ON f.id_ficha = v.id_ficha
JOIN marca m ON m.id_marca = f.id_marca
JOIN vehiculo_combustible vc ON vc.id_vehiculo = v.id_vehiculo
JOIN combustible c ON c.id_combustible = vc.id_combustible
JOIN registro_ruat rr ON rr.id_vehiculo = v.id_vehiculo
JOIN persona p ON p.id_persona = rr.id_persona
WHERE v.nro_chasis LIKE 'SIM26-V-%'
ORDER BY v.placa
FETCH FIRST 12 ROWS ONLY;