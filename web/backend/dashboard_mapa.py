"""Consultas de lectura para el mapa y el análisis de despachos."""
from datetime import date, datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException, Query

from . import db
from .admin_operaciones import BASE_REPORTE, CONSUMO_ESPERADO


# Una alerta puede tener una transacción principal y varias operaciones documentadas.
VINCULOS = """WITH vinculos AS (
    SELECT id_alerta,id_transaccion FROM alerta WHERE id_transaccion IS NOT NULL
    UNION SELECT id_alerta,id_transaccion FROM alerta_operacion),
    ubicadas AS (
    SELECT DISTINCT v.id_alerta,s.id_estacion,s.id_surtidor FROM vinculos v
    JOIN transaccion t ON t.id_transaccion=v.id_transaccion
    JOIN surtidor s ON s.id_surtidor=t.id_surtidor)"""

ACTIVAS = "a.estado IN ('PENDIENTE','EN_REVISION','CONFIRMADA')"
AMBITO = "(:estacion IS NULL OR s.id_estacion=:estacion) AND (:surtidor IS NULL OR s.id_surtidor=:surtidor)"
PERIODO = "t.fecha_hora>=:desde AND t.fecha_hora<:fin"


def router(user, allowed):
    api = APIRouter(prefix='/api/dashboard')

    def lectura(account=Depends(user)):
        allowed(account, 'administrador', 'analista', 'supervisor')
        return account

    @api.get('/estaciones')
    def estaciones(account=Depends(lectura)):
        with db.connection() as conn:
            return db.rows(conn, VINCULOS + f""", riesgo AS (
                SELECT u.id_estacion,COUNT(DISTINCT a.id_alerta) alertas,
                COUNT(DISTINCT u.id_surtidor) observados,
                MAX(CASE WHEN a.nivel IN ('ALTA','ALTO','CRITICA','CRITICO') THEN 1 ELSE 0 END) alta
                FROM ubicadas u JOIN alerta a ON a.id_alerta=u.id_alerta WHERE {ACTIVAS}
                GROUP BY u.id_estacion)
                SELECT e.id_estacion id,e.nombre,e.codigo_anh codigo,e.estado,e.latitud,e.longitud,e.origen_ubicacion,e.fuente_ubicacion,
                m.nombre municipio,m.latitud latitud_municipio,m.longitud longitud_municipio,
                d.nombre departamento,NVL(r.alertas,0) alertas,
                NVL(r.observados,0) observados,NVL(r.alta,0) alta
                FROM estacion_servicio e JOIN municipio m ON m.id_municipio=e.id_municipio
                JOIN departamento d ON d.id_departamento=m.id_departamento
                LEFT JOIN riesgo r ON r.id_estacion=e.id_estacion ORDER BY d.nombre,m.nombre,e.nombre""")

    @api.get('/analisis')
    def analisis(hasta: date | None = None, dias: int = Query(30, ge=1, le=90),
                 estacion: int | None = Query(None, gt=0), surtidor: int | None = Query(None, gt=0),
                 account=Depends(lectura)):
        hoy = datetime.now(timezone(timedelta(hours=-4))).date()
        hasta = hasta or hoy
        if hasta > hoy or (surtidor and not estacion):
            raise HTTPException(422, 'Comprueba el período y la estación seleccionada.')
        fin = hasta + timedelta(days=1)
        desde = fin - timedelta(days=dias)
        ids = dict(estacion=estacion, surtidor=surtidor)
        params = dict(**ids, desde=desde, fin=fin)
        with db.connection() as conn:
            bombas = []
            if estacion:
                if not db.rows(conn, 'SELECT 1 FROM estacion_servicio WHERE id_estacion=:id', id=estacion):
                    raise HTTPException(404, 'Estación no encontrada.')
                bombas = db.rows(conn, VINCULOS + f""", activas AS (
                    SELECT u.id_surtidor,COUNT(*) total FROM ubicadas u JOIN alerta a
                    ON a.id_alerta=u.id_alerta WHERE {ACTIVAS} AND u.id_estacion=:estacion GROUP BY u.id_surtidor)
                    SELECT s.id_surtidor id,s.codigo,s.estado,c.nombre combustible,NVL(a.total,0) alertas
                    FROM surtidor s JOIN combustible c ON c.id_combustible=s.id_combustible
                    LEFT JOIN activas a ON a.id_surtidor=s.id_surtidor WHERE s.id_estacion=:estacion
                    ORDER BY s.codigo""", estacion=estacion)
                if surtidor and not any(b['id'] == surtidor for b in bombas):
                    raise HTTPException(404, 'Surtidor no encontrado en la estación.')
            kpis = db.rows(conn, VINCULOS + f"""
                SELECT COUNT(*) despachos,COUNT(CASE WHEN EXISTS (SELECT 1 FROM vinculos v
                    WHERE v.id_transaccion=t.id_transaccion) THEN 1 END) observadas
                FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
                WHERE {AMBITO} AND {PERIODO} AND t.estado_despacho='DESPACHADA'""", **params)[0]
            desglose = db.rows(conn, VINCULOS + f"""
                SELECT tr.codigo tipo,r.id_regla regla,r.descripcion,a.nivel,a.estado,COUNT(*) total
                FROM alerta a JOIN regla r ON r.id_regla=a.id_regla
                JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
                WHERE a.fecha>=:desde AND a.fecha<:fin AND (:estacion IS NULL OR EXISTS (
                    SELECT 1 FROM ubicadas s WHERE s.id_alerta=a.id_alerta AND {AMBITO}))
                GROUP BY tr.codigo,r.id_regla,r.descripcion,a.nivel,a.estado ORDER BY total DESC""", **params)
            dias_alerta = db.rows(conn, VINCULOS + f"""
                SELECT TRUNC(a.fecha) dia,COUNT(*) total FROM alerta a
                WHERE a.fecha>=:desde AND a.fecha<:fin AND (:estacion IS NULL OR EXISTS (
                    SELECT 1 FROM ubicadas s WHERE s.id_alerta=a.id_alerta AND {AMBITO}))
                GROUP BY TRUNC(a.fecha)""", **params)
            volumen = db.rows(conn, f"""
                SELECT TRUNC(t.fecha_hora) dia,u.simbolo unidad,SUM(d.cantidad) real
                FROM transaccion t JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
                JOIN surtidor s ON s.id_surtidor=t.id_surtidor JOIN combustible c ON c.id_combustible=d.id_combustible
                JOIN unidad_medida u ON u.id_unidad=c.id_unidad
                WHERE t.estado_despacho='DESPACHADA' AND t.fecha_hora>=:base AND t.fecha_hora<:fin AND {AMBITO}
                GROUP BY TRUNC(t.fecha_hora),u.simbolo ORDER BY dia""",
                base=desde-timedelta(days=28), fin=fin, **ids)
            propietarios = db.rows(conn, '''WITH cargas AS (
                SELECT p.id_persona,p.nombres||' '||p.apellidos nombre,cv.id_vehiculo,d.cantidad,
                    um.simbolo unidad,t.id_transaccion
                FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
                JOIN persona p ON p.id_persona=t.id_persona
                JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
                JOIN combustible c ON c.id_combustible=d.id_combustible
                JOIN unidad_medida um ON um.id_unidad=c.id_unidad
                WHERE t.estado_despacho='DESPACHADA' AND t.fecha_hora>=:desde AND t.fecha_hora<:fin
                    AND EXISTS (SELECT 1 FROM registro_ruat rr WHERE rr.id_vehiculo=cv.id_vehiculo
                        AND rr.id_persona=t.id_persona AND rr.fecha_inicio<=t.fecha_hora
                        AND (rr.fecha_fin IS NULL OR rr.fecha_fin>t.fecha_hora))
            ), grupos AS (
                SELECT id_persona,nombre,unidad,COUNT(DISTINCT id_vehiculo) vehiculos,
                    SUM(cantidad) volumen,COUNT(DISTINCT id_transaccion) operaciones
                FROM cargas GROUP BY id_persona,nombre,unidad
                HAVING COUNT(DISTINCT id_vehiculo)>1
            ), ordenados AS (
                SELECT id_persona,nombre,unidad,vehiculos,volumen,operaciones,
                    ROW_NUMBER() OVER(PARTITION BY unidad ORDER BY volumen DESC,id_persona) posicion
                FROM grupos
            )
            SELECT CASE WHEN :anonimo=1 THEN 'Propietario '||TO_CHAR(posicion) ELSE nombre END nombre,
                vehiculos,volumen,unidad,operaciones
            FROM ordenados WHERE posicion<=10 ORDER BY unidad,posicion''',
                desde=desde, fin=fin, anonimo=int(account['rol']=='analista'))
            reglas = db.rows(conn, '''WITH alertas_periodo AS (
                SELECT a.id_alerta,a.id_regla,a.id_transaccion
                FROM alerta a WHERE a.fecha>=:desde AND a.fecha<:fin
            ), alertas_regla AS (
                SELECT id_regla,COUNT(DISTINCT id_alerta) alertas,
                    COUNT(DISTINCT id_transaccion) operaciones_principales
                FROM alertas_periodo GROUP BY id_regla
            ), evidencia_regla AS (
                SELECT ap.id_regla,COUNT(DISTINCT ao.id_transaccion) operaciones_vinculadas
                FROM alertas_periodo ap JOIN alerta_operacion ao ON ao.id_alerta=ap.id_alerta
                GROUP BY ap.id_regla
            ), operaciones_regla AS (
                SELECT id_regla,id_transaccion FROM alertas_periodo WHERE id_transaccion IS NOT NULL
                UNION
                SELECT ap.id_regla,ao.id_transaccion FROM alertas_periodo ap
                JOIN alerta_operacion ao ON ao.id_alerta=ap.id_alerta
            ), todas_regla AS (
                SELECT id_regla,COUNT(DISTINCT id_transaccion) operaciones_todas
                FROM operaciones_regla GROUP BY id_regla
            )
            SELECT r.id_regla,r.descripcion regla,ar.alertas,ar.operaciones_principales,
                NVL(er.operaciones_vinculadas,0) operaciones_vinculadas,
                NVL(tr.operaciones_todas,0) operaciones_todas
            FROM alertas_regla ar JOIN regla r ON r.id_regla=ar.id_regla
            LEFT JOIN evidencia_regla er ON er.id_regla=ar.id_regla
            LEFT JOIN todas_regla tr ON tr.id_regla=ar.id_regla
            ORDER BY ar.alertas DESC,r.id_regla''', desde=desde, fin=fin)
            volumen_estaciones = db.rows(conn, f"""
                SELECT e.id_estacion id,e.nombre estacion,c.nombre combustible,um.simbolo unidad,
                    SUM(d.cantidad) volumen,COUNT(DISTINCT t.id_transaccion) operaciones
                FROM transaccion t JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
                JOIN surtidor s ON s.id_surtidor=t.id_surtidor
                JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
                JOIN combustible c ON c.id_combustible=d.id_combustible
                JOIN unidad_medida um ON um.id_unidad=c.id_unidad
                WHERE t.estado_despacho='DESPACHADA' AND {PERIODO} AND {AMBITO}
                GROUP BY e.id_estacion,e.nombre,c.nombre,um.simbolo ORDER BY volumen DESC""", **params)
            inventario = db.rows(conn, '''WITH recepciones AS (
                SELECT ta.id_tanque,
                    SUM(CASE WHEN r.fecha_hora>=:desde AND r.fecha_hora<:fin THEN r.cantidad ELSE 0 END) recibidos,
                    SUM(CASE WHEN r.fecha_hora>=ta.fecha_inicio AND r.fecha_hora<:fin THEN r.cantidad ELSE 0 END) acumulado
                FROM tanque ta LEFT JOIN recepcion_combustible r ON r.id_tanque=ta.id_tanque
                    AND r.fecha_hora<:fin
                WHERE ta.fecha_inicio<:fin GROUP BY ta.id_tanque
            ), ventas AS (
                SELECT ta.id_tanque,
                    SUM(CASE WHEN t.fecha_hora>=:desde AND t.fecha_hora<:fin THEN d.cantidad ELSE 0 END) vendidos,
                    SUM(CASE WHEN t.fecha_hora>=ta.fecha_inicio AND t.fecha_hora<:fin THEN d.cantidad ELSE 0 END) acumulado
                FROM tanque ta LEFT JOIN surtidor s ON s.id_tanque=ta.id_tanque
                LEFT JOIN transaccion t ON t.id_surtidor=s.id_surtidor AND t.estado_despacho='DESPACHADA'
                    AND t.fecha_hora<:fin
                LEFT JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
                WHERE ta.fecha_inicio<:fin GROUP BY ta.id_tanque
            ), ajustes AS (
                SELECT ta.id_tanque,SUM(CASE WHEN a.fecha_hora>=ta.fecha_inicio AND a.fecha_hora<:fin
                    THEN a.cantidad ELSE 0 END) acumulado
                FROM tanque ta LEFT JOIN ajuste_inventario a ON a.id_tanque=ta.id_tanque AND a.fecha_hora<:fin
                WHERE ta.fecha_inicio<:fin GROUP BY ta.id_tanque
            )
            SELECT ta.id_tanque id,e.nombre estacion,ta.codigo tanque,c.nombre combustible,um.simbolo unidad,
                NVL(r.recibidos,0) recibidos,NVL(v.vendidos,0) vendidos,
                ta.stock_inicial+NVL(r.acumulado,0)-NVL(v.acumulado,0)+NVL(a.acumulado,0) saldo_estimado
            FROM tanque ta JOIN estacion_servicio e ON e.id_estacion=ta.id_estacion
            JOIN combustible c ON c.id_combustible=ta.id_combustible
            JOIN unidad_medida um ON um.id_unidad=c.id_unidad
            LEFT JOIN recepciones r ON r.id_tanque=ta.id_tanque
            LEFT JOIN ventas v ON v.id_tanque=ta.id_tanque
            LEFT JOIN ajustes a ON a.id_tanque=ta.id_tanque
            WHERE ta.fecha_inicio<:fin AND (:estacion IS NULL OR ta.id_estacion=:estacion)
                AND (:surtidor IS NULL OR EXISTS (SELECT 1 FROM surtidor s
                    WHERE s.id_tanque=ta.id_tanque AND s.id_surtidor=:surtidor))
            ORDER BY e.nombre,ta.codigo''', **params)
            actividad = db.rows(conn, f"""
                SELECT TRUNC(CAST(t.fecha_hora AS DATE))-TRUNC(CAST(t.fecha_hora AS DATE),'IW')+1 dia_semana,
                    TO_NUMBER(TO_CHAR(t.fecha_hora,'HH24')) hora,COUNT(DISTINCT t.id_transaccion) operaciones
                FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
                WHERE t.estado_despacho='DESPACHADA' AND {PERIODO} AND {AMBITO}
                GROUP BY TRUNC(CAST(t.fecha_hora AS DATE))-TRUNC(CAST(t.fecha_hora AS DATE),'IW')+1,
                    TO_NUMBER(TO_CHAR(t.fecha_hora,'HH24'))
                ORDER BY operaciones DESC,dia_semana,hora FETCH FIRST 20 ROWS ONLY""", **params)
            vehiculos = db.rows(conn, f"""WITH consumos AS (
                SELECT v.id_vehiculo,v.placa,tv.nombre categoria,um.simbolo unidad,
                    SUM(d.cantidad) volumen,COUNT(DISTINCT t.id_transaccion) operaciones
                FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
                JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo
                JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
                JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo
                JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
                JOIN combustible c ON c.id_combustible=d.id_combustible
                JOIN unidad_medida um ON um.id_unidad=c.id_unidad
                WHERE t.estado_despacho='DESPACHADA' AND {PERIODO}
                GROUP BY v.id_vehiculo,v.placa,tv.nombre,um.simbolo
            ), ordenados AS (
                SELECT consumos.*,
                    ROW_NUMBER() OVER(PARTITION BY unidad ORDER BY volumen DESC,id_vehiculo) posicion
                FROM consumos
            )
            SELECT CASE WHEN :anonimo=1 THEN 'Vehículo '||TO_CHAR(posicion) ELSE placa END placa,
                categoria,unidad,volumen,operaciones FROM ordenados
            WHERE posicion<=10 ORDER BY unidad,posicion""", desde=desde, fin=fin,
                anonimo=int(account['rol']=='analista'))
            capacidad_doble = db.rows(conn, '''WITH cargas AS (
                SELECT t.id_transaccion,t.fecha_hora,cv.id_vehiculo,v.placa,tv.nombre categoria,
                    t.id_combustible,c.nombre combustible,um.simbolo unidad,cv.capacidad_aplicada_lt capacidad,
                    SUM(d.cantidad) cantidad
                FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
                JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo
                JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
                JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo
                JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
                JOIN combustible c ON c.id_combustible=d.id_combustible
                JOIN unidad_medida um ON um.id_unidad=c.id_unidad
                WHERE t.estado_despacho='DESPACHADA' AND um.simbolo='L'
                    AND t.fecha_hora>=:desde-NUMTODSINTERVAL(1,'DAY') AND t.fecha_hora<:fin
                GROUP BY t.id_transaccion,t.fecha_hora,cv.id_vehiculo,v.placa,tv.nombre,
                    t.id_combustible,c.nombre,um.simbolo,cv.capacidad_aplicada_lt
            ), ventanas AS (
                SELECT cargas.*,
                    SUM(cantidad) OVER(PARTITION BY id_vehiculo,id_combustible ORDER BY fecha_hora
                        RANGE BETWEEN NUMTODSINTERVAL(86399.999999999,'SECOND') PRECEDING AND CURRENT ROW) litros_24h
                FROM cargas
            ), excedidas AS (
                SELECT * FROM ventanas WHERE fecha_hora>=:desde AND capacidad>0 AND litros_24h>capacidad*2
            ), resumidas AS (
                SELECT id_vehiculo,placa,categoria,combustible,capacidad,MAX(litros_24h) litros_maximos,
                    COUNT(DISTINCT id_transaccion) operaciones_excedidas,
                    MAX(litros_24h/capacidad) factor
                FROM excedidas GROUP BY id_vehiculo,placa,categoria,combustible,capacidad
            ), ordenadas AS (
                SELECT resumidas.*,
                    ROW_NUMBER() OVER(ORDER BY factor DESC,id_vehiculo,combustible) posicion
                FROM resumidas
            )
            SELECT CASE WHEN :anonimo=1 THEN 'Vehículo '||TO_CHAR(posicion) ELSE placa END placa,
                categoria,combustible,capacidad,litros_maximos,operaciones_excedidas,factor
            FROM ordenadas WHERE posicion<=100 ORDER BY posicion''',
                desde=desde, fin=fin, anonimo=int(account['rol']=='analista'))
            recientes = []
            if estacion and account['rol'] != 'analista':
                recientes = db.rows(conn, VINCULOS + f"""
                    SELECT t.id_transaccion id,t.fecha_hora fecha,s.codigo surtidor,c.nombre combustible,
                    t.estado_despacho estado,(SELECT COUNT(*) FROM vinculos v WHERE v.id_transaccion=t.id_transaccion) alertas
                    FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
                    JOIN combustible c ON c.id_combustible=t.id_combustible WHERE {AMBITO} AND {PERIODO}
                    ORDER BY t.fecha_hora DESC,t.id_transaccion DESC FETCH FIRST 30 ROWS ONLY""", **params)
            categorias = db.rows(conn, f"""WITH cargas AS ({BASE_REPORTE} AND {AMBITO} AND {PERIODO}),
                ventanas AS (SELECT c.categoria,c.cilindrada,c.unidad,TRUNC(c.fecha) dia,SUM(c.cantidad) real
                FROM cargas c GROUP BY c.categoria,c.cilindrada,c.unidad,TRUNC(c.fecha))
                SELECT * FROM ventanas ORDER BY dia DESC,categoria,cilindrada""", **params)
            esperados = db.rows(conn, f"""WITH cargas AS ({BASE_REPORTE} AND {AMBITO} AND {PERIODO})
                {CONSUMO_ESPERADO} ORDER BY categoria,combustible,unidad""", **params)
        return dict(desde=desde,hasta=hasta,kpis=kpis,surtidores=bombas,alertas=desglose,categorias=esperados,
                    volumen=volumen,operaciones=recientes,cilindradas=categorias,dias_alerta=dias_alerta,
                    propietarios=propietarios,reglas=reglas,volumen_estaciones=volumen_estaciones,
                    inventario=inventario,actividad=actividad,vehiculos=vehiculos,capacidad_doble=capacidad_doble)

    return api
