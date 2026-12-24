-- Compila objetos del modelo final y concede permisos. No modifica ventas ni cuentas.
-- Requiere el esquema final completo: no es un migrador de versiones antiguas.
-- Detener clientes y disponer de respaldo antes de reinstalar DDL en una base existente.
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE n NUMBER;
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20870,'Usar FUEL_APP en FREEPDB1.');
 END IF;
 SELECT COUNT(*) INTO n FROM user_tables;
 IF n<>43 THEN
  RAISE_APPLICATION_ERROR(-20870,'Se requieren las 43 tablas del modelo final. No ejecutar el esquema inicial sobre datos existentes.');
 END IF;
 SELECT COUNT(*) INTO n FROM user_tab_columns WHERE
  (table_name='TRANSACCION' AND column_name IN ('IDEMPOTENCY_KEY','IDEMPOTENCY_FINGERPRINT')) OR
  (table_name='ALERTA' AND column_name='ID_USUARIO_RESPONSABLE') OR
  (table_name='CARGA_VEHICULAR' AND column_name IN ('CAPACIDAD_APLICADA_LT','ID_UNIDAD_CAPACIDAD'));
 IF n<>5 THEN
  RAISE_APPLICATION_ERROR(-20870,'Esquema incompatible: comparar columnas con 01_schema.sql; no vaciar tablas.');
 END IF;
END;
/
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_tab_columns WHERE
  (table_name='ESTACION_SERVICIO' AND column_name='ORIGEN_UBICACION') OR
  (table_name='CARGA_VEHICULAR' AND column_name IN ('ID_TITULAR_APLICADO','ID_TIPO_APLICADO','ID_USO_APLICADO','CILINDRADA_APLICADA')) OR
  (table_name='EVALUACION_REGLA' AND column_name IN ('RESULTADO','VERSION_REGLA','ID_TRAYECTO')) OR
  (table_name='TRANSACCION' AND column_name IN ('FECHA_REGISTRO','ORIGEN_REGISTRO'));
 IF n<>10 THEN RAISE_APPLICATION_ERROR(-20870,'Faltan columnas de contexto: aplicar el borrador de migracion sobre datos operativos vacios.'); END IF;
END;
/
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_tab_columns WHERE
 (table_name='CARGA_VEHICULAR' AND column_name IN ('HUELLA_CONFIRMADA','ID_HUELLA_APLICADA','CUPO_SEMANAL_APLICADO')) OR
 (table_name='TRANSACCION' AND column_name='COBRO_CONFIRMADO');
 IF n<>4 THEN RAISE_APPLICATION_ERROR(-20870,'Faltan columnas V3: aplicar migracion externa antes de recompilar.'); END IF;
END;
/
@@06_cupo_semanal.sql
@@05_contexto_historico.sql
@@04_indicadores_estaciones.sql
@@02_logica_negocio.sql
@@03_permisos_web.sql
@@verificar_sistema.sql
COMMIT;
PROMPT Objetos del sistema final compilados y permisos concedidos.
