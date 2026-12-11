-- Oracle SQL*Plus. Usar en una sesion dedicada de pruebas.
-- Nombres y referencias de direccion: directorio publico de la ANH.
-- Codigos, estado e infraestructura: simulados.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  v_depto departamento.id_departamento%TYPE;
  v_municipio municipio.id_municipio%TYPE;
  v_estacion estacion_servicio.id_estacion%TYPE;
  v_unidad unidad_medida.id_unidad%TYPE;
  v_gas combustible.id_combustible%TYPE;
  v_diesel combustible.id_combustible%TYPE;
  v_tanque tanque.id_tanque%TYPE;
  v_codigo estacion_servicio.codigo_anh%TYPE;
  v_total NUMBER;
  v_capacidad NUMBER;

  FUNCTION asegurar_combustible(p_nombre VARCHAR2) RETURN NUMBER IS
    v_id combustible.id_combustible%TYPE;
    v_unidad_existente combustible.id_unidad%TYPE;
  BEGIN
    SELECT id_combustible, id_unidad
    INTO v_id, v_unidad_existente
    FROM combustible WHERE nombre = p_nombre;

    IF v_unidad_existente <> v_unidad THEN
      RAISE_APPLICATION_ERROR(-20402, p_nombre || ' no esta configurado en litros.');
    END IF;
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      INSERT INTO combustible (id_unidad, nombre, origen)
      VALUES (v_unidad, p_nombre, 'DESCONOCIDO')
      RETURNING id_combustible INTO v_id;
      RETURN v_id;
  END asegurar_combustible;

BEGIN
  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$');

  IF v_total <> 0 THEN
    RAISE_APPLICATION_ERROR(
      -20401, 'Ya existen codigos del lote ANH-FICT. No se reemplazaron estaciones.'
    );
  END IF;

  MERGE INTO departamento d
  USING (SELECT 'Cochabamba' nombre FROM dual) x
  ON (d.nombre = x.nombre)
  WHEN NOT MATCHED THEN INSERT (nombre) VALUES (x.nombre);

  SELECT id_departamento INTO v_depto
  FROM departamento WHERE nombre = 'Cochabamba';

  -- Coordenadas aproximadas de referencia municipal, no de estaciones.
  MERGE INTO municipio m
  USING (
    SELECT 'Cochabamba' nombre, -17.3895 lat, -66.1568 lon FROM dual UNION ALL
    SELECT 'Quillacollo', -17.3923, -66.2784 FROM dual UNION ALL
    SELECT 'Sacaba',      -17.4042, -66.0400 FROM dual UNION ALL
    SELECT 'Colcapirhua', -17.3915, -66.2400 FROM dual UNION ALL
    SELECT 'Punata',      -17.5420, -65.8350 FROM dual
  ) x
  ON (m.id_departamento = v_depto AND m.nombre = x.nombre)
  WHEN NOT MATCHED THEN
    INSERT (id_departamento, nombre, latitud, longitud, zona)
    VALUES (v_depto, x.nombre, x.lat, x.lon, 'URBANA');

  SELECT MIN(id_unidad), COUNT(*) INTO v_unidad, v_total
  FROM unidad_medida WHERE simbolo = 'L';

  IF v_total = 0 THEN
    INSERT INTO unidad_medida (nombre, simbolo)
    VALUES ('Litro', 'L')
    RETURNING id_unidad INTO v_unidad;
  ELSIF v_total <> 1 THEN
    RAISE_APPLICATION_ERROR(-20403, 'Hay mas de una unidad con simbolo L.');
  END IF;

  v_gas := asegurar_combustible('GASOLINA');
  v_diesel := asegurar_combustible('DIESEL');

  FOR r IN (
    SELECT 1 n, 'Cochabamba' localidad, 'Los Alamos' nombre,
           'Av. Blanco Galindo, km 3.5, Hipodromo' direccion FROM dual UNION ALL
    SELECT 2, 'Cochabamba', 'Dorbigni',
           'Av. Dorbigni 1201, Villa Galindo' FROM dual UNION ALL
    SELECT 3, 'Cochabamba', 'Circuito Bolivia S.A.',
           'Av. 6 de Agosto, Cerro Verde' FROM dual UNION ALL
    SELECT 4, 'Cochabamba', 'Cochabamba S.R.L.',
           'Av. Melchor Perez de Olguin, zona Chimba' FROM dual UNION ALL
    SELECT 5, 'Cochabamba', 'Cochabamba S.R.L. Sucursal I',
           'Av. Beijing, Sarcobamba' FROM dual UNION ALL
    SELECT 6, 'Cochabamba', 'Panamericana Sucursal Cochabamba',
           'Av. Tadeo Haenke esq. Ismael Cespedes' FROM dual UNION ALL
    SELECT 7, 'Cochabamba', 'Refineria',
           'Av. Siglo XX 500, Valle Hermoso' FROM dual UNION ALL
    SELECT 8, 'Cochabamba', 'Rioja',
           'Av. Petrolera, km 4.5, Valle Hermoso' FROM dual UNION ALL
    SELECT 9, 'Cochabamba', 'Santa Monica S.R.L.',
           'Av. Melchor Perez de Olguin 2279 esq. Wiracocha' FROM dual UNION ALL
    SELECT 10, 'Cochabamba', 'Ticti S.R.L.',
           'Av. Petrolera, km 2, zona Ticti' FROM dual UNION ALL
    SELECT 11, 'Quillacollo', 'Max Mamangueno',
           'Av. Reducto, Cuatro Esquinas' FROM dual UNION ALL
    SELECT 12, 'Quillacollo', 'Iquircollo S.R.L.',
           'Av. Blanco Galindo, km 11.5, Iquircollo' FROM dual UNION ALL
    SELECT 13, 'Quillacollo', 'Iquircollo S.R.L. Sucursal',
           'Av. Santa Cruz, zona Tacata' FROM dual UNION ALL
    SELECT 14, 'Quillacollo', '20 de Diciembre',
           'Calle 20 de Diciembre, Iquircollo' FROM dual UNION ALL
    SELECT 15, 'Sacaba', 'Chimboco',
           'Carretera Cochabamba - Santa Cruz, km 14.5' FROM dual UNION ALL
    SELECT 16, 'Sacaba', 'City Truck FH S.R.L.',
           'Av. Villazon, km 10.5' FROM dual UNION ALL
    SELECT 17, 'Sacaba', 'Trans Sacaba S.A. II',
           'Carretera nueva a Santa Cruz, km 18.5' FROM dual UNION ALL
    SELECT 18, 'Colcapirhua', 'Monterrey S.R.L.',
           'Av. Blanco Galindo, km 7' FROM dual UNION ALL
    SELECT 19, 'Colcapirhua', 'Urkupina',
           'Av. Blanco Galindo, km 6.5' FROM dual UNION ALL
    SELECT 20, 'Punata', 'EQGAS S.R.L.',
           'Calle Tte. Lucio Canedo, Punata' FROM dual
  ) LOOP
    SELECT id_municipio INTO v_municipio
    FROM municipio
    WHERE id_departamento = v_depto AND nombre = r.localidad;

    v_codigo := 'ANH-FICT-' || TO_CHAR(r.n, 'FM000');

    INSERT INTO estacion_servicio (
      codigo_anh, id_municipio, nombre, direccion, estado
    )
    VALUES (
      v_codigo, v_municipio, r.nombre, r.direccion, 'ACTIVA'
    )
    RETURNING id_estacion INTO v_estacion;

    -- Infraestructura de laboratorio, no inventario de las empresas reales.
    FOR c IN (
      SELECT v_gas id_combustible, 'GAS' sigla FROM dual UNION ALL
      SELECT v_diesel, 'DIE' FROM dual
    ) LOOP
      v_capacidad := 12000 + 1000 * MOD(r.n, 5);

      INSERT INTO tanque (
        id_estacion, id_combustible, codigo, capacidad, stock_inicial, fecha_inicio
      )
      VALUES (
        v_estacion, c.id_combustible, 'SIM-T-' || c.sigla,
        v_capacidad, ROUND(v_capacidad * 0.60, 2),
        TIMESTAMP '2026-06-01 00:00:00'
      )
      RETURNING id_tanque INTO v_tanque;

      FOR j IN 1 .. 2 LOOP
        INSERT INTO surtidor (
          id_tanque, id_estacion, id_combustible, codigo, estado
        )
        VALUES (
          v_tanque, v_estacion, c.id_combustible,
          'SIM-M-' || c.sigla || '-' || TO_CHAR(j, 'FM00'), 'ACTIVO'
        );
      END LOOP;
    END LOOP;
  END LOOP;

  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio e
  WHERE REGEXP_LIKE(e.codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$')
    AND (SELECT COUNT(*) FROM tanque t WHERE t.id_estacion = e.id_estacion) = 2
    AND (SELECT COUNT(*) FROM surtidor s WHERE s.id_estacion = e.id_estacion) = 4;

  IF v_total <> 20 THEN
    RAISE_APPLICATION_ERROR(-20404, 'Carga incompleta de estaciones o infraestructura.');
  END IF;

  DBMS_OUTPUT.PUT_LINE('Verificadas: 20 estaciones, 40 tanques y 80 surtidores.');
END;
/

COMMIT;
PROMPT CARGA DE ESTACIONES CONFIRMADA

SELECT e.codigo_anh, e.nombre AS estacion, m.nombre AS municipio
FROM estacion_servicio e
JOIN municipio m ON m.id_municipio = e.id_municipio
WHERE REGEXP_LIKE(e.codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$')
ORDER BY e.codigo_anh;