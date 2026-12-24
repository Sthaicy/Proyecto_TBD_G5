from datetime import datetime
from decimal import Decimal
from typing import Literal

import oracledb
from fastapi import Depends, HTTPException, Query, Request
from pydantic import BaseModel, ConfigDict, Field

from . import db
from .admin import fechas, filtros, listar


class Vigencia(BaseModel):
    desde: datetime
    hasta: datetime | None = None


class Precio(Vigencia):
    combustible: int = Field(gt=0)
    tarifa: int = Field(gt=0)
    precio_bs: Decimal = Field(gt=0, max_digits=10, decimal_places=4)
    reemplaza: int | None = Field(default=None, gt=0)


class Regla(Vigencia):
    descripcion: str | None = Field(default=None, max_length=250)
    tipo: int = Field(gt=0)
    combustible: int | None = Field(default=None, gt=0)
    categoria: int | None = Field(default=None, gt=0)
    periodo: int | None = Field(default=None, gt=0)
    uso: int | None = Field(default=None, gt=0)
    departamento: int | None = Field(default=None, gt=0)
    zona: str | None = Field(default=None, max_length=10)
    umbral: Decimal = Field(gt=0, max_digits=10, decimal_places=2)
    tipo_limite: str = Field(min_length=1, max_length=10)
    accion: str = Field(min_length=1, max_length=25)
    estado: Literal['ACTIVA', 'INACTIVA']
    versionar: bool = False


class InventarioBase(BaseModel):
    model_config = ConfigDict(extra='forbid', str_strip_whitespace=True)

    tanque: int = Field(gt=0)
    fecha_hora: datetime | None = None


class Recepcion(InventarioBase):
    entidad: int = Field(gt=0)
    tarifa: int = Field(gt=0)
    cantidad: Decimal = Field(gt=0, max_digits=12, decimal_places=2, allow_inf_nan=False)
    nro_documento: str | None = Field(default=None, max_length=30)


class Medicion(InventarioBase):
    cantidad: Decimal = Field(ge=0, max_digits=12, decimal_places=2, allow_inf_nan=False)
    observacion: str | None = Field(default=None, max_length=250)


class Ajuste(InventarioBase):
    cantidad: Decimal = Field(max_digits=12, decimal_places=2, allow_inf_nan=False)
    motivo: str = Field(min_length=1, max_length=250)


def validar_intervalo(data):
    fechas(data.desde, data.hasta)
    if data.desde == data.hasta:
        raise HTTPException(422, 'La vigencia final debe ser posterior a la inicial.')


SOLAPE = '''(vigente_hasta IS NULL OR vigente_hasta>:desde)
    AND (:hasta IS NULL OR vigente_desde<:hasta)'''

BASE_REPORTE = """
    SELECT t.id_transaccion,t.fecha_hora fecha,cv.id_vehiculo,d.id_combustible,v.id_tipo_uso,f.id_tipo_vehiculo,
        tv.nombre categoria,f.cilindrada_cc cilindrada,c.nombre combustible,e.nombre estacion,
        um.simbolo unidad,d.cantidad
    FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
    JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
    JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo
    JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
    JOIN combustible c ON c.id_combustible=d.id_combustible JOIN unidad_medida um ON um.id_unidad=c.id_unidad
    JOIN surtidor s ON s.id_surtidor=t.id_surtidor JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
    WHERE t.estado_despacho='DESPACHADA'
"""


CONSUMO_ESPERADO = '''SELECT categoria,combustible,unidad,SUM(real) real,
                SUM(CASE WHEN esperado IS NOT NULL THEN real END) real_comparable,
                SUM(esperado) esperado,SUM(CASE WHEN esperado IS NULL THEN real ELSE 0 END) sin_referencia,
                SUM(CASE WHEN esperado IS NOT NULL THEN 1 ELSE 0 END) ventanas
                FROM (
                    SELECT c.categoria,c.combustible,c.unidad, SUM(c.cantidad) real,r.cantidad_esperada esperado
                    FROM cargas c LEFT JOIN referencia_consumo r ON r.id_tipo_vehiculo=c.id_tipo_vehiculo
                        AND r.id_tipo_uso=c.id_tipo_uso AND r.id_combustible=c.id_combustible
                        AND c.cilindrada BETWEEN r.cilindrada_desde AND r.cilindrada_hasta
                        AND c.fecha>=r.vigente_desde AND (r.vigente_hasta IS NULL OR c.fecha<r.vigente_hasta)
                    GROUP BY c.categoria,c.combustible,c.unidad,c.id_vehiculo,r.id_referencia,r.cantidad_esperada,
                        FLOOR((CAST(c.fecha AS DATE)-r.vigente_desde)*1440/r.periodo_minutos)
                ) GROUP BY categoria,combustible,unidad'''


def error_escritura(exc):
    if getattr(exc.args[0], 'code', None) in {2291, 20011, 20114, 20116}:
        raise HTTPException(409, 'Revisa los identificadores y la vigencia. El historial puede impedir el cambio.') from exc


def guardar(conn, sql, **params):
    try:
        with conn.cursor() as cur:
            cur.execute(sql, params)
            return cur.rowcount
    except oracledb.Error as exc:
        error_escritura(exc)
        raise


def insertar_id(conn, sql, **params):
    try:
        with conn.cursor() as cur:
            nuevo = cur.var(oracledb.NUMBER)
            cur.execute(sql, **params, nuevo=nuevo)
            return int(nuevo.getvalue()[0])
    except oracledb.Error as exc:
        error_escritura(exc)
        raise


def auditar(conn, account, tabla, operacion, registro, nuevo, anterior=None):
    guardar(conn, '''INSERT INTO auditoria(id_usuario,tabla,operacion,id_registro,valor_anterior,valor_nuevo,fecha_hora)
        VALUES(:usuario,:tabla,:operacion,:registro,:anterior,:nuevo,LOCALTIMESTAMP)''',
        usuario=account['id'], tabla=tabla, operacion=operacion, registro=str(registro),
        anterior=anterior, nuevo=nuevo)


TANQUES_SQL = '''SELECT b.id_tanque id,t.id_estacion,e.nombre estacion,e.codigo_anh codigo_estacion,
    t.codigo tanque,c.nombre combustible,b.unidad,t.capacidad,b.saldo_teorico,
    b.ultima_medicion,b.fecha_ultima_medicion,vc.diferencia
    FROM v_balance_tanque b JOIN tanque t ON t.id_tanque=b.id_tanque
    JOIN estacion_servicio e ON e.id_estacion=t.id_estacion
    JOIN combustible c ON c.id_combustible=t.id_combustible
    LEFT JOIN v_conciliacion_tanque vc ON vc.id_tanque=t.id_tanque'''

INVENTARIO_SQL = {
    'recepciones': '''SELECT r.id_recepcion id,r.id_tanque,r.fecha_hora,e.nombre estacion,t.codigo tanque,
        c.nombre combustible,ent.nombre entidad,tt.codigo tarifa,r.cantidad,um.simbolo unidad,r.nro_documento documento
        FROM recepcion_combustible r JOIN tanque t ON t.id_tanque=r.id_tanque
        JOIN estacion_servicio e ON e.id_estacion=r.id_estacion
        JOIN combustible c ON c.id_combustible=r.id_combustible
        JOIN unidad_medida um ON um.id_unidad=c.id_unidad
        JOIN entidad ent ON ent.id_entidad=r.id_entidad
        JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=r.id_tipo_tarifa''',
    'mediciones': '''SELECT m.id_medicion id,m.id_tanque,m.fecha_hora,e.nombre estacion,t.codigo tanque,
        c.nombre combustible,m.cantidad,um.simbolo unidad,m.observacion
        FROM medicion_tanque m JOIN tanque t ON t.id_tanque=m.id_tanque
        JOIN estacion_servicio e ON e.id_estacion=t.id_estacion
        JOIN combustible c ON c.id_combustible=t.id_combustible
        JOIN unidad_medida um ON um.id_unidad=c.id_unidad''',
    'ajustes': '''SELECT a.id_ajuste id,a.id_tanque,a.fecha_hora,e.nombre estacion,t.codigo tanque,
        c.nombre combustible,a.cantidad,um.simbolo unidad,a.motivo,u.username actor
        FROM ajuste_inventario a JOIN tanque t ON t.id_tanque=a.id_tanque
        JOIN estacion_servicio e ON e.id_estacion=t.id_estacion
        JOIN combustible c ON c.id_combustible=t.id_combustible
        JOIN unidad_medida um ON um.id_unidad=c.id_unidad
        LEFT JOIN usuario_sistema u ON u.id_usuario=a.id_usuario''',
}


def tanque_bloqueado(conn, tanque_id):
    tanques = db.rows(conn, '''SELECT id_tanque id,id_estacion,id_combustible,capacidad,fecha_inicio
        FROM tanque WHERE id_tanque=:id FOR UPDATE''', id=tanque_id)
    if not tanques:
        raise HTTPException(404, 'Tanque no encontrado.')
    return tanques[0]


def validar_fecha_inventario(fecha, inicio):
    if fecha is not None and fecha.tzinfo is not None:
        raise HTTPException(422, 'Usa fecha y hora local de Bolivia.')
    if fecha is not None and fecha < inicio:
        raise HTTPException(422, 'La fecha no puede ser anterior al inicio del tanque.')


def saldo_tanque(conn, tanque_id):
    saldos = db.rows(conn, '''SELECT saldo_teorico,unidad FROM v_balance_tanque
        WHERE id_tanque=:id''', id=tanque_id)
    if not saldos:
        raise HTTPException(404, 'No hay un balance disponible para el tanque.')
    return Decimal(str(saldos[0]['saldo_teorico'])), saldos[0]['unidad']


def registrar_rutas(api, admin):
    @api.patch('/{recurso}/{id_registro}/estado')
    def cambiar_estado(recurso: Literal['estaciones', 'vehiculos'], id_registro: int,
                       estado: Literal['ACTIVO', 'INACTIVO', 'ACTIVA', 'INACTIVA'], account=Depends(admin)):
        tabla, pk, estados = (
            ('estacion_servicio', 'id_estacion', {'ACTIVA', 'INACTIVA'}) if recurso == 'estaciones'
            else ('vehiculo', 'id_vehiculo', {'ACTIVO', 'INACTIVO'})
        )
        if estado not in estados:
            raise HTTPException(422, 'Estado inválido para este registro.')
        with db.connection() as conn:
            anterior = db.rows(conn, f'SELECT estado FROM {tabla} WHERE {pk}=:id FOR UPDATE', id=id_registro)
            if not anterior:
                raise HTTPException(404, 'Registro no encontrado.')
            if anterior[0]['estado'] != estado:
                guardar(conn, f'UPDATE {tabla} SET estado=:estado WHERE {pk}=:id', estado=estado, id=id_registro)
                auditar(conn, account, tabla.upper(), 'UPDATE', id_registro, estado, anterior[0]['estado'])
            conn.commit()
        return {'mensaje': 'Estado actualizado.'}

    @api.patch('/reglas/{id_regla}/pausa')
    def pausar_regla(id_regla: int, account=Depends(admin)):
        with db.connection() as conn:
            anterior = db.rows(conn, 'SELECT estado FROM regla WHERE id_regla=:id FOR UPDATE', id=id_regla)
            if not anterior:
                raise HTTPException(404, 'Regla no encontrada.')
            if anterior[0]['estado'] != 'INACTIVA':
                guardar(conn, "UPDATE regla SET estado='INACTIVA' WHERE id_regla=:id", id=id_regla)
                auditar(conn, account, 'REGLA', 'UPDATE', id_regla, 'INACTIVA', anterior[0]['estado'])
            conn.commit()
        return {'mensaje': 'Regla pausada; sus alertas e historial se conservan.'}

    @api.get('/opciones')
    def opciones(account=Depends(admin)):
        with db.connection() as conn:
            return {
                clave: db.rows(conn, f'SELECT {id_col} id,{label} nombre FROM {tabla} ORDER BY nombre')
                for clave, tabla, id_col, label in (
                    ('combustible', 'combustible', 'id_combustible', 'nombre'),
                    ('tarifa', 'tipo_tarifa', 'id_tipo_tarifa', 'codigo'),
                    ('tipo', 'tipo_regla', 'id_tipo_regla', 'codigo'),
                    ('categoria', 'tipo_vehiculo', 'id_tipo_vehiculo', 'nombre'),
                    ('periodo', 'tipo_periodo', 'id_tipo_periodo', 'nombre'),
                    ('uso', 'tipo_uso', 'id_tipo_uso', 'nombre'),
                    ('departamento', 'departamento', 'id_departamento', 'nombre'),
                )
            }

    @api.get('/reportes/{vista}')
    def reporte(vista: Literal['cilindrada', 'esperado'], request: Request,
                desde: datetime | None = None, hasta: datetime | None = None,
                offset: int = Query(0, ge=0), account=Depends(admin)):
        condiciones, valores = filtros(request.query_params, '', 'combustible,categoria,estacion')
        nivel = request.query_params.get('nivel')
        if nivel:
            if nivel not in ('BAJA', 'MEDIA', 'ALTA', 'CRITICA'):
                raise HTTPException(422, 'Nivel de alerta inválido.')
            condiciones.append("""id_transaccion IN (SELECT id_transaccion FROM alerta WHERE nivel=:nivel
                UNION ALL SELECT ao.id_transaccion FROM alerta_operacion ao JOIN alerta a ON a.id_alerta=ao.id_alerta
                WHERE a.nivel=:nivel)""")
            valores['nivel'] = nivel
        rango, limites = fechas(desde, hasta)
        where = ' AND '.join(condiciones + rango) or '1=1'
        if vista == 'cilindrada':
            consulta = '''SELECT TRUNC(fecha) dia,cilindrada,combustible,unidad,
                SUM(cantidad) real,COUNT(DISTINCT id_vehiculo) vehiculos FROM cargas
                GROUP BY TRUNC(fecha),cilindrada,combustible,unidad'''
            orden = 'dia DESC,cilindrada,combustible,unidad'
        else:
            consulta = CONSUMO_ESPERADO
            orden = 'categoria,combustible,unidad'
        with db.connection() as conn:
            return listar(conn, f'WITH cargas AS (SELECT * FROM ({BASE_REPORTE}) WHERE {where}) {consulta}',
                          [], {**valores, **limites}, orden, offset)

    @api.post('/precios', status_code=201)
    def precio(data: Precio, account=Depends(admin)):
        validar_intervalo(data)
        with db.connection() as conn:
            if not db.rows(conn, 'SELECT id_combustible FROM combustible WHERE id_combustible=:id FOR UPDATE',
                           id=data.combustible):
                raise HTTPException(422, 'Combustible no encontrado.')
            if data.reemplaza:
                cambios = guardar(conn, '''UPDATE precio_combustible SET vigente_hasta=:desde
                    WHERE id_precio=:id AND id_combustible=:comb AND id_tipo_tarifa=:tarifa
                    AND vigente_desde<:desde AND (vigente_hasta IS NULL OR vigente_hasta>:desde)
                    AND :desde>=CURRENT_DATE''',
                    desde=data.desde, id=data.reemplaza, comb=data.combustible, tarifa=data.tarifa)
                if cambios != 1:
                    raise HTTPException(409, 'El reemplazo debe comenzar en el futuro dentro de la vigencia del precio original y usar su misma tarifa y combustible.')
            if db.rows(conn, f'''SELECT id_precio FROM precio_combustible
                WHERE id_combustible=:comb AND id_tipo_tarifa=:tarifa AND {SOLAPE}
                FETCH FIRST 1 ROWS ONLY''', comb=data.combustible, tarifa=data.tarifa, desde=data.desde, hasta=data.hasta):
                raise HTTPException(409, 'Ya existe un precio para ese combustible y tarifa en el intervalo.')
            nuevo = insertar_id(conn, '''INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde,vigente_hasta)
                VALUES(:comb,:tarifa,:valor,:desde,:hasta) RETURNING id_precio INTO :nuevo''',
                comb=data.combustible, tarifa=data.tarifa, valor=data.precio_bs, desde=data.desde, hasta=data.hasta)
            if data.reemplaza:
                auditar(conn, account, 'PRECIO_COMBUSTIBLE', 'UPDATE', data.reemplaza, f'Fin de vigencia: {data.desde}')
            auditar(conn, account, 'PRECIO_COMBUSTIBLE', 'INSERT', nuevo, f'{data.precio_bs} Bs desde {data.desde}')
            conn.commit()
        return {'mensaje': 'Precio guardado. La vigencia no tiene solapamientos.'}

    @api.post('/reglas', status_code=201)
    @api.put('/reglas/{id_regla}')
    def regla(data: Regla, id_regla: int | None = None, account=Depends(admin)):
        validar_intervalo(data)
        descripcion = (data.descripcion or '').strip() or None
        if not data.accion.strip() or not data.tipo_limite.strip():
            raise HTTPException(422, 'Completa el tipo de límite y la acción.')
        if data.versionar and id_regla is None:
            raise HTTPException(422, 'Indica la regla que quieres reemplazar.')
        params = dict(tipo=data.tipo, categoria=data.categoria, desde=data.desde, hasta=data.hasta)
        with db.connection() as conn:
            if not db.rows(conn, 'SELECT id_tipo_regla FROM tipo_regla WHERE id_tipo_regla=:id FOR UPDATE', id=data.tipo):
                raise HTTPException(422, 'Tipo de regla no encontrado.')
            with conn.cursor() as cur:
                cur.callproc('validar_parametros_alerta', [data.tipo, data.periodo, data.umbral,
                    data.tipo_limite.strip().upper(), data.accion.strip().upper()])
            alcance = dict(uso=data.uso, departamento=data.departamento, zona=data.zona)
            original = None
            if id_regla is not None:
                registros = db.rows(conn, '''SELECT r.id_tipo_uso uso,r.id_departamento departamento,r.zona,r.version_num,
                    (SELECT COUNT(*) FROM regla_combustible x WHERE x.id_regla=r.id_regla) combustibles,
                    ((SELECT COUNT(*) FROM alerta a WHERE a.id_regla=r.id_regla)+
                     (SELECT COUNT(*) FROM evaluacion_regla ev WHERE ev.id_regla=r.id_regla)) alertas
                    FROM regla r WHERE r.id_regla=:id FOR UPDATE OF r.estado''', id=id_regla)
                if not registros:
                    raise HTTPException(404, 'Regla no encontrada.')
                original = registros[0]
                alcance = {clave: getattr(data, clave) if clave in data.model_fields_set else original[clave]
                           for clave in alcance}
                if original['alertas'] and not data.versionar:
                    raise HTTPException(409, 'Esta regla ya tiene evaluaciones. Usa Nueva versión para conservar el historial.')
            conservar_combustibles = original is not None and original['combustibles'] > 1
            if conservar_combustibles and data.combustible:
                raise HTTPException(422, 'Conserva los combustibles asociados a esta regla.')
            original_id = id_regla
            if data.versionar:
                cambios = guardar(conn, '''UPDATE regla SET vigente_hasta=:desde WHERE id_regla=:id
                    AND vigente_desde<:desde AND (vigente_hasta IS NULL OR vigente_hasta>=:desde)
                    AND :desde>=CURRENT_DATE
                    AND NOT EXISTS (SELECT 1 FROM regla siguiente WHERE siguiente.id_regla_anterior=:id)''',
                    desde=data.desde, id=id_regla)
                if cambios != 1:
                    raise HTTPException(409, 'La nueva versión requiere una fecha futura dentro de la vigencia original y una regla sin versión sucesora.')
            if data.estado == 'ACTIVA':
                conflictos = db.rows(conn, f'''SELECT r.id_regla FROM regla r
                    WHERE r.estado='ACTIVA' AND r.id_tipo_regla=:tipo AND {SOLAPE}
                    AND (:id IS NULL OR r.id_regla<>:id)
                    AND (:categoria IS NULL OR r.id_tipo_vehiculo IS NULL OR r.id_tipo_vehiculo=:categoria)
                    AND (:uso IS NULL OR r.id_tipo_uso IS NULL OR r.id_tipo_uso=:uso)
                    AND (:departamento IS NULL OR r.id_departamento IS NULL OR r.id_departamento=:departamento)
                    AND (:zona IS NULL OR r.zona IS NULL OR r.zona=:zona)
                    AND ((:multiple=0 AND :comb IS NULL)
                        OR NOT EXISTS (SELECT 1 FROM regla_combustible x WHERE x.id_regla=r.id_regla)
                        OR EXISTS (SELECT 1 FROM regla_combustible x WHERE x.id_regla=r.id_regla
                            AND (x.id_combustible=:comb OR (:multiple=1 AND EXISTS (
                                SELECT 1 FROM regla_combustible orig WHERE orig.id_regla=:id
                                AND orig.id_combustible=x.id_combustible)))))
                    FETCH FIRST 1 ROWS ONLY''', **params, **alcance, id=id_regla, comb=data.combustible,
                    multiple=int(conservar_combustibles))
                if conflictos:
                    raise HTTPException(409, f'La vigencia y el alcance se cruzan con la regla {conflictos[0]["id_regla"]}.')
            valores = dict(**params, periodo=data.periodo, umbral=data.umbral, limite=data.tipo_limite.strip().upper(),
                           accion=data.accion.strip().upper(), descripcion=descripcion, estado=data.estado)
            if id_regla is None or data.versionar:
                if data.versionar:
                    auditar(conn, account, 'REGLA', 'UPDATE', id_regla, f'Fin de vigencia: {data.desde}')
                id_regla = insertar_id(conn, '''INSERT INTO regla(id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,valor_limite,
                        tipo_limite,accion,descripcion,vigente_desde,vigente_hasta,estado,id_usuario_crea,
                        id_tipo_uso,id_departamento,zona,id_regla_anterior,version_num)
                        VALUES(:tipo,:periodo,:categoria,:umbral,:limite,:accion,:descripcion,:desde,:hasta,:estado,
                            :usuario,:uso,:departamento,:zona,:anterior,:version)
                        RETURNING id_regla INTO :nuevo''', **valores, **alcance, anterior=id_regla,
                        version=int(original['version_num']) + 1 if original else 1,
                        usuario=account['id'])
                operacion = 'INSERT'
            else:
                cambio = guardar(conn, '''UPDATE regla SET id_tipo_regla=:tipo,id_tipo_periodo=:periodo,
                    id_tipo_vehiculo=:categoria,valor_limite=:umbral,tipo_limite=:limite,accion=:accion,
                    descripcion=:descripcion,vigente_desde=:desde,vigente_hasta=:hasta,estado=:estado,
                    id_tipo_uso=:uso,id_departamento=:departamento,zona=:zona
                    WHERE id_regla=:id''', **valores, **alcance, id=id_regla)
                if not cambio:
                    raise HTTPException(404, 'Regla no encontrada.')
                if not conservar_combustibles:
                    guardar(conn, 'DELETE FROM regla_combustible WHERE id_regla=:id', id=id_regla)
                operacion = 'UPDATE'
            if conservar_combustibles and data.versionar:
                guardar(conn, '''INSERT INTO regla_combustible(id_regla,id_combustible)
                    SELECT :id,id_combustible FROM regla_combustible WHERE id_regla=:anterior''',
                    id=id_regla, anterior=original_id)
            elif data.combustible:
                guardar(conn, 'INSERT INTO regla_combustible(id_regla,id_combustible) VALUES(:id,:comb)',
                        id=id_regla, comb=data.combustible)
            detalle = f'{data.estado} · Desde {data.desde}'
            auditar(conn, account, 'REGLA', operacion, id_regla,
                    f'{descripcion} · {detalle}' if descripcion else detalle)
            conn.commit()
        return {'mensaje': f'Regla {id_regla} guardada. Validación de vigencia completada.'}

    @api.get('/inventario/opciones')
    def opciones_inventario(account=Depends(admin)):
        with db.connection() as conn:
            return {
                'tanques': db.rows(conn, TANQUES_SQL + ' ORDER BY e.nombre,t.codigo'),
                'entidades': db.rows(conn, '''SELECT id_entidad id,nombre FROM entidad
                    WHERE UPPER(tipo)='PROVEEDOR' ORDER BY nombre'''),
                'tarifas': db.rows(conn, 'SELECT id_tipo_tarifa id,codigo nombre FROM tipo_tarifa ORDER BY codigo'),
            }

    @api.get('/inventario/tanques')
    def listar_tanques(account=Depends(admin)):
        with db.connection() as conn:
            return db.rows(conn, TANQUES_SQL + ' ORDER BY e.nombre,t.codigo')

    @api.get('/inventario/{recurso}')
    def historial_inventario(recurso: Literal['recepciones', 'mediciones', 'ajustes'],
                             id_tanque: int | None = Query(None, gt=0),
                             offset: int = Query(0, ge=0), account=Depends(admin)):
        condicion = ' WHERE id_tanque=:id_tanque' if id_tanque else ''
        with db.connection() as conn:
            return db.rows(conn, f'''SELECT * FROM ({INVENTARIO_SQL[recurso]}){condicion}
                ORDER BY fecha_hora DESC,id DESC OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''',
                **({'id_tanque': id_tanque} if id_tanque else {}), offset=offset)

    @api.post('/inventario/recepciones', status_code=201)
    def registrar_recepcion(data: Recepcion, account=Depends(admin)):
        with db.connection() as conn:
            tanque = tanque_bloqueado(conn, data.tanque)
            validar_fecha_inventario(data.fecha_hora, tanque['fecha_inicio'])
            if not db.rows(conn, '''SELECT id_entidad FROM entidad
                WHERE id_entidad=:id AND UPPER(tipo)='PROVEEDOR' ''', id=data.entidad):
                raise HTTPException(422, 'El proveedor no está registrado como entidad PROVEEDOR.')
            if not db.rows(conn, 'SELECT id_tipo_tarifa FROM tipo_tarifa WHERE id_tipo_tarifa=:id',
                           id=data.tarifa):
                raise HTTPException(422, 'Tipo de tarifa no encontrado.')
            saldo, unidad = saldo_tanque(conn, data.tanque)
            capacidad = Decimal(str(tanque['capacidad']))
            if saldo + data.cantidad > capacidad:
                raise HTTPException(409, f'Recepción rechazada: el tanque admite {capacidad - saldo} {unidad} '
                                         f'y se intentan ingresar {data.cantidad} {unidad}.')
            fecha_sql = 'LOCALTIMESTAMP' if data.fecha_hora is None else ':fecha'
            parametros = dict(tanque=data.tanque, entidad=data.entidad, tarifa=data.tarifa,
                estacion=tanque['id_estacion'], combustible=tanque['id_combustible'],
                cantidad=data.cantidad, documento=data.nro_documento or None)
            if data.fecha_hora is not None:
                parametros['fecha'] = data.fecha_hora
            nuevo = insertar_id(conn, f'''INSERT INTO recepcion_combustible(id_tanque,id_estacion,id_entidad,
                    id_combustible,id_tipo_tarifa,cantidad,fecha_hora,nro_documento)
                VALUES(:tanque,:estacion,:entidad,:combustible,:tarifa,:cantidad,{fecha_sql},:documento)
                RETURNING id_recepcion INTO :nuevo''', **parametros)
            auditar(conn, account, 'RECEPCION_COMBUSTIBLE', 'INSERT', nuevo,
                    f'{data.cantidad} {unidad}; tanque {data.tanque}; documento {data.nro_documento or "sin número"}')
            conn.commit()
        return {'id': nuevo, 'mensaje': 'Recepción registrada.'}

    @api.post('/inventario/mediciones', status_code=201)
    def registrar_medicion(data: Medicion, account=Depends(admin)):
        with db.connection() as conn:
            tanque = tanque_bloqueado(conn, data.tanque)
            validar_fecha_inventario(data.fecha_hora, tanque['fecha_inicio'])
            if data.cantidad > Decimal(str(tanque['capacidad'])):
                raise HTTPException(422, 'La medición no puede superar la capacidad del tanque.')
            fecha_sql = 'LOCALTIMESTAMP' if data.fecha_hora is None else ':fecha'
            parametros = {'tanque': data.tanque}
            if data.fecha_hora is not None:
                parametros['fecha'] = data.fecha_hora
                if db.rows(conn, '''SELECT id_medicion FROM medicion_tanque
                        WHERE id_tanque=:tanque AND fecha_hora=:fecha''', **parametros):
                    raise HTTPException(409, 'Ya existe una medición de ese tanque para esa fecha y hora.')
            parametros.update(cantidad=data.cantidad, observacion=data.observacion or None)
            nuevo = insertar_id(conn, f'''INSERT INTO medicion_tanque(id_tanque,fecha_hora,cantidad,observacion)
                VALUES(:tanque,{fecha_sql},:cantidad,:observacion)
                RETURNING id_medicion INTO :nuevo''', **parametros)
            _, unidad = saldo_tanque(conn, data.tanque)
            auditar(conn, account, 'MEDICION_TANQUE', 'INSERT', nuevo,
                    f'{data.cantidad} {unidad}; tanque {data.tanque}; {data.observacion or "sin observación"}')
            conn.commit()
        return {'id': nuevo, 'mensaje': 'Medición registrada.'}

    @api.post('/inventario/ajustes', status_code=201)
    def registrar_ajuste(data: Ajuste, account=Depends(admin)):
        if data.cantidad == 0:
            raise HTTPException(422, 'El ajuste debe ser distinto de cero.')
        with db.connection() as conn:
            tanque = tanque_bloqueado(conn, data.tanque)
            validar_fecha_inventario(data.fecha_hora, tanque['fecha_inicio'])
            saldo, unidad = saldo_tanque(conn, data.tanque)
            nuevo_saldo = saldo + data.cantidad
            capacidad = Decimal(str(tanque['capacidad']))
            if nuevo_saldo < 0:
                raise HTTPException(409, f'Ajuste rechazado: saldo {saldo} {unidad}, '
                                         f'no se puede descontar {abs(data.cantidad)} {unidad}.')
            if nuevo_saldo > capacidad:
                raise HTTPException(409, f'Ajuste rechazado: el saldo resultante {nuevo_saldo} {unidad} '
                                         f'superaría la capacidad {capacidad} {unidad}.')
            fecha_sql = 'LOCALTIMESTAMP' if data.fecha_hora is None else ':fecha'
            parametros = dict(tanque=data.tanque, usuario=account['id'], cantidad=data.cantidad,
                              motivo=data.motivo)
            if data.fecha_hora is not None:
                parametros['fecha'] = data.fecha_hora
            nuevo = insertar_id(conn, f'''INSERT INTO ajuste_inventario(
                    id_tanque,id_usuario,fecha_hora,cantidad,motivo)
                VALUES(:tanque,:usuario,{fecha_sql},:cantidad,:motivo)
                RETURNING id_ajuste INTO :nuevo''', **parametros)
            auditar(conn, account, 'AJUSTE_INVENTARIO', 'INSERT', nuevo,
                    f'{data.cantidad} {unidad}; tanque {data.tanque}; {data.motivo}')
            conn.commit()
        return {'id': nuevo, 'mensaje': 'Ajuste de inventario registrado.'}

