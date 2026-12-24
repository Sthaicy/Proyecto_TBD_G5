-- Historial sintetico coherente: junio a noviembre de 2026.
-- 1000 titulares NO son 1000 cuentas web. Las 20 estaciones operan los 183 dias.
-- Reutiliza el generador por bucles del proyecto; no ejecuta datos DEF.
-- Base historica: 13_historial_aleatorio_2026.sql (Git f6522e3), integrada en este archivo.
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
  destinos nums;
  sedes nums;
  municipios nums;
  orden_vehiculo mapa;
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
  bestaciones nums;
  operador NUMBER;
  admin_id NUMBER;
  rol_operador NUMBER;
  persona_operador NUMBER;
  turno_operador NUMBER;
  operadores_sede mapa;
  sede PLS_INTEGER;
  hogar PLS_INTEGER;
  contador PLS_INTEGER;
  generadas NUMBER;
  alertas_motor NUMBER:=0;

  pos_tanque mapa;
  ult_carga mapa;
  beneficio mapa;
  cobertura_diaria mapa;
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
  huella_ok NUMBER;
  limite_semana NUMBER;
  litros_sub NUMBER;
  litros_normal NUMBER;
  usado_semana mapa;
  semana_clave VARCHAR2(100);
  vehiculo_nuevo BOOLEAN;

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
  SELECT id_rol INTO rol_operador FROM usuario_sistema
  WHERE username='operador.cbba' AND estado='ACTIVO';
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

  SELECT id_estacion,id_municipio BULK COLLECT INTO sedes,municipios
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh,'^ANH-FICT-(00[1-9]|01[0-9]|020)$')
  ORDER BY codigo_anh;

  -- Dos turnos sinteticos por sede: 06:00-14:00 y 14:00-23:00.
  -- Son identidades de personal del historial, NO nuevas credenciales de prueba.
  -- Se conservan inactivas al publicar el lote: no habilitan acceso a la web.
  FOR e IN 1 .. sedes.COUNT LOOP
    orden_vehiculo(TO_CHAR(e)):=0;
    FOR turno IN 1 .. 2 LOOP
      INSERT INTO persona(ci,nombres,apellidos)
      VALUES('SIMOP-'||TO_CHAR(e,'FM000')||'-'||turno,
        'Operador sintetico '||TO_CHAR(e,'FM000'), 'Turno '||turno)
      RETURNING id_persona INTO persona_operador;
      INSERT INTO usuario_sistema(id_persona,id_rol,id_estacion,username,password_hash,estado,fecha_creacion)
      VALUES(persona_operador,rol_operador,sedes(e),
        'historico.op.'||TO_CHAR(e,'FM000')||'.'||turno,
        '!HISTORICO_SIN_ACCESO!', 'INACTIVO',ini-1)
      RETURNING id_usuario INTO operador;
      operadores_sede(TO_CHAR(sedes(e))||':'||turno):=operador;
    END LOOP;
  END LOOP;

  SELECT s.id_surtidor,s.id_tanque,s.id_combustible,s.id_estacion
  BULK COLLECT INTO bocas,btanques,bcomb,bestaciones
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

  SELECT id_tipo_tarifa INTO tarifa FROM tipo_tarifa WHERE codigo='INTERNACIONAL';

  SELECT id_tipo_tarifa INTO tarifa_ben FROM tipo_tarifa WHERE codigo='SUBVENCIONADO';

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
            SELECT 'CONCENTRACION_PROPIETARIO',150 FROM dual UNION ALL
            SELECT 'CAPACIDAD_ACUMULADA',200 FROM dual UNION ALL SELECT 'GEOLOCALIZACION',1 FROM dual) LOOP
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

  -- Aproximacion de laboratorio entre centros municipales, NO rutas oficiales.
  -- Distancia equirectangular local * 1.3 y velocidad media simulada de 30 km/h.
  -- Ambos sentidos; nunca se fabrican coordenadas precisas de estaciones.
  INSERT INTO tiempo_viaje (
    id_origen,id_destino,distancia_km,tiempo_min_minutos,fecha_actualizacion
  )
  SELECT id_origen,id_destino,ROUND(km,2),CEIL(km/30*60+5),ini FROM (
    SELECT x.id_municipio id_origen,y.id_municipio id_destino,
      111.32*SQRT(POWER(x.latitud-y.latitud,2)+
        POWER((x.longitud-y.longitud)*COS((x.latitud+y.latitud)/2*ACOS(-1)/180),2))*1.3 km
    FROM municipio x CROSS JOIN municipio y
    WHERE x.id_municipio<>y.id_municipio
      AND x.id_municipio IN (SELECT id_municipio FROM estacion_servicio WHERE codigo_anh LIKE 'ANH-FICT-%')
      AND y.id_municipio IN (SELECT id_municipio FROM estacion_servicio WHERE codigo_anh LIKE 'ANH-FICT-%')
  );

  -- 20 * 19 = 380 referencias dirigidas; incluyen estaciones del mismo municipio.
  -- Parametros SINTETICOS: distancia local aproximada * 1.3, 30/70 km/h y margen fijo de 3 minutos.
  INSERT INTO referencia_trayecto(id_estacion_origen,id_estacion_destino,distancia_km,
    tiempo_min_minutos,vigente_desde,origen_dato,metodologia)
  SELECT origen,destino,ROUND(km,3),ROUND(km/CASE WHEN km>50 THEN 70 ELSE 30 END*60+3,3),ini,'SIMULADA',
    'H26: distancia entre puntos simulados * 1.3 / 30 km/h local o 70 km/h interurbano + 3 min; NO tiempo de ruta oficial'
  FROM (
    SELECT x.id_estacion origen,y.id_estacion destino,
     111.32*SQRT(POWER(x.latitud-y.latitud,2)+POWER((x.longitud-y.longitud)*
       COS((x.latitud+y.latitud)/2*ACOS(-1)/180),2))*1.3 km
    FROM estacion_servicio x CROSS JOIN estacion_servicio y
    WHERE x.id_estacion<>y.id_estacion AND x.codigo_anh LIKE 'ANH-FICT-%' AND y.codigo_anh LIKE 'ANH-FICT-%'
  );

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
    IF TRUE THEN
      INSERT INTO registro_beneficio (
        id_registro_ruat, estado, fecha_inicio, fecha_fin, motivo
      )
      VALUES (ruats(i), 'HABILITADO', ini, fin, 'Elegibilidad simulada H26')
      RETURNING id_beneficio INTO id_ben;
      beneficio(TO_CHAR(vehs(i))) := id_ben;
    END IF;

  END LOOP;

  FOR mes IN 0 .. 5 LOOP
    FOR k IN 1 .. 2 LOOP
      c:=CASE k WHEN 1 THEN gas ELSE diesel END;
      FOR t IN 1 .. 2 LOOP
        id_tar:=CASE t WHEN 1 THEN tarifa ELSE tarifa_ben END;
        tasa:=CASE k WHEN 1 THEN 8.10 ELSE 9.30 END;
        IF t=2 THEN tasa:=CASE k WHEN 1 THEN 3.74 ELSE 3.72 END; END IF;
        INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde,vigente_hasta)
        VALUES(c,id_tar,tasa,ADD_MONTHS(ini,mes),ADD_MONTHS(ini,mes+1)) RETURNING id_precio INTO id_precio;
        clave:=TO_CHAR(c)||':'||TO_CHAR(id_tar)||':'||TO_CHAR(mes+6);
        px(clave):=id_precio; pu(clave):=tasa;
      END LOOP;
    END LOOP;
  END LOOP;

  -- Al menos una venta por estacion y dia; las restantes siguen demanda aleatoria.
  SELECT instante,sede BULK COLLECT INTO segs,destinos FROM (
    SELECT d*86400+CASE WHEN franja<0.35 THEN 21600+TRUNC(hora*14400)
      WHEN franja<0.75 THEN 57600+TRUNC(hora*25200)
      ELSE 36000+TRUNC(hora*21600) END+numero/100000 instante,sede
    FROM(SELECT LEVEL numero,
      CASE WHEN LEVEL<=183*20 THEN MOD(LEVEL-1,183) ELSE TRUNC(DBMS_RANDOM.VALUE(0,183)) END d,
      CASE WHEN LEVEL<=183*20 THEN TRUNC((LEVEL-1)/183)+1 ELSE TRUNC(DBMS_RANDOM.VALUE(1,21)) END sede,
      DBMS_RANDOM.VALUE franja,DBMS_RANDOM.VALUE hora FROM dual CONNECT BY LEVEL<=total)
  ) ORDER BY instante;

  FOR i IN 1 .. segs.COUNT LOOP
    IF MOD(i,1000)=0 THEN DBMS_APPLICATION_INFO.SET_ACTION(TO_CHAR(i)||'/50000'); END IF;
    segundos:=segs(i); dia:=FLOOR(segundos/86400); sede:=destinos(i);
    WHILE cierre<dia LOOP cerrar_dia(cierre); cierre:=cierre+1; END LOOP;
    fh:=CAST(ini AS TIMESTAMP)+NUMTODSINTERVAL(segundos,'SECOND');
    turno_operador:=CASE WHEN EXTRACT(HOUR FROM fh)<14 THEN 1 ELSE 2 END;
    operador:=operadores_sede(TO_CHAR(sedes(sede))||':'||turno_operador);
    contador:=orden_vehiculo(TO_CHAR(sede)); orden_vehiculo(TO_CHAR(sede)):=contador+1;
    intentos:=0;
    LOOP
      hogar:=sede;
      IF contador<75 AND intentos=0 THEN
        FOR candidato IN 0 .. 74 LOOP
          idx:=sede+20*candidato;
          EXIT WHEN NOT ult_carga.EXISTS(TO_CHAR(vehs(idx)));
        END LOOP;
      ELSE
        -- Una pequena fraccion visita otras sedes, incluso de otro departamento.
        IF DBMS_RANDOM.VALUE<0.05 THEN hogar:=azar(1,20); END IF;
        idx:=hogar+20*azar(0,74);
      END IF;
      clave:=TO_CHAR(vehs(idx));
      EXIT WHEN NOT ult_carga.EXISTS(clave);
      EXIT WHEN segundos-ult_carga(clave)>=43200
        OR(segundos-ult_carga(clave)>=1800 AND DBMS_RANDOM.VALUE<0.03);
      intentos:=intentos+1; exigir(intentos<3000,'No hay vehiculo disponible.');
    END LOOP;
    ult_carga(clave):=segundos; c:=combust(idx);
    intentos:=0;
    LOOP
      b:=azar(1,bocas.COUNT);
      EXIT WHEN bcomb(b)=c AND bestaciones(b)=sedes(sede);
      intentos:=intentos+1; exigir(intentos<3000,'Falta surtidor compatible.');
    END LOOP;
    j:=pos_tanque(TO_CHAR(btanques(b)));
    huella_ok:=CASE WHEN DBMS_RANDOM.VALUE<0.85 THEN 1 ELSE 0 END;
    id_ben:=beneficio(TO_CHAR(vehs(idx)));
    clase:='CARGA_VEHICULAR'; estado_tx:='APROBADA'; despacho:='DESPACHADA';
    q:=DBMS_RANDOM.VALUE;
    IF q<0.08 THEN litros:=caps(idx); llenos:=llenos+1;
    ELSIF q<0.29 THEN litros:=ROUND(caps(idx)*DBMS_RANDOM.VALUE(0.79,0.99),2);
    ELSE litros:=ROUND(caps(idx)*DBMS_RANDOM.VALUE(0.08,0.79),2); parciales:=parciales+1;
    END IF;
    normales:=normales+1;
    limite_semana:=fn_cupo_semanal(vehs(idx),c);
    semana_clave:=TO_CHAR(vehs(idx))||':'||TO_CHAR(TRUNC(CAST(fh AS DATE),'IW'),'YYYYMMDD');
    IF NOT usado_semana.EXISTS(semana_clave) THEN usado_semana(semana_clave):=0; END IF;
    litros_sub:=CASE WHEN huella_ok=1 THEN LEAST(litros,GREATEST(0,limite_semana-usado_semana(semana_clave))) ELSE 0 END;
    litros_normal:=litros-litros_sub;
    usado_semana(semana_clave):=usado_semana(semana_clave)+litros_sub;
    IF stock(j)-litros<capacidad(j)*0.18 THEN reponer(j,fh-NUMTODSINTERVAL(0.000001,'SECOND')); END IF;
    exigir(stock(j)>=litros,'Stock insuficiente.'); stock(j):=ROUND(stock(j)-litros,2);
    INSERT INTO transaccion(id_combustible,id_surtidor,id_persona,id_usuario,tipo_transaccion,
      fecha_hora,estado,estado_despacho,origen_registro,cobro_confirmado)
    VALUES(c,bocas(b),personas(idx),operador,clase,fh,estado_tx,despacho,'HISTORICO',1)
    RETURNING id_transaccion INTO tx;
    INSERT INTO carga_vehicular(id_transaccion,id_vehiculo,id_beneficio,huella_confirmada,cupo_semanal_aplicado)
    VALUES(tx,vehs(idx),CASE WHEN litros_sub>0 THEN id_ben END,huella_ok,limite_semana);
    FOR tramo IN 1 .. 2 LOOP
      q:=CASE tramo WHEN 1 THEN litros_sub ELSE litros_normal END;
      IF q>0 THEN
        id_tar:=CASE tramo WHEN 1 THEN tarifa_ben ELSE tarifa END;
        clave:=TO_CHAR(c)||':'||TO_CHAR(id_tar)||':'||TO_CHAR(EXTRACT(MONTH FROM fh));
        precio:=pu(clave); id_precio:=px(clave);
        INSERT INTO detalle_transaccion(id_transaccion,id_combustible,id_tipo_tarifa,id_precio,
          cantidad,precio_unitario_bs,monto_bs)
        VALUES(tx,c,id_tar,id_precio,q,precio,ROUND(q*precio,2));
      END IF;
    END LOOP;
    evaluar_alertas_venta(tx,generadas); alertas_motor:=alertas_motor+generadas;
  END LOOP;

  WHILE cierre < 183 LOOP
    cerrar_dia(cierre);
    cierre := cierre + 1;
  END LOOP;

  SELECT COUNT(*) INTO n
  FROM transaccion
  WHERE fecha_hora >= ini AND fecha_hora < fin;
  exigir(n = total AND normales = total,
         'No cuadran las 50000 operaciones.');

  SELECT COUNT(DISTINCT TRUNC(CAST(fecha_hora AS DATE))) INTO n
  FROM transaccion;
  exigir(n = 183, 'Hay un dia sin operaciones.');

  SELECT COUNT(DISTINCT t.id_transaccion) INTO n
  FROM transaccion t
  JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion
  JOIN carga_vehicular x ON x.id_transaccion = t.id_transaccion
  JOIN surtidor s ON s.id_surtidor = t.id_surtidor
  JOIN usuario_sistema u ON u.id_usuario = t.id_usuario
  WHERE t.estado = 'APROBADA'
    AND t.estado_despacho = 'DESPACHADA'
    AND d.cantidad <= x.capacidad_aplicada_lt
    AND s.id_combustible = d.id_combustible
    AND u.username LIKE 'historico.op.%'
    AND u.id_estacion=s.id_estacion
    AND SUBSTR(u.username,-1)=CASE WHEN EXTRACT(HOUR FROM t.fecha_hora)<14 THEN '1' ELSE '2' END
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
  DBMS_OUTPUT.PUT_LINE('Ventas fisicas verificadas: ' || normales);
  DBMS_OUTPUT.PUT_LINE('Llenas: ' || llenos || '; parciales: ' || parciales);
  DBMS_OUTPUT.PUT_LINE(
    'Recepciones de combustible: ' || entregas
  );
END;
/

SET CONSTRAINTS ALL IMMEDIATE;

-- Verificar tambien distribucion y operadores ANTES de confirmar las 50000 filas.
@@verificar_lote.sql
COMMIT;
BEGIN DBMS_APPLICATION_INFO.SET_MODULE(NULL,NULL); END;
/
PROMPT HISTORIAL H26 CONFIRMADO

SELECT TO_CHAR(t.fecha_hora, 'YYYY-MM') AS mes,
       c.nombre AS combustible,
       COUNT(DISTINCT t.id_transaccion) AS operaciones,
       COUNT(DISTINCT d.cantidad) AS volumenes_distintos,
       SUM(CASE WHEN t.estado_despacho = 'DESPACHADA'
                THEN d.cantidad ELSE 0 END) AS litros_despachados
FROM transaccion t
JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion
JOIN combustible c ON c.id_combustible = d.id_combustible
GROUP BY TO_CHAR(t.fecha_hora, 'YYYY-MM'), c.nombre
ORDER BY mes, combustible;
