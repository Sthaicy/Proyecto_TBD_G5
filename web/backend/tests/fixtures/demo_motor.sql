-- Datos ficticios adicionales y repetibles. No borra ni repuebla datos existentes.
-- Ejecutar como FUEL_APP despues de sql/02_logica_negocio.sql.
SET SERVEROUTPUT ON
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
DECLARE
 v_tipo NUMBER; v_uso NUMBER; v_comb NUMBER; v_unidad NUMBER; v_marca NUMBER; v_mun NUMBER;
 v_persona NUMBER; v_ficha NUMBER; v_veh NUMBER; v_est NUMBER; v_tanque NUMBER; v_rol NUMBER; n NUMBER;
 v_tarifa NUMBER; v_ahora DATE:=CURRENT_DATE;
 PROCEDURE cuenta(p_usuario VARCHAR2,p_ci VARCHAR2,p_nombre VARCHAR2,p_rol VARCHAR2,p_estacion NUMBER) IS
  persona_id NUMBER; rol_id NUMBER;
 BEGIN
  SELECT id_rol INTO rol_id FROM rol WHERE nombre=p_rol;
  MERGE INTO persona t USING(SELECT p_ci ci FROM dual) s ON(t.ci=s.ci)
  WHEN NOT MATCHED THEN INSERT(ci,nombres,apellidos) VALUES(s.ci,p_nombre,'Demo Motor');
  SELECT id_persona INTO persona_id FROM persona WHERE ci=p_ci;
  MERGE INTO usuario_sistema t USING(SELECT p_usuario username FROM dual) s ON(t.username=s.username)
  WHEN NOT MATCHED THEN INSERT(id_persona,id_rol,id_estacion,username,password_hash,estado,fecha_creacion)
    VALUES(persona_id,rol_id,p_estacion,s.username,'PENDIENTE_CONFIGURAR_PASSWORD','ACTIVO',v_ahora);
 END;
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20240,'Usar FUEL_APP en FREEPDB1.'); END IF;
 MERGE INTO unidad_medida t USING(SELECT 'Litro' nombre FROM dual) s ON(t.nombre=s.nombre)
 WHEN NOT MATCHED THEN INSERT(nombre,simbolo) VALUES(s.nombre,'L');
 SELECT id_unidad INTO v_unidad FROM unidad_medida WHERE nombre='Litro';
 SELECT COUNT(*) INTO n FROM combustible WHERE nombre='GASOLINA';
 IF n=0 THEN INSERT INTO combustible(id_unidad,nombre,origen) VALUES(v_unidad,'GASOLINA','SIMULADO'); END IF;
 SELECT id_combustible INTO v_comb FROM combustible WHERE nombre='GASOLINA' AND id_unidad=v_unidad;
 MERGE INTO tipo_vehiculo t USING(SELECT 'DEMO_MOTOR' nombre FROM dual) s ON(t.nombre=s.nombre)
 WHEN NOT MATCHED THEN INSERT(nombre) VALUES(s.nombre);
 SELECT id_tipo_vehiculo INTO v_tipo FROM tipo_vehiculo WHERE nombre='DEMO_MOTOR';
 MERGE INTO tipo_uso t USING(SELECT 'DEMO_MOTOR' nombre FROM dual) s ON(t.nombre=s.nombre)
 WHEN NOT MATCHED THEN INSERT(nombre) VALUES(s.nombre);
 SELECT id_tipo_uso INTO v_uso FROM tipo_uso WHERE nombre='DEMO_MOTOR';
 MERGE INTO marca t USING(SELECT 'DEMO_MOTOR' nombre FROM dual) s ON(t.nombre=s.nombre)
 WHEN NOT MATCHED THEN INSERT(nombre) VALUES(s.nombre);
 SELECT id_marca INTO v_marca FROM marca WHERE nombre='DEMO_MOTOR';
 SELECT MIN(id_municipio) INTO v_mun FROM municipio;
 IF v_mun IS NULL THEN RAISE_APPLICATION_ERROR(-20240,'Carga primero al menos un departamento y municipio.'); END IF;
 FOR r IN (SELECT 'ADMINISTRADOR' nombre FROM dual UNION ALL SELECT 'AUDITOR' FROM dual UNION ALL SELECT 'OPERADOR_ESTACION' FROM dual) LOOP
  MERGE INTO rol t USING(SELECT r.nombre nombre FROM dual) s ON(t.nombre=s.nombre)
  WHEN NOT MATCHED THEN INSERT(nombre,descripcion) VALUES(s.nombre,'Perfil de aplicacion');
 END LOOP;
 cuenta('admin.motor','DEMO-ADMIN-M','Admin','ADMINISTRADOR',NULL);
 cuenta('auditor.motor','DEMO-AUDIT-M','Auditor','AUDITOR',NULL);
 MERGE INTO persona t USING(SELECT 'DEMO-TITULAR-M' ci FROM dual) s ON(t.ci=s.ci)
 WHEN NOT MATCHED THEN INSERT(ci,nombres,apellidos) VALUES(s.ci,'Titular','Demo Motor');
 SELECT id_persona INTO v_persona FROM persona WHERE ci='DEMO-TITULAR-M';
 FOR i IN 1..3 LOOP
  MERGE INTO estacion_servicio t USING(SELECT 'DEMO-MOTOR-0'||i codigo FROM dual) s ON(t.codigo_anh=s.codigo)
  WHEN NOT MATCHED THEN INSERT(codigo_anh,id_municipio,nombre,estado)
    VALUES(s.codigo,v_mun,'Estacion Demo Motor '||i,'ACTIVA');
  SELECT id_estacion INTO v_est FROM estacion_servicio WHERE codigo_anh='DEMO-MOTOR-0'||i;
  SELECT COUNT(*),MIN(id_tanque) INTO n,v_tanque FROM tanque WHERE id_estacion=v_est AND codigo='DEMO-GAS';
  IF n=0 THEN
   INSERT INTO tanque(id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio)
   VALUES(v_est,v_comb,'DEMO-GAS',10000,5000,v_ahora-1) RETURNING id_tanque INTO v_tanque;
  END IF;
  MERGE INTO surtidor t USING(SELECT v_est estacion FROM dual) s ON(t.id_estacion=s.estacion AND t.codigo='DEMO-GAS-01')
  WHEN NOT MATCHED THEN INSERT(id_tanque,id_estacion,id_combustible,codigo,estado)
   VALUES(v_tanque,v_est,v_comb,'DEMO-GAS-01','ACTIVO');
  cuenta('operador.motor.0'||i,'DEMO-OP-M-'||i,'Operador '||i,'OPERADOR_ESTACION',v_est);
 END LOOP;
 SELECT COUNT(*),MIN(id_ficha) INTO n,v_ficha FROM ficha_aduana WHERE id_marca=v_marca AND modelo='DEMO_MOTOR';
 IF n=0 THEN
  INSERT INTO ficha_aduana(id_marca,id_tipo_vehiculo,id_combustible,modelo,anio_modelo,cilindrada_cc,capacidad_tanque_lt)
  VALUES(v_marca,v_tipo,v_comb,'DEMO_MOTOR',2026,1600,60) RETURNING id_ficha INTO v_ficha;
 END IF;
 FOR i IN 1..2 LOOP
  MERGE INTO vehiculo t USING(SELECT 'DEMO-M0'||i placa FROM dual) s ON(t.placa=s.placa)
  WHEN NOT MATCHED THEN INSERT(id_ficha,id_tipo_uso,placa,nro_chasis,nro_motor,estado)
   VALUES(v_ficha,v_uso,s.placa,'DEMO-CHASIS-M-'||i,'DEMO-MOTOR-M-'||i,'ACTIVO');
  SELECT id_vehiculo INTO v_veh FROM vehiculo WHERE placa='DEMO-M0'||i;
  MERGE INTO vehiculo_combustible t USING(SELECT v_veh vehiculo,v_comb combustible FROM dual) s
   ON(t.id_vehiculo=s.vehiculo AND t.id_combustible=s.combustible)
  WHEN NOT MATCHED THEN INSERT(id_vehiculo,id_combustible,capacidad_lt,origen_instalacion)
   VALUES(s.vehiculo,s.combustible,60,'FABRICA');
  INSERT INTO registro_ruat(id_persona,id_vehiculo,fecha_inicio)
  SELECT v_persona,v_veh,v_ahora-1 FROM dual
   WHERE NOT EXISTS(SELECT 1 FROM registro_ruat WHERE id_vehiculo=v_veh);
 END LOOP;
 MERGE INTO tipo_tarifa t USING(SELECT 'INTERNACIONAL' codigo FROM dual) s ON(t.codigo=s.codigo)
 WHEN NOT MATCHED THEN INSERT(codigo,descripcion) VALUES(s.codigo,'Tarifa sin subvencion');
 SELECT id_tipo_tarifa INTO v_tarifa FROM tipo_tarifa WHERE codigo='INTERNACIONAL';
 SELECT COUNT(*) INTO n FROM precio_combustible WHERE id_combustible=v_comb AND id_tipo_tarifa=v_tarifa
 AND vigente_desde<=v_ahora AND(vigente_hasta IS NULL OR vigente_hasta>v_ahora);
 IF n=0 THEN
  INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde)
  VALUES(v_comb,v_tarifa,8,v_ahora-1);
 ELSIF n>1 THEN RAISE_APPLICATION_ERROR(-20240,'Hay precios internacionales vigentes ambiguos. Revisar antes de la demo.'); END IF;
 SELECT COUNT(*) INTO n FROM referencia_consumo WHERE id_tipo_vehiculo=v_tipo AND id_tipo_uso=v_uso AND id_combustible=v_comb;
 IF n=0 THEN
  INSERT INTO referencia_consumo(id_tipo_vehiculo,id_tipo_uso,id_combustible,cilindrada_desde,cilindrada_hasta,
    cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
  VALUES(v_tipo,v_uso,v_comb,1000,2000,40,1440,v_ahora-1,'Referencia ficticia de adquisiciones para demostracion, no consumo medido.');
 END IF;
 MERGE INTO tipo_periodo t USING(SELECT 'DEMO_24_HORAS' nombre FROM dual) s ON(t.nombre=s.nombre)
 WHEN NOT MATCHED THEN INSERT(nombre,dias) VALUES(s.nombre,1);
 COMMIT;
 DBMS_OUTPUT.PUT_LINE('Demo preparada. Crea la regla desde Administrador con categoria DEMO_MOTOR.');
EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
END;
/
SELECT username,estado FROM usuario_sistema WHERE username LIKE '%.motor%' ORDER BY username;
SELECT placa FROM vehiculo WHERE placa IN ('DEMO-M01','DEMO-M02');
PROMPT Datos de demo listos. Asignar contrasenas con python -m web.run password USUARIO.
