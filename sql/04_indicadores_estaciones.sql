-- Vistas definitivas de indicadores de estaciones. No modifica datos.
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

CREATE OR REPLACE VIEW v_balance_tanque AS
SELECT q.* FROM (
  SELECT ta.id_tanque,ta.id_estacion,ta.id_combustible,ta.codigo,um.simbolo AS unidad,ta.stock_inicial,
    NVL((SELECT SUM(r.cantidad) FROM recepcion_combustible r WHERE r.id_tanque=ta.id_tanque AND r.fecha_hora>=ta.fecha_inicio),0) AS recibido,
    NVL((SELECT SUM(d.cantidad) FROM detalle_transaccion d JOIN transaccion t ON t.id_transaccion=d.id_transaccion JOIN surtidor s ON s.id_surtidor=t.id_surtidor
      WHERE s.id_tanque=ta.id_tanque AND t.estado_despacho='DESPACHADA' AND t.fecha_hora>=ta.fecha_inicio),0) AS vendido,
    NVL((SELECT SUM(a.cantidad) FROM ajuste_inventario a WHERE a.id_tanque=ta.id_tanque AND a.fecha_hora>=ta.fecha_inicio),0) AS ajustes,
    ta.stock_inicial
      +NVL((SELECT SUM(r.cantidad) FROM recepcion_combustible r WHERE r.id_tanque=ta.id_tanque AND r.fecha_hora>=ta.fecha_inicio),0)
      -NVL((SELECT SUM(d.cantidad) FROM detalle_transaccion d JOIN transaccion t ON t.id_transaccion=d.id_transaccion JOIN surtidor s ON s.id_surtidor=t.id_surtidor
        WHERE s.id_tanque=ta.id_tanque AND t.estado_despacho='DESPACHADA' AND t.fecha_hora>=ta.fecha_inicio),0)
      +NVL((SELECT SUM(a.cantidad) FROM ajuste_inventario a WHERE a.id_tanque=ta.id_tanque AND a.fecha_hora>=ta.fecha_inicio),0) AS saldo_teorico,
    (SELECT MAX(m.cantidad) KEEP(DENSE_RANK LAST ORDER BY m.fecha_hora) FROM medicion_tanque m WHERE m.id_tanque=ta.id_tanque) AS ultima_medicion,
    (SELECT MAX(m.fecha_hora) FROM medicion_tanque m WHERE m.id_tanque=ta.id_tanque) AS fecha_ultima_medicion
  FROM tanque ta JOIN combustible c ON c.id_combustible=ta.id_combustible JOIN unidad_medida um ON um.id_unidad=c.id_unidad
) q;
-- Diferencia = última medición física menos saldo teórico a esa fecha; negativo indica faltante.
CREATE OR REPLACE VIEW v_conciliacion_tanque AS
SELECT b.id_tanque,b.unidad,b.fecha_ultima_medicion,b.ultima_medicion,
  b.ultima_medicion - (b.stock_inicial
  +NVL((SELECT SUM(r.cantidad) FROM recepcion_combustible r WHERE r.id_tanque=b.id_tanque AND r.fecha_hora>=ta.fecha_inicio AND r.fecha_hora<=b.fecha_ultima_medicion),0)
  -NVL((SELECT SUM(d.cantidad) FROM detalle_transaccion d JOIN transaccion t ON t.id_transaccion=d.id_transaccion JOIN surtidor s ON s.id_surtidor=t.id_surtidor
    WHERE s.id_tanque=b.id_tanque AND t.estado_despacho='DESPACHADA' AND t.fecha_hora>=ta.fecha_inicio AND t.fecha_hora<=b.fecha_ultima_medicion),0)
  +NVL((SELECT SUM(a.cantidad) FROM ajuste_inventario a WHERE a.id_tanque=b.id_tanque AND a.fecha_hora>=ta.fecha_inicio AND a.fecha_hora<=b.fecha_ultima_medicion),0)) AS diferencia
FROM v_balance_tanque b JOIN tanque ta ON ta.id_tanque=b.id_tanque WHERE b.fecha_ultima_medicion IS NOT NULL;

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
