-- Comparacion de consultas sobre el reporte diario de ventas.
-- Ejecutar como SYSDBA. Solo lecturas y configuracion de esta sesion.
SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 240
SET PAGESIZE 50000
SET TRIMSPOOL ON
SET TAB OFF
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
  IF SYS_CONTEXT('USERENV','ISDBA') <> 'TRUE' THEN
    RAISE_APPLICATION_ERROR(-20960, 'Abrir SQL*Plus con / as sysdba para consultar los planes; no conceder privilegios al backend.');
  END IF;
END;
/
ALTER SESSION SET CONTAINER=FREEPDB1;
ALTER SESSION SET CURRENT_SCHEMA=FUEL_APP;
ALTER SESSION SET TIME_ZONE='-04:00';
ALTER SESSION SET NLS_NUMERIC_CHARACTERS='.,';
ALTER SESSION SET NLS_CALENDAR='GREGORIAN';
SET SERVEROUTPUT ON SIZE UNLIMITED

COLUMN archivo NEW_VALUE PERF_LOG NOPRINT
SELECT '/tmp/g5_rendimiento_'||TO_CHAR(SYSTIMESTAMP,'YYYYMMDD_HH24MISS_FF3')||'.log' archivo FROM dual;
SPOOL &PERF_LOG
PROMPT === OPTIMIZACION SQL: VENTAS DIARIAS ===
COLUMN pdb FORMAT A12
COLUMN esquema FORMAT A30
COLUMN fecha FORMAT A30
COLUMN index_name FORMAT A30
COLUMN column_name FORMAT A25
COLUMN column_position FORMAT 999
SELECT SYS_CONTEXT('USERENV','CON_NAME') pdb,
       SYS_CONTEXT('USERENV','CURRENT_SCHEMA') esquema,
       TO_CHAR(CURRENT_TIMESTAMP,'YYYY-MM-DD HH24:MI:SS TZH:TZM') fecha
FROM dual;
SELECT index_name, column_name, column_position
FROM all_ind_columns
WHERE index_owner=SYS_CONTEXT('USERENV','CURRENT_SCHEMA')
  AND index_name='IX_TX_SURTIDOR_FECHA'
ORDER BY column_position;

-- Todas las ejecuciones consultan la misma fotografia de los datos.
SET TRANSACTION READ ONLY;
DECLARE
  -- Parametros del reporte. El dia de fin no se incluye en el rango.
  c_estacion CONSTANT VARCHAR2(30) := 'ANH-FICT-001';
  c_dia CONSTANT DATE := DATE '2026-11-15';
  c_combustible CONSTANT VARCHAR2(30) := 'GASOLINA';
  c_repeticiones CONSTANT PLS_INTEGER := 20;
  c_inicio CONSTANT TIMESTAMP := CAST(c_dia AS TIMESTAMP);
  c_corte CONSTANT TIMESTAMP := CAST(c_dia+1 AS TIMESTAMP);
  c_token CONSTANT VARCHAR2(32) := RAWTOHEX(SYS_GUID());

  l_antes VARCHAR2(4000);
  l_despues VARCHAR2(4000);
  l_id_antes VARCHAR2(13);
  l_id_despues VARCHAR2(13);
  l_tiempos_antes SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
  l_tiempos_despues SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
  l_operaciones NUMBER;
  l_litros NUMBER;
  l_monto NUMBER;
  l_mediana_antes NUMBER;
  l_mediana_despues NUMBER;
  l_total NUMBER;
  ms NUMBER; operaciones NUMBER; litros NUMBER; monto NUMBER;

  TYPE t_metricas IS RECORD (
    ejecuciones NUMBER, cpu_us NUMBER, transcurrido_us NUMBER,
    buffers NUMBER, lecturas NUMBER
  );
  a0 t_metricas; a1 t_metricas;
  d0 t_metricas; d1 t_metricas;

  FUNCTION numero(p_valor NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN TO_CHAR(p_valor, 'FM999999999990D000');
  END;

  FUNCTION milisegundos(p_intervalo INTERVAL DAY TO SECOND) RETURN NUMBER IS
  BEGIN
    RETURN (EXTRACT(DAY FROM p_intervalo)*86400
          + EXTRACT(HOUR FROM p_intervalo)*3600
          + EXTRACT(MINUTE FROM p_intervalo)*60
          + EXTRACT(SECOND FROM p_intervalo))*1000;
  END;

  PROCEDURE ejecutar(p_antes BOOLEAN, p_ms OUT NUMBER,
      p_operaciones OUT NUMBER, p_litros OUT NUMBER, p_monto OUT NUMBER) IS
    inicio TIMESTAMP WITH TIME ZONE;
  BEGIN
    inicio := SYSTIMESTAMP;
    IF p_antes THEN
      EXECUTE IMMEDIATE l_antes INTO p_operaciones,p_litros,p_monto
        USING c_estacion,c_combustible,TO_CHAR(c_dia,'YYYY-MM-DD');
    ELSE
      EXECUTE IMMEDIATE l_despues INTO p_operaciones,p_litros,p_monto
        USING c_estacion,c_combustible,c_inicio,c_corte;
    END IF;
    p_ms := milisegundos(SYSTIMESTAMP-inicio);
  END;

  FUNCTION identificar(p_sql VARCHAR2) RETURN VARCHAR2 IS
    identificador VARCHAR2(13);
  BEGIN
    SELECT sql_id INTO identificador FROM v$sql
    WHERE SUBSTR(sql_text,1,INSTR(sql_text,'*/',1,2)+1)
         =SUBSTR(p_sql,1,INSTR(p_sql,'*/',1,2)+1)
    ORDER BY last_active_time DESC,child_number DESC
    FETCH FIRST 1 ROW ONLY;
    RETURN identificador;
  END;

  FUNCTION metricas(p_id VARCHAR2) RETURN t_metricas IS
    r t_metricas;
  BEGIN
    SELECT NVL(SUM(executions),0),NVL(SUM(cpu_time),0),
           NVL(SUM(elapsed_time),0),NVL(SUM(buffer_gets),0),NVL(SUM(disk_reads),0)
    INTO r.ejecuciones,r.cpu_us,r.transcurrido_us,r.buffers,r.lecturas
    FROM v$sql WHERE sql_id=p_id;
    RETURN r;
  END;

  PROCEDURE medir(p_antes BOOLEAN) IS
    ms NUMBER; operaciones NUMBER; litros NUMBER; monto NUMBER;
  BEGIN
    ejecutar(p_antes,ms,operaciones,litros,monto);
    IF operaciones<>l_operaciones OR litros<>l_litros OR monto<>l_monto THEN
      RAISE_APPLICATION_ERROR(-20961,'Las consultas no devuelven el mismo resultado. No se valida la optimizacion.');
    END IF;
    IF p_antes THEN
      l_tiempos_antes.EXTEND;
      l_tiempos_antes(l_tiempos_antes.COUNT) := ms;
    ELSE
      l_tiempos_despues.EXTEND;
      l_tiempos_despues(l_tiempos_despues.COUNT) := ms;
    END IF;
  END;

  PROCEDURE resumen(p_nombre VARCHAR2,p_tiempos SYS.ODCINUMBERLIST,
                    p_inicial t_metricas,p_final t_metricas,p_mediana OUT NUMBER) IS
    minimo NUMBER; maximo NUMBER;
  BEGIN
    SELECT MEDIAN(column_value),MIN(column_value),MAX(column_value)
      INTO p_mediana,minimo,maximo FROM TABLE(p_tiempos);
    DBMS_OUTPUT.PUT_LINE(p_nombre||': mediana='||numero(p_mediana)||' ms; minimo='
      ||numero(minimo)||' ms; maximo='||numero(maximo)||' ms');
    DBMS_OUTPUT.PUT_LINE('  Ejecuciones medidas='||(p_final.ejecuciones-p_inicial.ejecuciones)
      ||'; buffers='||(p_final.buffers-p_inicial.buffers)
      ||'; lecturas fisicas='||(p_final.lecturas-p_inicial.lecturas));
    DBMS_OUTPUT.PUT_LINE('  CPU acumulada='||numero((p_final.cpu_us-p_inicial.cpu_us)/1000)
      ||' ms; tiempo Oracle acumulado='||numero((p_final.transcurrido_us-p_inicial.transcurrido_us)/1000)||' ms');
  END;

  PROCEDURE plan(p_nombre VARCHAR2,p_id VARCHAR2) IS
    lineas PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE(CHR(10)||'=== PLAN REAL '||p_nombre||' / SQL_ID '||p_id||' ===');
    FOR r IN (SELECT plan_table_output FROM TABLE(
        DBMS_XPLAN.DISPLAY_CURSOR(p_id,NULL,'ALLSTATS LAST +PREDICATE'))) LOOP
      DBMS_OUTPUT.PUT_LINE(r.plan_table_output);
      IF INSTR(r.plan_table_output,'cannot fetch plan')>0
         OR INSTR(r.plan_table_output,'could not be found')>0 THEN
        RAISE_APPLICATION_ERROR(-20962,'No se pudo obtener el plan ejecutado. Repetir la prueba.');
      END IF;
      lineas := lineas+1;
    END LOOP;
    IF lineas=0 THEN RAISE_APPLICATION_ERROR(-20962,'El plan no devolvio filas.'); END IF;
  END;

BEGIN
  l_antes := 'SELECT /*+ GATHER_PLAN_STATISTICS */ /* G5_PERF_ANTES_'||c_token||' */
    COUNT(DISTINCT t.id_transaccion),NVL(SUM(d.cantidad),0),NVL(SUM(d.monto_bs),0)
    FROM transaccion t JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
    JOIN surtidor s ON s.id_surtidor=t.id_surtidor
    JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
    JOIN combustible c ON c.id_combustible=d.id_combustible
    WHERE t.estado_despacho=''DESPACHADA'' AND e.codigo_anh=:estacion
      AND c.nombre=:combustible AND TO_CHAR(t.fecha_hora,''YYYY-MM-DD'')=:dia';
  l_despues := 'SELECT /*+ GATHER_PLAN_STATISTICS */ /* G5_PERF_DESPUES_'||c_token||' */
    COUNT(DISTINCT t.id_transaccion),NVL(SUM(d.cantidad),0),NVL(SUM(d.monto_bs),0)
    FROM transaccion t JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
    JOIN surtidor s ON s.id_surtidor=t.id_surtidor
    JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
    JOIN combustible c ON c.id_combustible=d.id_combustible
    WHERE t.estado_despacho=''DESPACHADA'' AND e.codigo_anh=:estacion
      AND c.nombre=:combustible AND t.fecha_hora>=:inicio AND t.fecha_hora<:corte';

  SELECT COUNT(*) INTO l_total FROM transaccion;
  DBMS_OUTPUT.PUT_LINE('Transacciones en la base: '||l_total);
  DBMS_OUTPUT.PUT_LINE('Estacion: '||c_estacion||'; combustible: '||c_combustible
    ||'; dia: '||TO_CHAR(c_dia,'YYYY-MM-DD')||'; repeticiones por consulta: '||c_repeticiones);
  DBMS_OUTPUT.PUT_LINE(CHR(10)||'=== CONSULTA INICIAL ==='||CHR(10)||l_antes);
  DBMS_OUTPUT.PUT_LINE(CHR(10)||'=== CONSULTA OPTIMIZADA ==='||CHR(10)||l_despues);

  -- Calentamiento de ambas variantes; no se incluye en las mediciones.
  FOR i IN 1..2 LOOP
    ejecutar(TRUE,ms,l_operaciones,l_litros,l_monto);
    ejecutar(FALSE,ms,operaciones,litros,monto);
    IF operaciones<>l_operaciones OR litros<>l_litros OR monto<>l_monto THEN
      RAISE_APPLICATION_ERROR(-20961,'Resultados distintos durante el calentamiento.');
    END IF;
  END LOOP;
  IF l_operaciones=0 THEN
    RAISE_APPLICATION_ERROR(-20963,'La seleccion no tiene ventas. Cambiar estacion, dia o combustible antes de medir.');
  END IF;
  l_id_antes := identificar(l_antes);
  l_id_despues := identificar(l_despues);
  a0 := metricas(l_id_antes);
  d0 := metricas(l_id_despues);

  -- Alternar el orden reduce el sesgo por ejecutar siempre una variante primero.
  FOR i IN 1..c_repeticiones LOOP
    IF MOD(i,2)=1 THEN medir(TRUE); medir(FALSE);
    ELSE medir(FALSE); medir(TRUE); END IF;
  END LOOP;
  a1 := metricas(l_id_antes);
  d1 := metricas(l_id_despues);

  DBMS_OUTPUT.PUT_LINE(CHR(10)||'=== RESULTADOS ===');
  DBMS_OUTPUT.PUT_LINE('RESULTADOS_IGUALES: SI; operaciones='||l_operaciones
    ||'; litros='||numero(l_litros)||'; monto Bs='||numero(l_monto));
  resumen('ANTES',l_tiempos_antes,a0,a1,l_mediana_antes);
  resumen('DESPUES',l_tiempos_despues,d0,d1,l_mediana_despues);
  IF l_mediana_antes>0 AND l_mediana_despues<l_mediana_antes THEN
    DBMS_OUTPUT.PUT_LINE('Reduccion de mediana: '
      ||numero(100*(l_mediana_antes-l_mediana_despues)/l_mediana_antes)||' %');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No se observo reduccion de mediana en esta ejecucion. Revisar planes, buffers y carga concurrente.');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Comparacion con cache caliente; no se vacia la cache ni se modifica ningun indice.');
  plan('ANTES',l_id_antes);
  plan('DESPUES',l_id_despues);
  DBMS_OUTPUT.PUT_LINE(CHR(10)||'OPTIMIZACION_SQL: COMPARACION COMPLETADA');
END;
/
ROLLBACK;
SPOOL OFF
PROMPT Evidencia guardada en el contenedor: &PERF_LOG
EXIT SUCCESS
