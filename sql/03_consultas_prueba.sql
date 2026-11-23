SET ECHO OFF
SET FEEDBACK ON
SET LINESIZE 240
SET PAGESIZE 100
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK


PROMPT 1. ¿Cuáles son las personas registradas?
SELECT id_persona, ci, nombres, apellidos, telefono, email FROM persona ORDER BY apellidos, nombres;

PROMPT 2. ¿Qué vehículos existen y cuál es su marca y modelo?
SELECT v.placa, m.nombre AS marca, f.modelo, v.anio, v.color, v.estado FROM vehiculo v JOIN ficha_aduana f ON f.id_ficha = v.id_ficha JOIN marca m ON m.id_marca = f.id_marca ORDER BY m.nombre, f.modelo, v.placa;

PROMPT 3. ¿En qué municipio y departamento está cada estación?
SELECT e.nombre AS estacion, mu.nombre AS municipio, d.nombre AS departamento FROM estacion_servicio e JOIN municipio mu ON mu.id_municipio = e.id_municipio JOIN departamento d ON d.id_departamento = mu.id_departamento ORDER BY d.nombre, mu.nombre, e.nombre;

PROMPT 4. ¿Qué surtidores tiene la estación con identificador 1 y qué combustible despachan?
SELECT e.nombre AS estacion, s.codigo AS surtidor, c.nombre AS combustible, s.estado FROM surtidor s JOIN estacion_servicio e ON e.id_estacion = s.id_estacion JOIN combustible c ON c.id_combustible = s.id_combustible WHERE e.id_estacion = 1 ORDER BY s.codigo;

PROMPT 5. ¿Cómo busco el vehículo con placa 1234ABC?
SELECT id_vehiculo, placa, nro_chasis, nro_motor, color, anio, tag_rfid, estado FROM vehiculo WHERE placa = '1234ABC';

PROMPT 6. ¿Quién es el propietario actual del vehículo con placa 1234ABC?
SELECT v.placa, p.ci, p.nombres || ' ' || p.apellidos AS propietario, rr.fecha_inicio, rr.fecha_fin FROM registro_ruat rr JOIN persona p ON p.id_persona = rr.id_persona JOIN vehiculo v ON v.id_vehiculo = rr.id_vehiculo WHERE v.placa = '1234ABC' AND rr.fecha_inicio <= SYSDATE AND (rr.fecha_fin IS NULL OR rr.fecha_fin > SYSDATE);

PROMPT 7. ¿Qué transacciones se realizaron el 10 de noviembre de 2026?
SELECT id_transaccion, fecha_hora, tipo_transaccion, estado FROM transaccion WHERE fecha_hora >= TIMESTAMP '2026-11-10 00:00:00' AND fecha_hora < TIMESTAMP '2026-11-11 00:00:00' ORDER BY fecha_hora;

PROMPT 8. ¿Cuál es el historial de cargas del vehículo con placa 1234ABC?
SELECT v.placa, t.id_transaccion, t.fecha_hora, e.nombre AS estacion, c.nombre AS combustible, d.cantidad, u.simbolo AS unidad, d.monto_bs, t.estado FROM carga_vehicular cv JOIN vehiculo v ON v.id_vehiculo = cv.id_vehiculo JOIN transaccion t ON t.id_transaccion = cv.id_transaccion JOIN surtidor s ON s.id_surtidor = t.id_surtidor JOIN estacion_servicio e ON e.id_estacion = s.id_estacion JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion JOIN combustible c ON c.id_combustible = d.id_combustible JOIN unidad_medida u ON u.id_unidad = c.id_unidad WHERE v.placa = '1234ABC' ORDER BY t.fecha_hora, t.id_transaccion, d.id_detalle;

PROMPT 9. ¿Cuántas transacciones registra cada estación, incluyendo las que tienen cero?
SELECT e.id_estacion, e.nombre AS estacion, COUNT(t.id_transaccion) AS total_transacciones FROM estacion_servicio e LEFT JOIN surtidor s ON s.id_estacion = e.id_estacion LEFT JOIN transaccion t ON t.id_surtidor = s.id_surtidor GROUP BY e.id_estacion, e.nombre ORDER BY total_transacciones DESC;

PROMPT 10. ¿Qué cantidad de combustible registra cada vehículo, separada por combustible, unidad y estado?
SELECT v.placa, c.nombre AS combustible, u.simbolo AS unidad, t.estado, COUNT(DISTINCT t.id_transaccion) AS cargas, SUM(d.cantidad) AS cantidad_total, SUM(d.monto_bs) AS monto_total_bs FROM carga_vehicular cv JOIN vehiculo v ON v.id_vehiculo = cv.id_vehiculo JOIN transaccion t ON t.id_transaccion = cv.id_transaccion JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion JOIN combustible c ON c.id_combustible = d.id_combustible JOIN unidad_medida u ON u.id_unidad = c.id_unidad GROUP BY v.id_vehiculo, v.placa, c.id_combustible, c.nombre, u.simbolo, t.estado ORDER BY v.placa, c.nombre, t.estado;

PROMPT 11. ¿Cuál es el importe de las operaciones aprobadas por estación y día?
SELECT e.id_estacion, e.nombre AS estacion, TRUNC(CAST(t.fecha_hora AS DATE)) AS fecha, SUM(d.monto_bs) AS importe_aprobado_bs FROM estacion_servicio e JOIN surtidor s ON s.id_estacion = e.id_estacion JOIN transaccion t ON t.id_surtidor = s.id_surtidor JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion WHERE t.estado = 'APROBADA' GROUP BY e.id_estacion, e.nombre, TRUNC(CAST(t.fecha_hora AS DATE)) ORDER BY fecha, e.nombre;

PROMPT 12. ¿Qué cargas en litros superan la capacidad declarada del tanque del vehículo?
SELECT v.placa, t.id_transaccion, t.fecha_hora, c.nombre AS combustible, SUM(d.cantidad) AS litros_cargados, cv.capacidad_aplicada_lt, SUM(d.cantidad) - cv.capacidad_aplicada_lt AS exceso_litros FROM carga_vehicular cv JOIN vehiculo v ON v.id_vehiculo = cv.id_vehiculo JOIN transaccion t ON t.id_transaccion = cv.id_transaccion JOIN detalle_transaccion d ON d.id_transaccion = t.id_transaccion JOIN combustible c ON c.id_combustible = d.id_combustible JOIN unidad_medida u ON u.id_unidad = c.id_unidad WHERE u.simbolo = 'L' GROUP BY v.id_vehiculo, v.placa, t.id_transaccion, t.fecha_hora, c.id_combustible, c.nombre, cv.capacidad_aplicada_lt HAVING SUM(d.cantidad) > cv.capacidad_aplicada_lt ORDER BY t.fecha_hora;

PROMPT 13. ¿Qué alertas están pendientes y con qué regla están relacionadas?
SELECT a.id_alerta, a.fecha, v.placa, tr.codigo AS tipo_regla, r.descripcion AS regla, a.nivel, a.detalle FROM alerta a JOIN regla r ON r.id_regla = a.id_regla JOIN tipo_regla tr ON tr.id_tipo_regla = r.id_tipo_regla LEFT JOIN vehiculo v ON v.id_vehiculo = a.id_vehiculo WHERE a.estado = 'PENDIENTE' ORDER BY a.fecha;

PROMPT 14. ¿Qué propietarios tienen un beneficio habilitado y vigente?
SELECT p.ci, p.nombres || ' ' || p.apellidos AS propietario, v.placa, rb.estado, rb.fecha_inicio, rb.fecha_fin FROM registro_beneficio rb JOIN registro_ruat rr ON rr.id_registro_ruat = rb.id_registro_ruat JOIN persona p ON p.id_persona = rr.id_persona JOIN vehiculo v ON v.id_vehiculo = rr.id_vehiculo WHERE rb.estado = 'HABILITADO' AND rb.fecha_inicio <= SYSDATE AND (rb.fecha_fin IS NULL OR rb.fecha_fin > SYSDATE) AND rr.fecha_inicio <= SYSDATE AND (rr.fecha_fin IS NULL OR rr.fecha_fin > SYSDATE) ORDER BY p.apellidos, p.nombres;

PROMPT 15. ¿Qué permisos de compra en bidón están dentro de su periodo de vigencia y cuál es su estado?
SELECT pb.id_permiso, p.nombres || ' ' || p.apellidos AS persona, c.nombre AS combustible, pb.cantidad_maxima, u.simbolo AS unidad, tp.nombre AS periodo, pb.fecha_inicio, pb.fecha_fin, pb.estado FROM permiso_bidon pb JOIN persona p ON p.id_persona = pb.id_persona JOIN combustible c ON c.id_combustible = pb.id_combustible JOIN unidad_medida u ON u.id_unidad = c.id_unidad JOIN tipo_periodo tp ON tp.id_tipo_periodo = pb.id_tipo_periodo WHERE pb.fecha_inicio <= SYSDATE AND (pb.fecha_fin IS NULL OR pb.fecha_fin > SYSDATE) ORDER BY pb.fecha_inicio;

PROMPT 16. ¿Cuáles son los precios registrados para cada combustible y tarifa?
SELECT c.nombre AS combustible, tt.codigo AS tarifa, pc.precio_bs, pc.precio_usd, pc.vigente_desde, pc.vigente_hasta FROM precio_combustible pc JOIN combustible c ON c.id_combustible = pc.id_combustible JOIN tipo_tarifa tt ON tt.id_tipo_tarifa = pc.id_tipo_tarifa ORDER BY c.nombre, tt.codigo, pc.vigente_desde DESC;

PROMPT 17. ¿Qué vehículos todavía no tienen cargas registradas?
SELECT v.id_vehiculo, v.placa, v.estado FROM vehiculo v WHERE NOT EXISTS (SELECT 1 FROM carga_vehicular cv WHERE cv.id_vehiculo = v.id_vehiculo) ORDER BY v.placa;

PROMPT 18. ¿Cuál fue la última carga registrada de cada vehículo?
SELECT placa, id_transaccion, fecha_hora, estado FROM (SELECT v.placa, t.id_transaccion, t.fecha_hora, t.estado, ROW_NUMBER() OVER (PARTITION BY v.id_vehiculo ORDER BY t.fecha_hora DESC, t.id_transaccion DESC) AS posicion FROM vehiculo v JOIN carga_vehicular cv ON cv.id_vehiculo = v.id_vehiculo JOIN transaccion t ON t.id_transaccion = cv.id_transaccion) WHERE posicion = 1 ORDER BY placa;

PROMPT 19. ¿Qué estaciones todavía no tienen transacciones?
SELECT e.id_estacion, e.nombre, e.direccion FROM estacion_servicio e WHERE NOT EXISTS (SELECT 1 FROM surtidor s JOIN transaccion t ON t.id_surtidor = s.id_surtidor WHERE s.id_estacion = e.id_estacion) ORDER BY e.nombre;

PROMPT 20. ¿Cuál es el historial de propietarios del vehículo con placa 1234ABC?
SELECT v.placa, p.ci, p.nombres || ' ' || p.apellidos AS propietario, rr.nro_inscripcion, rr.fecha_inicio, rr.fecha_fin FROM registro_ruat rr JOIN vehiculo v ON v.id_vehiculo = rr.id_vehiculo JOIN persona p ON p.id_persona = rr.id_persona WHERE v.placa = '1234ABC' ORDER BY rr.fecha_inicio;

-- Pendientes de clasificar tras una migracion; no se asume despacho fisico.
SELECT id_transaccion,fecha_hora,estado,estado_despacho FROM transaccion WHERE estado_despacho='POR_CONFIRMAR';
SELECT * FROM referencia_consumo;
SELECT * FROM historial_alerta ORDER BY id_alerta,fecha_hora,id_historial;

SELECT * FROM v_balance_tanque ORDER BY id_tanque;
SELECT * FROM v_conciliacion_tanque ORDER BY id_tanque;
