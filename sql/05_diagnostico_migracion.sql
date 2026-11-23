SET SERVEROUTPUT ON
SET LINESIZE 220
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
BEGIN
  IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
    RAISE_APPLICATION_ERROR(-20100,'Conectarse como FUEL_APP a FREEPDB1.');
  END IF;
END;
/
PROMPT Diagnostico de solo lectura. No crea ni modifica objetos.
SELECT COUNT(*) AS tablas_actuales FROM user_tables;
SELECT table_name FROM user_tables WHERE table_name IN('TANQUE','MEDICION_TANQUE','AJUSTE_INVENTARIO','REFERENCIA_CONSUMO','HISTORIAL_ALERTA','VERSION_ESQUEMA') ORDER BY table_name;
SELECT COUNT(*) AS transacciones FROM transaccion;
SELECT COUNT(*) AS detalles FROM detalle_transaccion;
SELECT COUNT(*) AS alertas FROM alerta;
SELECT object_name,object_type FROM user_objects WHERE status='INVALID';
SELECT name,type,line,position,text FROM user_errors ORDER BY name,sequence;
PROMPT Estados que deben revisarse antes de migrar:
SELECT estado,nivel,COUNT(*) AS cantidad FROM alerta GROUP BY estado,nivel;
PROMPT Periodos de propiedad superpuestos (debe devolver cero filas):
SELECT a.id_vehiculo,a.id_registro_ruat AS registro_a,b.id_registro_ruat AS registro_b
FROM registro_ruat a JOIN registro_ruat b ON a.id_vehiculo=b.id_vehiculo AND a.id_registro_ruat<b.id_registro_ruat
 AND a.fecha_inicio<NVL(b.fecha_fin,DATE '9999-12-31') AND b.fecha_inicio<NVL(a.fecha_fin,DATE '9999-12-31');
PROMPT Cargas sin relacion vehiculo-combustible (debe devolver cero filas):
SELECT cv.id_transaccion,cv.id_vehiculo,t.id_combustible
FROM carga_vehicular cv JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
LEFT JOIN vehiculo_combustible vc ON vc.id_vehiculo=cv.id_vehiculo AND vc.id_combustible=t.id_combustible WHERE vc.id_vehiculo IS NULL;
DECLARE n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM user_tables WHERE table_name='VERSION_ESQUEMA';
  IF n=0 THEN DBMS_OUTPUT.PUT_LINE('No hay migraciones registradas todavia.');
  ELSE
    EXECUTE IMMEDIATE 'SELECT NVL(MAX(version_num),0) FROM version_esquema' INTO n;
    DBMS_OUTPUT.PUT_LINE('Ultima migracion registrada: '||n);
  END IF;
END;
/
