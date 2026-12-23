"""Indicadores de Sthaicy. Fechas de Bolivia, intervalos [inicio, corte)."""
from datetime import date, datetime, time, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query

from . import db

BOLIVIA = timezone(timedelta(hours=-4))
ALCANCE = '(:estacion IS NULL OR e.id_estacion=:estacion) AND (:combustible IS NULL OR c.id_combustible=:combustible)'


def periodo(desde, hasta, ahora=None):
    ahora = ahora or datetime.now(BOLIVIA).replace(tzinfo=None)
    hasta = hasta or ahora.date()
    desde = desde or hasta - timedelta(days=29)
    if desde > hasta or hasta > ahora.date() or (hasta-desde).days >= 366:
        raise HTTPException(422, 'Selecciona un período de hasta 366 días, sin fechas futuras.')
    inicio = datetime.combine(desde, time.min)
    corte = min(datetime.combine(hasta+timedelta(days=1), time.min), ahora)
    return inicio, corte


VOLUMEN = f'''SELECT e.id_estacion,e.nombre estacion,c.nombre combustible,u.simbolo unidad,
    COUNT(*) operaciones,SUM(v.cantidad) volumen,SUM(v.monto_bs) monto_bs
    FROM v_despacho_estacion v JOIN estacion_servicio e ON e.id_estacion=v.id_estacion
    JOIN combustible c ON c.id_combustible=v.id_combustible JOIN unidad_medida u ON u.id_unidad=c.id_unidad
    WHERE v.fecha_hora>=:inicio AND v.fecha_hora<:corte AND {ALCANCE}
    GROUP BY e.id_estacion,e.nombre,c.nombre,u.simbolo ORDER BY e.nombre,c.nombre,u.simbolo'''

ACTIVIDAD = f'''SELECT e.id_estacion,e.nombre estacion,c.nombre combustible,u.simbolo unidad,
    TRUNC(CAST(v.fecha_hora AS DATE))-TRUNC(CAST(v.fecha_hora AS DATE),'IW')+1 dia_semana,
    EXTRACT(HOUR FROM v.fecha_hora) hora,COUNT(*) operaciones,SUM(v.cantidad) volumen
    FROM v_despacho_estacion v JOIN estacion_servicio e ON e.id_estacion=v.id_estacion
    JOIN combustible c ON c.id_combustible=v.id_combustible JOIN unidad_medida u ON u.id_unidad=c.id_unidad
    WHERE v.fecha_hora>=:inicio AND v.fecha_hora<:corte AND {ALCANCE}
    GROUP BY e.id_estacion,e.nombre,c.nombre,u.simbolo,
      TRUNC(CAST(v.fecha_hora AS DATE))-TRUNC(CAST(v.fecha_hora AS DATE),'IW')+1,
      EXTRACT(HOUR FROM v.fecha_hora)
    ORDER BY operaciones DESC,e.nombre,c.nombre,dia_semana,hora FETCH FIRST 100 ROWS ONLY'''

BALANCE = f'''WITH movimientos AS (
    SELECT id_tanque,
      SUM(CASE WHEN fecha_hora<:inicio THEN cantidad ELSE 0 END) apertura,
      SUM(CASE WHEN fecha_hora>=:inicio AND tipo='INICIAL' THEN cantidad ELSE 0 END) inicial_periodo,
      SUM(CASE WHEN fecha_hora>=:inicio AND tipo='RECEPCION' THEN cantidad ELSE 0 END) recibido,
      SUM(CASE WHEN fecha_hora>=:inicio AND tipo='AJUSTE' THEN cantidad ELSE 0 END) ajustes,
      -SUM(CASE WHEN fecha_hora>=:inicio AND tipo='DESPACHO' THEN cantidad ELSE 0 END) vendido,
      SUM(cantidad) cierre
    FROM v_movimiento_tanque WHERE fecha_hora<:corte GROUP BY id_tanque)
    SELECT e.id_estacion,e.nombre estacion,ta.id_tanque,ta.codigo tanque,c.nombre combustible,u.simbolo unidad,
      ta.capacidad,NVL(m.apertura,0) apertura,NVL(m.inicial_periodo,0) inicial_periodo,
      NVL(m.recibido,0) recibido,NVL(m.ajustes,0) ajustes,NVL(m.vendido,0) vendido,NVL(m.cierre,0) cierre
    FROM tanque ta JOIN estacion_servicio e ON e.id_estacion=ta.id_estacion
    JOIN combustible c ON c.id_combustible=ta.id_combustible JOIN unidad_medida u ON u.id_unidad=c.id_unidad
    LEFT JOIN movimientos m ON m.id_tanque=ta.id_tanque
    WHERE ta.fecha_inicio<:corte AND {ALCANCE} ORDER BY e.nombre,c.nombre,ta.codigo'''

CONCILIACION = f'''WITH lecturas AS (
    SELECT m.*,ROW_NUMBER() OVER (PARTITION BY m.id_tanque ORDER BY m.fecha_hora DESC,m.id_medicion DESC) posicion
    FROM medicion_tanque m WHERE m.fecha_hora<:corte AND m.fecha_hora>=:inicio)
    SELECT e.nombre estacion,ta.codigo tanque,c.nombre combustible,u.simbolo unidad,
      l.fecha_hora fecha_medicion,l.cantidad medicion,
      NVL((SELECT SUM(m.cantidad) FROM v_movimiento_tanque m
        WHERE m.id_tanque=ta.id_tanque AND m.fecha_hora<=l.fecha_hora),0) teorico_a_medicion
    FROM lecturas l JOIN tanque ta ON ta.id_tanque=l.id_tanque
    JOIN estacion_servicio e ON e.id_estacion=ta.id_estacion
    JOIN combustible c ON c.id_combustible=ta.id_combustible JOIN unidad_medida u ON u.id_unidad=c.id_unidad
    WHERE l.posicion=1 AND {ALCANCE} ORDER BY e.nombre,c.nombre,ta.codigo'''


def resumir_balances(tanques):
    grupos = {}
    for t in tanques:
        clave = (t['id_estacion'], t['combustible'], t['unidad'])
        grupo = grupos.setdefault(clave, dict(estacion=t['estacion'], combustible=t['combustible'], unidad=t['unidad'],
            **{k: 0 for k in ('apertura', 'inicial_periodo', 'recibido', 'ajustes', 'vendido', 'cierre')}))
        for k in ('apertura', 'inicial_periodo', 'recibido', 'ajustes', 'vendido', 'cierre'):
            grupo[k] += t[k]
        t['fuera_rango'] = t['cierre'] < 0 or t['cierre'] > t['capacidad']
    return list(grupos.values())


def consultar_indicadores(desde=None, hasta=None, estacion=None, combustible=None):
    """Lectura consistente compartida por el endpoint y el exportador local."""
    inicio, corte = periodo(desde, hasta)
    params = dict(inicio=inicio, corte=corte, estacion=estacion, combustible=combustible)
    with db.connection() as conn:
        # Las cuatro consultas observan el mismo estado, aun con ventas concurrentes.
        with conn.cursor() as cur:
            cur.execute('SET TRANSACTION READ ONLY')
        catalogos = dict(
            estaciones=db.rows(conn, 'SELECT id_estacion id,nombre FROM estacion_servicio ORDER BY nombre'),
            combustibles=db.rows(conn, 'SELECT id_combustible id,nombre FROM combustible ORDER BY nombre'))
        if estacion and not any(x['id'] == estacion for x in catalogos['estaciones']):
            raise HTTPException(404, 'Estación no encontrada.')
        if combustible and not any(x['id'] == combustible for x in catalogos['combustibles']):
            raise HTTPException(404, 'Combustible no encontrado.')
        volumen = db.rows(conn, VOLUMEN, **params)
        tanques = db.rows(conn, BALANCE, **params)
        balances = resumir_balances(tanques)
        actividad = db.rows(conn, ACTIVIDAD, **params)
        conciliacion = db.rows(conn, CONCILIACION, **params)
    for lectura in conciliacion:
        lectura['diferencia'] = lectura['medicion'] - lectura['teorico_a_medicion']
    return dict(inicio=inicio, corte=corte, catalogos=catalogos, volumen=volumen,
                balances=balances, tanques=tanques, actividad=actividad, conciliacion=conciliacion)


def router(user, allowed):
    api = APIRouter(prefix='/api/indicadores')

    @api.get('/estaciones')
    def estaciones(desde: date | None = None, hasta: date | None = None,
                   estacion: int | None = Query(None, gt=0), combustible: int | None = Query(None, gt=0),
                   account=Depends(user)):
        allowed(account, 'administrador', 'analista', 'supervisor')
        return consultar_indicadores(desde, hasta, estacion, combustible)

    return api
