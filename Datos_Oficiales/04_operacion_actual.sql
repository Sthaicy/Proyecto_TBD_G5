-- Precios y referencias FICTICIOS vigentes desde diciembre. Conserva intactos los seis meses anteriores.
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE periodo NUMBER; operador NUMBER; auditor NUMBER; estacion NUMBER;
BEGIN
 SELECT id_usuario INTO operador FROM usuario_sistema WHERE username='operador.cbba';
 SELECT id_usuario INTO auditor FROM usuario_sistema WHERE username='auditor.demo';
 SELECT id_estacion INTO estacion FROM estacion_servicio WHERE codigo_anh='ANH-FICT-001';
 UPDATE usuario_sistema SET id_estacion=estacion WHERE id_usuario=operador;
 INSERT INTO auditoria(id_usuario,tabla,operacion,id_registro,valor_nuevo,fecha_hora)
 VALUES(auditor,'USUARIO_SISTEMA','UPDATE',TO_CHAR(operador),'ESTACION:'||TO_CHAR(estacion),TIMESTAMP '2026-12-01 00:00:00');
 FOR c IN(SELECT id_combustible,nombre FROM combustible WHERE nombre IN('GASOLINA','DIESEL')) LOOP
  FOR t IN(SELECT id_tipo_tarifa,codigo FROM tipo_tarifa WHERE codigo IN('INTERNACIONAL','SUBVENCIONADO')) LOOP
   INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde)
   VALUES(c.id_combustible,t.id_tipo_tarifa,
     CASE WHEN t.codigo='INTERNACIONAL' THEN CASE c.nombre WHEN 'GASOLINA' THEN 8.10 ELSE 9.30 END
          ELSE CASE c.nombre WHEN 'GASOLINA' THEN 3.74 ELSE 3.72 END END,DATE '2026-12-01');
  END LOOP;
 END LOOP;
 INSERT INTO referencia_consumo(id_tipo_vehiculo,id_tipo_uso,id_combustible,cilindrada_desde,cilindrada_hasta,
  cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
 SELECT id_tipo_vehiculo,id_tipo_uso,id_combustible,cilindrada_desde,cilindrada_hasta,
  cantidad_esperada,periodo_minutos,DATE '2026-12-01','ACTUAL: referencia sintetica para la demostracion'
 FROM referencia_consumo WHERE metodologia LIKE 'H26:%';
 INSERT INTO registro_beneficio(id_registro_ruat,estado,fecha_inicio,motivo)
 SELECT id_registro_ruat,'HABILITADO',DATE '2026-12-01','Elegibilidad sintetica actual'
 FROM registro_beneficio WHERE motivo='Elegibilidad simulada H26';
 INSERT INTO tipo_periodo(nombre,dias) VALUES('DIARIO_ACTUAL',1) RETURNING id_tipo_periodo INTO periodo;
 -- El cupo semanal por defecto lo calcula fn_cupo_semanal, sin regla global superpuesta.
 INSERT INTO tipo_periodo(nombre,dias) VALUES('SEMANAL_ACTUAL',7);
 FOR r IN(SELECT 'CAPACIDAD_ACUMULADA' codigo,200 limite FROM dual UNION ALL
   SELECT 'CONSUMO_ESPERADO',50 FROM dual UNION ALL SELECT 'GEOLOCALIZACION',1 FROM dual UNION ALL
   SELECT 'CONCENTRACION_PROPIETARIO',150 FROM dual UNION ALL SELECT 'LIMITE_FRECUENCIA',3 FROM dual) LOOP
  INSERT INTO regla(id_tipo_regla,id_tipo_periodo,valor_limite,tipo_limite,accion,descripcion,vigente_desde,id_usuario_crea)
  VALUES((SELECT id_tipo_regla FROM tipo_regla WHERE codigo=r.codigo),periodo,r.limite,'INDIVIDUAL',
   'GENERAR_ALERTA','Control vigente: '||r.codigo,DATE '2026-12-01',
   (SELECT id_usuario FROM usuario_sistema WHERE username='admin.prueba'));
 END LOOP;
END;
/
COMMIT;
DECLARE revisor NUMBER;
BEGIN
 SELECT id_usuario INTO revisor FROM usuario_sistema WHERE username='auditor.demo';
 FOR a IN(SELECT id_alerta,fecha FROM alerta ORDER BY fecha DESC FETCH FIRST 1000 ROWS ONLY) LOOP
  IF MOD(a.id_alerta,5) IN(0,2,3) THEN
   UPDATE alerta SET estado='EN_REVISION',id_usuario_revisor=revisor,fecha_revision=a.fecha+INTERVAL '15' MINUTE,
    observacion_revision='H26: revision sintetica del respaldo de operaciones' WHERE id_alerta=a.id_alerta;
  END IF;
  IF MOD(a.id_alerta,5) IN(0,3) THEN
   UPDATE alerta SET estado='CONFIRMADA',id_usuario_revisor=revisor,fecha_revision=a.fecha+INTERVAL '30' MINUTE,
    observacion_revision='H26: patron confirmado para seguimiento de laboratorio' WHERE id_alerta=a.id_alerta;
  ELSIF MOD(a.id_alerta,5)=1 THEN
   UPDATE alerta SET estado='DESCARTADA',id_usuario_revisor=revisor,fecha_revision=a.fecha+INTERVAL '30' MINUTE,
    observacion_revision='H26: caso justificado en la simulacion' WHERE id_alerta=a.id_alerta;
  END IF;
  IF MOD(a.id_alerta,5)=0 THEN
   UPDATE alerta SET estado='ATENDIDA',id_usuario_revisor=revisor,fecha_revision=a.fecha+INTERVAL '60' MINUTE,
    observacion_revision='H26: seguimiento finalizado en laboratorio' WHERE id_alerta=a.id_alerta;
  END IF;
 END LOOP;
END;
/
COMMIT;
