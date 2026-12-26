import hashlib
import logging
import os
import secrets
import time
from contextlib import asynccontextmanager
from datetime import datetime
from decimal import Decimal
from pathlib import Path
from threading import RLock
from typing import Annotated, Literal

import oracledb
from fastapi import Depends, FastAPI, HTTPException, Query, Request, Response
from fastapi import Path as PathParameter
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, ConfigDict, Field
from . import auth_events, db
from .admin import fechas, filtros, listar, router as admin_router
from .dashboard_mapa import router as mapa_router
from .indicadores_estaciones import router as indicadores_router
from .filtros_ui import opciones_filtros
from .diagnostics import describe_error
from .operador import ALCANCE, PLACA, coincide, normalizar_placa, router as operador_router
from .reglas_despacho import evaluar
from .tarifas_despacho import cotizar
from .security import TRANSITIONS, hash_password, rol_aplicacion, verify_password

log = logging.getLogger('fuel')
sessions = {}
attempts = {}
lock = RLock()
session_version = 0
dummy_hash = hash_password(secrets.token_urlsafe(24))
secure_cookie = os.getenv('COOKIE_SECURE', 'false').lower() == 'true'


@asynccontextmanager
async def lifespan(app):
    db.connect_pool()
    yield
    db.pool.close(force=True)


app = FastAPI(title='Control de combustible', lifespan=lifespan, docs_url=None, redoc_url=None)


@app.middleware('http')
async def request_guard(request, call_next):
    # A cross-origin form cannot provide this custom header; no permissive CORS.
    if request.url.path.startswith('/api/') and request.method not in ('GET', 'HEAD', 'OPTIONS'):
        if request.headers.get('x-requested-with') != 'fuel-app':
            return JSONResponse({'detail': 'Solicitud no autorizada.'}, status_code=403)
        origin = request.headers.get('origin')
        if origin:
            from urllib.parse import urlsplit
            if urlsplit(origin).netloc != request.headers.get('host'):
                return JSONResponse({'detail': 'Origen no autorizado.'}, status_code=403)
    response = await call_next(request)
    response.headers['X-Content-Type-Options'] = 'nosniff'
    response.headers['Referrer-Policy'] = 'strict-origin-when-cross-origin'
    response.headers['Content-Security-Policy'] = "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'"
    if request.url.path.startswith('/api/'):
        response.headers['Cache-Control'] = 'no-store'
    elif request.url.path == '/' or request.url.path.endswith(('.html', '.js', '.css')):
        # Revalidate the page and its assets together after a frontend update.
        response.headers['Cache-Control'] = 'no-cache'
    response.headers['Content-Security-Policy'] += "; img-src 'self' data: https://tile.openstreetmap.org"
    return response


@app.exception_handler(oracledb.Error)
async def oracle_error(request, exc):
    error = exc.args[0]
    code = getattr(error, 'code', 0)
    full_code, hint = describe_error(exc)
    log.error('Oracle error %s: %s', full_code, hint)
    motivos = {
        20114: 'La regla o referencia ya tiene historial. Crea una nueva versión; para detenerla usa Pausar.',
        20116: 'La fecha final excluiría operaciones históricas. Usa una vigencia posterior.',
        20231: 'Parámetros de regla incompatibles: revisa tipo, acción, período, unidad y umbral.',
        20232: 'No se pudo evaluar la carga: faltan datos de la operación o su contexto.',
        20010: 'El precio no está vigente en la fecha de la carga. Actualiza el cobro.',
        20011: 'La vigencia del precio excluiría ventas históricas. Elige otra fecha.',
    }
    if code in motivos:
        return JSONResponse({'detail': motivos[code]}, status_code=409)
    if code in (1, 2290, 2291, 2292, 1400, 1407) or 20000 <= code <= 20999:
        return JSONResponse({'detail': 'Oracle rechazó la operación. Comprueba relaciones, vigencias, capacidad y valores.'}, status_code=409)
    return JSONResponse({'detail': f'{full_code}: {hint}'}, status_code=503)


class Login(BaseModel):
    usuario: str = Field(min_length=1, max_length=40)
    clave: str = Field(min_length=1, max_length=128)


class Carga(BaseModel):
    model_config = ConfigDict(extra='forbid')

    huella_confirmada: bool = False
    cobro_confirmado: bool = False
    vehiculo: int = Field(gt=0)
    surtidor: int = Field(gt=0)
    precio: int | None = Field(default=None, gt=0)
    cotizacion: str | None = Field(default=None, pattern=r'^[a-f0-9]{64}$')
    idempotency_key: str | None = Field(default=None, pattern=r'^[a-f0-9]{32}$')
    cantidad: Decimal = Field(gt=0, le=Decimal('99999999.99'), max_digits=10, decimal_places=2)


class Revision(BaseModel):
    estado: str
    observacion: str = Field(min_length=1, max_length=400)

class ResponsableAlerta(BaseModel):
    id_usuario: int | None = Field(default=None, gt=0)


class EstadoUsuario(BaseModel):
    estado: Literal['ACTIVO', 'INACTIVO']


USER_SQL = '''SELECT u.id_usuario id, u.username usuario, u.id_estacion estacion,
    r.nombre rol_bd FROM usuario_sistema u JOIN rol r ON r.id_rol=u.id_rol
    WHERE u.id_usuario=:id AND u.estado='ACTIVO' '''

IDEMPOTENT_SALE_SQL = '''SELECT t.id_transaccion,t.fecha_hora,t.idempotency_fingerprint,
    (SELECT SUM(d.monto_bs) FROM detalle_transaccion d WHERE d.id_transaccion=t.id_transaccion),
    (SELECT SUM(d.cantidad) FROM detalle_transaccion d WHERE d.id_transaccion=t.id_transaccion),
    cv.capacidad_aplicada_lt,um.simbolo,
    (SELECT COUNT(*) FROM alerta a WHERE a.id_transaccion=t.id_transaccion),
    (SELECT COUNT(*) FROM alerta a JOIN regla r ON r.id_regla=a.id_regla
        JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
        WHERE a.id_transaccion=t.id_transaccion AND tr.codigo='CAPACIDAD_TANQUE'),
    t.estado_despacho
    FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
    LEFT JOIN unidad_medida um ON um.id_unidad=cv.id_unidad_capacidad
    WHERE t.idempotency_key=:key'''


def huella_idempotencia(data, user_id):
    cantidad = format(data.cantidad.quantize(Decimal('0.01')), '.2f')
    contenido = f'{user_id}|{data.vehiculo}|{data.surtidor}|{cantidad}|{int(data.huella_confirmada)}|{int(data.cobro_confirmado)}'
    return hashlib.sha256(contenido.encode()).hexdigest()


def resumen_evaluacion(cursor, tx):
    cursor.execute('''SELECT tr.codigo,a.nivel,a.valor_observado,a.valor_umbral_aplicado
        FROM alerta a JOIN regla r ON r.id_regla=a.id_regla
        JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla WHERE a.id_transaccion=:tx
        ORDER BY a.id_alerta''', tx=tx)
    alertas = [dict(tipo=r[0], nivel=r[1], observado=r[2], umbral=r[3]) for r in cursor.fetchall()]
    cursor.execute('''SELECT tr.codigo,ev.motivo FROM evaluacion_regla ev
        JOIN regla r ON r.id_regla=ev.id_regla JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
        WHERE ev.id_transaccion=:tx AND ev.resultado='NO_EVALUABLE' ORDER BY ev.id_evaluacion''', tx=tx)
    no_evaluables = [dict(tipo=r[0], motivo=r[1]) for r in cursor.fetchall()]
    return dict(alertas=alertas, no_evaluables=no_evaluables)


def resultado_venta_existente(cursor, key, fingerprint):
    cursor.execute(IDEMPOTENT_SALE_SQL, key=key)
    row = cursor.fetchone()
    if not row:
        return None
    if row[2] != fingerprint:
        raise HTTPException(409, 'La clave de idempotencia ya se usó para otra operación.')
    capacidad = Decimal(str(row[5])) if row[5] is not None else None
    cantidad = Decimal(str(row[4])) if row[4] is not None else Decimal(0)
    exceso_capacidad = row[6] == 'L' and capacidad is not None and cantidad > capacidad
    return {
        'id': int(row[0]), 'monto_bs': row[3], 'fecha': row[1],
        'alertas_generadas': int(row[7]), 'aceptado': row[9] == 'DESPACHADA',
        'estado_despacho': row[9], 'exceso_capacidad': exceso_capacidad,
        'alerta_capacidad': bool(row[8]),
        **resumen_evaluacion(cursor, int(row[0])),
    }


def user(request: Request):
    token = request.cookies.get('fuel_session', '')
    with lock:
        session = sessions.get(token)
        if not session or session[1] < time.time():
            sessions.pop(token, None)
            raise HTTPException(401, 'Inicia sesión nuevamente.')
    with db.connection() as conn:
        found = db.rows(conn, USER_SQL, id=session[0])
    if not found or rol_aplicacion(found[0]['rol_bd']) is None:
        raise HTTPException(403, 'Cuenta inactiva o rol no habilitado.')
    account = found[0]
    account['rol'] = rol_aplicacion(account.pop('rol_bd'))
    if account['rol'] == 'operador' and account['estacion'] is None:
        raise HTTPException(403, 'El operador necesita una estación asignada.')
    return account


def allowed(account, *roles):
    rol = rol_aplicacion(account.get('rol')) or account.get('rol')
    if rol not in roles:
        raise HTTPException(403, 'Tu rol no permite esta operación.')


@app.get('/api/health')
def health():
    with db.connection() as conn:
        db.rows(conn, 'SELECT 1 ok FROM dual')
        db.rows(conn, 'SELECT id_transaccion FROM v_despacho_estacion WHERE 1=0')
        db.rows(conn, 'SELECT id_tanque FROM v_movimiento_tanque WHERE 1=0')
    return {'oracle': 'disponible'}


@app.post('/api/login')
def login(data: Login, request: Request, response: Response):
    address = request.client.host
    username = data.usuario.strip().lower()
    now = time.time()
    rate_limited = False
    with lock:
        login_version = session_version
        for key in list(attempts):
            if attempts[key][1] <= now:
                attempts.pop(key)
        count, until = attempts.get(address, (0, now + 300))
        if count >= 10:
            rate_limited = True
        else:
            attempts[address] = (count + 1, until)
    if rate_limited:
        auth_events.record('LOGIN_FAILURE', username, address=address,
                           user_agent=request.headers.get('user-agent'))
        raise HTTPException(429, 'Demasiados intentos. Espera cinco minutos.')
    with db.connection() as conn:
        found = db.rows(conn, '''SELECT u.id_usuario id,u.username,u.password_hash,r.nombre rol_bd
            FROM usuario_sistema u JOIN rol r ON r.id_rol=u.id_rol
            WHERE LOWER(u.username)=:username AND u.estado='ACTIVO' ''', username=username)
    account = found[0] if len(found) == 1 else None
    valid = verify_password(data.clave, account['password_hash'] if account else dummy_hash)
    if not valid or not account or rol_aplicacion(account['rol_bd']) is None:
        auth_events.record('LOGIN_FAILURE', username, address=address,
                           user_agent=request.headers.get('user-agent'))
        raise HTTPException(401, 'Usuario o contraseña incorrectos.')
    token = secrets.token_urlsafe(32)
    with lock:
        attempts.pop(address, None)
        if login_version != session_version:
            raise HTTPException(409, 'Vuelve a intentar el inicio de sesión.')
        for key in list(sessions):
            if sessions[key][1] <= now:
                sessions.pop(key)
        if len(sessions) >= 1000:
            raise HTTPException(503, 'Hay demasiadas sesiones activas.')
        sessions.pop(request.cookies.get('fuel_session'), None)
        auth_events.record('LOGIN_SUCCESS', account['username'], account['id'], address,
                           request.headers.get('user-agent'))
        sessions[token] = (account['id'], now + 8 * 3600, account['username'])
    response.set_cookie('fuel_session', token, httponly=True, secure=secure_cookie,
                        samesite='strict', max_age=8 * 3600)
    return {'ok': True}


@app.post('/api/logout')
def logout(request: Request, response: Response):
    token = request.cookies.get('fuel_session', '')
    with lock:
        session = sessions.get(token)
        if session:
            auth_events.record('LOGOUT', session[2] if len(session) > 2 else None,
                               session[0], request.client.host,
                               request.headers.get('user-agent'))
            sessions.pop(token, None)
    response.delete_cookie('fuel_session')
    return {'ok': True}


@app.get('/api/me')
def me(account=Depends(user)):
    return account


DIRECTORIO_SQL = {
    'usuarios': '''SELECT u.id_usuario, u.username usuario, p.nombres||' '||p.apellidos nombre,
            r.nombre rol, u.estado, e.nombre estacion
        FROM usuario_sistema u
        JOIN persona p ON p.id_persona=u.id_persona
        JOIN rol r ON r.id_rol=u.id_rol
        LEFT JOIN estacion_servicio e ON e.id_estacion=u.id_estacion
        ORDER BY LOWER(u.username), u.id_usuario
        OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''',
    'propietarios': '''SELECT p.nombres||' '||p.apellidos nombre,
            COUNT(DISTINCT rr.id_vehiculo) vehiculos
        FROM registro_ruat rr
        JOIN persona p ON p.id_persona=rr.id_persona
        JOIN vehiculo v ON v.id_vehiculo=rr.id_vehiculo
        WHERE v.estado='ACTIVO' AND rr.fecha_inicio<=CURRENT_DATE
            AND (rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE)
        GROUP BY p.id_persona, p.nombres, p.apellidos
        ORDER BY LOWER(p.apellidos), LOWER(p.nombres), p.id_persona
        OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''',
    'vehiculos': '''SELECT v.placa, p.nombres||' '||p.apellidos propietario, v.estado
        FROM vehiculo v
        LEFT JOIN registro_ruat rr ON rr.id_vehiculo=v.id_vehiculo
            AND rr.fecha_inicio<=CURRENT_DATE AND (rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE)
        LEFT JOIN persona p ON p.id_persona=rr.id_persona
        ORDER BY v.placa, v.id_vehiculo, rr.id_registro_ruat
        OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''',
}


@app.get('/api/directorio/{recurso}')
def directorio(recurso: Literal['usuarios', 'propietarios', 'vehiculos'],
              offset: int = Query(0, ge=0), q: Annotated[str, Query(max_length=120)] = '',
              account=Depends(user)):
    allowed(account, 'administrador')
    with db.connection() as conn:
        if recurso == 'usuarios' and q.strip():
            sql = DIRECTORIO_SQL[recurso].split('ORDER BY', 1)[0]
            condiciones, valores = filtros({'q': q}, 'usuario,nombre,rol,estacion', '')
            return listar(conn, sql, condiciones, valores, 'LOWER(usuario),id_usuario', offset)
        return db.rows(conn, DIRECTORIO_SQL[recurso], offset=offset)


ERRORES_ESTADO_USUARIO = {
    20211: (409, 'La cuenta no admite ese cambio de estado.'),
    20212: (403, 'La cuenta administradora ya no tiene permiso para esta operación.'),
    20213: (409, 'No puedes cambiar el estado de tu propia cuenta.'),
    20214: (404, 'Cuenta no encontrada.'),
}


@app.patch('/api/usuarios/{id_usuario}/estado')
def cambiar_estado_usuario(id_usuario: Annotated[int, PathParameter(gt=0)],
                          data: EstadoUsuario, account=Depends(user)):
    global session_version
    allowed(account, 'administrador')
    if id_usuario == account['id']:
        raise HTTPException(*ERRORES_ESTADO_USUARIO[20213])

    with db.connection() as conn:
        try:
            with conn.cursor() as cur:
                cur.callproc('cambiar_estado_usuario_web', [account['id'], id_usuario, data.estado])
        except oracledb.Error as exc:
            oracle_error = exc.args[0]
            code = getattr(oracle_error, 'code', 0)
            error = ERRORES_ESTADO_USUARIO.get(code)
            if error is not None:
                raise HTTPException(*error) from exc
            message = getattr(oracle_error, 'message', '').upper()
            if (code == 6550 and 'CAMBIAR_ESTADO_USUARIO_WEB' in message
                    and ('PLS-00201' in message or 'PLS-00905' in message)):
                raise HTTPException(503, 'Revisa sql/02_logica_negocio.sql y reinstala sus objetos con sql/reinstalar_logica.sql; verifica su permiso de ejecución.') from exc
            raise

        with lock:
            conn.commit()
            if data.estado == 'INACTIVO':
                # A login that read the old state cannot publish a session after revocation.
                session_version += 1
                for token, session in list(sessions.items()):
                    if session[0] == id_usuario:
                        sessions.pop(token)
    return {'estado': data.estado}


@app.get('/api/filtros')
def catalogos_filtros(account=Depends(user)):
    allowed(account, 'administrador', 'operador', 'supervisor')
    with db.connection() as conn:
        return opciones_filtros(conn, account['rol'])


@app.get('/api/catalogos')
def catalogos(account=Depends(user)):
    allowed(account, 'administrador', 'operador', 'supervisor')
    if account['rol'] == 'operador' and account['estacion'] is None:
        raise HTTPException(403, 'Tu cuenta requiere una estación asignada.')
    operador = account['rol'] == 'operador'
    alcance = f'AND {ALCANCE}' if operador else ''
    parametros = {'estacion': account['estacion']} if operador else {}
    with db.connection() as conn:
        vehiculos = db.rows(conn, f'''SELECT v.id_vehiculo id,v.placa,p.id_persona propietario_id,
            p.nombres||' '||p.apellidos propietario,vc.id_combustible combustible
            FROM vehiculo v JOIN registro_ruat rr ON rr.id_vehiculo=v.id_vehiculo
            JOIN persona p ON p.id_persona=rr.id_persona
            JOIN vehiculo_combustible vc ON vc.id_vehiculo=v.id_vehiculo
            WHERE v.estado='ACTIVO' AND rr.fecha_inicio<=CURRENT_DATE
              AND (rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE)
            {alcance}
            ORDER BY p.id_persona,v.placa''', **parametros)
        ofertas = db.rows(conn, '''SELECT s.id_surtidor surtidor,pc.id_precio precio,
            s.id_combustible combustible,e.nombre estacion,s.codigo,
            c.nombre combustible_nombre,um.simbolo unidad,tt.codigo tarifa,pc.precio_bs
            FROM surtidor s JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
            JOIN combustible c ON c.id_combustible=s.id_combustible
            JOIN unidad_medida um ON um.id_unidad=c.id_unidad
            JOIN precio_combustible pc ON pc.id_combustible=c.id_combustible
            JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=pc.id_tipo_tarifa
            WHERE s.estado='ACTIVO' AND e.estado='ACTIVA'
              AND pc.vigente_desde<=CURRENT_DATE AND (pc.vigente_hasta IS NULL OR pc.vigente_hasta>CURRENT_DATE)
              AND (:station IS NULL OR s.id_estacion=:station)
            ORDER BY e.nombre,s.codigo,tt.codigo,pc.vigente_desde DESC''',
            station=account['estacion'] if account['rol']=='operador' else None)
    return {'vehiculos': vehiculos, 'ofertas': ofertas}


CAMPOS_BUSQUEDA_CARGAS = {
    'placa': ('v.placa',),
    'propietario': ("p.nombres||' '||p.apellidos",),
    'estacion': ('e.nombre',),
    'trabajador': ("trabajador.nombres||' '||trabajador.apellidos", 'u.username'),
}


@app.get('/api/cargas')
def cargas(
    offset: Annotated[int, Query(ge=0)] = 0,
    account=Depends(user),
    q: Annotated[str, Query(max_length=120)] = '',
    campo: Literal['todos', 'placa', 'propietario', 'estacion', 'trabajador'] = 'todos',
    desde: datetime | None = None, hasta: datetime | None = None,
    combustible: str = '', categoria: str = '', estado: str = '',
    placa: str = Query('', max_length=20), titular: str = Query('', max_length=120),
):
    filtros = []
    allowed(account, 'administrador', 'operador', 'supervisor')
    parametros = {'offset': offset}
    rango, valores = fechas(desde, hasta, 't.fecha_hora')
    filtros.extend(rango)
    parametros.update(valores)
    for campo_extra, columna, valor in (
        ('combustible', 'c.nombre', combustible), ('categoria', 'tv.nombre', categoria),
        ('estado', 't.estado', estado),
    ):
        if valor.strip():
            filtros.append(f'UPPER({columna})=UPPER(:estado)' if campo_extra == 'estado'
                           else f'INSTR(UPPER({columna}),UPPER(:{campo_extra}))>0')
            parametros[campo_extra] = valor.strip()
    if account['rol'] == 'operador':
        if account['estacion'] is None:
            raise HTTPException(403, 'Tu cuenta requiere una estación asignada.')
        filtros.append('s.id_estacion=:station')
        parametros['station'] = account['estacion']
    if placa_normalizada := normalizar_placa(placa):
        filtros.append(f"INSTR({PLACA.format('v.placa')},:placa)>0")
        parametros['placa'] = placa_normalizada
    if titular.strip():
        nombre = "p.nombres||' '||p.apellidos"
        filtros.append(f"({coincide(nombre, 'titular')} OR {coincide('p.ci', 'titular')})")
        parametros['titular'] = titular.strip()

    termino = q.strip()
    if termino:
        columnas = CAMPOS_BUSQUEDA_CARGAS[campo] if campo != 'todos' else (
            columna for grupo in CAMPOS_BUSQUEDA_CARGAS.values() for columna in grupo
        )
        coincidencias = []
        for columna in columnas:
            if columna == 'v.placa':
                coincidencias.append(
                    "INSTR(REPLACE(REPLACE(UPPER(v.placa), '-', ''), ' ', ''), "
                    "REPLACE(REPLACE(UPPER(:q), '-', ''), ' ', '')) > 0"
                )
            else:
                coincidencias.append(
                    f"INSTR(TRANSLATE(UPPER({columna}), 'ÁÉÍÓÚÜÑ', 'AEIOUUN'), "
                    "TRANSLATE(UPPER(:q), 'ÁÉÍÓÚÜÑ', 'AEIOUUN')) > 0"
                )
        if campo == 'todos' and termino.isascii() and termino.isdecimal():
            coincidencias.append('TO_CHAR(t.id_transaccion)=:q')
        filtros.append('(' + ' OR '.join(coincidencias) + ')')
        parametros['q'] = termino

    donde = 'WHERE ' + ' AND '.join(filtros) if filtros else ''
    with db.connection() as conn:
        return db.rows(conn, f'''SELECT t.id_transaccion id,p.nombres||' '||p.apellidos propietario,
            v.placa,d.cantidad,um.simbolo unidad,t.estado_despacho despacho,u.username actor,
            t.fecha_hora fecha,e.nombre estacion,trabajador.nombres||' '||trabajador.apellidos trabajador,
            d.id_detalle,c.nombre combustible,tt.codigo tarifa, d.precio_unitario_bs precio_bs,d.monto_bs,
            t.estado,s.codigo surtidor,e.codigo_anh codigo_estacion,tv.nombre categoria,
            cv.capacidad_aplicada_lt capacidad,cv.origen_capacidad,p.ci
            FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
            JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo JOIN persona p ON p.id_persona=t.id_persona
            JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
            JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo
            JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
            JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=d.id_tipo_tarifa
            JOIN combustible c ON c.id_combustible=d.id_combustible
            JOIN unidad_medida um ON um.id_unidad=c.id_unidad
            JOIN usuario_sistema u ON u.id_usuario=t.id_usuario
            JOIN persona trabajador ON trabajador.id_persona=u.id_persona
            JOIN surtidor s ON s.id_surtidor=t.id_surtidor JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
            {donde}
            ORDER BY t.fecha_hora DESC,t.id_transaccion DESC,d.id_detalle
            OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''', **parametros)


@app.post('/api/cargas/cotizacion')
def cotizacion_carga(data: Carga, account=Depends(user)):
    allowed(account, 'operador')
    with db.connection() as conn:
        _, resultado = cotizar(conn, data, account['estacion'])
    return resultado


@app.post('/api/cargas', status_code=201)
def registrar(data: Carga, account=Depends(user)):
    allowed(account, 'operador')
    if not data.cobro_confirmado:
        raise HTTPException(422, 'Confirma que el cobro fue realizado antes de registrar la venta.')
    usuario_id = account.get('id')
    if not isinstance(usuario_id, int):
        raise HTTPException(401, 'No se pudo identificar al operador autenticado.')
    if not data.idempotency_key:
        raise HTTPException(422, 'Falta la clave de idempotencia del abastecimiento.')
    fingerprint = huella_idempotencia(data, usuario_id)
    with db.connection() as conn:
        # The database validates the pump/fuel context again when inserting.
        with conn.cursor() as cur:
            cur.execute('SELECT id_estacion FROM surtidor WHERE id_surtidor=:id', id=data.surtidor)
            station = cur.fetchone()
            if not station or account['estacion'] is None or station[0] != account['estacion']:
                raise HTTPException(403, 'Surtidor no autorizado para tu estación.')
            existente = resultado_venta_existente(cur, data.idempotency_key, fingerprint)
            if existente:
                return existente
            cur.execute('SELECT id_vehiculo FROM vehiculo WHERE id_vehiculo=:id FOR UPDATE', id=data.vehiculo)
            if not cur.fetchone():
                raise HTTPException(404, 'Vehículo no encontrado.')
            estacion_stock = cur.var(oracledb.NUMBER)
            unidad_stock = cur.var(oracledb.DB_TYPE_VARCHAR, size=10)
            disponible_stock = cur.var(oracledb.NUMBER)
            cur.callproc('bloquear_stock_surtidor', [
                data.surtidor, estacion_stock, unidad_stock, disponible_stock,
            ])
            if estacion_stock.getvalue() != account['estacion']:
                raise HTTPException(403, 'El surtidor cambió de estación y ya no está autorizado.')
            existente = resultado_venta_existente(cur, data.idempotency_key, fingerprint)
            if existente:
                return existente
            stock = Decimal(str(disponible_stock.getvalue()))
            if data.cantidad > stock:
                raise HTTPException(
                    409,
                    f'Stock insuficiente: disponibles {stock} {unidad_stock.getvalue()}; '
                    f'solicitados {data.cantidad} {unidad_stock.getvalue()}.',
                )
            ctx, resultado = cotizar(conn, data, account['estacion'])
            if data.cotizacion != resultado['cotizacion']:
                raise HTTPException(409, 'El cobro requiere una cotización vigente. Vuelve a calcular antes de confirmar.')
            capacidad = ctx.get('capacidad')
            exceso_capacidad = (
                ctx.get('unidad') == 'L' and capacidad is not None
                and data.cantidad > Decimal(str(capacidad))
            )
            out = cur.var(oracledb.NUMBER)
            fecha = cur.var(oracledb.DB_TYPE_TIMESTAMP)
            try:
                cur.execute('''INSERT INTO transaccion(id_surtidor,id_persona,id_usuario,tipo_transaccion,
                    fecha_hora,estado,estado_despacho,idempotency_key,idempotency_fingerprint)
                    VALUES(:surtidor,:persona,:usuario,'CARGA_VEHICULAR',LOCALTIMESTAMP,'APROBADA','DESPACHADA',
                    :idempotency_key,:fingerprint)
                    RETURNING id_transaccion,fecha_hora INTO :nuevo,:fecha''',
                    surtidor=data.surtidor, persona=ctx['persona'], usuario=usuario_id,
                    idempotency_key=data.idempotency_key, fingerprint=fingerprint,
                    nuevo=out, fecha=fecha)
            except oracledb.IntegrityError as exc:
                if not exc.args or getattr(exc.args[0], 'code', None) != 1:
                    raise
                existente = resultado_venta_existente(cur, data.idempotency_key, fingerprint)
                if not existente:
                    raise
                return existente
            tx = int(out.getvalue()[0])
            fecha_registrada = fecha.getvalue()[0]
            beneficio = ctx['beneficio'] if any(t['codigo']=='SUBVENCIONADO' for t in resultado['tramos']) else None
            cur.execute('''INSERT INTO carga_vehicular(id_transaccion,id_vehiculo,id_beneficio,huella_confirmada,cupo_semanal_aplicado)
                VALUES(:tx,:vehiculo,:beneficio,:huella,:cupo)''', tx=tx, vehiculo=data.vehiculo, beneficio=beneficio, huella=int(ctx.get('huella_valida',False)),
                cupo=resultado.get('limite_subvencionado') or ctx.get('limite_perfil',0))
            for tramo in resultado['tramos']:
                cur.execute('''INSERT INTO detalle_transaccion(id_transaccion,id_combustible,id_tipo_tarifa,id_precio,
                    id_regla,cantidad,precio_unitario_bs,monto_bs)
                    VALUES(:tx,:comb,:tarifa,:precio,:regla,:cantidad,:unitario,:monto)''',
                    tx=tx, comb=ctx['combustible'], tarifa=tramo['tarifa'], precio=tramo['precio'],
                    regla=resultado['regla'], cantidad=tramo['cantidad'], unitario=tramo['precio_bs'], monto=tramo['monto_bs'])
            alertas_generadas = evaluar(cur, tx)
            resumen = resumen_evaluacion(cur, tx)
            alerta_capacidad = False
            if exceso_capacidad:
                alertas_capacidad = db.rows(conn, '''SELECT COUNT(*) total
                    FROM alerta a JOIN regla r ON r.id_regla=a.id_regla
                    JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
                    WHERE a.id_transaccion=:tx AND tr.codigo='CAPACIDAD_TANQUE' ''', tx=tx)
                alerta_capacidad = bool(alertas_capacidad and alertas_capacidad[0]['total'])
        conn.commit()  # Deferred subtype FKs are checked here. Never commit a partial load.
    return {'id': tx, 'monto_bs': resultado['total_bs'], 'fecha': fecha_registrada,
            'alertas_generadas': alertas_generadas, 'aceptado': True,
            'estado_despacho': 'DESPACHADA', 'cobro_confirmado': True, 'exceso_capacidad': exceso_capacidad,
            'alerta_capacidad': alerta_capacidad, **resumen}


@app.get('/api/alertas')
def alertas(request: Request, offset: int = Query(0, ge=0), estado: str = '',
            estacion_id: int | None = Query(None, gt=0),
            desde: datetime | None = None, hasta: datetime | None = None, account=Depends(user)):
    allowed(account, 'supervisor', 'administrador')
    if estado and estado not in TRANSITIONS:
        raise HTTPException(422, 'Estado inválido.')
    condiciones, valores = filtros(request.query_params, 'id,placa,regla,estacion,revisor,responsable',
                                   'tipo,nivel,placa,estacion,revisor,responsable,dias,departamento,municipio')
    rango, limites = fechas(desde, hasta)
    if estacion_id:
        condiciones.append("""id IN (WITH tx_estacion AS (
            SELECT tx.id_transaccion FROM transaccion tx JOIN surtidor su ON su.id_surtidor=tx.id_surtidor
            WHERE su.id_estacion=:estacion_id)
            SELECT a.id_alerta FROM alerta a JOIN tx_estacion t ON t.id_transaccion=a.id_transaccion
            UNION ALL SELECT ao.id_alerta FROM alerta_operacion ao JOIN tx_estacion t
            ON t.id_transaccion=ao.id_transaccion)""")
        valores['estacion_id'] = estacion_id
    if estado:
        condiciones.append('estado=:estado')
        valores['estado'] = estado
    with db.connection() as conn:
        return listar(conn, '''SELECT a.id_alerta id,a.id_transaccion operacion,a.estado,a.nivel,a.detalle evidencia,
            r.descripcion regla,tr.codigo tipo,a.fecha,v.placa,a.origen_evidencia origen,e.nombre estacion,
            dep.nombre departamento,mun.nombre municipio,
            u.username revisor,ur.id_usuario id_responsable,ur.username responsable,
            a.fecha_revision,a.observacion_revision,a.valor_observado,a.valor_umbral_aplicado,
            um.simbolo unidad,a.inicio_ventana,a.fin_ventana,a.id_referencia,
            GREATEST(0,TRUNC(CAST(CASE WHEN a.estado IN ('ATENDIDA','DESCARTADA')
              THEN NVL(a.fecha_revision,LOCALTIMESTAMP) ELSE LOCALTIMESTAMP END AS DATE)-CAST(a.fecha AS DATE))) dias
            FROM alerta a JOIN regla r ON r.id_regla=a.id_regla JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
            LEFT JOIN transaccion t ON t.id_transaccion=a.id_transaccion
            LEFT JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
            LEFT JOIN vehiculo v ON v.id_vehiculo=COALESCE(a.id_vehiculo,cv.id_vehiculo)
            LEFT JOIN surtidor s ON s.id_surtidor=t.id_surtidor
            LEFT JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
            LEFT JOIN municipio mun ON mun.id_municipio=e.id_municipio
            LEFT JOIN departamento dep ON dep.id_departamento=mun.id_departamento
            LEFT JOIN usuario_sistema u ON u.id_usuario=a.id_usuario_revisor
            LEFT JOIN usuario_sistema ur ON ur.id_usuario=a.id_usuario_responsable
            LEFT JOIN unidad_medida um ON um.id_unidad=a.id_unidad_evaluacion''',
            condiciones + rango, {**valores, **limites}, 'fecha DESC,id DESC', offset)

@app.get('/api/alertas/no-evaluables')
def alertas_no_evaluables(offset: int = Query(0, ge=0), account=Depends(user)):
    allowed(account, 'supervisor', 'administrador')
    with db.connection() as conn:
        return db.rows(conn, '''SELECT ev.id_evaluacion id,ev.id_transaccion operacion,ev.fecha,ev.motivo,
            r.descripcion regla,tr.codigo tipo,v.placa,e.nombre estacion
            FROM evaluacion_regla ev JOIN regla r ON r.id_regla=ev.id_regla
            JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
            JOIN transaccion t ON t.id_transaccion=ev.id_transaccion
            JOIN vehiculo v ON v.id_vehiculo=ev.id_vehiculo
            JOIN surtidor s ON s.id_surtidor=t.id_surtidor
            JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
            ORDER BY ev.fecha DESC,ev.id_evaluacion DESC
            OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''', offset=offset)

@app.get('/api/alertas/responsables')
def responsables_alertas(account=Depends(user)):
    allowed(account, 'supervisor', 'administrador')
    with db.connection() as conn:
        return db.rows(conn, '''SELECT u.id_usuario,u.username FROM usuario_sistema u
            JOIN rol r ON r.id_rol=u.id_rol WHERE u.estado='ACTIVO'
            AND UPPER(r.nombre) IN ('ADMINISTRADOR','AUDITOR','SUPERVISOR')
            ORDER BY u.username''')


@app.get('/api/alertas/{id}/historial')
def historial(id: int, account=Depends(user)):
    allowed(account, 'supervisor', 'administrador')
    with db.connection() as conn:
        return db.rows(conn, '''SELECT h.fecha_hora fecha,COALESCE(u.username,h.usuario_bd) actor,
            h.estado_nuevo estado,h.observacion nota FROM historial_alerta h
            LEFT JOIN usuario_sistema u ON u.id_usuario=h.id_usuario WHERE h.id_alerta=:id
            ORDER BY h.fecha_hora,h.id_historial''', id=id)


@app.get('/api/alertas/{id}/operaciones')
def evidencia_operaciones(id: int, offset: int = Query(0, ge=0), account=Depends(user)):
    allowed(account, 'supervisor', 'administrador')
    with db.connection() as conn:
        return db.rows(conn, """SELECT t.id_transaccion id,t.fecha_hora fecha,v.placa,
            e.nombre estacion,c.nombre combustible,u.simbolo unidad,SUM(d.cantidad) cantidad,
            t.estado_despacho despacho,a.valor_observado,a.valor_umbral_aplicado,
            a.inicio_ventana,a.fin_ventana,r.version_num version_regla
            FROM alerta a JOIN regla r ON r.id_regla=a.id_regla
            JOIN transaccion t ON t.id_transaccion=a.id_transaccion OR EXISTS (
                SELECT 1 FROM alerta_operacion ao WHERE ao.id_alerta=a.id_alerta AND ao.id_transaccion=t.id_transaccion)
            JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
            JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo JOIN surtidor s ON s.id_surtidor=t.id_surtidor
            JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
            JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
            JOIN combustible c ON c.id_combustible=d.id_combustible
            JOIN unidad_medida u ON u.id_unidad=c.id_unidad
            WHERE a.id_alerta=:id
            GROUP BY t.id_transaccion,t.fecha_hora,v.placa,e.nombre,c.nombre,u.simbolo,t.estado_despacho,
                a.valor_observado,a.valor_umbral_aplicado,a.inicio_ventana,a.fin_ventana,r.version_num
            ORDER BY t.fecha_hora,t.id_transaccion OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY""", id=id, offset=offset)


@app.post('/api/alertas/{id}/revision')
def revisar(id: int, data: Revision, account=Depends(user)):
    allowed(account, 'supervisor', 'administrador')
    if not data.observacion.strip():
        raise HTTPException(422, 'Escribe una observación.')
    with db.connection() as conn:
        with conn.cursor() as cur:
            cur.execute('SELECT estado FROM alerta WHERE id_alerta=:id FOR UPDATE', id=id)
            old = cur.fetchone()
            if not old:
                raise HTTPException(404, 'Alerta no encontrada.')
            if data.estado not in TRANSITIONS.get(old[0], []):
                raise HTTPException(409, 'La transición no está permitida o la alerta ya fue revisada.')
            cur.execute('''UPDATE alerta SET estado=:estado,id_usuario_revisor=:usuario,
                fecha_revision=LOCALTIMESTAMP,observacion_revision=:nota WHERE id_alerta=:id''',
                estado=data.estado, usuario=account['id'], nota=data.observacion.strip(), id=id)
        conn.commit()
    return {'ok': True}

@app.put('/api/alertas/{id}/responsable')
def asignar_responsable(id: int, data: ResponsableAlerta, account=Depends(user)):
    allowed(account, 'supervisor', 'administrador')
    with db.connection() as conn:
        with conn.cursor() as cur:
            cur.execute('SELECT id_usuario_responsable FROM alerta WHERE id_alerta=:id FOR UPDATE', id=id)
            actual = cur.fetchone()
            if not actual:
                raise HTTPException(404, 'Alerta no encontrada.')
            anterior = actual[0]
            responsable = None
            if data.id_usuario is not None:
                candidatos = db.rows(conn, '''SELECT u.id_usuario,u.username FROM usuario_sistema u
                    JOIN rol r ON r.id_rol=u.id_rol WHERE u.id_usuario=:id AND u.estado='ACTIVO'
                    AND UPPER(r.nombre) IN ('ADMINISTRADOR','AUDITOR','SUPERVISOR')''', id=data.id_usuario)
                if not candidatos:
                    raise HTTPException(422, 'El responsable debe ser una cuenta activa de Administrador, Auditor o Supervisor.')
                responsable = candidatos[0]
            nuevo = data.id_usuario
            if anterior == nuevo:
                return {'ok': True, 'id_usuario': nuevo,
                        'username': responsable['username'] if responsable else None}
            cur.execute('UPDATE alerta SET id_usuario_responsable=:usuario WHERE id_alerta=:id',
                        usuario=nuevo, id=id)
            cur.execute('''INSERT INTO auditoria(id_usuario,tabla,operacion,id_registro,valor_anterior,valor_nuevo,fecha_hora)
                VALUES(:actor,'ALERTA','UPDATE',:registro,:anterior,:nuevo,LOCALTIMESTAMP)''',
                actor=account['id'], registro=str(id),
                anterior=f'id_usuario={anterior}' if anterior is not None else 'Sin responsable',
                nuevo=f'id_usuario={nuevo}' if nuevo is not None else 'Sin responsable')
        conn.commit()
    return {'ok': True, 'id_usuario': nuevo, 'username': responsable['username'] if responsable else None}


@app.get('/api/dashboard')
def dashboard(account=Depends(user)):
    allowed(account, 'supervisor', 'analista', 'administrador')
    with db.connection() as conn:
        totals = db.rows(conn, '''SELECT (SELECT COUNT(*) FROM transaccion WHERE tipo_transaccion='CARGA_VEHICULAR') cargas,
            (SELECT COUNT(*) FROM alerta WHERE estado='PENDIENTE') pendientes,
            (SELECT COUNT(DISTINCT id_transaccion) FROM alerta) operaciones,
            (SELECT MIN(fecha_hora) FROM transaccion WHERE tipo_transaccion='CARGA_VEHICULAR' AND estado_despacho='DESPACHADA') desde,
            (SELECT MAX(fecha_hora) FROM transaccion WHERE tipo_transaccion='CARGA_VEHICULAR' AND estado_despacho='DESPACHADA') hasta
            FROM dual''')[0]
        tipos = db.rows(conn, '''SELECT tr.codigo tipo,a.nivel,a.estado,COUNT(*) total FROM alerta a
            JOIN regla r ON r.id_regla=a.id_regla JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
            GROUP BY tr.codigo,a.nivel,a.estado ORDER BY tr.codigo,a.nivel,a.estado''')
        reglas = db.rows(conn, '''SELECT r.id_regla,r.descripcion nombre,COUNT(*) total,COUNT(DISTINCT a.id_transaccion) operaciones
            FROM alerta a JOIN regla r ON r.id_regla=a.id_regla GROUP BY r.id_regla,r.descripcion ORDER BY r.id_regla''')
        propietarios = db.rows(conn, '''WITH volumenes AS (
            SELECT p.id_persona,p.nombres||' '||p.apellidos nombre,
                COUNT(DISTINCT cv.id_vehiculo) vehiculos,SUM(d.cantidad) volumen,um.simbolo unidad,
                COUNT(DISTINCT t.id_transaccion) operaciones,MIN(t.fecha_hora) primera,MAX(t.fecha_hora) ultima,
                LISTAGG(DISTINCT tv.nombre, ', ') WITHIN GROUP (ORDER BY tv.nombre) categorias
            FROM transaccion t JOIN carga_vehicular cv ON cv.id_transaccion=t.id_transaccion
            JOIN persona p ON p.id_persona=t.id_persona JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
            LEFT JOIN vehiculo v ON v.id_vehiculo=cv.id_vehiculo
            LEFT JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
            LEFT JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo
            JOIN combustible c ON c.id_combustible=d.id_combustible JOIN unidad_medida um ON um.id_unidad=c.id_unidad
            WHERE t.estado_despacho='DESPACHADA'
              AND EXISTS (
                  SELECT 1 FROM registro_ruat rr
                  WHERE rr.id_vehiculo=cv.id_vehiculo AND rr.id_persona=t.id_persona
                    AND rr.fecha_inicio<=t.fecha_hora AND (rr.fecha_fin IS NULL OR rr.fecha_fin>t.fecha_hora)
              )
            GROUP BY p.id_persona,p.nombres,p.apellidos,um.simbolo HAVING COUNT(DISTINCT cv.id_vehiculo)>1
        ), ordenados AS (
            SELECT nombre,vehiculos,volumen,unidad,operaciones,primera,ultima,categorias,
                ROW_NUMBER() OVER (PARTITION BY unidad ORDER BY volumen DESC,id_persona) posicion
            FROM volumenes
        )
        SELECT CASE WHEN :estadistico=1 THEN 'Propietario '||TO_CHAR(posicion) ELSE nombre END nombre,
               vehiculos,volumen,unidad,operaciones,primera,ultima,categorias FROM ordenados
        WHERE posicion<=100 ORDER BY unidad,posicion''', estadistico=int(account['rol']=='analista'))
    periodo = {'desde': totals.pop('desde', None), 'hasta': totals.pop('hasta', None)}
    return {'totales': totals, 'periodo': periodo, 'tipos': [[r['tipo'],r['nivel'],r['estado'],r['total']] for r in tipos],
        'reglas': [[r['nombre'] or str(r['id_regla']),r['total'],r['operaciones']] for r in reglas],
        'propietarios': [[r['nombre'],r['vehiculos'],r['volumen'],r['unidad'],r['operaciones'],r['primera'],r['ultima'],r['categorias']] for r in propietarios]}




app.include_router(mapa_router(user, allowed))
app.include_router(indicadores_router(user, allowed))
app.include_router(admin_router(user, allowed))
app.include_router(operador_router(user, allowed))
app.mount('/', StaticFiles(directory=Path(__file__).resolve().parent.parent/'frontend', html=True), name='frontend')
