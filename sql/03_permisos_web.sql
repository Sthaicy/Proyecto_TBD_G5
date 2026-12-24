-- Conserva el modo de permisos existente: roles técnicos instalados o grants directos.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE
 n NUMBER; destino VARCHAR2(30);
 PROCEDURE conceder(p_obj VARCHAR2,p_priv VARCHAR2,p_rol VARCHAR2) IS
 BEGIN
  destino:=CASE WHEN n=3 THEN p_rol ELSE 'FUEL_WEB' END;
  EXECUTE IMMEDIATE 'GRANT '||p_priv||' ON FUEL_APP.'||p_obj||' TO '||destino;
 END;
BEGIN
 SELECT COUNT(DISTINCT grantee) INTO n FROM user_tab_privs_made
 WHERE grantee IN ('FUEL_WEB_READ_R','FUEL_WEB_WRITE_R','FUEL_WEB_EXEC_R');
 conceder('usuario_sistema','SELECT','FUEL_WEB_READ_R');
 conceder('rol','SELECT','FUEL_WEB_READ_R');
 conceder('persona','SELECT','FUEL_WEB_READ_R');
 conceder('vehiculo','SELECT','FUEL_WEB_READ_R');
 conceder('registro_ruat','SELECT','FUEL_WEB_READ_R');
 conceder('vehiculo_combustible','SELECT','FUEL_WEB_READ_R');
 conceder('surtidor','SELECT','FUEL_WEB_READ_R');
 conceder('estacion_servicio','SELECT','FUEL_WEB_READ_R');
 conceder('combustible','SELECT','FUEL_WEB_READ_R');
 conceder('unidad_medida','SELECT','FUEL_WEB_READ_R');
 conceder('tanque','SELECT','FUEL_WEB_READ_R');
 conceder('medicion_tanque','SELECT','FUEL_WEB_READ_R');
 conceder('precio_combustible','SELECT','FUEL_WEB_READ_R');
 conceder('tipo_tarifa','SELECT','FUEL_WEB_READ_R');
 conceder('regla','SELECT','FUEL_WEB_READ_R');
 conceder('tipo_regla','SELECT','FUEL_WEB_READ_R');
 conceder('historial_alerta','SELECT','FUEL_WEB_READ_R');
 conceder('transaccion','SELECT','FUEL_WEB_READ_R');
 conceder('transaccion','INSERT','FUEL_WEB_WRITE_R');
 conceder('carga_vehicular','SELECT','FUEL_WEB_READ_R');
 conceder('carga_vehicular','INSERT','FUEL_WEB_WRITE_R');
 conceder('detalle_transaccion','SELECT','FUEL_WEB_READ_R');
 conceder('detalle_transaccion','INSERT','FUEL_WEB_WRITE_R');
 conceder('alerta','SELECT','FUEL_WEB_READ_R');
 conceder('alerta','UPDATE (estado, id_usuario_revisor, id_usuario_responsable, fecha_revision, observacion_revision)','FUEL_WEB_WRITE_R');
 conceder('municipio','SELECT','FUEL_WEB_READ_R');
 conceder('departamento','SELECT','FUEL_WEB_READ_R');
 conceder('ficha_aduana','SELECT','FUEL_WEB_READ_R');
 conceder('marca','SELECT','FUEL_WEB_READ_R');
 conceder('tipo_vehiculo','SELECT','FUEL_WEB_READ_R');
 conceder('tipo_uso','SELECT','FUEL_WEB_READ_R');
 conceder('tipo_periodo','SELECT','FUEL_WEB_READ_R');
 conceder('referencia_trayecto','SELECT','FUEL_WEB_READ_R');
 conceder('referencia_consumo','SELECT','FUEL_WEB_READ_R');
 conceder('auditoria','SELECT','FUEL_WEB_READ_R');
 conceder('auditoria','INSERT','FUEL_WEB_WRITE_R');
 conceder('auth_access_log','SELECT','FUEL_WEB_READ_R');
 conceder('auth_access_log','INSERT','FUEL_WEB_WRITE_R');
 conceder('regla','INSERT','FUEL_WEB_WRITE_R');
 conceder('regla','UPDATE','FUEL_WEB_WRITE_R');
 conceder('regla_combustible','SELECT','FUEL_WEB_READ_R');
 conceder('regla_combustible','INSERT','FUEL_WEB_WRITE_R');
 conceder('regla_combustible','DELETE','FUEL_WEB_WRITE_R');
 conceder('precio_combustible','INSERT','FUEL_WEB_WRITE_R');
 conceder('precio_combustible','UPDATE (vigente_hasta)','FUEL_WEB_WRITE_R');
 conceder('estacion_servicio','UPDATE (estado)','FUEL_WEB_WRITE_R');
 conceder('vehiculo','UPDATE (estado)','FUEL_WEB_WRITE_R');
 conceder('alerta','INSERT','FUEL_WEB_WRITE_R');
 conceder('persona','INSERT','FUEL_WEB_WRITE_R');
 conceder('ficha_aduana','INSERT','FUEL_WEB_WRITE_R');
 conceder('vehiculo','INSERT','FUEL_WEB_WRITE_R');
 conceder('vehiculo_combustible','INSERT','FUEL_WEB_WRITE_R');
 conceder('registro_ruat','INSERT','FUEL_WEB_WRITE_R');
 conceder('registro_beneficio','SELECT','FUEL_WEB_READ_R');
 conceder('entidad','SELECT','FUEL_WEB_READ_R');
 conceder('tanque','SELECT','FUEL_WEB_READ_R');
 conceder('v_balance_tanque','SELECT','FUEL_WEB_READ_R');
 conceder('v_conciliacion_tanque','SELECT','FUEL_WEB_READ_R');
 conceder('recepcion_combustible','SELECT','FUEL_WEB_READ_R');
 conceder('recepcion_combustible','INSERT','FUEL_WEB_WRITE_R');
 conceder('medicion_tanque','SELECT','FUEL_WEB_READ_R');
 conceder('medicion_tanque','INSERT','FUEL_WEB_WRITE_R');
 conceder('ajuste_inventario','SELECT','FUEL_WEB_READ_R');
 conceder('ajuste_inventario','INSERT','FUEL_WEB_WRITE_R');
 conceder('fn_cupo_semanal','EXECUTE','FUEL_WEB_EXEC_R');
 conceder('huella_digital','SELECT','FUEL_WEB_READ_R');
 conceder('huella_digital','INSERT','FUEL_WEB_WRITE_R');
 conceder('evaluar_alertas_venta','EXECUTE','FUEL_WEB_EXEC_R');
 conceder('validar_parametros_alerta','EXECUTE','FUEL_WEB_EXEC_R');
 conceder('cambiar_estado_usuario_web','EXECUTE','FUEL_WEB_EXEC_R');
 conceder('bloquear_stock_surtidor','EXECUTE','FUEL_WEB_EXEC_R');
 conceder('alerta_operacion','SELECT','FUEL_WEB_READ_R');
 conceder('evaluacion_regla','SELECT','FUEL_WEB_READ_R');
 FOR v IN (SELECT view_name FROM user_views WHERE view_name IN
  ('V_DESPACHO_ESTACION','V_MOVIMIENTO_TANQUE','V_BALANCE_TANQUE','V_CONCILIACION_TANQUE')) LOOP
  conceder(v.view_name,'SELECT','FUEL_WEB_READ_R');
 END LOOP;
END;
/
PROMPT Permisos de FUEL_WEB actualizados respetando los roles técnicos existentes.
