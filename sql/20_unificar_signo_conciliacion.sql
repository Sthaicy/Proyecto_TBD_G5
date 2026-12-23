SET ECHO ON
SET FEEDBACK ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    IF USER <> 'FUEL_APP' OR SYS_CONTEXT('USERENV', 'CON_NAME') <> 'FREEPDB1' THEN
        RAISE_APPLICATION_ERROR(-20000, 'Conectate como FUEL_APP a FREEPDB1.');
    END IF;
END;
/

-- Diferencia = última medición física menos saldo teórico a esa fecha; negativo indica faltante.
CREATE OR REPLACE VIEW v_conciliacion_tanque AS
SELECT b.id_tanque,b.unidad,b.fecha_ultima_medicion,b.ultima_medicion,
  b.ultima_medicion - (b.stock_inicial
  +NVL((SELECT SUM(r.cantidad) FROM recepcion_combustible r
    WHERE r.id_tanque=b.id_tanque AND r.fecha_hora>=ta.fecha_inicio
      AND r.fecha_hora<=b.fecha_ultima_medicion),0)
  -NVL((SELECT SUM(d.cantidad) FROM detalle_transaccion d
    JOIN transaccion t ON t.id_transaccion=d.id_transaccion
    JOIN surtidor s ON s.id_surtidor=t.id_surtidor
    WHERE s.id_tanque=b.id_tanque AND t.estado_despacho='DESPACHADA'
      AND t.fecha_hora>=ta.fecha_inicio AND t.fecha_hora<=b.fecha_ultima_medicion),0)
  +NVL((SELECT SUM(a.cantidad) FROM ajuste_inventario a
    WHERE a.id_tanque=b.id_tanque AND a.fecha_hora>=ta.fecha_inicio
      AND a.fecha_hora<=b.fecha_ultima_medicion),0)) AS diferencia
FROM v_balance_tanque b
JOIN tanque ta ON ta.id_tanque=b.id_tanque
WHERE b.fecha_ultima_medicion IS NOT NULL;
/
SHOW ERRORS VIEW v_conciliacion_tanque
