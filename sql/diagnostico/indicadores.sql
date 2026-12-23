-- Verificacion de lectura, independiente de la cantidad de cuentas/datos de demo.
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM user_objects WHERE object_type='VIEW' AND status='VALID'
  AND object_name IN ('V_DESPACHO_ESTACION','V_MOVIMIENTO_TANQUE');
 IF n<>2 THEN RAISE_APPLICATION_ERROR(-20862,'Falta instalar vistas validas de indicadores.'); END IF;
 SELECT COUNT(DISTINCT table_name) INTO n FROM user_tab_privs_made
 WHERE grantee IN ('FUEL_WEB','FUEL_WEB_READ_R') AND privilege='SELECT'
 AND table_name IN ('V_DESPACHO_ESTACION','V_MOVIMIENTO_TANQUE',
   'ESTACION_SERVICIO','COMBUSTIBLE','UNIDAD_MEDIDA','TANQUE','MEDICION_TANQUE');
 IF n<>7 THEN RAISE_APPLICATION_ERROR(-20862,'Faltan permisos de lectura para FUEL_WEB en vistas o tablas de indicadores.'); END IF;
 DBMS_OUTPUT.PUT_LINE('Vistas y permisos de infraestructura verificados.');
END;
/
SELECT COUNT(*) despachos,MIN(fecha_hora) primer_despacho,MAX(fecha_hora) ultimo_despacho FROM v_despacho_estacion;
SELECT tipo,COUNT(*) movimientos FROM v_movimiento_tanque GROUP BY tipo ORDER BY tipo;
