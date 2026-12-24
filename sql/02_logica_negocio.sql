-- Motor definitivo de reglas, alertas, historial, estado de cuentas y bloqueo de stock.
-- Ejecutar como FUEL_APP sobre el modelo completo; no crea ni migra tablas.
SET SERVEROUTPUT ON
SET DEFINE OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN
  IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
    RAISE_APPLICATION_ERROR(-20230,'Usar FUEL_APP en FREEPDB1.');
  END IF;
END;
/
INSERT INTO unidad_medida(nombre,simbolo)
SELECT 'Unidad','u' FROM dual WHERE NOT EXISTS
 (SELECT 1 FROM unidad_medida WHERE UPPER(nombre) IN ('UNIDAD','UNIDADES') OR UPPER(simbolo) IN ('U','UN','UND'));
MERGE INTO tipo_regla t USING (
 SELECT 'MULTIPLES_ESTACIONES' codigo,'ESTACIONES' unidad,'Numero de estaciones distintas por vehiculo y ventana' descripcion FROM dual UNION ALL
 SELECT 'CAPACIDAD_ACUMULADA','PORCENTAJE','Porcentaje de capacidad adquirido en una ventana; 200 equivale al doble' FROM dual UNION ALL
 SELECT 'CONSUMO_ESPERADO','PORCENTAJE','Porcentaje adicional sobre referencia ficticia por categoria, uso y cilindrada' FROM dual UNION ALL
 SELECT 'CONCENTRACION_PROPIETARIO','LITROS','Litros adquiridos por una persona con varios vehiculos en una ventana' FROM dual UNION ALL
 SELECT 'CUPO_SUBVENCIONADO','LITROS','Cupo subvencionado por vehiculo; el excedente cambia de tarifa' FROM dual
) s ON(t.codigo=s.codigo)
WHEN NOT MATCHED THEN INSERT(codigo,categoria,unidad_valor,descripcion)
 VALUES(s.codigo,'ANOMALIA',s.unidad,s.descripcion);
COMMIT;

CREATE OR REPLACE PROCEDURE validar_parametros_alerta(
 p_tipo NUMBER,p_periodo NUMBER,p_umbral NUMBER,p_limite VARCHAR2,p_accion VARCHAR2
) AUTHID DEFINER AS
 v_codigo tipo_regla.codigo%TYPE; v_unidad tipo_regla.unidad_valor%TYPE; v_dias NUMBER;
BEGIN
 SELECT codigo,unidad_valor INTO v_codigo,v_unidad FROM tipo_regla WHERE id_tipo_regla=p_tipo;
 IF p_umbral IS NULL OR p_umbral<=0 OR p_limite IS NULL OR p_limite<>'INDIVIDUAL' THEN
   RAISE_APPLICATION_ERROR(-20231,'Umbral positivo y limite INDIVIDUAL requeridos.'); END IF;
 IF v_codigo='CUPO_SUBVENCIONADO' THEN
   IF p_accion IS NULL OR p_accion<>'COBRAR_EXCEDENTE' THEN
     RAISE_APPLICATION_ERROR(-20231,'El cupo requiere COBRAR_EXCEDENTE.'); END IF;
 ELSIF v_codigo NOT IN ('CAPACIDAD_TANQUE','LIMITE_VOLUMEN','LIMITE_FRECUENCIA','MAX_VEHICULOS',
   'MULTIPLES_ESTACIONES','CAPACIDAD_ACUMULADA','GEOLOCALIZACION','CONSUMO_ESPERADO','CONCENTRACION_PROPIETARIO')
   OR p_accion IS NULL OR p_accion<>'GENERAR_ALERTA' THEN
   RAISE_APPLICATION_ERROR(-20231,'Tipo o accion no soportados por el motor.');
 END IF;
 IF (v_codigo IN ('CAPACIDAD_TANQUE','CAPACIDAD_ACUMULADA','CONSUMO_ESPERADO') AND v_unidad<>'PORCENTAJE')
 OR (v_codigo IN ('LIMITE_VOLUMEN','CONCENTRACION_PROPIETARIO','CUPO_SUBVENCIONADO') AND v_unidad<>'LITROS')
 OR (v_codigo='LIMITE_FRECUENCIA' AND v_unidad<>'CARGAS')
 OR (v_codigo='MULTIPLES_ESTACIONES' AND v_unidad<>'ESTACIONES')
 OR (v_codigo='MAX_VEHICULOS' AND v_unidad<>'VEHICULOS')
 OR (v_codigo='GEOLOCALIZACION' AND v_unidad<>'FACTOR') THEN
   RAISE_APPLICATION_ERROR(-20231,'Unidad incompatible con el tipo de regla.'); END IF;
 IF v_codigo NOT IN ('CAPACIDAD_TANQUE','MAX_VEHICULOS') THEN
   IF p_periodo IS NULL THEN RAISE_APPLICATION_ERROR(-20231,'Selecciona un periodo para esta regla.'); END IF;
   SELECT dias INTO v_dias FROM tipo_periodo WHERE id_tipo_periodo=p_periodo;
   IF v_dias IS NULL OR v_dias<=0 THEN RAISE_APPLICATION_ERROR(-20231,'El periodo debe tener dias positivos.'); END IF;
   IF v_codigo='CUPO_SUBVENCIONADO' AND v_dias<>7 THEN RAISE_APPLICATION_ERROR(-20231,'El cupo subvencionado debe ser semanal (7 dias).'); END IF;
 END IF;
 IF v_codigo IN ('LIMITE_FRECUENCIA','MULTIPLES_ESTACIONES','MAX_VEHICULOS') AND p_umbral<>TRUNC(p_umbral) THEN
   RAISE_APPLICATION_ERROR(-20231,'El limite de conteo debe ser entero.'); END IF;
EXCEPTION WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20231,'Tipo o periodo inexistente.');
END;
/
CREATE OR REPLACE TRIGGER trg_validar_motor_regla
BEFORE INSERT OR UPDATE OF id_tipo_regla,id_tipo_periodo,valor_limite,tipo_limite,accion ON regla
FOR EACH ROW
BEGIN
 validar_parametros_alerta(:NEW.id_tipo_regla,:NEW.id_tipo_periodo,:NEW.valor_limite,:NEW.tipo_limite,:NEW.accion);
END;
/

CREATE OR REPLACE FUNCTION fn_volumen_vehiculo(
 p_vehiculo NUMBER,p_combustible NUMBER,p_inicio TIMESTAMP,p_fin TIMESTAMP,p_tx NUMBER
) RETURN NUMBER AUTHID DEFINER AS v_total NUMBER;
BEGIN
 SELECT NVL(SUM(d.cantidad),0) INTO v_total FROM transaccion t
 JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
 JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
 WHERE cv.id_vehiculo=p_vehiculo AND d.id_combustible=p_combustible AND t.estado_despacho='DESPACHADA'
 AND t.fecha_hora>p_inicio AND (t.fecha_hora<p_fin OR(t.fecha_hora=p_fin AND t.id_transaccion<=p_tx));
 RETURN v_total;
END;
/

CREATE OR REPLACE PROCEDURE evaluar_alertas_venta(p_tx IN NUMBER,p_generadas OUT NUMBER)
AUTHID DEFINER AS
 v_veh NUMBER; v_persona NUMBER; v_titular NUMBER; v_fecha TIMESTAMP; v_comb NUMBER; v_cantidad NUMBER;
 v_cap NUMBER; v_unidad NUMBER; v_simbolo VARCHAR2(10); v_tipo NUMBER; v_uso NUMBER;
 v_cilindrada NUMBER; v_departamento NUMBER; v_zona VARCHAR2(10); v_municipio NUMBER;
 v_estacion NUMBER; v_estacion_anterior NUMBER; v_trayecto NUMBER; v_resultado VARCHAR2(15);
 v_inicio TIMESTAMP; v_observado NUMBER; v_umbral NUMBER; v_alerta NUMBER; v_ref NUMBER;
 v_unidad_eval NUMBER; v_unidad_conteo NUMBER; v_unidad_min NUMBER; v_detalle VARCHAR2(400);
 v_anterior NUMBER; v_anterior_fecha TIMESTAMP; v_origen NUMBER; v_viaje NUMBER;
 v_esperado NUMBER; v_minutos NUMBER; v_num NUMBER; v_dummy NUMBER;
 v_motivo VARCHAR2(1000); v_nivel VARCHAR2(10); v_ratio NUMBER; v_no_aplica BOOLEAN;
BEGIN
 p_generadas:=0;
 SELECT cv.id_vehiculo,t.id_persona,t.fecha_hora,t.id_combustible,cv.capacidad_aplicada_lt,
        c.id_unidad,u.simbolo,cv.id_tipo_aplicado,cv.id_uso_aplicado,cv.cilindrada_aplicada,m.id_departamento,m.zona,m.id_municipio,cv.id_titular_aplicado,e.id_estacion
 INTO v_veh,v_persona,v_fecha,v_comb,v_cap,v_unidad,v_simbolo,v_tipo,v_uso,v_cilindrada,v_departamento,v_zona,v_municipio,v_titular,v_estacion
 FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
 JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
 JOIN combustible c ON c.id_combustible=t.id_combustible JOIN unidad_medida u ON u.id_unidad=c.id_unidad
 JOIN surtidor s ON s.id_surtidor=t.id_surtidor JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
 JOIN municipio m ON m.id_municipio=e.id_municipio
 WHERE t.id_transaccion=p_tx AND t.estado_despacho='DESPACHADA';
 -- Titularidad, categoria, uso y cilindrada son los capturados al registrar la carga.
 -- Mismo orden de bloqueo que el backend: vehiculo, despues persona.
 SELECT id_vehiculo INTO v_dummy FROM vehiculo WHERE id_vehiculo=v_veh FOR UPDATE;
 SELECT id_persona INTO v_dummy FROM persona WHERE id_persona=v_persona FOR UPDATE;
 SELECT NVL(SUM(cantidad),0) INTO v_cantidad FROM detalle_transaccion WHERE id_transaccion=p_tx;
 IF v_cantidad<=0 THEN RAISE_APPLICATION_ERROR(-20232,'La venta requiere detalles completos.'); END IF;
 SELECT MIN(id_unidad) INTO v_unidad_conteo FROM unidad_medida
 WHERE UPPER(nombre) IN ('UNIDAD','UNIDADES') OR UPPER(simbolo) IN ('U','UN','UND');
 SELECT MIN(id_unidad) INTO v_unidad_min FROM unidad_medida WHERE simbolo='min';

 FOR r IN (
 SELECT r.*,tr.codigo,tp.dias FROM regla r JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
 LEFT JOIN tipo_periodo tp ON tp.id_tipo_periodo=r.id_tipo_periodo
 WHERE r.estado='ACTIVA' AND r.accion='GENERAR_ALERTA' AND r.tipo_limite='INDIVIDUAL'
 AND r.vigente_desde<=v_fecha AND (r.vigente_hasta IS NULL OR r.vigente_hasta>v_fecha)
 AND (r.id_tipo_vehiculo IS NULL OR r.id_tipo_vehiculo=v_tipo)
 AND (r.id_tipo_uso IS NULL OR r.id_tipo_uso=v_uso)
 AND (r.id_departamento IS NULL OR r.id_departamento=v_departamento)
 AND (r.zona IS NULL OR r.zona=v_zona)
 AND (NOT EXISTS(SELECT 1 FROM regla_combustible rc WHERE rc.id_regla=r.id_regla)
   OR EXISTS(SELECT 1 FROM regla_combustible rc WHERE rc.id_regla=r.id_regla AND rc.id_combustible=v_comb))
 ORDER BY r.id_regla FOR UPDATE OF r.estado
 ) LOOP
  validar_parametros_alerta(r.id_tipo_regla,r.id_tipo_periodo,r.valor_limite,r.tipo_limite,r.accion);
  v_inicio:=v_fecha-NUMTODSINTERVAL(NVL(r.dias,0),'DAY');
  v_observado:=NULL; v_umbral:=r.valor_limite; v_unidad_eval:=v_unidad;
  v_ref:=NULL; v_trayecto:=NULL; v_anterior:=NULL; v_motivo:=NULL; v_no_aplica:=FALSE;
  v_detalle:=SUBSTR(r.codigo||' / version '||r.version_num||'. ',1,180);
  CASE r.codigo
   WHEN 'CAPACIDAD_TANQUE' THEN
    IF v_simbolo='L' AND v_cap>0 THEN
     v_observado:=v_cantidad; v_umbral:=v_cap*r.valor_limite/100;
    ELSIF v_simbolo<>'L' THEN v_motivo:='El combustible no está medido en litros.';
    ELSE v_motivo:='No hay una capacidad de tanque válida para el vehículo.';
    END IF;
   WHEN 'LIMITE_VOLUMEN' THEN
    IF v_simbolo='L' THEN v_observado:=fn_volumen_vehiculo(v_veh,v_comb,v_inicio,v_fecha,p_tx);
    ELSE v_motivo:='El combustible no está medido en litros.';
    END IF;
   WHEN 'CAPACIDAD_ACUMULADA' THEN
    IF v_simbolo='L' AND v_cap>0 THEN
     v_observado:=fn_volumen_vehiculo(v_veh,v_comb,v_inicio,v_fecha,p_tx); v_umbral:=v_cap*r.valor_limite/100;
    ELSIF v_simbolo<>'L' THEN v_motivo:='El combustible no está medido en litros.';
    ELSE v_motivo:='No hay una capacidad de tanque válida para el vehículo.';
    END IF;
   WHEN 'LIMITE_FRECUENCIA' THEN
    IF v_unidad_conteo IS NULL THEN v_motivo:='No está configurada una unidad de conteo.';
    ELSE
     SELECT COUNT(*) INTO v_observado FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
     WHERE cv.id_vehiculo=v_veh AND t.id_combustible=v_comb AND t.estado_despacho='DESPACHADA'
     AND t.fecha_hora>v_inicio AND (t.fecha_hora<v_fecha OR(t.fecha_hora=v_fecha AND t.id_transaccion<=p_tx));
     v_unidad_eval:=v_unidad_conteo;
    END IF;
   WHEN 'MULTIPLES_ESTACIONES' THEN
    IF v_unidad_conteo IS NULL THEN v_motivo:='No está configurada una unidad de conteo.';
    ELSE
     SELECT COUNT(DISTINCT s.id_estacion) INTO v_observado FROM transaccion t
     JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion JOIN surtidor s ON s.id_surtidor=t.id_surtidor
     WHERE cv.id_vehiculo=v_veh AND t.id_combustible=v_comb AND t.estado_despacho='DESPACHADA'
     AND t.fecha_hora>v_inicio AND (t.fecha_hora<v_fecha OR(t.fecha_hora=v_fecha AND t.id_transaccion<=p_tx));
     v_unidad_eval:=v_unidad_conteo;
    END IF;
   WHEN 'MAX_VEHICULOS' THEN
    IF v_titular IS NULL THEN v_motivo:='No hay titularidad vigente para la operación.';
    ELSIF v_unidad_conteo IS NULL THEN v_motivo:='No está configurada una unidad de conteo.';
    ELSE
     SELECT COUNT(DISTINCT id_vehiculo) INTO v_observado FROM registro_ruat
     WHERE id_persona=v_titular AND fecha_inicio<=v_fecha AND(fecha_fin IS NULL OR fecha_fin>v_fecha);
     v_unidad_eval:=v_unidad_conteo;
    END IF;
   WHEN 'CONCENTRACION_PROPIETARIO' THEN
    IF v_titular IS NULL THEN v_motivo:='No hay titularidad vigente para la operación.';
    ELSIF v_simbolo='L' THEN
     SELECT COUNT(DISTINCT cv.id_vehiculo),NVL(SUM(d.cantidad),0) INTO v_num,v_observado
     FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
     JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
     WHERE cv.id_titular_aplicado=v_titular
     AND t.estado_despacho='DESPACHADA' AND d.id_combustible=v_comb
     AND t.fecha_hora>v_inicio AND(t.fecha_hora<v_fecha OR(t.fecha_hora=v_fecha AND t.id_transaccion<=p_tx));
     IF v_num<2 THEN v_observado:=NULL; v_no_aplica:=TRUE;
     END IF;
    ELSE v_motivo:='El combustible no está medido en litros.';
    END IF;
   WHEN 'CONSUMO_ESPERADO' THEN
    IF v_simbolo='L' THEN
     BEGIN
      SELECT id_referencia,cantidad_esperada,periodo_minutos INTO v_ref,v_esperado,v_minutos
      FROM referencia_consumo WHERE id_tipo_vehiculo=v_tipo AND id_tipo_uso=v_uso AND id_combustible=v_comb
      AND v_cilindrada BETWEEN cilindrada_desde AND cilindrada_hasta
      AND vigente_desde<=v_fecha AND(vigente_hasta IS NULL OR vigente_hasta>v_fecha);
      v_observado:=fn_volumen_vehiculo(v_veh,v_comb,v_inicio,v_fecha,p_tx);
      v_umbral:=v_esperado*(r.dias*1440/v_minutos)*(1+r.valor_limite/100);
     EXCEPTION WHEN NO_DATA_FOUND THEN v_motivo:='No existe una referencia de consumo vigente para el vehículo y combustible.';
     END;
    ELSE v_motivo:='El combustible no está medido en litros.';
    END IF;
   WHEN 'GEOLOCALIZACION' THEN
    BEGIN
     BEGIN
      SELECT id_transaccion,fecha_hora,id_municipio,id_estacion INTO v_anterior,v_anterior_fecha,v_origen,v_estacion_anterior FROM (
        SELECT t.id_transaccion,t.fecha_hora,e.id_municipio,e.id_estacion FROM transaccion t
        JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion JOIN surtidor s ON s.id_surtidor=t.id_surtidor
        JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
        WHERE cv.id_vehiculo=v_veh AND t.estado_despacho='DESPACHADA' AND t.fecha_hora>v_inicio
        AND(t.fecha_hora<v_fecha OR(t.fecha_hora=v_fecha AND t.id_transaccion<p_tx))
        ORDER BY t.fecha_hora DESC,t.id_transaccion DESC) WHERE ROWNUM=1;
     EXCEPTION WHEN NO_DATA_FOUND THEN
      v_no_aplica:=TRUE;
     END;
     IF v_anterior IS NOT NULL AND v_estacion_anterior=v_estacion THEN
      v_no_aplica:=TRUE;
     ELSIF v_anterior IS NOT NULL THEN
      BEGIN
       SELECT id_trayecto,tiempo_min_minutos INTO v_trayecto,v_viaje FROM referencia_trayecto
        WHERE id_estacion_origen=v_estacion_anterior AND id_estacion_destino=v_estacion
         AND vigente_desde<=v_fecha AND(vigente_hasta IS NULL OR vigente_hasta>v_fecha);
      EXCEPTION WHEN NO_DATA_FOUND THEN
       -- Compatibilidad con fixtures/estaciones antiguas sin coordenadas propias.
       -- Las sedes nuevas con ubicacion no sustituyen una ruta faltante por una estimacion silenciosa.
       SELECT COUNT(*) INTO v_num FROM estacion_servicio WHERE id_estacion IN(v_estacion_anterior,v_estacion)
         AND latitud IS NOT NULL AND longitud IS NOT NULL AND origen_ubicacion IN ('SIMULADA','VERIFICADA');
       IF v_num>0 THEN
        v_motivo:='No hay referencia de trayecto vigente entre las estaciones.';
       ELSIF v_origen=v_municipio THEN v_no_aplica:=TRUE;
       ELSE
        BEGIN
         SELECT tiempo_min_minutos INTO v_viaje FROM tiempo_viaje
          WHERE id_origen=v_origen AND id_destino=v_municipio AND fecha_actualizacion<=v_fecha;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_motivo:='No hay un tiempo de viaje vigente para los municipios del trayecto.';
        END;
       END IF;
      END;
      IF v_motivo IS NULL AND NOT v_no_aplica THEN
       v_observado:=EXTRACT(DAY FROM (v_fecha-v_anterior_fecha))*1440
        +EXTRACT(HOUR FROM (v_fecha-v_anterior_fecha))*60
        +EXTRACT(MINUTE FROM (v_fecha-v_anterior_fecha))
        +EXTRACT(SECOND FROM (v_fecha-v_anterior_fecha))/60;
       v_umbral:=v_viaje*r.valor_limite; v_inicio:=v_anterior_fecha; v_unidad_eval:=v_unidad_min;
       IF v_unidad_min IS NULL THEN
        v_observado:=NULL; v_motivo:='No esta configurada una unidad de minutos.';
       END IF;
      END IF;
     END IF;
    EXCEPTION WHEN NO_DATA_FOUND THEN
     v_observado:=NULL; v_motivo:='Falta información geográfica necesaria para evaluar el trayecto.';
    END;
   ELSE RAISE_APPLICATION_ERROR(-20231,'Tipo no implementado.');
  END CASE;
  IF v_observado IS NULL AND v_motivo IS NULL AND NOT v_no_aplica THEN
   v_motivo:='Falta información necesaria para evaluar esta regla.';
  END IF;
  v_resultado:=CASE WHEN v_no_aplica THEN 'NO_APLICA'
   WHEN v_motivo IS NOT NULL THEN 'NO_EVALUABLE'
   WHEN (r.codigo='GEOLOCALIZACION' AND v_observado<v_umbral)
     OR(r.codigo<>'GEOLOCALIZACION' AND v_observado>v_umbral) THEN 'INCUMPLE'
   ELSE 'CUMPLE' END;
  MERGE INTO evaluacion_regla e USING(SELECT r.id_regla id_regla,p_tx id_transaccion FROM dual) x
   ON(e.id_regla=x.id_regla AND e.id_transaccion=x.id_transaccion)
   WHEN MATCHED THEN UPDATE SET e.fecha=LOCALTIMESTAMP,e.motivo=NVL(v_motivo,v_resultado),
    e.resultado=v_resultado,e.version_regla=r.version_num,e.valor_observado=ROUND(v_observado,4),
    e.valor_umbral=ROUND(v_umbral,4),e.id_unidad=v_unidad_eval,e.inicio_ventana=v_inicio,
    e.fin_ventana=v_fecha,e.id_referencia=v_ref,e.id_trayecto=v_trayecto
   WHEN NOT MATCHED THEN INSERT(id_regla,id_transaccion,id_vehiculo,fecha,motivo,resultado,version_regla,
    valor_observado,valor_umbral,id_unidad,inicio_ventana,fin_ventana,id_referencia,id_trayecto)
   VALUES(x.id_regla,x.id_transaccion,v_veh,LOCALTIMESTAMP,NVL(v_motivo,v_resultado),v_resultado,r.version_num,
    ROUND(v_observado,4),ROUND(v_umbral,4),v_unidad_eval,v_inicio,v_fecha,v_ref,v_trayecto);
  IF v_observado IS NOT NULL AND ((r.codigo='GEOLOCALIZACION' AND v_observado<v_umbral)
     OR(r.codigo<>'GEOLOCALIZACION' AND v_observado>v_umbral)) THEN
   IF v_unidad_eval IS NULL THEN RAISE_APPLICATION_ERROR(-20232,'Falta unidad de evaluacion del motor.'); END IF;
   IF v_umbral<=0 THEN v_ratio:=1;
   ELSIF r.codigo='GEOLOCALIZACION' THEN v_ratio:=(v_umbral-v_observado)/v_umbral;
   ELSE v_ratio:=(v_observado-v_umbral)/v_umbral;
   END IF;
   v_nivel:=CASE WHEN v_ratio<=0.10 THEN 'BAJA' WHEN v_ratio<=0.25 THEN 'MEDIA'
     WHEN v_ratio<=0.50 THEN 'ALTA' ELSE 'CRITICA' END;
   v_detalle:=SUBSTR(v_detalle||'Observado '||TO_CHAR(ROUND(v_observado,4))||'; umbral '||TO_CHAR(ROUND(v_umbral,4))||
     '. Ventana '||TO_CHAR(v_inicio,'YYYY-MM-DD HH24:MI:SS')||' a '||TO_CHAR(v_fecha,'YYYY-MM-DD HH24:MI:SS')||
     '. Requiere revision, no demuestra fraude.',1,400);
   BEGIN
    INSERT INTO alerta(id_regla,id_transaccion,id_vehiculo,fecha,nivel,detalle,estado,
     valor_observado,valor_umbral_aplicado,id_unidad_evaluacion,inicio_ventana,fin_ventana,
     id_referencia,clave_deteccion,origen_evidencia)
    VALUES(r.id_regla,p_tx,v_veh,v_fecha,v_nivel,v_detalle,'PENDIENTE',ROUND(v_observado,4),ROUND(v_umbral,4),
     v_unidad_eval,v_inicio,v_fecha,v_ref,'MOTOR:'||p_tx||':'||r.id_regla,'CALCULADA') RETURNING id_alerta INTO v_alerta;
    p_generadas:=p_generadas+1;
    INSERT INTO alerta_operacion(id_alerta,id_transaccion)
    SELECT v_alerta,t.id_transaccion FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
    WHERE t.estado_despacho='DESPACHADA'
     AND ((r.codigo='CONCENTRACION_PROPIETARIO' AND cv.id_titular_aplicado=v_titular) OR
          (r.codigo<>'CONCENTRACION_PROPIETARIO' AND cv.id_vehiculo=v_veh))
     AND (r.codigo='GEOLOCALIZACION' OR t.id_combustible=v_comb)
     AND ((r.codigo IN ('CAPACIDAD_TANQUE','MAX_VEHICULOS') AND t.id_transaccion=p_tx)
       OR(r.codigo='GEOLOCALIZACION' AND t.id_transaccion IN(p_tx,v_anterior))
       OR(r.codigo NOT IN('CAPACIDAD_TANQUE','MAX_VEHICULOS','GEOLOCALIZACION') AND t.fecha_hora>v_inicio
           AND(t.fecha_hora<v_fecha OR(t.fecha_hora=v_fecha AND t.id_transaccion<=p_tx))));
   EXCEPTION WHEN DUP_VAL_ON_INDEX THEN
    -- Solo es idempotente si la alerta ya existe; otros duplicados deben fallar.
    SELECT COUNT(*) INTO v_num FROM alerta WHERE clave_deteccion='MOTOR:'||p_tx||':'||r.id_regla;
    IF v_num=0 THEN RAISE; END IF;
   END;
  END IF;
 END LOOP;
EXCEPTION WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20232,'Venta o contexto no encontrados.');
END;
/
INSERT INTO unidad_medida(nombre,simbolo)
SELECT 'Minuto','min' FROM dual WHERE NOT EXISTS(SELECT 1 FROM unidad_medida WHERE simbolo='min');
COMMIT;
-- La creacion automatica identifica al operador de la venta; la revision conserva su propio autor.
CREATE OR REPLACE TRIGGER trg_alerta_historial
AFTER INSERT OR UPDATE OF estado,id_usuario_revisor,fecha_revision,observacion_revision ON alerta
FOR EACH ROW
DECLARE v_actor NUMBER; v_nota VARCHAR2(400);
BEGIN
 IF INSERTING THEN
  v_actor:=NULL;
  v_nota:='Alta de alerta. Usuario tecnico registrado; evidencia de carga inicial.';
  IF :NEW.origen_evidencia='CALCULADA' THEN
   SELECT id_usuario INTO v_actor FROM transaccion WHERE id_transaccion=:NEW.id_transaccion;
   v_nota:='Motor PL/SQL: deteccion automatica al registrar la venta del operador. Requiere revision.';
  END IF;
  INSERT INTO historial_alerta(id_alerta,id_usuario,fecha_hora,estado_nuevo,tipo_evento,observacion)
   VALUES(:NEW.id_alerta,v_actor,:NEW.fecha,:NEW.estado,'CREACION',v_nota);
 ELSIF :NEW.estado<>:OLD.estado OR NVL(:NEW.id_usuario_revisor,-1)<>NVL(:OLD.id_usuario_revisor,-1)
  OR NVL(:NEW.observacion_revision,CHR(1))<>NVL(:OLD.observacion_revision,CHR(1))
  OR NVL(:NEW.fecha_revision,TIMESTAMP '1900-01-01 00:00:00')<>NVL(:OLD.fecha_revision,TIMESTAMP '1900-01-01 00:00:00') THEN
  INSERT INTO historial_alerta(id_alerta,id_usuario,fecha_hora,estado_anterior,estado_nuevo,tipo_evento,observacion)
   VALUES(:NEW.id_alerta,:NEW.id_usuario_revisor,NVL(:NEW.fecha_revision,LOCALTIMESTAMP),:OLD.estado,:NEW.estado,
    'REVISION',NVL(:NEW.observacion_revision,'Cambio de metadatos de revision.'));
 END IF;
END;
/
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_objects WHERE object_name IN ('VALIDAR_PARAMETROS_ALERTA','TRG_VALIDAR_MOTOR_REGLA',
  'FN_VOLUMEN_VEHICULO','EVALUAR_ALERTAS_VENTA','TRG_ALERTA_HISTORIAL') AND status='INVALID';
 IF n>0 THEN RAISE_APPLICATION_ERROR(-20233,'Objetos invalidos; consulta USER_ERRORS.'); END IF;
END;
/

CREATE OR REPLACE PROCEDURE cambiar_estado_usuario_web (
  p_actor_id IN NUMBER,
  p_usuario_id IN NUMBER,
  p_estado IN VARCHAR2
) AUTHID DEFINER AS
  v_rol_admin rol.id_rol%TYPE;
  v_actor usuario_sistema.id_usuario%TYPE;
  v_estado_anterior usuario_sistema.estado%TYPE;
BEGIN
  IF p_estado IS NULL OR p_estado NOT IN ('ACTIVO', 'INACTIVO') THEN
    RAISE_APPLICATION_ERROR(-20211, 'Estado de cuenta no permitido.');
  END IF;

  BEGIN
    -- Serializa los cambios de estado para validar al administrador tras cada cambio concurrente.
    SELECT id_rol INTO v_rol_admin
    FROM rol
    WHERE nombre = 'ADMINISTRADOR'
    FOR UPDATE;

    SELECT id_usuario INTO v_actor
    FROM usuario_sistema
    WHERE id_usuario = p_actor_id AND id_rol = v_rol_admin AND estado = 'ACTIVO'
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20212, 'Se requiere un administrador activo.');
  END;

  IF v_actor = p_usuario_id THEN
    RAISE_APPLICATION_ERROR(-20213, 'No puedes cambiar el estado de tu propia cuenta.');
  END IF;

  BEGIN
    SELECT estado INTO v_estado_anterior
    FROM usuario_sistema
    WHERE id_usuario = p_usuario_id
    FOR UPDATE;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20214, 'La cuenta indicada no existe.');
  END;

  IF v_estado_anterior NOT IN ('ACTIVO', 'INACTIVO') THEN
    RAISE_APPLICATION_ERROR(-20211, 'El estado actual de la cuenta requiere otro procedimiento.');
  END IF;

  IF v_estado_anterior = p_estado THEN
    RETURN;
  END IF;

  SAVEPOINT estado_usuario_web_cambio;
  BEGIN
    UPDATE usuario_sistema
    SET estado = p_estado
    WHERE id_usuario = p_usuario_id;

    INSERT INTO auditoria (
      id_usuario, tabla, operacion, id_registro, valor_anterior, valor_nuevo, fecha_hora
    ) VALUES (
      v_actor, 'USUARIO_SISTEMA', 'UPDATE', TO_CHAR(p_usuario_id),
      v_estado_anterior, p_estado, LOCALTIMESTAMP
    );
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK TO estado_usuario_web_cambio;
      RAISE;
  END;
END cambiar_estado_usuario_web;
/

SHOW ERRORS PROCEDURE cambiar_estado_usuario_web

CREATE OR REPLACE PROCEDURE bloquear_stock_surtidor(
  p_surtidor IN NUMBER,
  p_estacion OUT NUMBER,
  p_unidad OUT VARCHAR2,
  p_stock OUT NUMBER
) AUTHID DEFINER AS
  v_tanque NUMBER;
BEGIN
  SELECT s.id_estacion,s.id_tanque INTO p_estacion,v_tanque
  FROM surtidor s JOIN tanque ta ON ta.id_tanque=s.id_tanque
  WHERE s.id_surtidor=p_surtidor
  FOR UPDATE OF s.id_surtidor,ta.id_tanque;

  SELECT unidad,saldo_teorico INTO p_unidad,p_stock
  FROM v_balance_tanque WHERE id_tanque=v_tanque;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20240,'Surtidor o balance de stock no encontrado.');
END bloquear_stock_surtidor;
/
SHOW ERRORS PROCEDURE bloquear_stock_surtidor

DECLARE
  v_valido NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_valido
  FROM user_objects
  WHERE object_name = 'CAMBIAR_ESTADO_USUARIO_WEB'
    AND object_type = 'PROCEDURE'
    AND status = 'VALID';

  IF v_valido <> 1 THEN
    RAISE_APPLICATION_ERROR(-20216, 'El procedimiento de estado no compilo correctamente.');
  END IF;
  SELECT COUNT(*) INTO v_valido
  FROM user_objects
  WHERE object_name = 'BLOQUEAR_STOCK_SURTIDOR'
    AND object_type = 'PROCEDURE'
    AND status = 'VALID';
  IF v_valido <> 1 THEN
    RAISE_APPLICATION_ERROR(-20240, 'El procedimiento de stock no compilo correctamente.');
  END IF;
END;
/


PROMPT Logica PL/SQL instalada y validada.
