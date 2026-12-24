-- Politica sintetica, no oficial: litros subvencionados por semana ISO (lunes-domingo).
-- Una misma funcion se usa en cotizaciones web y en el generador historico.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
CREATE OR REPLACE FUNCTION fn_cupo_semanal(p_vehiculo NUMBER,p_combustible NUMBER)
RETURN NUMBER AUTHID DEFINER AS
 cap NUMBER; cc NUMBER; tipo VARCHAR2(100); uso VARCHAR2(100); unidad VARCHAR2(10); factor NUMBER;
BEGIN
 SELECT vc.capacidad_lt,f.cilindrada_cc,UPPER(tv.nombre),UPPER(tu.nombre),u.simbolo
 INTO cap,cc,tipo,uso,unidad
 FROM vehiculo v JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
 JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo JOIN tipo_uso tu ON tu.id_tipo_uso=v.id_tipo_uso
 JOIN vehiculo_combustible vc ON vc.id_vehiculo=v.id_vehiculo AND vc.id_combustible=p_combustible
 JOIN combustible c ON c.id_combustible=vc.id_combustible JOIN unidad_medida u ON u.id_unidad=c.id_unidad
 WHERE v.id_vehiculo=p_vehiculo;
 IF unidad<>'L' THEN RETURN 0; END IF;
 factor:=CASE WHEN uso='TRANSPORTE PUBLICO' THEN 5
  WHEN uso='TRANSPORTE DE CARGA' THEN 4 WHEN tipo='MOTO' THEN 2
  WHEN cc<=1600 THEN 1.5 WHEN cc<=2500 THEN 2 ELSE 2.5 END;
 RETURN ROUND(cap*factor,2);
EXCEPTION WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20232,'Vehiculo sin perfil de cupo compatible.');
END;
/
