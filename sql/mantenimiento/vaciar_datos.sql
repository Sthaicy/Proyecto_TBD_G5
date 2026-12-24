-- DESTRUCTIVO: elimina datos operativos, conserva cuatro cuentas, sus personas, roles y contrasenas.
-- Detener todos los backends y obtener respaldo frio verificado ANTES de ejecutar.
-- No borra usuarios Oracle, tablas, procedimientos, permisos ni volumenes.
SET SERVEROUTPUT ON
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
WHENEVER OSERROR EXIT FAILURE ROLLBACK
DECLARE
 n NUMBER; v_estado VARCHAR2(10); v_desactivado BOOLEAN:=FALSE;
 PROCEDURE borrar(p_tabla VARCHAR2) IS BEGIN EXECUTE IMMEDIATE 'DELETE FROM '||p_tabla; END;
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20801,'Ejecutar como FUEL_APP en FREEPDB1.'); END IF;
 SELECT COUNT(*) INTO n FROM usuario_sistema u JOIN rol r ON r.id_rol=u.id_rol
 WHERE u.estado='ACTIVO' AND (
  (u.username='admin.prueba' AND r.nombre='ADMINISTRADOR') OR
  (u.username='analista.prueba' AND r.nombre='ANALISTA') OR
  (u.username='auditor.demo' AND r.nombre IN ('AUDITOR','SUPERVISOR')) OR
  (u.username='operador.cbba' AND r.nombre IN ('OPERADOR_ESTACION','OPERADOR')));
 IF n<>4 THEN RAISE_APPLICATION_ERROR(-20801,'Faltan las cuatro cuentas ACTIVAS con sus roles esperados. No se borro nada.'); END IF;
 SELECT status INTO v_estado FROM user_triggers WHERE trigger_name='TRG_HIST_ALERTA_INMUTABLE';
 IF v_estado<>'ENABLED' THEN RAISE_APPLICATION_ERROR(-20801,'El trigger de historial debe estar habilitado antes de iniciar.'); END IF;
 -- DDL implica COMMIT: solo se desactiva el bloqueo de borrado del historial.
 EXECUTE IMMEDIATE 'ALTER TRIGGER trg_hist_alerta_inmutable DISABLE'; v_desactivado:=TRUE;
 EXECUTE IMMEDIATE 'SET CONSTRAINTS ALL DEFERRED';
 borrar('evaluacion_regla'); borrar('historial_alerta'); borrar('alerta_operacion'); borrar('alerta');
 SELECT COUNT(*) INTO n FROM user_tables WHERE table_name='REFERENCIA_TRAYECTO';
 IF n=1 THEN borrar('referencia_trayecto'); END IF;
 borrar('detalle_transaccion'); borrar('carga_vehicular'); borrar('transaccion');
 borrar('recepcion_combustible'); borrar('ajuste_inventario'); borrar('medicion_tanque');
 borrar('registro_beneficio'); borrar('registro_ruat'); borrar('huella_digital');
 borrar('vehiculo_combustible'); borrar('vehiculo'); borrar('ficha_aduana'); borrar('auditoria');
 borrar('regla_combustible'); borrar('regla'); borrar('referencia_consumo'); borrar('precio_combustible'); borrar('tipo_cambio');
 -- Conservar eventos de acceso y sus usernames al retirar cuentas adicionales del lote.
 UPDATE auth_access_log SET id_usuario=NULL WHERE id_usuario IN
  (SELECT id_usuario FROM usuario_sistema WHERE username NOT IN ('admin.prueba','analista.prueba','auditor.demo','operador.cbba'));
 DELETE FROM usuario_sistema WHERE username NOT IN ('admin.prueba','analista.prueba','auditor.demo','operador.cbba');
 UPDATE usuario_sistema SET id_estacion=NULL,fecha_creacion=LEAST(fecha_creacion,DATE '2026-05-25');
 borrar('surtidor'); borrar('tanque'); borrar('estacion_servicio'); borrar('tiempo_viaje'); borrar('municipio'); borrar('departamento');
 DELETE FROM persona WHERE id_persona NOT IN(SELECT id_persona FROM usuario_sistema);
 borrar('marca'); borrar('tipo_vehiculo'); borrar('tipo_uso'); borrar('tipo_tarifa'); borrar('tipo_regla'); borrar('tipo_periodo');
 borrar('combustible'); borrar('unidad_medida'); borrar('entidad');
 EXECUTE IMMEDIATE 'SET CONSTRAINTS ALL IMMEDIATE';
 COMMIT;
 EXECUTE IMMEDIATE 'ALTER TRIGGER trg_hist_alerta_inmutable ENABLE'; v_desactivado:=FALSE;
 DBMS_OUTPUT.PUT_LINE('Datos anteriores retirados. Cuatro cuentas y contrasenas conservadas.');
EXCEPTION WHEN OTHERS THEN
 ROLLBACK;
 IF v_desactivado THEN EXECUTE IMMEDIATE 'ALTER TRIGGER trg_hist_alerta_inmutable ENABLE'; END IF;
 RAISE;
END;
/
