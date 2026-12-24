SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_tables;
 IF n<>43 THEN RAISE_APPLICATION_ERROR(-20810,'El modelo debe contener 43 tablas.'); END IF;
 SELECT COUNT(*) INTO n FROM user_objects WHERE status='INVALID';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Objetos invalidos; consultar USER_ERRORS.'); END IF;
 SELECT COUNT(*) INTO n FROM user_constraints WHERE status<>'ENABLED' OR validated<>'VALIDATED';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay restricciones sin validar.'); END IF;
 SELECT COUNT(*) INTO n FROM user_triggers WHERE status<>'ENABLED';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay triggers deshabilitados.'); END IF;
 SELECT COUNT(*) INTO n FROM usuario_sistema
 WHERE username IN ('admin.prueba','analista.prueba','auditor.demo','operador.cbba') AND estado='ACTIVO';
 IF n<>4 THEN RAISE_APPLICATION_ERROR(-20810,'Faltan las cuatro cuentas activas conservadas.'); END IF;
 SELECT COUNT(*) INTO n FROM usuario_sistema u JOIN rol r ON r.id_rol=u.id_rol
 JOIN persona p ON p.id_persona=u.id_persona JOIN estacion_servicio e ON e.id_estacion=u.id_estacion
 WHERE REGEXP_LIKE(u.username,'^historico[.]op[.](00[1-9]|01[0-9]|020)[.][12]$','c')
 AND u.estado='INACTIVO' AND r.nombre IN ('OPERADOR_ESTACION','OPERADOR')
 AND p.ci='SIMOP-'||SUBSTR(e.codigo_anh,-3)||'-'||SUBSTR(u.username,-1)
 AND u.fecha_creacion<DATE '2026-06-01';
 IF n<>40 THEN RAISE_APPLICATION_ERROR(-20810,'Faltan los 40 operadores historicos sin acceso web.'); END IF;
 SELECT COUNT(*) INTO n FROM transaccion WHERE fecha_hora>=TIMESTAMP '2026-06-01 00:00:00' AND fecha_hora<TIMESTAMP '2026-12-01 00:00:00';
 IF n<>50000 THEN RAISE_APPLICATION_ERROR(-20810,'El historico debe contener 50000 operaciones.'); END IF;
 SELECT COUNT(*) INTO n FROM (SELECT TO_CHAR(fecha_hora,'YYYY-MM') FROM transaccion GROUP BY TO_CHAR(fecha_hora,'YYYY-MM'));
 IF n<6 THEN RAISE_APPLICATION_ERROR(-20810,'Faltan meses de historial.'); END IF;
 SELECT COUNT(*) INTO n FROM persona WHERE ci LIKE 'SIM-%';
 IF n<>1000 THEN RAISE_APPLICATION_ERROR(-20810,'Se requieren 1000 titulares.'); END IF;
 SELECT COUNT(*) INTO n FROM vehiculo WHERE nro_chasis LIKE 'SIM26-V-%';
 IF n<>1500 THEN RAISE_APPLICATION_ERROR(-20810,'Se requieren 1500 vehiculos.'); END IF;
 SELECT COUNT(*) INTO n FROM estacion_servicio WHERE codigo_anh LIKE 'ANH-FICT-%'
  AND latitud IS NOT NULL AND longitud IS NOT NULL AND origen_ubicacion='SIMULADA';
 IF n<>20 THEN RAISE_APPLICATION_ERROR(-20810,'Faltan los 20 puntos de estacion simulados.'); END IF;
 SELECT COUNT(*) INTO n FROM (SELECT latitud,longitud FROM estacion_servicio
  WHERE codigo_anh LIKE 'ANH-FICT-%' GROUP BY latitud,longitud);
 IF n<>20 THEN RAISE_APPLICATION_ERROR(-20810,'Hay estaciones del lote superpuestas en el mapa.'); END IF;
 SELECT COUNT(*) INTO n FROM referencia_trayecto WHERE origen_dato='SIMULADA';
 IF n<>380 THEN RAISE_APPLICATION_ERROR(-20810,'Se requieren 380 trayectos dirigidos entre 20 estaciones.'); END IF;
 SELECT COUNT(*) INTO n FROM carga_vehicular WHERE id_ruat_aplicado IS NULL OR id_titular_aplicado IS NULL
  OR id_tipo_aplicado IS NULL OR id_uso_aplicado IS NULL OR cilindrada_aplicada IS NULL;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Falta contexto historico en las cargas.'); END IF;
 SELECT COUNT(*) INTO n FROM transaccion WHERE origen_registro<>'HISTORICO' OR fecha_registro IS NULL;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Falta identificar la importacion del historial.'); END IF;
 SELECT COUNT(*) INTO n FROM carga_vehicular cv JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
  WHERE t.estado_despacho='DESPACHADA' AND NOT EXISTS
   (SELECT 1 FROM evaluacion_regla ev WHERE ev.id_transaccion=t.id_transaccion);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay ventas vehiculares sin evaluaciones registradas.'); END IF;
 SELECT COUNT(*) INTO n FROM (
  SELECT d.nombre,COUNT(*) sedes FROM estacion_servicio e JOIN municipio m ON m.id_municipio=e.id_municipio
  JOIN departamento d ON d.id_departamento=m.id_departamento WHERE e.codigo_anh LIKE 'ANH-FICT-%'
  GROUP BY d.nombre HAVING COUNT(*)<>CASE d.nombre WHEN 'Cochabamba' THEN 7 WHEN 'Santa Cruz' THEN 7 WHEN 'La Paz' THEN 6 ELSE 0 END);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'La distribucion debe ser 7 Cochabamba, 7 Santa Cruz, 6 La Paz.'); END IF;
 SELECT COUNT(*) INTO n FROM transaccion WHERE estado_despacho<>'DESPACHADA' OR cobro_confirmado<>1;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'El historial contiene ventas sin cobro o despacho.'); END IF;
 SELECT COUNT(*) INTO n FROM detalle_transaccion dt JOIN carga_vehicular cv ON cv.id_transaccion=dt.id_transaccion
  JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=dt.id_tipo_tarifa
  WHERE tt.codigo='SUBVENCIONADO' AND (cv.huella_confirmada<>1 OR cv.id_huella_aplicada IS NULL);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay subvencion sin confirmacion de huella.'); END IF;
 SELECT COUNT(*) INTO n FROM (
  SELECT cv.id_vehiculo,TRUNC(CAST(t.fecha_hora AS DATE),'IW') semana,
   SUM(CASE WHEN tt.codigo='SUBVENCIONADO' THEN dt.cantidad ELSE 0 END) subv,
   MIN(cv.cupo_semanal_aplicado) limite
  FROM carga_vehicular cv JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
  JOIN detalle_transaccion dt ON dt.id_transaccion=t.id_transaccion JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=dt.id_tipo_tarifa
  GROUP BY cv.id_vehiculo,TRUNC(CAST(t.fecha_hora AS DATE),'IW')) WHERE subv>limite;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Se excedio el cupo subvencionado semanal.'); END IF;
 SELECT COUNT(DISTINCT t.id_persona) INTO n FROM transaccion t JOIN persona p ON p.id_persona=t.id_persona
 WHERE p.ci LIKE 'SIM-%' AND t.estado_despacho='DESPACHADA';
 IF n<>1000 THEN RAISE_APPLICATION_ERROR(-20810,'Los 1000 titulares deben participar en despachos.'); END IF;
 SELECT COUNT(DISTINCT cv.id_vehiculo) INTO n FROM carga_vehicular cv
 JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
 WHERE t.estado_despacho='DESPACHADA';
 IF n<>1500 THEN RAISE_APPLICATION_ERROR(-20810,'Los 1500 vehiculos deben participar en despachos.'); END IF;
 SELECT COUNT(*) INTO n FROM (
  SELECT s.id_estacion,TRUNC(CAST(t.fecha_hora AS DATE)) dia FROM transaccion t
  JOIN surtidor s ON s.id_surtidor=t.id_surtidor JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
  WHERE REGEXP_LIKE(e.codigo_anh,'^ANH-FICT-(00[1-9]|01[0-9]|020)$')
   AND t.estado_despacho='DESPACHADA' AND t.fecha_hora>=TIMESTAMP '2026-06-01 00:00:00'
   AND t.fecha_hora<TIMESTAMP '2026-12-01 00:00:00'
  GROUP BY s.id_estacion,TRUNC(CAST(t.fecha_hora AS DATE)));
 IF n<>20*183 THEN RAISE_APPLICATION_ERROR(-20810,'Cada estacion debe despachar los 183 dias.'); END IF;
 SELECT COUNT(*) INTO n FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
 JOIN usuario_sistema u ON u.id_usuario=t.id_usuario
 WHERE u.id_estacion IS NULL OR u.id_estacion<>s.id_estacion
  OR u.username NOT LIKE 'historico.op.%'
  OR SUBSTR(u.username,-1)<>CASE WHEN EXTRACT(HOUR FROM t.fecha_hora)<14 THEN '1' ELSE '2' END;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Operaciones con operador de otra sede o turno.'); END IF;
 SELECT COUNT(*) INTO n FROM v_balance_tanque b JOIN tanque t ON t.id_tanque=b.id_tanque
 WHERE b.saldo_teorico<0 OR b.saldo_teorico>t.capacidad;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay saldos de tanque fuera de capacidad.'); END IF;
 SELECT COUNT(*) INTO n FROM (
  SELECT m.id_tanque,t.capacidad,SUM(m.cantidad) OVER
   (PARTITION BY m.id_tanque ORDER BY m.fecha_hora ROWS UNBOUNDED PRECEDING) saldo
  FROM (SELECT id_tanque,fecha_hora,SUM(cantidad) cantidad FROM v_movimiento_tanque
    GROUP BY id_tanque,fecha_hora) m JOIN tanque t ON t.id_tanque=m.id_tanque)
 WHERE saldo < -0.001 OR saldo > capacidad+0.001;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'El inventario intermedio queda fuera de capacidad.'); END IF;
 SELECT COUNT(*) INTO n FROM alerta WHERE clave_deteccion LIKE 'MOTOR:%';
 IF n=0 THEN RAISE_APPLICATION_ERROR(-20810,'No hay alertas calculadas por el motor PL/SQL.'); END IF;
 SELECT COUNT(*) INTO n FROM alerta WHERE clave_deteccion IS NULL OR clave_deteccion NOT LIKE 'MOTOR:%';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay alertas insertadas fuera del motor en el lote.'); END IF;
 SELECT COUNT(*) INTO n FROM alerta a WHERE a.origen_evidencia='CALCULADA'
  AND NOT EXISTS(SELECT 1 FROM alerta_operacion ao WHERE ao.id_alerta=a.id_alerta);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay alertas sin operaciones de respaldo.'); END IF;
 DBMS_OUTPUT.PUT_LINE('Verificado: 1000 titulares, 1500 vehiculos, 50000 operaciones, 20 sedes x 183 dias y 40 operadores historicos.');
END;
/
SELECT username,estado FROM usuario_sistema ORDER BY username;
SELECT TO_CHAR(fecha_hora,'YYYY-MM') mes,COUNT(*) operaciones FROM transaccion GROUP BY TO_CHAR(fecha_hora,'YYYY-MM') ORDER BY mes;
SELECT e.codigo_anh,COUNT(*) operaciones,COUNT(DISTINCT TRUNC(CAST(t.fecha_hora AS DATE))) dias_activos,
 COUNT(DISTINCT TO_CHAR(t.fecha_hora,'YYYY-MM')) meses,COUNT(DISTINCT t.id_usuario) operadores
FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
GROUP BY e.codigo_anh ORDER BY e.codigo_anh;
SELECT tr.codigo,COUNT(*) alertas FROM alerta a JOIN regla r ON r.id_regla=a.id_regla JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla GROUP BY tr.codigo ORDER BY tr.codigo;
SELECT estado,COUNT(*) alertas FROM alerta GROUP BY estado ORDER BY estado;
SELECT resultado,COUNT(*) evaluaciones FROM evaluacion_regla GROUP BY resultado ORDER BY resultado;
SELECT v.placa,c.nombre combustible,vc.capacidad_lt FROM vehiculo v JOIN vehiculo_combustible vc ON vc.id_vehiculo=v.id_vehiculo JOIN combustible c ON c.id_combustible=vc.id_combustible JOIN ficha_aduana f ON f.id_ficha=v.id_ficha JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo WHERE tv.nombre='AUTOMOVIL' AND c.nombre='GASOLINA' AND vc.capacidad_lt>=45 ORDER BY v.placa FETCH FIRST 5 ROWS ONLY;
