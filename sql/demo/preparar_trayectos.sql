-- Ejecutar justo antes de demostrar GEOLOCALIZACION y MULTIPLES_ESTACIONES.
-- Importa una operación sintética previa por vehículo, atribuida a admin.prueba.
-- No mueve al operador de estación, no crea alertas ni modifica ventas anteriores.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET TIME_ZONE='-04:00';
DECLARE actor NUMBER; pump NUMBER; precio NUMBER; tarifa NUMBER; comb NUMBER;
 veh NUMBER; persona_id NUMBER; tx NUMBER; n NUMBER; fecha TIMESTAMP;
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20870,'Usar FUEL_APP en FREEPDB1.'); END IF;
 SELECT id_usuario INTO actor FROM usuario_sistema WHERE username='admin.prueba' AND estado='ACTIVO';
 SELECT s.id_surtidor,s.id_combustible INTO pump,comb FROM surtidor s JOIN estacion_servicio e
  ON e.id_estacion=s.id_estacion WHERE e.codigo_anh='DEF-ORIGEN' AND s.codigo='DEFENSA-01';
 SELECT p.id_precio,p.id_tipo_tarifa INTO precio,tarifa FROM precio_combustible p
  JOIN tipo_tarifa t ON t.id_tipo_tarifa=p.id_tipo_tarifa WHERE p.id_combustible=comb
  AND t.codigo='INTERNACIONAL' AND p.vigente_desde<=CURRENT_DATE-1/86400
  AND(p.vigente_hasta IS NULL OR p.vigente_hasta>CURRENT_DATE);
 FOR caso IN (SELECT 'DEFGEO1' placa FROM dual UNION ALL SELECT 'DEFEST1' FROM dual) LOOP
  SELECT COUNT(*) INTO n FROM transaccion WHERE idempotency_key='DEF-ORIGEN-'||caso.placa;
  IF n=0 THEN
   SELECT v.id_vehiculo,rr.id_persona INTO veh,persona_id FROM vehiculo v JOIN registro_ruat rr
    ON rr.id_vehiculo=v.id_vehiculo WHERE v.placa=caso.placa AND rr.fecha_inicio<=CURRENT_DATE
    AND(rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE);
   fecha:=LOCALTIMESTAMP-INTERVAL '5' SECOND;
   INSERT INTO transaccion(id_surtidor,id_persona,id_usuario,tipo_transaccion,fecha_hora,estado,
    estado_despacho,origen_registro,idempotency_key,idempotency_fingerprint) VALUES(pump,persona_id,actor,'CARGA_VEHICULAR',fecha,
    'APROBADA','DESPACHADA','IMPORTACION','DEF-ORIGEN-'||caso.placa,
    -- Marcador exclusivo de importación; estas claves no se reutilizan desde la API.
    RPAD('IMPORTACION-DEF-ORIGEN-'||caso.placa,64,'_')) RETURNING id_transaccion INTO tx;
   INSERT INTO carga_vehicular(id_transaccion,id_vehiculo) VALUES(tx,veh);
   INSERT INTO detalle_transaccion(id_transaccion,id_combustible,id_tipo_tarifa,id_precio,cantidad,precio_unitario_bs,monto_bs)
    SELECT tx,comb,tarifa,precio,20,precio_bs,ROUND(20*precio_bs,2) FROM precio_combustible WHERE id_precio=precio;
   INSERT INTO auditoria(id_usuario,tabla,operacion,id_registro,valor_nuevo,fecha_hora)
    VALUES(actor,'TRANSACCION','INSERT',TO_CHAR(tx),'DEFENSA: importación sintética previa; no venta realizada por operador.cbba.',LOCALTIMESTAMP);
   DBMS_OUTPUT.PUT_LINE(caso.placa||': operación previa importada '||tx);
  ELSE
   DBMS_OUTPUT.PUT_LINE(caso.placa||': la operación previa ya existe. No se cambió su fecha.');
  END IF;
 END LOOP;
 COMMIT;
EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
END;
/
SELECT v.placa,t.fecha_hora,e.nombre estacion FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
 JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo JOIN surtidor s ON s.id_surtidor=t.id_surtidor
 JOIN estacion_servicio e ON e.id_estacion=s.id_estacion WHERE t.idempotency_key LIKE 'DEF-ORIGEN-%';
