-- Generador completo por bucles. Solo sobre datos operativos vacios.
-- Conserva las cuatro cuentas de acceso y agrega 40 identidades historicas INACTIVAS.
-- 1000 titulares, 1500 vehiculos, 20 estaciones activas 183 dias y 50000 operaciones.
-- No borra datos ni se puede repetir sobre una carga existente.
SET TIMING ON
SET SERVEROUTPUT ON
SET DEFINE OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET TIME_ZONE='-04:00';
-- Prevalidar ANTES de que los componentes confirmen catalogos/estaciones.
DECLARE n NUMBER;
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20800,'Usar FUEL_APP en FREEPDB1.'); END IF;
 SELECT COUNT(*) INTO n FROM transaccion;
 IF n<>0 THEN RAISE_APPLICATION_ERROR(-20800,'Ya hay operaciones. Usar una base de pruebas vacia; no se borro nada.'); END IF;
 SELECT COUNT(*) INTO n FROM usuario_sistema;
 IF n<>4 THEN RAISE_APPLICATION_ERROR(-20800,'Se requieren las cuatro cuentas iniciales, sin otro lote instalado.'); END IF;
 SELECT COUNT(*) INTO n FROM usuario_sistema WHERE estado='ACTIVO'
 AND username IN ('admin.prueba','analista.prueba','auditor.demo','operador.cbba');
 IF n<>4 THEN RAISE_APPLICATION_ERROR(-20800,'Faltan las cuatro cuentas activas esperadas.'); END IF;
END;
/
@@00_catalogos.sql
@@01_estaciones.sql
@@02_titulares_vehiculos.sql
@@03_historial.sql
@@04_operacion_actual.sql
@@05_estadisticas.sql
@@verificar_lote.sql
PROMPT Carga definitiva finalizada. Las contrasenas de las cuatro cuentas no cambiaron.
