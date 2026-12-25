-- Datos aislados para validar el comparador; no es el generador del proyecto.
-- El ejecutor crea un propietario temporal local antes de incluir este archivo.
CREATE TABLE estacion_servicio (
  id_estacion NUMBER PRIMARY KEY, codigo_anh VARCHAR2(30) UNIQUE
);
CREATE TABLE combustible (
  id_combustible NUMBER PRIMARY KEY, nombre VARCHAR2(30) UNIQUE
);
CREATE TABLE surtidor (
  id_surtidor NUMBER PRIMARY KEY, id_estacion NUMBER, id_combustible NUMBER
);
CREATE INDEX ix_perf_surtidor_estacion ON surtidor(id_estacion);
CREATE TABLE transaccion (
  id_transaccion NUMBER PRIMARY KEY, id_surtidor NUMBER,
  fecha_hora TIMESTAMP, estado_despacho VARCHAR2(15)
);
CREATE INDEX ix_tx_surtidor_fecha ON transaccion(id_surtidor,fecha_hora);
CREATE TABLE detalle_transaccion (
  id_transaccion NUMBER, id_combustible NUMBER, cantidad NUMBER(10,2), monto_bs NUMBER(12,2)
);
CREATE INDEX ix_det_tx ON detalle_transaccion(id_transaccion);

INSERT INTO estacion_servicio
SELECT level,'ANH-FICT-'||TO_CHAR(level,'FM000') FROM dual CONNECT BY level<=20;
INSERT INTO combustible VALUES(1,'GASOLINA');
INSERT INTO combustible VALUES(2,'DIESEL');
INSERT INTO surtidor
SELECT level,TRUNC((level-1)/4)+1,CASE WHEN MOD(level-1,4)<2 THEN 1 ELSE 2 END
FROM dual CONNECT BY level<=80;
INSERT INTO transaccion
SELECT level,MOD(level-1,80)+1,
  CAST(DATE '2026-06-01'+MOD(TRUNC((level-1)/80),183)+MOD(level*7919,86400)/86400 AS TIMESTAMP),
  'DESPACHADA'
FROM dual CONNECT BY level<=50000;
INSERT INTO detalle_transaccion
SELECT t.id_transaccion,s.id_combustible,MOD(t.id_transaccion,20)+1,
       (MOD(t.id_transaccion,20)+1)*3.74
FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor;
-- Una misma operacion puede tener dos tramos; COUNT DISTINCT evita duplicarla.
INSERT INTO detalle_transaccion
SELECT t.id_transaccion,s.id_combustible,5,40.50
FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
WHERE MOD(t.id_transaccion,3)=0;
COMMIT;
BEGIN
  DBMS_STATS.GATHER_SCHEMA_STATS(SYS_CONTEXT('USERENV','CURRENT_SCHEMA'),cascade=>TRUE);
END;
/
