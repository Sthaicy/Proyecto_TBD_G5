SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
-- Funciona sobre datos propios o de ejemplo. Todo el fixture se revierte.
DECLARE
  v_u NUMBER; v_dep NUMBER; v_mun NUMBER; v_comb NUMBER; v_est NUMBER; v_tan NUMBER; v_sur NUMBER;
  v_mar NUMBER; v_tip NUMBER; v_uso NUMBER; v_ficha NUMBER; v_per NUMBER; v_rol NUMBER; v_usr NUMBER;
  v_veh NUMBER; v_reg NUMBER; v_tr NUMBER; v_pr NUMBER; v_tar NUMBER; v_tx NUMBER; v_ref NUMBER; v_al NUMBER; v_ruat_base NUMBER;
  n NUMBER; val NUMBER; total NUMBER:=0; tx_antes NUMBER; hist_antes NUMBER;
  etiqueta VARCHAR2(14):=SUBSTR(RAWTOHEX(SYS_GUID()),1,14);
  PROCEDURE ok(condicion BOOLEAN,texto VARCHAR2) IS
  BEGIN
    IF condicion IS NULL OR NOT condicion THEN RAISE_APPLICATION_ERROR(-20950,texto); END IF;
    total:=total+1; DBMS_OUTPUT.PUT_LINE('CORRECTO: '||texto);
  END;
  PROCEDURE rechazar(sql_texto VARCHAR2,codigo NUMBER) IS
  BEGIN
    EXECUTE IMMEDIATE sql_texto;
    RAISE_APPLICATION_ERROR(-20951,'Se acepto una operacion que debia rechazarse.');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE<>codigo THEN RAISE; END IF;
    total:=total+1; DBMS_OUTPUT.PUT_LINE('CORRECTO: rechazo '||codigo);
  END;
BEGIN
  SAVEPOINT tbd_pruebas_v2;
  ok(USER='FUEL_APP' AND SYS_CONTEXT('USERENV','CON_NAME')='FREEPDB1','Cuenta y PDB');
  SELECT COUNT(*) INTO n FROM version_esquema WHERE version_num=1;
  ok(n=1,'Migracion 001 registrada');
  SELECT COUNT(*) INTO n FROM user_objects WHERE status='INVALID';
  ok(n=0,'Sin objetos invalidos');
  SELECT COUNT(*) INTO tx_antes FROM transaccion;
  SELECT COUNT(*) INTO hist_antes FROM historial_alerta;

  INSERT INTO unidad_medida(nombre,simbolo) VALUES('PRUEBA_'||etiqueta,'L') RETURNING id_unidad INTO v_u;
  INSERT INTO departamento(nombre) VALUES('PRUEBA_'||etiqueta) RETURNING id_departamento INTO v_dep;
  INSERT INTO municipio(id_departamento,nombre,latitud,longitud,zona) VALUES(v_dep,'PRUEBA_'||etiqueta,0,0,'URBANA') RETURNING id_municipio INTO v_mun;
  INSERT INTO combustible(id_unidad,nombre,origen) VALUES(v_u,'PRUEBA_'||etiqueta,'SIMULADO') RETURNING id_combustible INTO v_comb;
  INSERT INTO estacion_servicio(codigo_anh,id_municipio,nombre,estado) VALUES('TEST_'||etiqueta,v_mun,'PRUEBA_'||etiqueta,'ACTIVA') RETURNING id_estacion INTO v_est;
  INSERT INTO tanque(id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio) VALUES(v_est,v_comb,'T1',1000,100,TIMESTAMP '2026-01-01 00:00:00') RETURNING id_tanque INTO v_tan;
  INSERT INTO surtidor(id_tanque,id_estacion,id_combustible,codigo,estado) VALUES(v_tan,v_est,v_comb,'S1','ACTIVO') RETURNING id_surtidor INTO v_sur;
  INSERT INTO marca(nombre) VALUES('PRUEBA_'||etiqueta) RETURNING id_marca INTO v_mar;
  INSERT INTO tipo_vehiculo(nombre) VALUES('PRUEBA_'||etiqueta) RETURNING id_tipo_vehiculo INTO v_tip;
  INSERT INTO tipo_uso(nombre) VALUES('PRUEBA_'||etiqueta) RETURNING id_tipo_uso INTO v_uso;
  INSERT INTO ficha_aduana(id_marca,id_tipo_vehiculo,id_combustible,modelo,cilindrada_cc,capacidad_tanque_lt) VALUES(v_mar,v_tip,v_comb,'PRUEBA',1600,50) RETURNING id_ficha INTO v_ficha;
  INSERT INTO persona(ci,nombres,apellidos) VALUES('TEST_'||etiqueta,'PRUEBA','TEMPORAL') RETURNING id_persona INTO v_per;
  INSERT INTO rol(nombre) VALUES('PRUEBA_'||etiqueta) RETURNING id_rol INTO v_rol;
  INSERT INTO usuario_sistema(id_persona,id_rol,id_estacion,username,password_hash,estado,fecha_creacion) VALUES(v_per,v_rol,v_est,'TEST_'||etiqueta,'HASH_NO_UTILIZABLE','ACTIVO',SYSDATE) RETURNING id_usuario INTO v_usr;
  INSERT INTO vehiculo(id_ficha,id_tipo_uso,placa,nro_chasis,nro_motor,estado) VALUES(v_ficha,v_uso,etiqueta,'CH_'||etiqueta,'MO_'||etiqueta,'ACTIVO') RETURNING id_vehiculo INTO v_veh;
  INSERT INTO vehiculo_combustible(id_vehiculo,id_combustible,capacidad_lt,origen_instalacion) VALUES(v_veh,v_comb,50,'FABRICA');
  INSERT INTO tipo_tarifa(codigo) VALUES('TEST_'||etiqueta) RETURNING id_tipo_tarifa INTO v_tar;
  INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde) VALUES(v_comb,v_tar,2,DATE '2026-01-01') RETURNING id_precio INTO v_pr;
  INSERT INTO tipo_regla(codigo,categoria,unidad_valor) VALUES('TEST_'||etiqueta,'ANOMALIA','LITROS') RETURNING id_tipo_regla INTO v_tr;
  INSERT INTO regla(id_tipo_regla,valor_limite,tipo_limite,accion,vigente_desde) VALUES(v_tr,50,'INDIVIDUAL','GENERAR_ALERTA',DATE '2026-01-01') RETURNING id_regla INTO v_reg;
  ok(TRUE,'Fixture autonomo creado sin usar identificadores de tus datos');

  INSERT INTO referencia_consumo(id_tipo_vehiculo,id_tipo_uso,id_combustible,cilindrada_desde,cilindrada_hasta,cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
  VALUES(v_tip,v_uso,v_comb,1000,2000,40,1440,DATE '2026-01-01','REFERENCIA INVENTADA PARA PRUEBAS') RETURNING id_referencia INTO v_ref;
  rechazar('UPDATE referencia_consumo SET cantidad_esperada=0 WHERE id_referencia='||v_ref,-2290);
  rechazar('UPDATE referencia_consumo SET periodo_minutos=0 WHERE id_referencia='||v_ref,-2290);
  rechazar('INSERT INTO referencia_consumo(id_tipo_vehiculo,id_tipo_uso,id_combustible,cilindrada_desde,cilindrada_hasta,cantidad_esperada,periodo_minutos,vigente_desde,metodologia) VALUES('
    ||v_tip||','||v_uso||','||v_comb||q'[ ,1500,2500,40,1440,DATE '2026-06-01','PRUEBA')]',-20111);

  INSERT INTO transaccion(id_surtidor,id_persona,id_usuario,tipo_transaccion,fecha_hora,estado,estado_despacho)
  VALUES(v_sur,v_per,v_usr,'CARGA_VEHICULAR',TIMESTAMP '2026-11-10 10:00:00','OBSERVADA','DESPACHADA') RETURNING id_transaccion INTO v_tx;
  INSERT INTO carga_vehicular(id_transaccion,id_vehiculo) VALUES(v_tx,v_veh);
  INSERT INTO detalle_transaccion(id_transaccion,id_combustible,id_tipo_tarifa,id_precio,cantidad,precio_unitario_bs,monto_bs)
  VALUES(v_tx,v_comb,v_tar,v_pr,10,2,20);
  SELECT capacidad_aplicada_lt INTO val FROM carga_vehicular WHERE id_transaccion=v_tx;
  ok(val=50,'Capacidad capturada al registrar la carga');
  UPDATE vehiculo_combustible SET capacidad_lt=80 WHERE id_vehiculo=v_veh;
  SELECT capacidad_aplicada_lt INTO val FROM carga_vehicular WHERE id_transaccion=v_tx;
  ok(val=50,'Cambiar la capacidad actual no reescribe la historia');
  rechazar('UPDATE carga_vehicular SET capacidad_aplicada_lt=80 WHERE id_transaccion='||v_tx,-20112);
  SELECT saldo_teorico INTO val FROM v_balance_tanque WHERE id_tanque=v_tan;
  ok(val=90,'Una carga observada pero despachada descuenta existencias');
  UPDATE transaccion SET estado_despacho='NO_DESPACHADA' WHERE id_transaccion=v_tx;
  SELECT saldo_teorico INTO val FROM v_balance_tanque WHERE id_tanque=v_tan;
  ok(val=100,'Una operacion no despachada no descuenta existencias');
  UPDATE transaccion SET estado_despacho='DESPACHADA' WHERE id_transaccion=v_tx;

  INSERT INTO alerta(id_regla,id_transaccion,id_vehiculo,fecha,nivel,estado,valor_observado,valor_umbral_aplicado,id_unidad_evaluacion,inicio_ventana,fin_ventana,id_referencia,clave_deteccion,origen_evidencia)
  VALUES(v_reg,v_tx,v_veh,TIMESTAMP '2026-11-10 11:00:00','ALTA','PENDIENTE',10,5,v_u,TIMESTAMP '2026-11-09 10:00:00',TIMESTAMP '2026-11-10 10:00:00',v_ref,'TEST_'||etiqueta,'SIMULADA') RETURNING id_alerta INTO v_al;
  SELECT COUNT(*) INTO n FROM historial_alerta WHERE id_alerta=v_al;
  ok(n=1,'Creacion de alerta deja historial automatico');
  rechazar('UPDATE alerta SET estado=''DESCARTADA'' WHERE id_alerta='||v_al,-20121);
  UPDATE alerta SET estado='EN_REVISION',id_usuario_revisor=v_usr,fecha_revision=TIMESTAMP '2026-11-10 12:00:00',observacion_revision='Revision simulada' WHERE id_alerta=v_al;
  UPDATE alerta SET estado='DESCARTADA',fecha_revision=TIMESTAMP '2026-11-10 13:00:00',observacion_revision='Caso explicado en el laboratorio' WHERE id_alerta=v_al;
  SELECT COUNT(*) INTO n FROM historial_alerta WHERE id_alerta=v_al;
  ok(n=3,'Se conservan las dos revisiones con su observacion');
  rechazar('UPDATE alerta SET estado=''PENDIENTE'' WHERE id_alerta='||v_al,-20123);
  rechazar('DELETE FROM historial_alerta WHERE id_alerta='||v_al,-20124);
  rechazar('UPDATE historial_alerta SET observacion=''CAMBIO'' WHERE id_alerta='||v_al,-20124);
  rechazar('UPDATE alerta SET valor_observado=20 WHERE id_alerta='||v_al,-20125);
  rechazar('UPDATE regla SET valor_limite=20 WHERE id_regla='||v_reg,-20114);
  UPDATE regla SET estado='INACTIVA' WHERE id_regla=v_reg;
  ok(SQL%ROWCOUNT=1,'Deshabilitar una regla conserva su significado historico');
  rechazar('UPDATE regla SET estado=''OTRO'' WHERE id_regla='||v_reg,-2290);
  rechazar('UPDATE referencia_consumo SET cantidad_esperada=30 WHERE id_referencia='||v_ref,-20115);
  rechazar('UPDATE regla SET vigente_hasta=DATE ''2026-11-09'' WHERE id_regla='||v_reg,-20116);
  UPDATE referencia_consumo SET vigente_hasta=DATE '2026-12-01' WHERE id_referencia=v_ref;
  INSERT INTO referencia_consumo(id_tipo_vehiculo,id_tipo_uso,id_combustible,cilindrada_desde,cilindrada_hasta,cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
  VALUES(v_tip,v_uso,v_comb,1000,2000,45,1440,DATE '2026-12-01','SEGUNDA VERSION SIMULADA');
  ok(TRUE,'Se puede cerrar una referencia usada y crear otra sin solapamientos');
  rechazar('INSERT INTO alerta(id_regla,fecha,nivel,estado,clave_deteccion) VALUES('||v_reg||q'[,TIMESTAMP '2026-11-10 14:00:00','ALTA','PENDIENTE','TEST_]'||etiqueta||''')',-1);

  INSERT INTO registro_ruat(id_persona,id_vehiculo,fecha_inicio,fecha_fin) VALUES(v_per,v_veh,DATE '2026-01-01',DATE '2026-06-01');
  rechazar('INSERT INTO registro_ruat(id_persona,id_vehiculo,fecha_inicio,fecha_fin) VALUES('||v_per||','||v_veh||q'[,DATE '2026-02-01',DATE '2026-05-01')]',-20110);
  INSERT INTO registro_ruat(id_persona,id_vehiculo,fecha_inicio,fecha_fin) VALUES(v_per,v_veh,DATE '2026-06-01',DATE '2026-07-01');
  ok(TRUE,'Periodos de propiedad contiguos permitidos');
  SELECT NVL(MAX(id_registro_ruat),0)+1000 INTO v_ruat_base FROM registro_ruat;
  rechazar('INSERT ALL INTO registro_ruat(id_registro_ruat,id_persona,id_vehiculo,fecha_inicio,fecha_fin) VALUES('||v_ruat_base||','||v_per||','||v_veh||q'[,DATE '2026-07-01',DATE '2026-08-01') INTO registro_ruat(id_registro_ruat,id_persona,id_vehiculo,fecha_inicio,fecha_fin) VALUES(]'||(v_ruat_base+1)||','||v_per||','||v_veh||q'[,DATE '2026-07-15',DATE '2026-08-15') SELECT 1 FROM dual]',-20110);

  EXECUTE IMMEDIATE 'SET CONSTRAINTS ALL IMMEDIATE';
  EXECUTE IMMEDIATE 'SET CONSTRAINTS ALL DEFERRED';
  ROLLBACK TO tbd_pruebas_v2;
  SELECT COUNT(*) INTO n FROM transaccion;
  ok(n=tx_antes,'Ninguna transaccion de prueba conservada');
  SELECT COUNT(*) INTO n FROM historial_alerta;
  ok(n=hist_antes,'Ningun historial temporal conservado');
  DBMS_OUTPUT.PUT_LINE('TOTAL EVOLUCION: '||total||' comprobaciones correctas.');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  RAISE;
END;
/
