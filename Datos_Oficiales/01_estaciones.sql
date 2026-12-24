-- Oracle SQL*Plus. Usar en una sesion dedicada de pruebas.
-- Distribucion sintetica: 7 Cochabamba, 7 Santa Cruz y 6 La Paz.
-- Nombres, puntos e infraestructura de laboratorio; no estaciones reales verificadas.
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
    SELECT 1 n, 'Cochabamba' depto, 'Cercado Centro' localidad, -17.3895 lat, -66.1568 lon FROM dual UNION ALL
    SELECT 2, 'Cochabamba', 'Cercado Norte', -17.365, -66.16 FROM dual UNION ALL
    SELECT 3, 'Cochabamba', 'Quillacollo', -17.392, -66.278 FROM dual UNION ALL
    SELECT 4, 'Cochabamba', 'Sacaba', -17.404, -66.04 FROM dual UNION ALL
    SELECT 5, 'Cochabamba', 'Colcapirhua', -17.391, -66.24 FROM dual UNION ALL
    SELECT 6, 'Cochabamba', 'Punata', -17.542, -65.835 FROM dual UNION ALL
    SELECT 7, 'Cochabamba', 'Cliza', -17.59, -65.93 FROM dual UNION ALL
    SELECT 8, 'Santa Cruz', 'Centro', -17.783, -63.182 FROM dual UNION ALL
    SELECT 9, 'Santa Cruz', 'Plan Tres Mil', -17.84, -63.13 FROM dual UNION ALL
    SELECT 10, 'Santa Cruz', 'Warnes', -17.51, -63.16 FROM dual UNION ALL
    SELECT 11, 'Santa Cruz', 'Montero', -17.34, -63.25 FROM dual UNION ALL
    SELECT 12, 'Santa Cruz', 'Cotoca', -17.75, -62.99 FROM dual UNION ALL
    SELECT 13, 'Santa Cruz', 'La Guardia', -17.89, -63.32 FROM dual UNION ALL
    SELECT 14, 'Santa Cruz', 'Camiri', -20.04, -63.52 FROM dual UNION ALL
    SELECT 15, 'La Paz', 'Centro', -16.5, -68.15 FROM dual UNION ALL
    SELECT 16, 'La Paz', 'El Alto', -16.51, -68.2 FROM dual UNION ALL
    SELECT 17, 'La Paz', 'Viacha', -16.65, -68.3 FROM dual UNION ALL
    SELECT 18, 'La Paz', 'Achacachi', -16.05, -68.68 FROM dual UNION ALL
    SELECT 19, 'La Paz', 'Copacabana', -16.16, -69.08 FROM dual UNION ALL
    SELECT 20, 'La Paz', 'Patacamaya', -17.24, -67.92 FROM dual
  ) LOOP
    MERGE INTO departamento d USING(SELECT r.depto nombre FROM dual) x ON(d.nombre=x.nombre)
     WHEN NOT MATCHED THEN INSERT(nombre) VALUES(x.nombre);
    SELECT id_departamento INTO v_depto FROM departamento WHERE nombre=r.depto;
    INSERT INTO municipio(id_departamento,nombre,latitud,longitud,zona)
    VALUES(v_depto,r.localidad,r.lat,r.lon,'URBANA') RETURNING id_municipio INTO v_municipio;

    v_codigo := 'ANH-FICT-' || TO_CHAR(r.n, 'FM000');

    INSERT INTO estacion_servicio (
      codigo_anh, id_municipio, nombre, direccion, estado,
      latitud,longitud,origen_ubicacion,fuente_ubicacion,fecha_ubicacion
    )
    VALUES (
      v_codigo, v_municipio, 'Estacion SIM '||r.depto||' - '||r.localidad, 'Entorno municipal simulado: '||r.localidad, 'ACTIVA',
      r.lat+0.001,
      r.lon+0.001,
      'SIMULADA','Punto de laboratorio desplazado del centro municipal; NO ubicacion real verificada',DATE '2026-05-31'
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