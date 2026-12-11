SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_tables;
 IF n<>42 THEN RAISE_APPLICATION_ERROR(-20810,'El modelo debe contener 42 tablas.'); END IF;
 SELECT COUNT(*) INTO n FROM user_objects WHERE status='INVALID';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Objetos invalidos; consultar USER_ERRORS.'); END IF;
 SELECT COUNT(*) INTO n FROM user_constraints WHERE status<>'ENABLED' OR validated<>'VALIDATED';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay restricciones sin validar.'); END IF;
 SELECT COUNT(*) INTO n FROM user_triggers WHERE status<>'ENABLED';
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay triggers deshabilitados.'); END IF;
 SELECT COUNT(*) INTO n FROM usuario_sistema;
 IF n<>4 THEN RAISE_APPLICATION_ERROR(-20810,'Deben existir solo cuatro cuentas.'); END IF;
 SELECT COUNT(*) INTO n FROM transaccion WHERE fecha_hora>=TIMESTAMP '2026-06-01 00:00:00' AND fecha_hora<TIMESTAMP '2026-12-01 00:00:00';
 IF n<>50000 THEN RAISE_APPLICATION_ERROR(-20810,'El historico debe contener 50000 operaciones.'); END IF;
 SELECT COUNT(*) INTO n FROM (SELECT TO_CHAR(fecha_hora,'YYYY-MM') FROM transaccion GROUP BY TO_CHAR(fecha_hora,'YYYY-MM'));
 IF n<6 THEN RAISE_APPLICATION_ERROR(-20810,'Faltan meses de historial.'); END IF;
 SELECT COUNT(*) INTO n FROM persona WHERE ci LIKE 'SIM-%';
 IF n<>1000 THEN RAISE_APPLICATION_ERROR(-20810,'Se requieren 1000 titulares.'); END IF;
 SELECT COUNT(*) INTO n FROM vehiculo WHERE nro_chasis LIKE 'SIM26-V-%';
 IF n<>1500 THEN RAISE_APPLICATION_ERROR(-20810,'Se requieren 1500 vehiculos.'); END IF;
 SELECT COUNT(*) INTO n FROM alerta WHERE clave_deteccion LIKE 'MOTOR:%';
 IF n=0 THEN RAISE_APPLICATION_ERROR(-20810,'No hay alertas calculadas por el motor PL/SQL.'); END IF;
 SELECT COUNT(*) INTO n FROM alerta a WHERE a.origen_evidencia='CALCULADA'
  AND NOT EXISTS(SELECT 1 FROM alerta_operacion ao WHERE ao.id_alerta=a.id_alerta);
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20810,'Hay alertas sin operaciones de respaldo.'); END IF;
 DBMS_OUTPUT.PUT_LINE('Sistema verificado: cuatro cuentas, 1500 vehiculos, 50000 operaciones y alertas PL/SQL.');
END;
/
SELECT username,estado FROM usuario_sistema ORDER BY username;
SELECT TO_CHAR(fecha_hora,'YYYY-MM') mes,COUNT(*) operaciones FROM transaccion GROUP BY TO_CHAR(fecha_hora,'YYYY-MM') ORDER BY mes;
SELECT tr.codigo,COUNT(*) alertas FROM alerta a JOIN regla r ON r.id_regla=a.id_regla JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla GROUP BY tr.codigo ORDER BY tr.codigo;
SELECT estado,COUNT(*) alertas FROM alerta GROUP BY estado ORDER BY estado;
SELECT v.placa,c.nombre combustible,vc.capacidad_lt FROM vehiculo v JOIN vehiculo_combustible vc ON vc.id_vehiculo=v.id_vehiculo JOIN combustible c ON c.id_combustible=vc.id_combustible JOIN ficha_aduana f ON f.id_ficha=v.id_ficha JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo WHERE tv.nombre='AUTOMOVIL' AND c.nombre='GASOLINA' AND vc.capacidad_lt>=45 ORDER BY v.placa FETCH FIRST 5 ROWS ONLY;
