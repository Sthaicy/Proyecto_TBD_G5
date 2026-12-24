CREATE OR REPLACE TRIGGER trg_tx_contexto
BEFORE INSERT OR UPDATE ON transaccion
FOR EACH ROW
BEGIN
 IF :NEW.id_combustible IS NULL THEN
  SELECT id_combustible INTO :NEW.id_combustible FROM surtidor WHERE id_surtidor=:NEW.id_surtidor;
 END IF;
 :NEW.ref_carga:=:NEW.id_transaccion;
END;
/

-- Objetos reinstalables de la version 2. Requiere columnas y REFERENCIA_TRAYECTO.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
CREATE OR REPLACE TRIGGER trg_cv_snapshot
BEFORE INSERT OR UPDATE ON carga_vehicular
FOR EACH ROW
DECLARE v_cap NUMBER; v_unidad NUMBER; v_simbolo VARCHAR2(10); v_fecha TIMESTAMP; v_comb NUMBER;
BEGIN
 IF INSERTING THEN
  SELECT vc.capacidad_lt,c.id_unidad,u.simbolo,t.fecha_hora,t.id_combustible,
   f.id_tipo_vehiculo,v.id_tipo_uso,f.cilindrada_cc
  INTO v_cap,v_unidad,v_simbolo,v_fecha,v_comb,:NEW.id_tipo_aplicado,:NEW.id_uso_aplicado,:NEW.cilindrada_aplicada
  FROM transaccion t JOIN vehiculo v ON v.id_vehiculo=:NEW.id_vehiculo
  JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
  JOIN vehiculo_combustible vc ON vc.id_vehiculo=v.id_vehiculo AND vc.id_combustible=t.id_combustible
  JOIN combustible c ON c.id_combustible=t.id_combustible JOIN unidad_medida u ON u.id_unidad=c.id_unidad
  WHERE t.id_transaccion=:NEW.id_transaccion;
  SELECT MAX(id_registro_ruat),MAX(id_persona) INTO :NEW.id_ruat_aplicado,:NEW.id_titular_aplicado
  FROM registro_ruat WHERE id_vehiculo=:NEW.id_vehiculo AND fecha_inicio<=v_fecha
   AND (fecha_fin IS NULL OR fecha_fin>v_fecha);
  IF :NEW.cupo_semanal_aplicado IS NULL THEN
   :NEW.cupo_semanal_aplicado:=fn_cupo_semanal(:NEW.id_vehiculo,v_comb);
  END IF;
  :NEW.id_huella_aplicada:=NULL;
  IF :NEW.huella_confirmada=1 THEN
   SELECT MAX(id_huella) INTO :NEW.id_huella_aplicada FROM huella_digital
   WHERE id_persona=:NEW.id_titular_aplicado AND estado='ACTIVA' AND fecha_registro<=v_fecha;
   IF :NEW.id_huella_aplicada IS NULL THEN
    RAISE_APPLICATION_ERROR(-20113,'No hay codigo de huella activo para el titular. Cotizar sin subvencion.'); END IF;
  END IF;
  IF v_simbolo='L' THEN
   :NEW.capacidad_aplicada_lt:=v_cap; :NEW.id_unidad_capacidad:=v_unidad; :NEW.origen_capacidad:='CAPTURADA';
  ELSE
   :NEW.capacidad_aplicada_lt:=NULL; :NEW.id_unidad_capacidad:=NULL; :NEW.origen_capacidad:='NO_APLICA';
  END IF;
 ELSIF :NEW.id_transaccion<>:OLD.id_transaccion OR :NEW.id_vehiculo<>:OLD.id_vehiculo
  OR NVL(:NEW.capacidad_aplicada_lt,-1)<>NVL(:OLD.capacidad_aplicada_lt,-1)
  OR NVL(:NEW.id_unidad_capacidad,-1)<>NVL(:OLD.id_unidad_capacidad,-1)
  OR NVL(:NEW.cupo_semanal_aplicado,-1)<>NVL(:OLD.cupo_semanal_aplicado,-1)
  OR :NEW.huella_confirmada<>:OLD.huella_confirmada
  OR NVL(:NEW.id_huella_aplicada,-1)<>NVL(:OLD.id_huella_aplicada,-1)
  OR :NEW.origen_capacidad<>:OLD.origen_capacidad
  OR NVL(:NEW.id_ruat_aplicado,-1)<>NVL(:OLD.id_ruat_aplicado,-1)
  OR NVL(:NEW.id_titular_aplicado,-1)<>NVL(:OLD.id_titular_aplicado,-1)
  OR NVL(:NEW.id_tipo_aplicado,-1)<>NVL(:OLD.id_tipo_aplicado,-1)
  OR NVL(:NEW.id_uso_aplicado,-1)<>NVL(:OLD.id_uso_aplicado,-1)
  OR NVL(:NEW.cilindrada_aplicada,-1)<>NVL(:OLD.cilindrada_aplicada,-1) THEN
  RAISE_APPLICATION_ERROR(-20112,'La capacidad y el contexto aplicado son historicos e inmutables.');
 END IF;
EXCEPTION WHEN NO_DATA_FOUND THEN
 RAISE_APPLICATION_ERROR(-20113,'La carga requiere una transaccion y combustible compatible con el vehiculo.');
END;
/
CREATE OR REPLACE TRIGGER trg_ruat_historial
BEFORE UPDATE ON registro_ruat
FOR EACH ROW
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM carga_vehicular WHERE id_ruat_aplicado=:OLD.id_registro_ruat;
 IF n>0 THEN
  IF :NEW.id_vehiculo<>:OLD.id_vehiculo OR :NEW.id_persona<>:OLD.id_persona OR :NEW.fecha_inicio<>:OLD.fecha_inicio THEN
   RAISE_APPLICATION_ERROR(-20118,'Titularidad usada: conservar historia y registrar una transferencia.'); END IF;
  SELECT COUNT(*) INTO n FROM carga_vehicular cv JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
   WHERE cv.id_ruat_aplicado=:OLD.id_registro_ruat AND :NEW.fecha_fin IS NOT NULL AND t.fecha_hora>=:NEW.fecha_fin;
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20118,'El fin de titularidad excluye operaciones historicas.'); END IF;
 END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_trayecto_periodos
FOR INSERT OR UPDATE ON referencia_trayecto
COMPOUND TRIGGER
 BEFORE EACH ROW IS v NUMBER;
 BEGIN
  SELECT id_estacion INTO v FROM estacion_servicio WHERE id_estacion=:NEW.id_estacion_origen FOR UPDATE;
 END BEFORE EACH ROW;
 AFTER STATEMENT IS n NUMBER;
 BEGIN
  SELECT COUNT(*) INTO n FROM referencia_trayecto a JOIN referencia_trayecto b
   ON a.id_trayecto<b.id_trayecto AND a.id_estacion_origen=b.id_estacion_origen
   AND a.id_estacion_destino=b.id_estacion_destino
   AND a.vigente_desde<NVL(b.vigente_hasta,DATE '9999-12-31')
   AND b.vigente_desde<NVL(a.vigente_hasta,DATE '9999-12-31');
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20119,'Trayectos ambiguos: vigencias superpuestas para las mismas estaciones.'); END IF;
 END AFTER STATEMENT;
END;
/
CREATE OR REPLACE TRIGGER trg_trayecto_historial
BEFORE UPDATE ON referencia_trayecto
FOR EACH ROW
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM evaluacion_regla WHERE id_trayecto=:OLD.id_trayecto;
 IF n>0 THEN
  IF :NEW.id_estacion_origen<>:OLD.id_estacion_origen OR :NEW.id_estacion_destino<>:OLD.id_estacion_destino
   OR :NEW.distancia_km<>:OLD.distancia_km OR :NEW.tiempo_min_minutos<>:OLD.tiempo_min_minutos
   OR :NEW.vigente_desde<>:OLD.vigente_desde OR :NEW.origen_dato<>:OLD.origen_dato
   OR :NEW.metodologia<>:OLD.metodologia THEN
   RAISE_APPLICATION_ERROR(-20119,'Trayecto utilizado: crear una version nueva.'); END IF;
  SELECT COUNT(*) INTO n FROM evaluacion_regla WHERE id_trayecto=:OLD.id_trayecto
   AND :NEW.vigente_hasta IS NOT NULL AND fin_ventana>=:NEW.vigente_hasta;
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20119,'El fin del trayecto excluye evaluaciones historicas.'); END IF;
 END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_regla_version
BEFORE UPDATE OF id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,id_tipo_uso,id_departamento,zona,valor_limite,tipo_limite,accion,vigente_desde,version_num,id_regla_anterior ON regla
FOR EACH ROW
DECLARE n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM (SELECT id_regla FROM alerta WHERE id_regla=:OLD.id_regla
   UNION ALL SELECT id_regla FROM evaluacion_regla WHERE id_regla=:OLD.id_regla);
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20114,'Regla usada por alertas: crear una nueva version, no modificar su significado.'); END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_regla_comb_hist
BEFORE INSERT OR UPDATE OR DELETE ON regla_combustible
FOR EACH ROW
DECLARE n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM (
   SELECT id_regla FROM alerta WHERE id_regla=NVL(:OLD.id_regla,:NEW.id_regla) OR id_regla=:NEW.id_regla
   UNION ALL SELECT id_regla FROM evaluacion_regla WHERE id_regla=NVL(:OLD.id_regla,:NEW.id_regla) OR id_regla=:NEW.id_regla);
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20114,'No cambiar combustibles de una regla usada por alertas. Crear nueva version.'); END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_ref_historial
BEFORE UPDATE ON referencia_consumo
FOR EACH ROW
DECLARE n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM (SELECT id_referencia FROM alerta WHERE id_referencia=:OLD.id_referencia
   UNION ALL SELECT id_referencia FROM evaluacion_regla WHERE id_referencia=:OLD.id_referencia);
  IF n>0 THEN
    IF :NEW.id_tipo_vehiculo<>:OLD.id_tipo_vehiculo OR :NEW.id_tipo_uso<>:OLD.id_tipo_uso
      OR :NEW.id_combustible<>:OLD.id_combustible OR :NEW.cilindrada_desde<>:OLD.cilindrada_desde
      OR :NEW.cilindrada_hasta<>:OLD.cilindrada_hasta OR :NEW.cantidad_esperada<>:OLD.cantidad_esperada
      OR :NEW.periodo_minutos<>:OLD.periodo_minutos OR :NEW.vigente_desde<>:OLD.vigente_desde
      OR :NEW.metodologia<>:OLD.metodologia THEN
      RAISE_APPLICATION_ERROR(-20115,'Referencia usada: conservar su significado y crear una nueva version.');
    END IF;
    SELECT COUNT(*) INTO n FROM alerta a LEFT JOIN transaccion t ON t.id_transaccion=a.id_transaccion
      WHERE a.id_referencia=:OLD.id_referencia AND :NEW.vigente_hasta IS NOT NULL
      AND NVL(a.fin_ventana,NVL(t.fecha_hora,a.fecha))>=CAST(:NEW.vigente_hasta AS TIMESTAMP);
    SELECT n+COUNT(*) INTO n FROM evaluacion_regla WHERE id_referencia=:OLD.id_referencia
      AND :NEW.vigente_hasta IS NOT NULL AND fin_ventana>=:NEW.vigente_hasta;
    IF n>0 THEN RAISE_APPLICATION_ERROR(-20116,'La nueva vigencia excluye una evaluacion historica.'); END IF;
  END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_regla_fin_vigencia
BEFORE UPDATE OF vigente_hasta ON regla
FOR EACH ROW
DECLARE n NUMBER;
BEGIN
  SELECT COUNT(*) INTO n FROM alerta a LEFT JOIN transaccion t ON t.id_transaccion=a.id_transaccion
    WHERE a.id_regla=:OLD.id_regla AND :NEW.vigente_hasta IS NOT NULL
    AND NVL(a.fin_ventana,NVL(t.fecha_hora,a.fecha))>=CAST(:NEW.vigente_hasta AS TIMESTAMP);
  SELECT n+COUNT(*) INTO n FROM evaluacion_regla WHERE id_regla=:OLD.id_regla
    AND :NEW.vigente_hasta IS NOT NULL AND fin_ventana>=:NEW.vigente_hasta;
  IF n>0 THEN RAISE_APPLICATION_ERROR(-20116,'La nueva vigencia excluye una evaluacion historica.'); END IF;
END;
/

