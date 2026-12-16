-- Historial de laboratorio: junio a noviembre de 2026.
-- Ejecutar despues de estaciones, usuarios y vehiculos.
SET DEFINE OFF
SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET CONSTRAINTS ALL DEFERRED;
BEGIN DBMS_APPLICATION_INFO.SET_MODULE('TBD_CARGA_H26','Preparando'); END;
/

DECLARE
  ini CONSTANT DATE := DATE '2026-06-01';
  fin CONSTANT DATE := DATE '2026-12-01';
  total CONSTANT PLS_INTEGER := 50000;

  TYPE nums IS TABLE OF NUMBER;
  TYPE mapa IS TABLE OF NUMBER INDEX BY VARCHAR2(100);

  segs nums;
  vehs nums;
  personas nums;
  combust nums;
  caps nums;
  ruats nums;

  tanques nums;
  estaciones nums;
  productos nums;
  capacidad nums;
  stock nums;

  bocas nums;
  btanques nums;
  bcomb nums;
  operadores nums;
  bestaciones nums;
  operador NUMBER;
  admin_id NUMBER;
  estacion_dia NUMBER;
  ultimo_turno NUMBER:=-1;
  generadas NUMBER;
  alertas_motor NUMBER:=0;

  pos_tanque mapa;
  ult_carga mapa;
  beneficio mapa;
  permisos mapa;
  bidon_diario mapa;
  px mapa;
  pu mapa;

  gas NUMBER;
  diesel NUMBER;
  litro NUMBER;
  proveedor NUMBER;
  supervisor NUMBER;
  tarifa NUMBER;
  tarifa_ben NUMBER;
  periodo NUMBER;
  tipo_reg NUMBER;
  regla_cap NUMBER;
  id_mon NUMBER;

  n NUMBER;
  idx PLS_INTEGER;
  b PLS_INTEGER;
  j PLS_INTEGER;
  c NUMBER;
  tx NUMBER;
  id_ben NUMBER;
  id_perm NUMBER;
  id_tar NUMBER;
  id_precio NUMBER;
  tasa NUMBER;
  litros NUMBER;
  precio NUMBER;
  segundos NUMBER;
  dia PLS_INTEGER;
  cierre PLS_INTEGER := 0;

  normales NUMBER := 0;
  retenidas NUMBER := 0;
  bidones NUMBER := 0;
  llenos NUMBER := 0;
  parciales NUMBER := 0;
  entregas NUMBER := 0;

  entradas NUMBER;
  salidas NUMBER;
  ajustes NUMBER;
  base NUMBER;
  lectura NUMBER;
  q NUMBER;
  parte NUMBER;
  intentos PLS_INTEGER;

  fh TIMESTAMP;
  clase VARCHAR2(20);
  estado_tx VARCHAR2(10);
  despacho VARCHAR2(15);
  clave VARCHAR2(100);
  clave_bidon VARCHAR2(100);
  es_bidon BOOLEAN;
  anomala BOOLEAN;

  FUNCTION azar(a PLS_INTEGER, z PLS_INTEGER) RETURN PLS_INTEGER IS
  BEGIN
    RETURN TRUNC(DBMS_RANDOM.VALUE(a, z + 1));
  END;

  PROCEDURE exigir(ok BOOLEAN, msg VARCHAR2) IS
  BEGIN
    IF ok IS NULL OR NOT ok THEN
      RAISE_APPLICATION_ERROR(-20700, msg);
    END IF;
  END;

  PROCEDURE reponer(i PLS_INTEGER, momento TIMESTAMP) IS
    entrega NUMBER;
  BEGIN
    entrega := ROUND(
      capacidad(i) * DBMS_RANDOM.VALUE(0.74, 0.93) - stock(i), 2
    );

    IF entrega > 0 THEN
      entregas := entregas + 1;

      INSERT INTO recepcion_combustible (
        id_tanque, id_estacion, id_entidad, id_combustible,
        id_tipo_tarifa, cantidad, fecha_hora, nro_documento
      )
      VALUES (
        tanques(i), estaciones(i), proveedor, productos(i),
        tarifa, entrega, momento,
        'H26-REC-' || TO_CHAR(entregas, 'FM000000')
      );

      stock(i) := stock(i) + entrega;
    END IF;
  END;

  PROCEDURE cerrar_dia(d PLS_INTEGER) IS
    diferencia NUMBER;
    momento TIMESTAMP;
  BEGIN
    momento := CAST(ini + d AS TIMESTAMP)
               + NUMTODSINTERVAL(86399,'SECOND');

    FOR i IN 1 .. tanques.COUNT LOOP
      IF stock(i) > 20
         AND (DBMS_RANDOM.VALUE < 0.018 OR (d = 0 AND i = 1))
      THEN
        diferencia := -ROUND(DBMS_RANDOM.VALUE(0.10, 6), 2);

        INSERT INTO ajuste_inventario (
          id_tanque, id_usuario, fecha_hora, cantidad, motivo
        )
        VALUES (
          tanques(i), supervisor, momento - INTERVAL '1' SECOND,
          diferencia, 'SIMULADO: diferencia de conciliacion'
        );

        stock(i) := stock(i) + diferencia;
      END IF;

      INSERT INTO medicion_tanque (
        id_tanque, fecha_hora, cantidad, observacion
      )
      VALUES (
        tanques(i), momento, stock(i), 'H26: cierre diario simulado'
      );
    END LOOP;
  END;

BEGIN
  SELECT COUNT(*) INTO n FROM transaccion;
  exigir(n = 0,
    'Ya hay transacciones. Usa una base de pruebas sin operaciones.');

  SELECT COUNT(*) INTO n FROM usuario_sistema;
  exigir(n=4,'Se requieren solo las cuatro cuentas conservadas.');
  SELECT id_usuario INTO operador FROM usuario_sistema WHERE username='operador.cbba' AND estado='ACTIVO';
  SELECT id_usuario INTO admin_id FROM usuario_sistema WHERE username='admin.prueba' AND estado='ACTIVO';

  SELECT id_combustible INTO gas
  FROM combustible WHERE nombre = 'GASOLINA';

  SELECT id_combustible INTO diesel
  FROM combustible WHERE nombre = 'DIESEL';

  SELECT id_unidad INTO litro
  FROM unidad_medida WHERE simbolo = 'L';

  SELECT MIN(u.id_usuario) INTO supervisor
  FROM usuario_sistema u
  JOIN rol r ON r.id_rol = u.id_rol
  WHERE u.username='auditor.demo' AND r.nombre IN ('AUDITOR','SUPERVISOR') AND u.estado='ACTIVO';
  exigir(supervisor IS NOT NULL, 'Falta un supervisor activo.');

  SELECT COUNT(*) INTO n
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$')
    AND estado = 'ACTIVA';
  exigir(n = 20, 'Se requieren las 20 estaciones activas.');

  SELECT t.id_tanque, t.id_estacion, t.id_combustible,
         t.capacidad, t.stock_inicial
  BULK COLLECT INTO tanques, estaciones, productos, capacidad, stock
  FROM tanque t
  JOIN estacion_servicio e ON e.id_estacion = t.id_estacion
  WHERE REGEXP_LIKE(e.codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$')
    AND e.estado = 'ACTIVA'
    AND t.codigo IN ('SIM-T-GAS', 'SIM-T-DIE')
    AND t.id_combustible IN (gas, diesel)
    AND t.fecha_inicio = CAST(ini AS TIMESTAMP)
  ORDER BY t.id_tanque;
  exigir(tanques.COUNT = 40, 'Faltan los 40 tanques del script de estaciones.');

  FOR i IN 1 .. tanques.COUNT LOOP
    pos_tanque(TO_CHAR(tanques(i))) := i;

    SELECT (SELECT COUNT(*) FROM recepcion_combustible r
            WHERE r.id_tanque = tanques(i))
         + (SELECT COUNT(*) FROM medicion_tanque m
            WHERE m.id_tanque = tanques(i))
         + (SELECT COUNT(*) FROM ajuste_inventario a
            WHERE a.id_tanque = tanques(i))
    INTO n
    FROM dual;

    exigir(n = 0, 'Hay movimientos previos en un tanque del lote.');
  END LOOP;

  SELECT s.id_surtidor,s.id_tanque,s.id_combustible,operador,s.id_estacion
  BULK COLLECT INTO bocas,btanques,bcomb,operadores,bestaciones
  FROM surtidor s JOIN tanque t ON t.id_tanque=s.id_tanque
  JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
  WHERE t.codigo IN ('SIM-T-GAS','SIM-T-DIE') AND s.estado='ACTIVO'
   AND REGEXP_LIKE(e.codigo_anh,'^ANH-FICT-(00[1-9]|01[0-9]|020)$')
  ORDER BY e.codigo_anh,s.id_surtidor;
  exigir(bocas.COUNT=80,'Se requieren 80 surtidores del lote.');

  SELECT v.id_vehiculo, rr.id_persona, vc.id_combustible,
         vc.capacidad_lt, rr.id_registro_ruat
  BULK COLLECT INTO vehs, personas, combust, caps, ruats
  FROM vehiculo v
  JOIN vehiculo_combustible vc ON vc.id_vehiculo = v.id_vehiculo
  JOIN registro_ruat rr ON rr.id_vehiculo = v.id_vehiculo
  JOIN persona p ON p.id_persona = rr.id_persona
  WHERE v.nro_chasis LIKE 'SIM26-V-%'
    AND v.estado = 'ACTIVO'
    AND p.ci LIKE 'SIM-%'
    AND rr.fecha_inicio <= ini
    AND (rr.fecha_fin IS NULL OR rr.fecha_fin >= fin)
    AND vc.id_combustible IN (gas, diesel)
  ORDER BY v.id_vehiculo;
  exigir(vehs.COUNT = 1500, 'Se requieren los 1500 vehiculos con titular y combustible.');

  INSERT INTO entidad (nombre, tipo)
  VALUES ('Proveedor laboratorio H26', 'PROVEEDOR')
  RETURNING id_entidad INTO proveedor;

  INSERT INTO tipo_periodo (nombre, dias)
  VALUES ('DIARIO_H26', 1)
  RETURNING id_tipo_periodo INTO periodo;

  INSERT INTO tipo_tarifa (codigo, descripcion)
  VALUES ('H26_GENERAL', 'Tarifa de prueba')
  RETURNING id_tipo_tarifa INTO tarifa;

  INSERT INTO tipo_tarifa (codigo, descripcion)
  VALUES ('H26_BENEFICIO', 'Tarifa de prueba con beneficio simulado')
  RETURNING id_tipo_tarifa INTO tarifa_ben;

  SELECT id_tipo_regla INTO tipo_reg FROM tipo_regla WHERE codigo='CAPACIDAD_TANQUE';

  INSERT INTO regla (
    id_tipo_regla, valor_limite, tipo_limite, accion, descripcion,
    vigente_desde, vigente_hasta, id_usuario_crea
  )
  VALUES (
    tipo_reg, 100, 'INDIVIDUAL', 'GENERAR_ALERTA', 'H26: exceso de capacidad',
    ini, fin, admin_id
  )
  RETURNING id_regla INTO regla_cap;

  INSERT INTO regla_combustible (id_regla, id_combustible)
  VALUES (regla_cap, gas);
  INSERT INTO regla_combustible (id_regla, id_combustible)
  VALUES (regla_cap, diesel);

  FOR r IN (SELECT 'LIMITE_VOLUMEN' codigo,100 limite FROM dual UNION ALL
            SELECT 'LIMITE_FRECUENCIA',1 FROM dual UNION ALL
            SELECT 'CONSUMO_ESPERADO',50 FROM dual UNION ALL
            SELECT 'CONCENTRACION_PROPIETARIO',150 FROM dual) LOOP
    INSERT INTO regla(id_tipo_regla,id_tipo_periodo,valor_limite,tipo_limite,accion,
      descripcion,vigente_desde,vigente_hasta,id_usuario_crea)
    VALUES((SELECT id_tipo_regla FROM tipo_regla WHERE codigo=r.codigo),periodo,r.limite,
      'INDIVIDUAL','GENERAR_ALERTA','H26: '||r.codigo,ini,fin,admin_id);
  END LOOP;

  INSERT INTO entidad (nombre, tipo)
  VALUES ('Referencia monetaria H26', 'DATOS')
  RETURNING id_entidad INTO id_mon;

  INSERT INTO tipo_cambio (id_entidad, fecha, valor_bs_usd)
  SELECT id_mon, ini + LEVEL - 1, 7
  FROM dual CONNECT BY LEVEL <= 183;

  -- Marcadores de prueba: no contienen datos biometricos.
  INSERT INTO huella_digital (id_persona, plantilla_hash, fecha_registro, estado)
  SELECT p.id_persona, RAWTOHEX(STANDARD_HASH('SIN-BIOMETRIA:' || p.ci, 'SHA256')),
         DATE '2026-05-31', 'ACTIVA'
  FROM persona p
  WHERE p.ci LIKE 'SIM-%'
    AND NOT EXISTS (
      SELECT 1 FROM huella_digital h WHERE h.id_persona = p.id_persona
    );

  INSERT INTO tiempo_viaje (
    id_origen, id_destino, distancia_km, tiempo_min_minutos, fecha_actualizacion
  )
  SELECT x.id_municipio, y.id_municipio, 14, 35, ini
  FROM municipio x CROSS JOIN municipio y
  WHERE (x.nombre = 'Cochabamba' AND y.nombre = 'Quillacollo')
     OR (y.nombre = 'Cochabamba' AND x.nombre = 'Quillacollo');

  INSERT INTO referencia_consumo (
    id_tipo_vehiculo, id_tipo_uso, id_combustible,
    cilindrada_desde, cilindrada_hasta, cantidad_esperada,
    periodo_minutos, vigente_desde, vigente_hasta, metodologia
  )
  SELECT f.id_tipo_vehiculo, v.id_tipo_uso, f.id_combustible,
         MIN(f.cilindrada_cc), MAX(f.cilindrada_cc),
         ROUND(AVG(f.capacidad_tanque_lt) * 0.45, 2),
         1440, ini, fin, 'H26: referencia simulada; no es consumo medido'
  FROM vehiculo v
  JOIN ficha_aduana f ON f.id_ficha = v.id_ficha
  WHERE v.nro_chasis LIKE 'SIM26-V-%'
  GROUP BY f.id_tipo_vehiculo, v.id_tipo_uso, f.id_combustible;

  -- Semilla fija para poder repetir la prueba sin imponer horarios fijos.
  DBMS_RANDOM.SEED(20261210);

  FOR i IN 1 .. vehs.COUNT LOOP
    IF DBMS_RANDOM.VALUE < 0.20 THEN
      INSERT INTO registro_beneficio (
        id_registro_ruat, estado, fecha_inicio, fecha_fin, motivo
      )
      VALUES (ruats(i), 'HABILITADO', ini, fin, 'Elegibilidad simulada H26')
      RETURNING id_beneficio INTO id_ben;
      beneficio(TO_CHAR(vehs(i))) := id_ben;
    END IF;

    clave := TO_CHAR(personas(i)) || ':' || TO_CHAR(combust(i));
    IF NOT permisos.EXISTS(clave) THEN
      INSERT INTO permiso_bidon (
        id_persona, id_combustible, id_entidad, id_tipo_periodo,
        motivo, cantidad_maxima, fecha_inicio, fecha_fin, estado
      )
      VALUES (
        personas(i), combust(i), proveedor, periodo, 'Permiso ficticio H26',
        40, ini, fin, 'VIGENTE'
      )
      RETURNING id_permiso INTO id_perm;
      permisos(clave) := id_perm;
    END IF;
  END LOOP;

  FOR mes IN 0 .. 5 LOOP
    FOR k IN 1 .. 2 LOOP
      c := CASE k WHEN 1 THEN gas ELSE diesel END;
      FOR t IN 1 .. 2 LOOP
        id_tar := CASE t WHEN 1 THEN tarifa ELSE tarifa_ben END;
        tasa := ROUND(
          (CASE k WHEN 1 THEN 8.10 ELSE 9.30 END)
          + DBMS_RANDOM.VALUE(-0.20, 0.21) - (t - 1) * 1.15, 2
        );

        INSERT INTO precio_combustible (
          id_combustible, id_tipo_tarifa, precio_bs, vigente_desde, vigente_hasta
        )
        VALUES (
          c, id_tar, tasa, ADD_MONTHS(ini, mes), ADD_MONTHS(ini, mes + 1)
        )
        RETURNING id_precio INTO id_precio;

        clave := TO_CHAR(c) || ':' || TO_CHAR(id_tar) || ':' || TO_CHAR(mes + 6);
        px(clave) := id_precio;
        pu(clave) := tasa;
      END LOOP;
    END LOOP;
  END LOOP;

  -- Sortea dia y segundo. Luego ordena para calcular el saldo cronologico.
  -- La fraccion de segundo evita empates sin fijar intervalos entre cargas.
  SELECT instante BULK COLLECT INTO segs
  FROM (
    SELECT TRUNC(DBMS_RANDOM.VALUE(0, 183)) * 86400
         + 21600 + TRUNC(DBMS_RANDOM.VALUE(0, 61200))
         + LEVEL / 100000 AS instante
    FROM dual CONNECT BY LEVEL <= 50000
  )
  ORDER BY instante;

  FOR i IN 1 .. segs.COUNT LOOP
    IF MOD(i,1000)=0 THEN DBMS_APPLICATION_INFO.SET_ACTION(TO_CHAR(i)||'/50000'); END IF;
    segundos := segs(i);
    dia := FLOOR(segundos / 86400);

    WHILE cierre < dia LOOP
      cerrar_dia(cierre);
      cierre := cierre + 1;
    END LOOP;

    fh := CAST(ini AS TIMESTAMP) + NUMTODSINTERVAL(segundos, 'SECOND');
    SELECT id_estacion INTO estacion_dia FROM estacion_servicio
    WHERE codigo_anh='ANH-FICT-'||TO_CHAR(TRUNC(dia*20/183)+1,'FM000');
    IF ultimo_turno<>estacion_dia THEN
      INSERT INTO auditoria(id_usuario,tabla,operacion,id_registro,valor_anterior,valor_nuevo,fecha_hora)
      VALUES(admin_id,'USUARIO_SISTEMA','UPDATE',TO_CHAR(operador),
        CASE WHEN ultimo_turno=-1 THEN NULL ELSE 'ESTACION:'||TO_CHAR(ultimo_turno) END,
        'ESTACION:'||TO_CHAR(estacion_dia),fh-NUMTODSINTERVAL(0.0000001,'SECOND'));
      ultimo_turno:=estacion_dia;
    END IF;


    -- El titular se obtiene del vehiculo; no se generan personas nuevas.
    intentos := 0;
    LOOP
      idx := azar(1, vehs.COUNT);
      clave := TO_CHAR(vehs(idx));

      EXIT WHEN NOT ult_carga.EXISTS(clave);
      EXIT WHEN segundos - ult_carga(clave) >= 43200;

      intentos := intentos + 1;
      exigir(intentos < 300, 'No se encontro un vehiculo disponible.');
    END LOOP;
    ult_carga(clave) := segundos;
    c := combust(idx);

    intentos := 0;
    LOOP
      b := azar(1, bocas.COUNT);

      EXIT WHEN bcomb(b) = c AND bestaciones(b)=estacion_dia
        AND pos_tanque.EXISTS(TO_CHAR(btanques(b)));

      intentos := intentos + 1;
      exigir(intentos < 3000, 'Falta un surtidor compatible.');
    END LOOP;
    j := pos_tanque(TO_CHAR(btanques(b)));

    parte := DBMS_RANDOM.VALUE;
    clave_bidon := TO_CHAR(personas(idx)) || ':' || TO_CHAR(c) || ':' || TO_CHAR(dia);

    IF NOT bidon_diario.EXISTS(clave_bidon) THEN
      bidon_diario(clave_bidon) := 0;
    END IF;

    es_bidon := parte < 0.004 AND bidon_diario(clave_bidon) < 2;
    anomala := parte >= 0.004 AND parte < 0.014;
    id_ben := NULL;
    id_tar := tarifa;
    clase := 'CARGA_VEHICULAR';
    estado_tx := 'APROBADA';
    despacho := 'DESPACHADA';

    IF es_bidon THEN
      litros := ROUND(DBMS_RANDOM.VALUE(3, 20), 2);
      id_perm := permisos(TO_CHAR(personas(idx)) || ':' || TO_CHAR(c));
      clase := 'COMPRA_BIDON';
      bidones := bidones + 1;
      bidon_diario(clave_bidon) := bidon_diario(clave_bidon) + 1;

    ELSIF anomala THEN
      litros := ROUND(caps(idx) + DBMS_RANDOM.VALUE(0.50, caps(idx) * 0.18 + 1), 2);
      estado_tx := 'OBSERVADA';
      despacho := 'NO_DESPACHADA';
      retenidas := retenidas + 1;

    ELSE
      q := DBMS_RANDOM.VALUE;
      IF q < 0.08 THEN
        litros := caps(idx);
        llenos := llenos + 1;
      ELSIF q < 0.29 THEN
        litros := ROUND(caps(idx) * DBMS_RANDOM.VALUE(0.79, 0.99), 2);
      ELSE
        litros := ROUND(caps(idx) * DBMS_RANDOM.VALUE(0.08, 0.79), 2);
        parciales := parciales + 1;
      END IF;

      normales := normales + 1;

      IF beneficio.EXISTS(TO_CHAR(vehs(idx))) THEN
        id_ben := beneficio(TO_CHAR(vehs(idx)));
        id_tar := tarifa_ben;
      END IF;
    END IF;

    -- Solo los despachos afectan el inventario.
    IF NOT anomala THEN
      IF stock(j) - litros < capacidad(j) * 0.18 THEN
        reponer(j, fh - NUMTODSINTERVAL(0.000001, 'SECOND'));
      END IF;

      exigir(stock(j) >= litros, 'Stock insuficiente para el despacho.');
      stock(j) := ROUND(stock(j) - litros, 2);
    END IF;

    clave := TO_CHAR(c) || ':' || TO_CHAR(id_tar) || ':'
             || TO_CHAR(EXTRACT(MONTH FROM fh));
    precio := pu(clave);
    id_precio := px(clave);

    INSERT INTO transaccion (
      id_combustible, id_surtidor, id_persona, id_usuario,
      tipo_transaccion, fecha_hora, estado, estado_despacho
    )
    VALUES (
      c, bocas(b), personas(idx), operadores(b),
      clase, fh, estado_tx, despacho
    )
    RETURNING id_transaccion INTO tx;

    IF es_bidon THEN
      INSERT INTO compra_bidon (
        id_transaccion, id_permiso, nro_bidones, capacidad_bidon_lt
      )
      VALUES (tx, id_perm, 1, litros);
    ELSE
      INSERT INTO carga_vehicular (id_transaccion, id_vehiculo, id_beneficio)
      VALUES (tx, vehs(idx), id_ben);
    END IF;

    INSERT INTO detalle_transaccion (
      id_transaccion, id_combustible, id_tipo_tarifa, id_precio,
      cantidad, precio_unitario_bs, monto_bs, id_regla
    )
    VALUES (
      tx, c, id_tar, id_precio, litros, precio, ROUND(litros * precio, 2),
      CASE WHEN estado_tx = 'OBSERVADA' THEN regla_cap END
    );

    IF anomala THEN
      INSERT INTO alerta (
        id_regla, id_transaccion, id_vehiculo, fecha, nivel, detalle, estado,
        valor_observado, valor_umbral_aplicado, id_unidad_evaluacion,
        clave_deteccion, origen_evidencia
      )
      SELECT regla_cap, tx, x.id_vehiculo, fh,
             CASE WHEN d.cantidad<=x.capacidad_aplicada_lt*1.10 THEN 'BAJA'
                  WHEN d.cantidad<=x.capacidad_aplicada_lt*1.25 THEN 'MEDIA'
                  WHEN d.cantidad<=x.capacidad_aplicada_lt*1.50 THEN 'ALTA'
                  ELSE 'CRITICA' END,
             'H26: exceso registrado; no despachado', 'PENDIENTE',
             d.cantidad, x.capacidad_aplicada_lt, litro,
             'H26-CAP-' || TO_CHAR(tx), 'CALCULADA'
      FROM carga_vehicular x
      JOIN detalle_transaccion d ON d.id_transaccion = x.id_transaccion
      WHERE x.id_transaccion = tx
        AND d.cantidad > x.capacidad_aplicada_lt;

      exigir(SQL%ROWCOUNT = 1, 'La alerta no coincide con la capacidad registrada.');
      INSERT INTO alerta_operacion(id_alerta,id_transaccion)
      SELECT id_alerta,tx FROM alerta WHERE clave_deteccion='H26-CAP-'||TO_CHAR(tx);
    ELSIF NOT es_bidon THEN
      evaluar_alertas_venta(tx,generadas);
      alertas_motor:=alertas_motor+generadas;
    END IF;
  END LOOP;

  WHILE cierre < 183 LOOP
    cerrar_dia(cierre);
    cierre := cierre + 1;
  END LOOP;

  SELECT COUNT(*) INTO n
  FROM transaccion
  WHERE fecha_hora >= ini AND fecha_hora < fin;
  exigir(n = total AND normales + retenidas + bidones = total,
         'No cuadran las 50000 operaciones.');

  SELECT COUNT(DISTINCT TRUNC(CAST(fecha_hora AS DATE))) INTO n
  FROM transaccion;
  exigir(n = 183, 'Hay un dia sin operaciones.');

  SELECT COUNT(*) INTO n
  FROM transaccion t
  JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion
  JOIN carga_vehicular x ON x.id_transaccion = t.id_transaccion
  JOIN surtidor s ON s.id_surtidor = t.id_surtidor
  JOIN usuario_sistema u ON u.id_usuario = t.id_usuario
  WHERE t.estado = 'APROBADA'
    AND t.estado_despacho = 'DESPACHADA'
    AND d.cantidad <= x.capacidad_aplicada_lt
    AND s.id_combustible = d.id_combustible
    AND u.id_usuario=operador
    AND s.id_estacion=(SELECT TO_NUMBER(SUBSTR(a.valor_nuevo,10)) FROM auditoria a
      WHERE a.tabla='USUARIO_SISTEMA' AND a.id_registro=TO_CHAR(operador)
       AND a.valor_nuevo LIKE 'ESTACION:%' AND a.fecha_hora<=t.fecha_hora
      ORDER BY a.fecha_hora DESC FETCH FIRST 1 ROW ONLY)
    AND EXISTS (
      SELECT 1
      FROM registro_ruat rr
      WHERE rr.id_vehiculo = x.id_vehiculo
        AND rr.id_persona = t.id_persona
        AND rr.fecha_inicio <= t.fecha_hora
        AND (rr.fecha_fin IS NULL OR rr.fecha_fin > t.fecha_hora)
    );
  exigir(n = normales AND n >= 10000 AND llenos > 0 AND parciales > 0,
         'Cargas normales incompletas.');

  SELECT COUNT(*) INTO n FROM alerta WHERE clave_deteccion LIKE 'H26-CAP-%';
  exigir(n = retenidas AND n > 0, 'Faltan alertas de exceso.');

  SELECT COUNT(*) INTO n FROM compra_bidon;
  exigir(n = bidones AND n > 0, 'Faltan operaciones con bidon.');

  -- Saldo inicial + recepciones + ajustes - despachos = cierre.
  FOR i IN 1 .. tanques.COUNT LOOP
    SELECT stock_inicial INTO base
    FROM tanque WHERE id_tanque = tanques(i);

    SELECT NVL(SUM(cantidad), 0) INTO entradas
    FROM recepcion_combustible WHERE id_tanque = tanques(i);

    SELECT NVL(SUM(cantidad), 0) INTO ajustes
    FROM ajuste_inventario WHERE id_tanque = tanques(i);

    SELECT NVL(SUM(d.cantidad), 0) INTO salidas
    FROM transaccion t
    JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion
    JOIN surtidor s ON s.id_surtidor = t.id_surtidor
    WHERE s.id_tanque = tanques(i)
      AND t.estado_despacho = 'DESPACHADA';

    SELECT cantidad INTO lectura
    FROM medicion_tanque
    WHERE id_tanque = tanques(i)
      AND fecha_hora = CAST(fin - 1 AS TIMESTAMP)
                       + NUMTODSINTERVAL(86399,'SECOND');

    exigir(
      lectura = ROUND(base + entradas + ajustes - salidas, 2)
      AND lectura BETWEEN 0 AND capacidad(i),
      'Saldo final inconsistente en tanque ' || tanques(i)
    );
  END LOOP;

  INSERT INTO auditoria (
    id_usuario, tabla, operacion, id_registro, valor_nuevo, fecha_hora
  )
  VALUES (
    supervisor, 'TRANSACCION', 'INSERT', 'H26',
    'Lote historico sintetico de 50000 operaciones',
    CAST(fin AS TIMESTAMP) - NUMTODSINTERVAL(0.5, 'SECOND')
  );

  DBMS_OUTPUT.PUT_LINE('Alertas del motor PL/SQL: '||alertas_motor);
  DBMS_OUTPUT.PUT_LINE('Cargas normales verificadas: ' || normales);
  DBMS_OUTPUT.PUT_LINE('Llenas: ' || llenos || '; parciales: ' || parciales);
  DBMS_OUTPUT.PUT_LINE(
    'Bidones: ' || bidones || '; retenidas: ' || retenidas
    || '; recepciones: ' || entregas
  );
END;
/

SET CONSTRAINTS ALL IMMEDIATE;

DECLARE
  n NUMBER;
  v_tablas SYS.ODCIVARCHAR2LIST := SYS.ODCIVARCHAR2LIST(
    'UNIDAD_MEDIDA', 'ENTIDAD', 'MARCA', 'DEPARTAMENTO',
    'TIPO_PERIODO', 'TIPO_REGLA', 'TIPO_TARIFA', 'TIPO_VEHICULO',
    'TIPO_USO', 'ROL', 'PERSONA', 'MUNICIPIO', 'COMBUSTIBLE',
    'ESTACION_SERVICIO', 'TANQUE', 'MEDICION_TANQUE',
    'AJUSTE_INVENTARIO', 'SURTIDOR', 'FICHA_ADUANA', 'VEHICULO',
    'VEHICULO_COMBUSTIBLE', 'REGISTRO_RUAT', 'REGISTRO_BENEFICIO',
    'HUELLA_DIGITAL', 'USUARIO_SISTEMA', 'REGLA', 'REGLA_COMBUSTIBLE',
    'TIPO_CAMBIO', 'PRECIO_COMBUSTIBLE', 'TRANSACCION',
    'DETALLE_TRANSACCION', 'PERMISO_BIDON', 'RECEPCION_COMBUSTIBLE',
    'REFERENCIA_CONSUMO', 'ALERTA', 'CARGA_VEHICULAR', 'COMPRA_BIDON',
    'AUDITORIA', 'TIEMPO_VIAJE', 'HISTORIAL_ALERTA', 'VERSION_ESQUEMA', 'ALERTA_OPERACION'
  );
BEGIN
  FOR i IN 1 .. v_tablas.COUNT LOOP
    EXECUTE IMMEDIATE
      'SELECT COUNT(*) FROM ' || v_tablas(i) || ' WHERE ROWNUM = 1'
      INTO n;

    IF n = 0 THEN
      RAISE_APPLICATION_ERROR(-20701, 'Tabla sin filas: ' || v_tablas(i));
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Cobertura verificada: ' || v_tablas.COUNT || ' tablas con filas.');
END;
/

COMMIT;
BEGIN DBMS_APPLICATION_INFO.SET_MODULE(NULL,NULL); END;
/
PROMPT HISTORIAL H26 CONFIRMADO

SELECT TO_CHAR(t.fecha_hora, 'YYYY-MM') AS mes,
       c.nombre AS combustible,
       COUNT(*) AS operaciones,
       COUNT(DISTINCT d.cantidad) AS volumenes_distintos,
       SUM(CASE WHEN t.estado_despacho = 'DESPACHADA'
                THEN d.cantidad ELSE 0 END) AS litros_despachados
FROM transaccion t
JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion
JOIN combustible c ON c.id_combustible = d.id_combustible
GROUP BY TO_CHAR(t.fecha_hora, 'YYYY-MM'), c.nombre
ORDER BY mes, combustible;