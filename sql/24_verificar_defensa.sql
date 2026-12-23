-- Diagnóstico de lectura; no requiere vaciar tablas ni cambiar reglas.
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SELECT object_name,object_type,status FROM user_objects WHERE status='INVALID';
SELECT username,estado FROM usuario_sistema WHERE username IN
 ('admin.prueba','analista.prueba','auditor.demo','operador.cbba') ORDER BY username;
SELECT tr.codigo,r.id_regla,r.estado,r.valor_limite,r.vigente_desde,r.vigente_hasta,
 tv.nombre categoria FROM regla r JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
 LEFT JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=r.id_tipo_vehiculo
 WHERE r.estado='ACTIVA' AND r.vigente_desde<=CURRENT_DATE
 AND(r.vigente_hasta IS NULL OR r.vigente_hasta>CURRENT_DATE) ORDER BY tr.codigo,r.id_regla;
SELECT v.placa,COUNT(t.id_transaccion) cargas_previas,NVL(SUM(d.cantidad),0) volumen_previo
 FROM vehiculo v LEFT JOIN carga_vehicular cv ON cv.id_vehiculo=v.id_vehiculo
 LEFT JOIN transaccion t ON t.id_transaccion=cv.id_transaccion AND t.estado_despacho='DESPACHADA'
 LEFT JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
 WHERE v.placa LIKE 'DEF%' GROUP BY v.placa ORDER BY v.placa;
SELECT e.nombre estacion,s.codigo,b.unidad,b.saldo_teorico FROM surtidor s
 JOIN estacion_servicio e ON e.id_estacion=s.id_estacion JOIN v_balance_tanque b ON b.id_tanque=s.id_tanque
 WHERE s.codigo='DEFENSA-01';
SELECT r.id_regla,r.descripcion,ev.id_transaccion,ev.motivo FROM evaluacion_regla ev
 JOIN regla r ON r.id_regla=ev.id_regla ORDER BY ev.fecha DESC FETCH FIRST 20 ROWS ONLY;
PROMPT Verificar los resultados: este informe no declara instalados objetos que no aparecen.
