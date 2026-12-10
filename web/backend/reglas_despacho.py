"""Evalúa las reglas operativas compatibles con los datos de un despacho."""

INSERTAR_ALERTAS = """
    INSERT INTO alerta (id_regla,id_transaccion,id_vehiculo,fecha,nivel,detalle,estado,
        valor_observado,valor_umbral_aplicado,id_unidad_evaluacion,inicio_ventana,fin_ventana,
        clave_deteccion,origen_evidencia)
    WITH actual AS (
        SELECT t.id_transaccion,t.id_persona,t.fecha_hora,cv.id_vehiculo,cv.capacidad_aplicada_lt,
            v.id_tipo_uso,f.id_tipo_vehiculo,m.id_departamento,m.zona,d.id_combustible,d.cantidad,
            um.id_unidad,um.simbolo
        FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
        JOIN (SELECT id_transaccion,id_combustible,SUM(cantidad) cantidad FROM detalle_transaccion
            WHERE id_transaccion=:tx GROUP BY id_transaccion,id_combustible) d ON d.id_transaccion=t.id_transaccion
        JOIN combustible c ON c.id_combustible=d.id_combustible
        JOIN unidad_medida um ON um.id_unidad=c.id_unidad
        JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
        JOIN surtidor s ON s.id_surtidor=t.id_surtidor JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
        JOIN municipio m ON m.id_municipio=e.id_municipio
        WHERE t.id_transaccion=:tx
    ), aplicables AS (
        SELECT a.*,r.id_regla,r.valor_limite,tr.codigo,tp.dias,
            CASE WHEN tr.codigo IN ('LIMITE_VOLUMEN','LIMITE_FRECUENCIA')
                THEN a.fecha_hora-NUMTODSINTERVAL(tp.dias,'DAY') ELSE a.fecha_hora END inicio
        FROM actual a JOIN regla r ON r.estado='ACTIVA' AND r.vigente_desde<=a.fecha_hora
            AND (r.vigente_hasta IS NULL OR r.vigente_hasta>a.fecha_hora)
        JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
        LEFT JOIN tipo_periodo tp ON tp.id_tipo_periodo=r.id_tipo_periodo
        WHERE r.accion='GENERAR_ALERTA' AND r.tipo_limite='INDIVIDUAL'
            AND (r.id_tipo_vehiculo IS NULL OR r.id_tipo_vehiculo=a.id_tipo_vehiculo)
            AND (r.id_tipo_uso IS NULL OR r.id_tipo_uso=a.id_tipo_uso)
            AND (r.id_departamento IS NULL OR r.id_departamento=a.id_departamento)
            AND (r.zona IS NULL OR r.zona=a.zona)
            AND (NOT EXISTS (SELECT 1 FROM regla_combustible rc WHERE rc.id_regla=r.id_regla)
                OR EXISTS (SELECT 1 FROM regla_combustible rc
                    WHERE rc.id_regla=r.id_regla AND rc.id_combustible=a.id_combustible))
            AND ((tr.codigo='CAPACIDAD_TANQUE' AND tr.unidad_valor='PORCENTAJE'
                    AND a.capacidad_aplicada_lt>0 AND a.simbolo='L')
                OR (tr.codigo='LIMITE_VOLUMEN' AND tr.unidad_valor='LITROS' AND a.simbolo='L' AND tp.dias>0)
                OR (tr.codigo='LIMITE_FRECUENCIA' AND tr.unidad_valor='CARGAS' AND tp.dias>0)
                OR (tr.codigo='MAX_VEHICULOS' AND tr.unidad_valor='VEHICULOS'))
    ), evaluadas AS (
        SELECT a.*,
            CASE a.codigo
                WHEN 'CAPACIDAD_TANQUE' THEN a.cantidad
                WHEN 'LIMITE_VOLUMEN' THEN (
                    SELECT SUM(d.cantidad) FROM transaccion t
                    JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
                    JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
                    WHERE cv.id_vehiculo=a.id_vehiculo AND t.estado_despacho='DESPACHADA'
                        AND d.id_combustible=a.id_combustible AND t.fecha_hora>a.inicio
                        AND t.fecha_hora<=a.fecha_hora)
                WHEN 'LIMITE_FRECUENCIA' THEN (
                    SELECT COUNT(*) FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
                    WHERE cv.id_vehiculo=a.id_vehiculo AND t.estado_despacho='DESPACHADA'
                        AND t.id_combustible=a.id_combustible AND t.fecha_hora>a.inicio
                        AND t.fecha_hora<=a.fecha_hora)
                WHEN 'MAX_VEHICULOS' THEN (
                    SELECT COUNT(DISTINCT rr.id_vehiculo) FROM registro_ruat rr WHERE rr.id_persona=a.id_persona
                        AND rr.fecha_inicio<=a.fecha_hora AND (rr.fecha_fin IS NULL OR rr.fecha_fin>a.fecha_hora))
            END observado,
            CASE WHEN a.codigo='CAPACIDAD_TANQUE' THEN a.capacidad_aplicada_lt*a.valor_limite/100
                ELSE a.valor_limite END umbral,
            CASE WHEN a.codigo IN ('CAPACIDAD_TANQUE','LIMITE_VOLUMEN') THEN a.id_unidad
                ELSE (SELECT MIN(um.id_unidad) FROM unidad_medida um
                    WHERE UPPER(um.nombre) IN ('UNIDAD','UNIDADES') OR UPPER(um.simbolo) IN ('U','UN','UND'))
            END unidad_evaluacion
        FROM aplicables a
    )
    SELECT id_regla,id_transaccion,id_vehiculo,fecha_hora,'MEDIA','Límite superado al registrar el despacho.',
        'PENDIENTE',observado,umbral,unidad_evaluacion,inicio,fecha_hora,
        'DESPACHO:'||id_transaccion||':'||id_regla,'CALCULADA'
    FROM evaluadas WHERE observado>umbral AND unidad_evaluacion IS NOT NULL
"""


def evaluar(cursor, transaccion):
    cursor.execute(INSERTAR_ALERTAS, tx=transaccion)
    return cursor.rowcount
