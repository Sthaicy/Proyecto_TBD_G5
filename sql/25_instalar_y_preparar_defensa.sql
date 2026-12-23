-- Entrada única: ejecutar como FUEL_APP en FREEPDB1, con respaldo y clientes detenidos.
-- Copiar la carpeta sql completa: los archivos @@ se resuelven respecto a este archivo.
-- Conserva cuentas e historial. No crea reglas ni reinicia escenarios ya utilizados.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN
 IF USER<>'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME')<>'FREEPDB1' THEN
  RAISE_APPLICATION_ERROR(-20870,'Usar FUEL_APP en FREEPDB1.');
 END IF;
END;
/
@@21_actualizar_flujo_alertas.sql
@@22_preparar_defensa.sql
@@23_preparar_trayectos_defensa.sql
@@24_verificar_defensa.sql
PROMPT Instalacion y preparacion ejecutadas. Revisar los resultados de verificacion anteriores.
PROMPT Crear las reglas en la interfaz y realizar las cargas desde operador.cbba.
PROMPT GEO depende del tiempo desde el antecedente mostrado; repetir no actualiza su fecha.
