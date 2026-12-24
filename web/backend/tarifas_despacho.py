import hashlib
import json
from decimal import Decimal, ROUND_HALF_UP

from fastapi import HTTPException

from . import db


CONTEXTO = """SELECT s.id_combustible combustible,rr.id_persona persona,
    CASE WHEN um.simbolo='L' THEN vc.capacidad_lt END capacidad,um.simbolo unidad,
    f.id_tipo_vehiculo categoria,v.id_tipo_uso uso,m.id_departamento departamento,m.zona,
    fn_cupo_semanal(v.id_vehiculo,s.id_combustible) limite_perfil,
    (SELECT MAX(h.id_huella) FROM huella_digital h WHERE h.id_persona=rr.id_persona
     AND h.estado='ACTIVA' AND h.fecha_registro<=CURRENT_DATE) huella_id,
    (SELECT MAX(b.id_beneficio) FROM registro_beneficio b WHERE b.id_registro_ruat=rr.id_registro_ruat
        AND b.estado='HABILITADO' AND b.fecha_inicio<=CURRENT_DATE
        AND (b.fecha_fin IS NULL OR b.fecha_fin>CURRENT_DATE)) beneficio
    FROM surtidor s JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
    JOIN municipio m ON m.id_municipio=e.id_municipio
    JOIN combustible c ON c.id_combustible=s.id_combustible
    JOIN unidad_medida um ON um.id_unidad=c.id_unidad
    JOIN vehiculo_combustible vc ON vc.id_combustible=s.id_combustible AND vc.id_vehiculo=:vehiculo
    JOIN vehiculo v ON v.id_vehiculo=vc.id_vehiculo JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
    JOIN registro_ruat rr ON rr.id_vehiculo=v.id_vehiculo
    WHERE s.id_surtidor=:surtidor AND s.id_estacion=:estacion AND s.estado='ACTIVO'
      AND e.estado='ACTIVA' AND v.estado='ACTIVO'
      AND rr.fecha_inicio<=CURRENT_DATE AND (rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE)"""

CUPOS = """SELECT r.id_regla id,r.valor_limite limite,tp.dias
    FROM regla r JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
    JOIN tipo_periodo tp ON tp.id_tipo_periodo=r.id_tipo_periodo
    WHERE tr.codigo='CUPO_SUBVENCIONADO' AND tr.unidad_valor='LITROS' AND r.accion='COBRAR_EXCEDENTE'
      AND r.tipo_limite='INDIVIDUAL' AND tp.dias>0 AND r.valor_limite>=0
      AND r.estado='ACTIVA' AND r.vigente_desde<=CURRENT_DATE
      AND (r.vigente_hasta IS NULL OR r.vigente_hasta>CURRENT_DATE)
      AND (r.id_tipo_vehiculo IS NULL OR r.id_tipo_vehiculo=:categoria)
      AND (r.id_tipo_uso IS NULL OR r.id_tipo_uso=:uso)
      AND (r.id_departamento IS NULL OR r.id_departamento=:departamento)
      AND (r.zona IS NULL OR r.zona=:zona)
      AND (NOT EXISTS (SELECT 1 FROM regla_combustible rc WHERE rc.id_regla=r.id_regla)
        OR EXISTS (SELECT 1 FROM regla_combustible rc WHERE rc.id_regla=r.id_regla
            AND rc.id_combustible=:combustible))
    FETCH FIRST 2 ROWS ONLY"""

PRECIOS = """SELECT p.id_precio id,p.id_tipo_tarifa tarifa,tt.codigo,p.precio_bs
    FROM precio_combustible p JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=p.id_tipo_tarifa
    WHERE p.id_combustible=:combustible AND tt.codigo IN ('SUBVENCIONADO','INTERNACIONAL')
      AND p.vigente_desde<=CURRENT_DATE AND (p.vigente_hasta IS NULL OR p.vigente_hasta>CURRENT_DATE)"""

CONSUMIDO = """SELECT NVL(SUM(d.cantidad),0) cantidad
    FROM carga_vehicular cv JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
    JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
    JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=d.id_tipo_tarifa
    WHERE cv.id_vehiculo=:vehiculo AND t.estado_despacho='DESPACHADA'
      AND d.id_combustible=:combustible AND tt.codigo='SUBVENCIONADO'
      AND t.fecha_hora>=TRUNC(CAST(LOCALTIMESTAMP AS DATE),'IW')
      AND t.fecha_hora<=LOCALTIMESTAMP"""


def cotizar(conn, data, estacion):
    filas = db.rows(conn, CONTEXTO, vehiculo=data.vehiculo, surtidor=data.surtidor, estacion=estacion)
    if len(filas) != 1:
        raise HTTPException(409, 'Verifica la titularidad vigente, el vehículo y el surtidor de tu estación.')
    ctx = filas[0]
    if ctx['unidad'] == 'L' and ctx.get('capacidad') is not None and data.cantidad > Decimal(str(ctx['capacidad'])):
        raise HTTPException(409, f'La carga supera la capacidad registrada de {ctx["capacidad"]} L. '
                                 'Reduce la cantidad; no se registró ningún despacho.')

    subsidio = Decimal(0)
    id_regla = None
    limite_subvencionado = None
    consumido_subvencionado = Decimal(0)
    disponible_subvencionado = Decimal(0)
    ctx['huella_valida'] = bool(getattr(data, 'huella_confirmada', False) and ctx.get('huella_id'))
    if ctx['unidad'] == 'L':
        cupos = db.rows(conn, CUPOS, **{clave: ctx[clave] for clave in ('categoria', 'uso', 'departamento', 'zona', 'combustible')})
        if len(cupos) > 1:
            raise HTTPException(409, 'El vehículo tiene beneficio vigente. Se requiere un único cupo subvencionado aplicable.')
        cupo = cupos[0] if cupos else {'id': None, 'limite': ctx['limite_perfil'], 'dias': 7}
        if cupo['dias'] != 7:
            raise HTTPException(409, 'El cupo debe configurarse para una semana de siete días.')
        consumo = db.rows(conn, CONSUMIDO, vehiculo=data.vehiculo, combustible=ctx['combustible'])[0]
        limite_subvencionado = Decimal(str(cupo['limite']))
        consumido_subvencionado = Decimal(str(consumo['cantidad']))
        disponible_subvencionado = max(Decimal(0), limite_subvencionado - consumido_subvencionado)
        subsidio = min(data.cantidad, disponible_subvencionado) if ctx['huella_valida'] else Decimal(0)
        id_regla = cupo['id']

    precios = db.rows(conn, PRECIOS, combustible=ctx['combustible'])
    tramos = []
    for tarifa, cantidad in (('SUBVENCIONADO', subsidio), ('INTERNACIONAL', data.cantidad - subsidio)):
        if cantidad <= 0:
            continue
        disponibles = [precio for precio in precios if precio['codigo'] == tarifa]
        if len(disponibles) != 1:
            raise HTTPException(409, f'Se requiere un único precio vigente para la tarifa {tarifa.lower()}.')
        precio = disponibles[0]
        unitario = Decimal(str(precio['precio_bs']))
        monto = (cantidad * unitario).quantize(Decimal('0.01'), rounding=ROUND_HALF_UP)
        if monto <= 0 or monto > Decimal('9999999999.99'):
            raise HTTPException(422, 'El importe del tramo está fuera del rango permitido.')
        tramos.append({'codigo': tarifa, 'precio': precio['id'], 'tarifa': precio['tarifa'],
                       'cantidad': cantidad, 'precio_bs': unitario, 'monto_bs': monto})
    total = sum(tramo['monto_bs'] for tramo in tramos)
    datos = [data.vehiculo, data.surtidor, ctx['persona'], ctx['beneficio'], ctx['huella_valida'], bool(getattr(data, 'huella_confirmada', False)), id_regla, tramos]
    huella = hashlib.sha256(json.dumps(datos, default=str, sort_keys=True).encode()).hexdigest()
    return ctx, {'unidad': ctx['unidad'], 'tramos': tramos, 'total_bs': total, 'cotizacion': huella,
                 'regla': id_regla,
                 'huella_valida': ctx['huella_valida'], 'semana': 'Lunes a domingo (Bolivia)',
                 'limite_subvencionado': limite_subvencionado,
                 'consumido_subvencionado': consumido_subvencionado,
                 'disponible_subvencionado': disponible_subvencionado}
