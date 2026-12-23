-- Migracion aditiva: no borra tablas, usuarios, operaciones ni alertas.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20860,'Usar FUEL_APP en FREEPDB1.');
 END IF;
END;
/

-- Una fila por despacho: las tarifas partidas no duplican las operaciones.
CREATE OR REPLACE VIEW v_despacho_estacion AS
SELECT t.id_transaccion,t.fecha_hora,s.id_estacion,s.id_tanque,s.id_surtidor,
 t.id_combustible,SUM(d.cantidad) cantidad,SUM(d.monto_bs) monto_bs
FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
WHERE t.estado_despacho='DESPACHADA'
GROUP BY t.id_transaccion,t.fecha_hora,s.id_estacion,s.id_tanque,s.id_surtidor,t.id_combustible;

-- Libro de movimientos. INICIAL se incorpora exactamente una vez en su fecha.
CREATE OR REPLACE VIEW v_movimiento_tanque AS
SELECT id_tanque,fecha_inicio fecha_hora,'INICIAL' tipo,stock_inicial cantidad FROM tanque
UNION ALL
SELECT r.id_tanque,r.fecha_hora,'RECEPCION',r.cantidad FROM recepcion_combustible r
UNION ALL
SELECT a.id_tanque,a.fecha_hora,'AJUSTE',a.cantidad FROM ajuste_inventario a
UNION ALL
SELECT v.id_tanque,v.fecha_hora,'DESPACHO',-v.cantidad FROM v_despacho_estacion v;

DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_objects
 WHERE object_name IN ('V_DESPACHO_ESTACION','V_MOVIMIENTO_TANQUE') AND status='VALID' AND object_type='VIEW';
 IF n<>2 THEN RAISE_APPLICATION_ERROR(-20861,'Vistas de estaciones invalidas; consultar USER_ERRORS.'); END IF;
END;
/
PROMPT Vistas de indicadores instaladas. No se reemplazaron datos.
