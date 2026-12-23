-- PENDIENTE: Oracle esta apagado; este script no se ha ejecutado ni validado en instancia.
-- Solo lectura. Ejecutar en el PDB objetivo como SYSDBA o conceder SELECT en cada vista indicada.
SET PAGESIZE 100
SET LINESIZE 240
SET TRIMSPOOL ON
WHENEVER SQLERROR EXIT FAILURE

-- Q1 Estado y arranque de la instancia; privilegio minimo: SELECT en SYS.V_$INSTANCE.
SELECT instance_name, host_name, version, status, database_status, startup_time, archiver, logins
FROM v$instance;

-- Q2 Sesiones de usuario recientes; privilegio minimo: SELECT en SYS.V_$SESSION.
SELECT *
FROM (
  SELECT sid, serial#, username, status, logon_time, machine, program, module,
         service_name, sql_id, blocking_session
  FROM v$session
  WHERE type = 'USER'
  ORDER BY logon_time DESC
)
WHERE ROWNUM <= 100;

-- Q3 Conexiones agrupadas por usuario/cliente; privilegio minimo: SELECT en SYS.V_$SESSION.
SELECT username, status, machine, program, COUNT(*) AS conexiones
FROM v$session
WHERE type = 'USER'
GROUP BY username, status, machine, program
ORDER BY conexiones DESC;

-- Q4 Uso y limites de procesos/sesiones; privilegio minimo: SELECT en SYS.V_$RESOURCE_LIMIT.
SELECT resource_name, current_utilization, max_utilization, limit_value
FROM v$resource_limit
WHERE resource_name IN ('processes', 'sessions', 'transactions')
ORDER BY resource_name;

-- Q5 Tablespaces permanentes/temporales/undo: espacio en bloques; privilegio minimo: SELECT en SYS.DBA_TABLESPACE_USAGE_METRICS.
SELECT tablespace_name, used_space, tablespace_size, ROUND(used_percent, 2) AS used_percent
FROM dba_tablespace_usage_metrics
ORDER BY used_percent DESC, tablespace_name;

-- Q6 Esperas activas no idle; privilegio minimo: SELECT en SYS.V_$SESSION.
SELECT sid, serial#, username, event, wait_class, state, seconds_in_wait, blocking_session
FROM v$session
WHERE type = 'USER'
  AND state = 'WAITING'
  AND wait_class <> 'Idle'
ORDER BY seconds_in_wait DESC;

-- Q7 Esperas acumuladas desde el arranque; privilegio minimo: SELECT en SYS.V_$SYSTEM_EVENT.
SELECT *
FROM (
  SELECT event, total_waits, total_timeouts,
         ROUND(time_waited_micro / 1000000, 2) AS waited_seconds
  FROM v$system_event
  WHERE wait_class <> 'Idle'
  ORDER BY time_waited_micro DESC
)
WHERE ROWNUM <= 20;

-- Q8 Lecturas/escrituras y redo acumulados desde el arranque; privilegio minimo: SELECT en SYS.V_$SYSSTAT.
SELECT name, value
FROM v$sysstat
WHERE name IN (
  'physical reads', 'physical writes', 'physical reads direct',
  'physical writes direct', 'db block gets', 'consistent gets', 'redo size'
)
ORDER BY name;

-- Q9 Top 10 SQL por CPU acumulada; incluye tiempo transcurrido e I/O, sin mostrar texto SQL; privilegio minimo: SELECT en SYS.V_$SQL.
SELECT sql_id, executions, cpu_seconds, elapsed_seconds, buffer_gets, disk_reads,
       rows_processed, last_active_time
FROM (
  SELECT sql_id, SUM(executions) AS executions,
         ROUND(SUM(cpu_time) / 1000000, 2) AS cpu_seconds,
         ROUND(SUM(elapsed_time) / 1000000, 2) AS elapsed_seconds,
         SUM(buffer_gets) AS buffer_gets,
         SUM(disk_reads) AS disk_reads,
         SUM(rows_processed) AS rows_processed,
         MAX(last_active_time) AS last_active_time
  FROM v$sql
  WHERE sql_id IS NOT NULL
    AND executions > 0
  GROUP BY sql_id
  ORDER BY SUM(cpu_time) DESC
)
WHERE ROWNUM <= 10
ORDER BY cpu_seconds DESC;
