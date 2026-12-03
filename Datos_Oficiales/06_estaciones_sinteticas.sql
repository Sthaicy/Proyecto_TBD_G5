-- Ejecutar como propietario del esquema, despues de 01 y 02,
-- en una sesion SQL*Plus dedicada y una base de pruebas.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DECLARE
  v_municipio municipio.id_municipio%TYPE;
  v_total NUMBER;
  v_codigo estacion_servicio.codigo_anh%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio
  WHERE codigo_anh IN ('ANH-FICT-001', 'ANH-FICT-002', 'ANH-FICT-003');

  IF v_total <> 3 THEN
    RAISE_APPLICATION_ERROR(-20061, 'Carga primero los datos base de 02_datos_ficticios.sql.');
  END IF;

  FOR r IN (
    SELECT 4 n, 'Cochabamba' depto, 'Cochabamba' localidad, 'Norte' sector FROM dual UNION ALL
    SELECT 5, 'Cochabamba', 'Cochabamba', 'Sur' FROM dual UNION ALL
    SELECT 6, 'Cochabamba', 'Cochabamba', 'Este' FROM dual UNION ALL
    SELECT 7, 'Cochabamba', 'Cochabamba', 'Oeste' FROM dual UNION ALL
    SELECT 8, 'Cochabamba', 'Cochabamba', 'Centro' FROM dual UNION ALL
    SELECT 9, 'Cochabamba', 'Quillacollo', 'Norte' FROM dual UNION ALL
    SELECT 10, 'Cochabamba', 'Quillacollo', 'Sur' FROM dual UNION ALL
    SELECT 11, 'Cochabamba', 'Quillacollo', 'Oeste' FROM dual UNION ALL
    SELECT 12, 'Cochabamba', 'Sacaba', 'Norte' FROM dual UNION ALL
    SELECT 13, 'Cochabamba', 'Sacaba', 'Sur' FROM dual UNION ALL
    SELECT 14, 'Cochabamba', 'Sacaba', 'Este' FROM dual UNION ALL
    SELECT 15, 'Santa Cruz', 'Santa Cruz de la Sierra', 'Norte' FROM dual UNION ALL
    SELECT 16, 'Santa Cruz', 'Santa Cruz de la Sierra', 'Sur' FROM dual UNION ALL
    SELECT 17, 'Santa Cruz', 'Santa Cruz de la Sierra', 'Oeste' FROM dual UNION ALL
    SELECT 18, 'La Paz', 'La Paz', 'Norte' FROM dual UNION ALL
    SELECT 19, 'La Paz', 'La Paz', 'Sur' FROM dual UNION ALL
    SELECT 20, 'La Paz', 'La Paz', 'Centro' FROM dual
  ) LOOP
    SELECT COUNT(*), MIN(m.id_municipio) INTO v_total, v_municipio
    FROM municipio m
    JOIN departamento d ON d.id_departamento = m.id_departamento
    WHERE m.nombre = r.localidad AND d.nombre = r.depto;

    IF v_total <> 1 THEN
      RAISE_APPLICATION_ERROR(-20062, 'Municipio ausente o ambiguo: ' || r.localidad);
    END IF;

    v_codigo := 'ANH-FICT-' || TO_CHAR(r.n, 'FM000');

    MERGE INTO estacion_servicio e
    USING (
      SELECT v_codigo codigo, v_municipio municipio_id,
             'Estacion ficticia ' || TO_CHAR(r.n, 'FM00') || ' - ' || r.localidad || ' ' || r.sector nombre,
             'Sector simulado: ' || r.sector direccion
      FROM dual
    ) s
    ON (e.codigo_anh = s.codigo)
    WHEN NOT MATCHED THEN
      INSERT (codigo_anh, id_municipio, nombre, direccion, estado)
      VALUES (s.codigo, s.municipio_id, s.nombre, s.direccion, 'ACTIVA');

    SELECT COUNT(*) INTO v_total
    FROM estacion_servicio
    WHERE codigo_anh = v_codigo AND id_municipio = v_municipio;

    IF v_total <> 1 THEN
      RAISE_APPLICATION_ERROR(-20063, 'Codigo existente asociado a otro municipio: ' || v_codigo);
    END IF;
  END LOOP;

  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c');

  IF v_total <> 20 THEN
    RAISE_APPLICATION_ERROR(-20064, 'Se esperaban 20 estaciones ficticias.');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Estaciones ficticias verificadas: ' || v_total);
END;
/

SELECT d.nombre AS departamento, m.nombre AS municipio, COUNT(*) AS estaciones
FROM estacion_servicio e
JOIN municipio m ON m.id_municipio = e.id_municipio
JOIN departamento d ON d.id_departamento = m.id_departamento
WHERE REGEXP_LIKE(e.codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c')
GROUP BY d.nombre, m.nombre
ORDER BY d.nombre, m.nombre;

COMMIT;
