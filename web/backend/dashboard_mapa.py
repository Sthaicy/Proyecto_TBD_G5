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
                SELECT e.id_estacion id,e.nombre,e.codigo_anh codigo,e.estado,e.latitud,e.longitud,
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
                    volumen=volumen,operaciones=recientes,cilindradas=categorias,dias_alerta=dias_alerta)

    return api
