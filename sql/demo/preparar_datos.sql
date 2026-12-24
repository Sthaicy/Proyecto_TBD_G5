-- Datos ADICIONALES y explícitamente sintéticos; no borra ni modifica históricos.
-- Conserva las cuatro cuentas, sus claves y la estación de operador.cbba.
-- Solo prepara catálogos, vehículos y stock aislados. Las reglas se crean en la UI.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET TIME_ZONE='-04:00';
DECLARE
 est NUMBER; est_origen NUMBER; mun NUMBER; otro NUMBER; uni NUMBER; comb NUMBER; tanque_id NUMBER;
 marca_id NUMBER; uso_id NUMBER; tarifa NUMBER; categoria NUMBER; ficha NUMBER;
 titular NUMBER; veh NUMBER; n NUMBER; ahora DATE:=CURRENT_DATE;
 PROCEDURE estacion_aux(p_est NUMBER) IS t NUMBER;
 BEGIN
  SELECT COUNT(*),MIN(id_tanque) INTO n,t FROM tanque WHERE id_estacion=p_est AND codigo='DEFENSA-GAS';
  IF n=0 THEN
   INSERT INTO tanque(id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio)
    VALUES(p_est,comb,'DEFENSA-GAS',10000,5000,ahora-2) RETURNING id_tanque INTO t;
  END IF;
  INSERT INTO surtidor(id_tanque,id_estacion,id_combustible,codigo,estado)
   SELECT t,p_est,comb,'DEFENSA-01','ACTIVO' FROM dual WHERE NOT EXISTS
    (SELECT 1 FROM surtidor WHERE id_estacion=p_est AND codigo='DEFENSA-01');
 END;
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20870,'Usar FUEL_APP en FREEPDB1.'); END IF;
 SELECT u.id_estacion,e.id_municipio INTO est,mun FROM usuario_sistema u
  JOIN estacion_servicio e ON e.id_estacion=u.id_estacion
  WHERE u.username='operador.cbba' AND u.estado='ACTIVO' AND e.estado='ACTIVA';
 SELECT MIN(id_municipio) INTO otro FROM municipio WHERE id_municipio<>mun;
 IF otro IS NULL THEN RAISE_APPLICATION_ERROR(-20870,'Se requieren dos municipios para el trayecto.'); END IF;
 SELECT MIN(id_unidad) INTO uni FROM unidad_medida WHERE simbolo='L';
 IF uni IS NULL THEN RAISE_APPLICATION_ERROR(-20870,'Falta la unidad L.'); END IF;
 INSERT INTO combustible(id_unidad,nombre,origen)
  SELECT uni,'DEMO_GASOLINA','SINTETICO' FROM dual WHERE NOT EXISTS
   (SELECT 1 FROM combustible WHERE nombre='DEMO_GASOLINA');
 SELECT id_combustible INTO comb FROM combustible WHERE nombre='DEMO_GASOLINA' AND id_unidad=uni;
 INSERT INTO marca(nombre) SELECT 'DEFENSA G5' FROM dual WHERE NOT EXISTS(SELECT 1 FROM marca WHERE nombre='DEFENSA G5');
 SELECT id_marca INTO marca_id FROM marca WHERE nombre='DEFENSA G5';
 INSERT INTO tipo_uso(nombre) SELECT 'DEFENSA G5' FROM dual WHERE NOT EXISTS(SELECT 1 FROM tipo_uso WHERE nombre='DEFENSA G5');
 SELECT id_tipo_uso INTO uso_id FROM tipo_uso WHERE nombre='DEFENSA G5';
 INSERT INTO tipo_periodo(nombre,dias) SELECT 'DEFENSA_24H',1 FROM dual WHERE NOT EXISTS
  (SELECT 1 FROM tipo_periodo WHERE nombre='DEFENSA_24H');
 INSERT INTO tipo_tarifa(codigo,descripcion) SELECT 'INTERNACIONAL','Tarifa sin subvención' FROM dual
  WHERE NOT EXISTS(SELECT 1 FROM tipo_tarifa WHERE codigo='INTERNACIONAL');
 INSERT INTO tipo_periodo(nombre,dias) SELECT 'DEFENSA_SEMANAL',7 FROM dual WHERE NOT EXISTS
  (SELECT 1 FROM tipo_periodo WHERE nombre='DEFENSA_SEMANAL');
 SELECT id_tipo_tarifa INTO tarifa FROM tipo_tarifa WHERE codigo='INTERNACIONAL';
 INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde)
  SELECT comb,tarifa,8,ahora-2 FROM dual WHERE NOT EXISTS
   (SELECT 1 FROM precio_combustible WHERE id_combustible=comb AND id_tipo_tarifa=tarifa);
 INSERT INTO tipo_tarifa(codigo,descripcion) SELECT 'SUBVENCIONADO','Tarifa sintética de demostración' FROM dual
  WHERE NOT EXISTS(SELECT 1 FROM tipo_tarifa WHERE codigo='SUBVENCIONADO');
 SELECT id_tipo_tarifa INTO tarifa FROM tipo_tarifa WHERE codigo='SUBVENCIONADO';
 INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde)
  SELECT comb,tarifa,4,ahora-2 FROM dual WHERE NOT EXISTS
   (SELECT 1 FROM precio_combustible WHERE id_combustible=comb AND id_tipo_tarifa=tarifa);
 estacion_aux(est);
 INSERT INTO estacion_servicio(codigo_anh,id_municipio,nombre,estado)
  SELECT 'DEF-ORIGEN',otro,'Origen sintético de trayecto DEFENSA','ACTIVA' FROM dual WHERE NOT EXISTS
   (SELECT 1 FROM estacion_servicio WHERE codigo_anh='DEF-ORIGEN');
 SELECT id_estacion INTO est_origen FROM estacion_servicio WHERE codigo_anh='DEF-ORIGEN';
 estacion_aux(est_origen);
 INSERT INTO referencia_trayecto(id_estacion_origen,id_estacion_destino,distancia_km,
  tiempo_min_minutos,vigente_desde,origen_dato,metodologia)
 SELECT est_origen,est,30,60,ahora-2,'SIMULADA','DEF: referencia explicita de laboratorio, no ruta verificada'
 FROM dual WHERE NOT EXISTS(SELECT 1 FROM referencia_trayecto
  WHERE id_estacion_origen=est_origen AND id_estacion_destino=est);
 -- No se alteran tiempos de viaje reales: solo se inserta si el par no existe.
 INSERT INTO tiempo_viaje(id_origen,id_destino,distancia_km,tiempo_min_minutos,fecha_actualizacion)
  SELECT otro,mun,30,60,ahora-2 FROM dual WHERE NOT EXISTS
   (SELECT 1 FROM tiempo_viaje WHERE id_origen=otro AND id_destino=mun);
 FOR caso IN (SELECT 'CAP' codigo FROM dual UNION ALL SELECT 'VOL' FROM dual UNION ALL
  SELECT 'FRE' FROM dual UNION ALL SELECT 'GEO' FROM dual UNION ALL SELECT 'MAX' FROM dual UNION ALL
  SELECT 'ACU' FROM dual UNION ALL SELECT 'ESP' FROM dual UNION ALL SELECT 'CON' FROM dual UNION ALL SELECT 'EST' FROM dual UNION ALL SELECT 'CUP' FROM dual) LOOP
  INSERT INTO tipo_vehiculo(nombre) SELECT 'DEF_'||caso.codigo FROM dual WHERE NOT EXISTS
   (SELECT 1 FROM tipo_vehiculo WHERE nombre='DEF_'||caso.codigo);
  SELECT id_tipo_vehiculo INTO categoria FROM tipo_vehiculo WHERE nombre='DEF_'||caso.codigo;
  INSERT INTO persona(ci,nombres,apellidos) SELECT 'DEF-'||caso.codigo,'Titular sintético',caso.codigo
   FROM dual WHERE NOT EXISTS(SELECT 1 FROM persona WHERE ci='DEF-'||caso.codigo);
  SELECT id_persona INTO titular FROM persona WHERE ci='DEF-'||caso.codigo;
  INSERT INTO huella_digital(id_persona,plantilla_hash,fecha_registro,estado)
  SELECT titular,'SIM-'||RAWTOHEX(SYS_GUID()),ahora-2,'ACTIVA' FROM dual WHERE NOT EXISTS
   (SELECT 1 FROM huella_digital WHERE id_persona=titular);
  SELECT COUNT(*),MIN(id_ficha) INTO n,ficha FROM ficha_aduana
   WHERE id_marca=marca_id AND modelo='DEF_'||caso.codigo;
  IF n=0 THEN
   INSERT INTO ficha_aduana(id_marca,id_tipo_vehiculo,id_combustible,modelo,anio_modelo,cilindrada_cc,capacidad_tanque_lt)
    VALUES(marca_id,categoria,comb,'DEF_'||caso.codigo,2026,1600,60) RETURNING id_ficha INTO ficha;
  END IF;
  FOR i IN 1..(CASE WHEN caso.codigo IN ('MAX','CON') THEN 2 ELSE 1 END) LOOP
   INSERT INTO vehiculo(id_ficha,id_tipo_uso,placa,nro_chasis,nro_motor,estado)
    SELECT ficha,uso_id,'DEF'||caso.codigo||i,'DEF-CH-'||caso.codigo||i,'DEF-MO-'||caso.codigo||i,'ACTIVO'
    FROM dual WHERE NOT EXISTS(SELECT 1 FROM vehiculo WHERE placa='DEF'||caso.codigo||i);
   SELECT id_vehiculo INTO veh FROM vehiculo WHERE placa='DEF'||caso.codigo||i;
   INSERT INTO vehiculo_combustible(id_vehiculo,id_combustible,capacidad_lt,origen_instalacion)
    SELECT veh,comb,60,'FABRICA' FROM dual WHERE NOT EXISTS
     (SELECT 1 FROM vehiculo_combustible WHERE id_vehiculo=veh AND id_combustible=comb);
   INSERT INTO registro_ruat(id_persona,id_vehiculo,nro_inscripcion,fecha_inicio)
    SELECT titular,veh,'DEF-RUAT-'||caso.codigo||i,ahora-2 FROM dual WHERE NOT EXISTS
     (SELECT 1 FROM registro_ruat WHERE id_vehiculo=veh);
  END LOOP;
  IF caso.codigo='CUP' THEN
   INSERT INTO registro_beneficio(id_registro_ruat,estado,fecha_inicio,motivo)
    SELECT id_registro_ruat,'HABILITADO',ahora-2,'DEFENSA: elegibilidad sintética para cupo' FROM registro_ruat
    WHERE id_vehiculo=veh AND NOT EXISTS(SELECT 1 FROM registro_beneficio b WHERE b.id_registro_ruat=registro_ruat.id_registro_ruat);
  END IF;
  IF caso.codigo='ESP' THEN
   INSERT INTO referencia_consumo(id_tipo_vehiculo,id_tipo_uso,id_combustible,cilindrada_desde,cilindrada_hasta,
    cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
    SELECT categoria,uso_id,comb,1000,2000,20,1440,ahora-2,'DEFENSA: referencia sintética de 20 L/24 h. No consumo medido.'
     FROM dual WHERE NOT EXISTS(SELECT 1 FROM referencia_consumo WHERE id_tipo_vehiculo=categoria);
  END IF;
 END LOOP;
 COMMIT;
 DBMS_OUTPUT.PUT_LINE('Defensa preparada sin reemplazar datos ni cuentas. No se crearon reglas ni alertas.');
EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
END;
/
SELECT v.placa,t.nombre categoria,vc.capacidad_lt FROM vehiculo v JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
 JOIN tipo_vehiculo t ON t.id_tipo_vehiculo=f.id_tipo_vehiculo
 JOIN vehiculo_combustible vc ON vc.id_vehiculo=v.id_vehiculo WHERE t.nombre LIKE 'DEF\_%' ESCAPE '\' ORDER BY v.placa;
SELECT e.nombre estacion,s.codigo surtidor FROM usuario_sistema u JOIN estacion_servicio e ON e.id_estacion=u.id_estacion
 JOIN surtidor s ON s.id_estacion=e.id_estacion WHERE u.username='operador.cbba' AND s.codigo='DEFENSA-01';
