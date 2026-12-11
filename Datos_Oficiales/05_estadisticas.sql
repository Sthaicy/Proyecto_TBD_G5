-- Actualiza las estadisticas del optimizador despues de confirmar el lote completo.
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN
 DBMS_STATS.GATHER_SCHEMA_STATS(ownname=>USER,options=>'GATHER',cascade=>TRUE,
   estimate_percent=>DBMS_STATS.AUTO_SAMPLE_SIZE);
END;
/
PROMPT Estadisticas actualizadas para consultas y dashboard.
