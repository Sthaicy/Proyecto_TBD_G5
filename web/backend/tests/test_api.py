"""Contract/security tests. Oracle integration must also run against the deployed schema."""
from contextlib import contextmanager
from types import SimpleNamespace
from unittest.mock import patch
import time
import re
from datetime import datetime

import pytest
from fastapi.testclient import TestClient
from web.backend import main, security


@pytest.fixture
def client():
    main.sessions.clear()
    main.attempts.clear()
    main.app.dependency_overrides.clear()
    # Without lifespan: no external Oracle connection in contract tests.
    yield TestClient(main.app)
    main.app.dependency_overrides.clear()


HEADERS = {'X-Requested-With': 'fuel-app'}


def role(name, station=1):
    main.app.dependency_overrides[main.user] = lambda: {'id': 7, 'rol': name, 'estacion': station, 'usuario': 'test'}


def test_hash_and_no_demo_fallback():
    encoded = security.hash_password('Strong-password-123')
    assert encoded != security.hash_password('Strong-password-123')
    assert security.verify_password('Strong-password-123', encoded)
    assert not security.verify_password('wrong', encoded)
    assert not security.verify_password('demo2026', 'HASH_FICTICIO_NO_UTILIZABLE')
    assert len(encoded) <= 256


def test_short_password_rejected():
    with pytest.raises(ValueError):
        security.hash_password('short')


@pytest.mark.parametrize('nombre,esperado', [
    ('OPERADOR_ESTACION', 'operador'),
    ('operador-estacion', 'operador'),
    ('OPERADOR', 'operador'),
])
def test_database_operator_role_aliases(nombre, esperado):
    assert security.rol_aplicacion(nombre) == esperado


def test_private_routes_require_session(client):
    assert client.get('/api/cargas').status_code == 401
    assert client.get('/api/catalogos').status_code == 401
    assert client.get('/api/dashboard').status_code == 401


@pytest.mark.parametrize('name, status', [
    ('administrador', 200),
    ('operador', 403),
    ('supervisor', 200),
    ('analista', 200),
])
def test_dashboard_permissions_match_visible_roles(client, name, status):
    role(name)
    if status == 403:
        with patch.object(main.db, 'connection') as connection:
            response = client.get('/api/dashboard')
        connection.assert_not_called()
    else:
        conn = Connection()
        with use_connection(conn), patch.object(main.db, 'rows', side_effect=[
            [{'cargas': 0, 'pendientes': 0, 'operaciones': 0}], [], [], [],
        ]):
            response = client.get('/api/dashboard')
    assert response.status_code == status


@pytest.mark.parametrize('name, status', [
    ('administrador', 200),
    ('operador', 403),
    ('supervisor', 200),
    ('analista', 403),
])
def test_web_access_log_permissions_match_visible_roles(client, name, status):
    role(name)
    if status == 403:
        with patch.object(main.db, 'connection') as connection:
            response = client.get('/api/admin/listados/accesos_web')
        connection.assert_not_called()
    else:
        conn = Connection()
        with use_connection(conn), patch.object(main.db, 'rows', return_value=[]):
            response = client.get('/api/admin/listados/accesos_web')
    assert response.status_code == status


def test_dashboard_analisis_incluye_nueve_indicadores_y_conteos_explicitos(client):
    role('supervisor')
    conn = Connection()
    resultados = [
        [{'id': 14}],
        [{'id': 5, 'codigo': 'S-1', 'combustible': 'GASOLINA', 'estado': 'ACTIVO', 'alertas': 0}],
        [{'despachos': 0, 'observadas': 0}],
        [], [], [], [], [], [], [], [], [], [], [], [], [],
    ]
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=resultados) as rows:
        response = client.get('/api/dashboard/analisis', params={'dias': 7, 'estacion': 14, 'cobro_confirmado': True, 'surtidor': 5})
    assert response.status_code == 200, response.text
    data = response.json()
    assert {'kpis', 'surtidores', 'alertas', 'categorias', 'volumen', 'operaciones',
            'cilindradas', 'dias_alerta', 'propietarios', 'reglas', 'volumen_estaciones',
            'inventario', 'actividad', 'vehiculos', 'capacidad_doble'} <= data.keys()
    assert {'propietarios', 'reglas', 'volumen_estaciones', 'inventario', 'actividad',
            'vehiculos', 'capacidad_doble'} <= data.keys()
    calls = rows.call_args_list
    for index in (2, 3, 4, 5, 8, 9, 10, 13, 14, 15):
        assert calls[index].kwargs['estacion'] == 14
        assert calls[index].kwargs['surtidor'] == 5
    for index in (2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15):
        assert 'desde' in calls[index].kwargs
        assert 'fin' in calls[index].kwargs
    assert calls[5].kwargs['base'] < calls[5].kwargs['fin']
    assert (calls[2].kwargs['fin'] - calls[2].kwargs['desde']).days == 7
    assert (calls[2].kwargs['desde'] - calls[5].kwargs['base']).days == 28
    for index in (3, 4):
        assert 'a.fecha>=:desde AND a.fecha<:fin' in calls[index].args[1]
    for index in (6, 7, 11, 12):
        sql = calls[index].args[1]
        assert 'estacion' not in calls[index].kwargs and 'surtidor' not in calls[index].kwargs
        assert ':estacion' not in sql and ':surtidor' not in sql
    assert 'um.simbolo unidad' in calls[6].args[1]
    assert 'um.simbolo unidad' in calls[8].args[1]
    assert 'um.simbolo unidad' in calls[9].args[1]
    assert 'PARTITION BY unidad' in calls[11].args[1]
    assert "um.simbolo='L'" in calls[12].args[1]
    assert ':estacion IS NULL OR ta.id_estacion=:estacion' in calls[9].args[1]
    assert ':surtidor IS NULL OR EXISTS' in calls[9].args[1]
    rules_sql = rows.call_args_list[7].args[1]
    assert 'COUNT(DISTINCT id_alerta) alertas' in rules_sql
    assert 'COUNT(DISTINCT id_transaccion) operaciones_principales' in rules_sql
    assert 'COUNT(DISTINCT ao.id_transaccion) operaciones_vinculadas' in rules_sql
    assert rows.call_args_list[6].kwargs['anonimo'] == 0
    assert 'rr.fecha_inicio<=t.fecha_hora' in rows.call_args_list[6].args[1]
    assert ':estacion IS NULL OR ta.id_estacion=:estacion' in rows.call_args_list[9].args[1]
    assert 'RANGE BETWEEN NUMTODSINTERVAL(86399.999999999' in rows.call_args_list[12].args[1]
    assert 'litros_24h>capacidad*2' in rows.call_args_list[12].args[1]
    assert rows.call_args_list[11].kwargs['anonimo'] == 0
    assert rows.call_args_list[12].kwargs['anonimo'] == 0
    assert 'CASE WHEN :anonimo=1' in rows.call_args_list[11].args[1]
    assert 'CASE WHEN :anonimo=1' in rows.call_args_list[12].args[1]
    assert '(:estacion IS NULL OR s.id_estacion=:estacion)' not in rows.call_args_list[11].args[1]

    role('analista')
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=[
        [{'despachos': 0, 'observadas': 0}], [], [], [], [], [], [], [], [], [], [], [], [],
    ]) as analyst_rows:
        response = client.get('/api/dashboard/analisis', params={'dias': 7})
    assert response.status_code == 200, response.text
    assert analyst_rows.call_args_list[4].kwargs['anonimo'] == 1
    assert analyst_rows.call_args_list[9].kwargs['anonimo'] == 1
    assert analyst_rows.call_args_list[10].kwargs['anonimo'] == 1


@pytest.mark.parametrize('ruta', ['/api/dashboard', '/api/dashboard/estaciones',
                                  '/api/dashboard/analisis?estacion=2&surtidor=4'])
def test_operador_no_consulta_analitica(client, ruta):
    role('operador', station=1)
    with patch.object(main.db, 'connection') as connection:
        assert client.get(ruta).status_code == 403
    connection.assert_not_called()


@pytest.mark.parametrize('ruta', ['/api/cargas', '/api/catalogos', '/api/alertas',
                                  '/api/alertas/1/historial', '/api/alertas/1/operaciones'])
def test_analista_solo_consulta_estadisticas(client, ruta):
    role('analista')
    with patch.object(main.db, 'connection') as connection:
        assert client.get(ruta).status_code == 403
    connection.assert_not_called()


def test_frontend_revalidates_html_and_updated_scripts(client):
    page = client.get('/')
    assert page.status_code == 200
    assert page.headers['Cache-Control'] == 'no-cache'
    assets = re.findall(r'<script\b[^>]*\bsrc="([^"]+)"', page.text)
    names = [asset.split('?', 1)[0] for asset in assets]
    for name in ('admin.js', 'operador.js', 'mapa.js', 'indicadores-estaciones.js', 'app.js'):
        assert names.count(name) == 1
        asset = assets[names.index(name)]
        assert re.fullmatch(re.escape(name) + r'\?v=\d+', asset)
        script = client.get('/' + asset)
        assert script.status_code == 200
        assert script.headers['Cache-Control'] == 'no-cache'
    assert 'X-Content-Type-Options' in page.headers
    assert names.index('indicadores-estaciones.js') < names.index('app.js')


@pytest.mark.parametrize('name', ['operador', 'supervisor', 'analista'])
def test_directory_requires_administrator(client, name):
    role(name)
    with patch.object(main.db, 'connection') as connection:
        assert client.get('/api/directorio/usuarios').status_code == 403
    connection.assert_not_called()


@pytest.mark.parametrize('resource, record', [
    ('usuarios', {'id_usuario': 8, 'usuario': 'prueba', 'nombre': 'Nombre Prueba', 'rol': 'ANALISTA',
                  'estado': 'ACTIVO', 'estacion': None}),
    ('propietarios', {'nombre': 'Nombre Prueba', 'vehiculos': 2}),
    ('vehiculos', {'placa': '123ABC', 'propietario': 'Nombre Prueba', 'estado': 'ACTIVO'}),
])
def test_directory_reads_page(client, resource, record):
    role('administrador')
    conn = Connection()
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[record]) as rows:
        response = client.get(f'/api/directorio/{resource}', params={'offset': 100})
    assert response.status_code == 200
    assert response.json() == [record]
    rows.assert_called_once_with(conn, main.DIRECTORIO_SQL[resource], offset=100)
    assert conn.commits == 0


def test_write_requires_custom_header_and_same_origin(client):
    assert client.post('/api/logout').status_code == 403
    assert client.post('/api/logout', headers={**HEADERS, 'Origin': 'https://evil.example'}).status_code == 403
    assert client.post('/api/logout', headers=HEADERS).status_code == 200


def test_operator_cannot_review_or_view_alerts(client):
    role('operador')
    assert client.get('/api/alertas').status_code == 403
    assert client.get('/api/dashboard').status_code == 403
    assert client.post('/api/alertas/1/revision', headers=HEADERS,
        json={'estado': 'CONFIRMADA', 'observacion': 'Prueba'}).status_code == 403


def test_alert_follow_up_views_are_restricted_to_review_roles(client):
    role('operador')
    with patch.object(main.db, 'connection') as connection:
        assert client.get('/api/alertas/no-evaluables').status_code == 403
        assert client.get('/api/alertas/responsables').status_code == 403
    connection.assert_not_called()
    role('supervisor')
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]) as rows:
        assert client.get('/api/alertas/no-evaluables').status_code == 200
        assert client.get('/api/alertas/responsables').status_code == 200
    assert 'FROM evaluacion_regla' in rows.call_args_list[0].args[1]
    assert 'u.estado=' in rows.call_args_list[1].args[1]
    assert 'SUPERVISOR' in rows.call_args_list[1].args[1]


def test_alert_responsibility_assignment_requires_active_review_role(client):
    role('supervisor')
    conn = Connection(value=(None,))
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[
        {'id_usuario': 8, 'username': 'auditor.demo'},
    ]) as rows:
        response = client.put('/api/alertas/5/responsable', headers=HEADERS, json={'id_usuario': 8})
    assert response.status_code == 200
    assert response.json() == {'ok': True, 'id_usuario': 8, 'username': 'auditor.demo'}
    assert conn.commits == 1
    assert any('UPDATE alerta SET id_usuario_responsable' in sql for sql in conn.sql)
    assert any('INSERT INTO auditoria' in sql for sql in conn.sql)
    assert 'SUPERVISOR' in rows.call_args.args[1]


def test_alert_responsibility_rejects_inactive_or_unqualified_accounts(client):
    role('administrador')
    conn = Connection(value=(None,))
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[]):
        response = client.put('/api/alertas/5/responsable', headers=HEADERS, json={'id_usuario': 8})
    assert response.status_code == 422
    assert not any('UPDATE alerta SET id_usuario_responsable' in sql for sql in conn.sql)
    assert conn.commits == 0 and conn.rollbacks == 1


def test_admin_catalog_filters_and_role(client):
    role('analista')
    assert client.get('/api/admin/listados/estaciones').status_code == 403
    role('administrador')
    conn = Connection()
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[{'id': 1}]) as rows:
        response = client.get('/api/admin/listados/estaciones', params={'estado': 'activa', 'offset': 100})
    assert response.json() == [{'id': 1}]
    assert 'UPPER(estado)=:estado' in rows.call_args.args[1]
    assert rows.call_args.kwargs == {'estado': 'ACTIVA', 'offset': 100}


def test_owner_search_accepts_name_or_identity_number(client):
    role('administrador')
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]) as rows:
        assert client.get('/api/admin/listados/propietarios', params={'q': '12345'}).status_code == 200
    assert 'INSTR(UPPER(propietario),UPPER(:q))' in rows.call_args.args[1]
    assert 'INSTR(UPPER(documento),UPPER(:q))' in rows.call_args.args[1]
    assert rows.call_args.kwargs['q'] == '12345'


def test_audit_text_search_checks_recorded_values(client):
    role('administrador')
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]) as rows:
        assert client.get('/api/admin/listados/auditoria', params={'q': 'activo'}).status_code == 200
    assert 'INSTR(UPPER(anterior),UPPER(:q))' in rows.call_args.args[1]
    assert 'INSTR(UPPER(nuevo),UPPER(:q))' in rows.call_args.args[1]
    assert 'INSTR(UPPER(registro),UPPER(:q))' not in rows.call_args.args[1]


def test_auditor_can_read_web_access_events_but_not_business_audit(client):
    role('supervisor')
    conn = Connection()
    params = {
        'desde': '2026-12-01T00:00:00',
        'hasta': '2026-12-23T23:59:59',
        'resultado': 'LOGIN_FAILURE',
    }
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[]) as rows:
        response = client.get('/api/admin/listados/accesos_web', params=params)
        assert client.get('/api/admin/listados/auditoria').status_code == 403
    assert response.status_code == 200
    sql = rows.call_args.args[1]
    assert 'FROM auth_access_log' in sql
    assert 'UPPER(resultado)=:resultado' in sql
    assert rows.call_args.kwargs['resultado'] == 'LOGIN_FAILURE'
    assert rows.call_args.kwargs['desde'] == datetime(2026, 12, 1)


def test_non_review_role_cannot_read_web_access_events(client):
    role('operador')
    with patch.object(main.db, 'connection') as connection:
        assert client.get('/api/admin/listados/accesos_web').status_code == 403
    connection.assert_not_called()


def test_administrator_cannot_register_load(client):
    role('administrador')
    with patch.object(main.db, 'connection') as connection:
        response = client.post('/api/cargas', headers=HEADERS,
                               json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'precio': 1, 'cantidad': '12.00'})
    assert response.status_code == 403
    connection.assert_not_called()


def test_reversed_date_range_rejected_before_query(client):
    role('administrador')
    params = {'desde': '2026-12-10T12:00', 'hasta': '2026-12-10T11:00'}
    with patch.object(main.db, 'connection') as connection:
        assert client.get('/api/cargas', params=params).status_code == 422
        assert client.get('/api/admin/reportes/esperado', params=params).status_code == 422
        assert client.get('/api/alertas', params=params).status_code == 422
    connection.assert_not_called()


def test_conflicting_price_never_commits(client):
    role('administrador')
    conn = Connection()
    payload = {'combustible': 1, 'tarifa': 1, 'precio_bs': '3.74', 'desde': '2027-01-01T00:00'}
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=[
        [{'id_combustible': 1}], [{'id_precio': 7}],
    ]) as rows:
        response = client.post('/api/admin/precios', headers=HEADERS, json=payload)
    assert response.status_code == 409
    assert 'FOR UPDATE' in rows.call_args_list[0].args[1]
    assert 'vigente_hasta>:desde' in rows.call_args.args[1]
    assert conn.commits == 0
    assert conn.rollbacks == 1


def test_analyst_cannot_register(client):
    role('analista')
    assert client.post('/api/cargas', headers=HEADERS,
        json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'precio': 1, 'cantidad': 12}).status_code == 403


@pytest.mark.parametrize('cantidad', [0, -1, 'NaN', 'Infinity', '1.001', '100000000'])
def test_invalid_amounts(client, cantidad):
    role('operador')
    assert client.post('/api/cargas', headers=HEADERS,
        json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'precio': 1, 'cantidad': cantidad}).status_code == 422


class Output:
    def __init__(self, value):
        self.value = value
        self.list_result = True
    def getvalue(self): return [self.value] if self.list_result else self.value


class Cursor:
    rowcount = 1

    def __init__(self, conn): self.conn = conn
    def __enter__(self): return self
    def __exit__(self, *args): pass
    def var(self, kind, size=None):
        value = (datetime(2026, 12, 10, 12) if kind == main.oracledb.DB_TYPE_TIMESTAMP
                 else None if kind == main.oracledb.DB_TYPE_VARCHAR else 1000001)
        return Output(value)
    def execute(self, sql, *args, **kwargs):
        self.conn.sql.append(sql)
        self.conn.calls.append((sql, {**(args[0] if args and isinstance(args[0], dict) else {}), **kwargs}))
        if sql.startswith('INSERT INTO transaccion') and self.conn.insert_error:
            raise self.conn.insert_error
        if self.conn.fail_detail and sql.startswith('INSERT INTO detalle'):
            raise RuntimeError('detail failure')
    def callproc(self, name, parameters):
        self.conn.procedures.append((name, parameters))
        if self.conn.procedure_error:
            raise self.conn.procedure_error
        if name == 'bloquear_stock_surtidor':
            for output, value in zip(parameters[1:], (self.conn.station[0], self.conn.unit, self.conn.stock)):
                output.value = value
                output.list_result = False
    def fetchall(self): return []
    def fetchone(self):
        if self.conn.calls[-1][0].startswith('SELECT t.id_transaccion,t.fecha_hora'):
            if self.conn.idempotent_rows:
                return self.conn.idempotent_rows.pop(0)
            return None
        return self.conn.value


class Connection:
    def __init__(self, value=(1,), fail_detail=False, procedure_error=None, stock=100, unit='L',
                 station=(1, 1), idempotent_rows=None, insert_error=None):
        self.value, self.fail_detail = value, fail_detail
        self.procedure_error = procedure_error
        self.stock, self.unit, self.station = stock, unit, station
        self.idempotent_rows = list(idempotent_rows or [])
        self.insert_error = insert_error
        self.procedures = []
        self.sql = []; self.calls = []; self.commits = 0; self.rollbacks = 0
    def cursor(self): return Cursor(self)
    def commit(self): self.commits += 1
    def rollback(self): self.rollbacks += 1
    def close(self): pass


def use_connection(conn):
    @contextmanager
    def fake():
        try: yield conn
        except BaseException:
            conn.rollback(); raise
    return patch.object(main.db, 'connection', fake)


def tanque_prueba(capacidad=1000, inicio=None):
    return {'id': 4, 'id_estacion': 14, 'id_combustible': 1, 'capacidad': capacidad,
            'fecha_inicio': inicio or datetime(2026, 1, 1)}


@pytest.mark.parametrize('method,path,payload', [
    ('get', '/api/admin/inventario/opciones', None),
    ('get', '/api/admin/inventario/tanques', None),
    ('get', '/api/admin/inventario/recepciones', None),
    ('post', '/api/admin/inventario/recepciones', {'tanque': 4, 'entidad': 8, 'tarifa': 2, 'cantidad': '1'}),
    ('post', '/api/admin/inventario/mediciones', {'tanque': 4, 'cantidad': '1'}),
    ('post', '/api/admin/inventario/ajustes', {'tanque': 4, 'cantidad': '1', 'motivo': 'Corrección'}),
])
def test_inventory_management_is_administrator_only(client, method, path, payload):
    role('operador')
    with patch.object(main.db, 'connection') as connection:
        response = getattr(client, method)(path, headers=HEADERS, json=payload) if payload else getattr(client, method)(path)
    assert response.status_code == 403
    connection.assert_not_called()


def test_inventory_receipt_is_recorded_with_station_fuel_and_audit(client):
    role('administrador')
    conn = Connection()
    with (
        use_connection(conn),
        patch.object(main.db, 'rows', side_effect=[
            [tanque_prueba()], [{'id': 8}], [{'id': 2}], [{'saldo_teorico': 800, 'unidad': 'L'}],
        ]),
    ):
        response = client.post('/api/admin/inventario/recepciones', headers=HEADERS,
            json={'tanque': 4, 'entidad': 8, 'tarifa': 2, 'cantidad': '100', 'nro_documento': 'DOC-1'})
    assert response.status_code == 201
    assert response.json()['mensaje'] == 'Recepción registrada.'
    assert conn.commits == 1
    insercion = next(call for call in conn.calls if call[0].startswith('INSERT INTO recepcion_combustible'))
    assert insercion[1]['estacion'] == 14 and insercion[1]['combustible'] == 1
    assert insercion[1]['entidad'] == 8 and insercion[1]['tarifa'] == 2
    assert any(call[0].startswith('INSERT INTO auditoria') for call in conn.calls)


def test_inventory_receipt_rejects_tank_overflow_before_insert(client):
    role('administrador')
    conn = Connection()
    with (
        use_connection(conn),
        patch.object(main.db, 'rows', side_effect=[
            [tanque_prueba(100)], [{'id': 8}], [{'id': 2}], [{'saldo_teorico': 90, 'unidad': 'L'}],
        ]),
    ):
        response = client.post('/api/admin/inventario/recepciones', headers=HEADERS,
            json={'tanque': 4, 'entidad': 8, 'tarifa': 2, 'cantidad': '20'})
    assert response.status_code == 409
    assert 'tanque admite 10 L' in response.json()['detail']
    assert conn.commits == 0 and not [sql for sql in conn.sql if sql.startswith('INSERT')]


def test_inventory_measurement_is_recorded_and_audited(client):
    role('administrador')
    conn = Connection()
    with (
        use_connection(conn),
        patch.object(main.db, 'rows', side_effect=[
            [tanque_prueba()], [{'saldo_teorico': 800, 'unidad': 'L'}],
        ]),
    ):
        response = client.post('/api/admin/inventario/mediciones', headers=HEADERS,
            json={'tanque': 4, 'cantidad': '785.50', 'observacion': 'Lectura de cierre'})
    assert response.status_code == 201
    assert conn.commits == 1
    assert any(sql.startswith('INSERT INTO medicion_tanque') for sql in conn.sql)
    assert any(sql.startswith('INSERT INTO auditoria') for sql in conn.sql)


def test_inventory_adjustment_records_actor_and_rejects_negative_balance(client):
    role('administrador')
    conn = Connection()
    with (
        use_connection(conn),
        patch.object(main.db, 'rows', side_effect=[
            [tanque_prueba()], [{'saldo_teorico': 20, 'unidad': 'L'}],
        ]),
    ):
        response = client.post('/api/admin/inventario/ajustes', headers=HEADERS,
            json={'tanque': 4, 'cantidad': '-25', 'motivo': 'Ajuste documentado'})
    assert response.status_code == 409
    assert 'no se puede descontar 25 L' in response.json()['detail']
    assert conn.commits == 0 and not [sql for sql in conn.sql if sql.startswith('INSERT')]


def test_inventory_lists_expose_balance_and_filtered_history(client):
    role('administrador')
    conn = Connection()
    tanks = [{'id': 4, 'tanque': 'T-01', 'saldo_teorico': 800}]
    receipts = [{'id': 10, 'id_tanque': 4, 'fecha_hora': datetime(2026, 12, 1)}]
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=[tanks, receipts]) as rows:
        balance = client.get('/api/admin/inventario/tanques')
        history = client.get('/api/admin/inventario/recepciones?id_tanque=4&offset=100')
    assert balance.status_code == 200 and balance.json() == tanks
    assert history.status_code == 200
    assert history.json() == [{'id': 10, 'id_tanque': 4, 'fecha_hora': '2026-12-01T00:00:00'}]
    assert 'WHERE id_tanque=:id_tanque' in rows.call_args_list[1].args[1]
    assert rows.call_args_list[1].kwargs == {'id_tanque': 4, 'offset': 100}


@pytest.mark.parametrize('recurso,tabla', [
    ('recepciones', 'FROM recepcion_combustible r'),
    ('mediciones', 'FROM medicion_tanque m'),
    ('ajustes', 'FROM ajuste_inventario a'),
])
def test_inventory_history_reads_each_record_type(client, recurso, tabla):
    role('administrador')
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[{'id': 5}]) as rows:
        response = client.get(f'/api/admin/inventario/{recurso}')
    assert response.status_code == 200 and response.json() == [{'id': 5}]
    assert tabla in rows.call_args.args[1]


def test_inventory_adjustment_records_authenticated_user(client):
    role('administrador')
    conn = Connection()
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=[
        [tanque_prueba()], [{'saldo_teorico': 20, 'unidad': 'L'}],
    ]):
        response = client.post('/api/admin/inventario/ajustes', headers=HEADERS,
            json={'tanque': 4, 'cantidad': '5', 'motivo': 'Ajuste documentado'})
    assert response.status_code == 201
    insercion = next(call for call in conn.calls if call[0].startswith('INSERT INTO ajuste_inventario'))
    assert insercion[1]['usuario'] == 7 and insercion[1]['cantidad'] == 5
    assert conn.commits == 1


@pytest.mark.parametrize('name, status', [(None, 401), ('analista', 403), ('operador', 403), ('supervisor', 403)])
def test_user_state_change_requires_administrator(client, name, status):
    if name:
        role(name)
    with patch.object(main.db, 'connection') as connection:
        response = client.patch('/api/usuarios/8/estado', headers=HEADERS, json={'estado': 'INACTIVO'})
    assert response.status_code == status
    connection.assert_not_called()


@pytest.mark.parametrize('user_id, state, status', [
    (7, 'INACTIVO', 409), (8, 'BLOQUEADO', 422), (0, 'ACTIVO', 422),
])
def test_user_state_rejects_self_change_and_invalid_values(client, user_id, state, status):
    role('administrador')
    with patch.object(main.db, 'connection') as connection:
        response = client.patch(f'/api/usuarios/{user_id}/estado', headers=HEADERS, json={'estado': state})
    assert response.status_code == status
    connection.assert_not_called()


def test_deactivation_revokes_only_target_sessions_and_reactivation_requires_login(client):
    role('administrador')
    conn = Connection()
    expires = time.time() + 60
    main.sessions.update({'admin': (7, expires), 'target': (8, expires), 'target-other': (8, expires)})

    with use_connection(conn):
        disabled = client.patch('/api/usuarios/8/estado', headers=HEADERS, json={'estado': 'INACTIVO'})
        enabled = client.patch('/api/usuarios/8/estado', headers=HEADERS, json={'estado': 'ACTIVO'})

    assert disabled.status_code == enabled.status_code == 200
    assert disabled.json() == {'estado': 'INACTIVO'}
    assert enabled.json() == {'estado': 'ACTIVO'}
    assert conn.procedures == [('cambiar_estado_usuario_web', [7, 8, 'INACTIVO']),
                               ('cambiar_estado_usuario_web', [7, 8, 'ACTIVO'])]
    assert conn.commits == 2 and conn.rollbacks == 0
    assert main.sessions == {'admin': (7, expires)}
    main.app.dependency_overrides.clear()
    with patch.object(main.db, 'connection') as connection:
        assert client.get('/api/me', headers={'Cookie': 'fuel_session=target'}).status_code == 401
    connection.assert_not_called()


@pytest.mark.parametrize('code, status, message', [
    (20211, 409, 'oracle message'), (20212, 403, 'oracle message'), (20213, 409, 'oracle message'),
    (20214, 404, 'oracle message'),
    (6550, 503, 'PLS-00201 CAMBIAR_ESTADO_USUARIO_WEB'),
])
def test_user_state_change_rolls_back_if_oracle_rejects_it(client, code, status, message):
    role('administrador')
    conn = Connection(procedure_error=main.oracledb.DatabaseError(SimpleNamespace(code=code, message=message)))
    main.sessions['target'] = (8, time.time() + 60)
    with use_connection(conn):
        response = client.patch('/api/usuarios/8/estado', headers=HEADERS, json={'estado': 'INACTIVO'})
    assert response.status_code == status
    assert message not in response.text
    if code == 6550:
        assert 'sql/02_logica_negocio.sql' in response.json()['detail']
    assert conn.commits == 0 and conn.rollbacks == 1
    assert 'target' in main.sessions


def test_concurrent_deactivation_prevents_new_session_from_stale_login(client):
    conn = Connection()
    account = {'id': 8, 'rol_bd': 'ANALISTA', 'password_hash': 'encoded'}

    def verify_during_deactivation(*args):
        main.cambiar_estado_usuario(8, main.EstadoUsuario(estado='INACTIVO'), {'id': 7, 'rol': 'administrador'})
        return True

    with use_connection(conn), patch.object(main.db, 'rows', return_value=[account]), \
         patch.object(main, 'verify_password', side_effect=verify_during_deactivation):
        response = client.post('/api/login', headers=HEADERS, json={'usuario': 'cuenta', 'clave': 'prueba'})
    assert response.status_code == 409
    assert 'set-cookie' not in response.headers and not main.sessions


@pytest.mark.parametrize('campo,columnas', [
    ('placa', ('v.placa',)),
    ('propietario', ("p.nombres||' '||p.apellidos",)),
    ('estacion', ('e.nombre',)),
    ('trabajador', ("trabajador.nombres||' '||trabajador.apellidos", 'u.username')),
])
def test_load_search_filters_station_and_term_before_pagination(client, campo, columnas):
    role('operador', station=2)
    conn = Connection()
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[]) as rows:
        response = client.get('/api/cargas', params={'q': '  Peña_100%  ', 'campo': campo, 'offset': 100})

    assert response.status_code == 200
    sql = rows.call_args.args[1]
    assert 'WHERE s.id_estacion=:station AND (' in sql
    assert sql.count('INSTR(') == len(columnas)
    for columna in columnas:
        assert sql.index(f'UPPER({columna})') < sql.index('OFFSET :offset')
    assert 'Peña_100%' not in sql
    assert rows.call_args.kwargs == {'offset': 100, 'station': 2, 'q': 'Peña_100%'}


def test_general_search_keeps_exact_operation_id(client):
    role('supervisor')
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]) as rows:
        response = client.get('/api/cargas', params={'q': '2458'})
    assert response.status_code == 200
    assert 'TO_CHAR(t.id_transaccion)=:q' in rows.call_args.args[1]
    assert rows.call_args.kwargs == {'offset': 0, 'q': '2458'}


def test_load_search_rejects_unknown_fields_and_long_terms(client):
    role('supervisor')
    assert client.get('/api/cargas', params={'campo': 'fecha', 'q': 'hoy'}).status_code == 422
    assert client.get('/api/cargas', params={'q': 'a' * 121}).status_code == 422


def cobro_prueba():
    tramo = {'codigo': 'INTERNACIONAL', 'precio': 1, 'tarifa': 1,
             'cantidad': 12.5, 'precio_bs': 3.74, 'monto_bs': 46.75}
    return {'persona': 2, 'combustible': 1, 'beneficio': None}, {
        'cotizacion': 'a' * 64, 'regla': None, 'total_bs': 46.75, 'tramos': [tramo],
    }


def test_registration_is_single_transaction(client):
    role('operador'); conn = Connection()
    with (
        use_connection(conn),
        patch.object(main, 'cotizar', return_value=cobro_prueba()),
        patch.object(main, 'evaluar', return_value=0),
    ):
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '12.50', 'cotizacion': 'a' * 64,
                  'idempotency_key': 'a' * 32})
    assert response.status_code == 201
    assert response.json()['id'] == 1000001
    assert response.json()['fecha'] == '2026-12-10T12:00:00'
    assert response.json()['monto_bs'] == 46.75
    assert conn.commits == 1
    inserts = [sql for sql in conn.sql if sql.startswith('INSERT')]
    assert len(inserts) == 3
    assert 'carga_vehicular' in inserts[1]
    assert 'LOCALTIMESTAMP' in inserts[0]
    transaction_call = next(call for call in conn.calls if call[0].startswith('INSERT INTO transaccion'))
    assert transaction_call[1]['usuario'] == 7
    assert transaction_call[1]['idempotency_key'] == 'a' * 32
    assert transaction_call[1]['fingerprint'] == main.huella_idempotencia(
        main.Carga(cobro_confirmado=True, vehiculo=1, surtidor=1, cantidad='12.50'), 7)
    assert conn.procedures[0][0] == 'bloquear_stock_surtidor'


def test_registration_requires_idempotency_key(client):
    role('operador')
    with patch.object(main.db, 'connection') as connection:
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '12.50'})
    assert response.status_code == 422
    connection.assert_not_called()


def venta_guardada(fingerprint):
    return (77, datetime(2026, 12, 10, 12), fingerprint, 46.75, 12.5, 45, 'L', 1, 0, 'DESPACHADA')


def test_repeated_idempotency_key_returns_saved_sale_without_new_dispatch(client):
    role('operador')
    datos = {'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '12.50', 'cotizacion': 'b' * 64,
             'idempotency_key': 'a' * 32}
    fingerprint = main.huella_idempotencia(main.Carga(**datos), 7)
    conn = Connection(idempotent_rows=[venta_guardada(fingerprint)])
    with use_connection(conn):
        response = client.post('/api/cargas', headers=HEADERS, json=datos)
    assert response.status_code == 201
    assert response.json()['id'] == 77
    assert response.json()['monto_bs'] == 46.75
    assert response.json()['alertas_generadas'] == 1
    assert conn.commits == 0 and not conn.procedures
    assert not [sql for sql in conn.sql if sql.startswith('INSERT')]


def test_reusing_idempotency_key_for_different_sale_returns_conflict(client):
    role('operador')
    original = main.Carga(cobro_confirmado=True, vehiculo=1, surtidor=1, cantidad='12.50', idempotency_key='a' * 32)
    fingerprint = main.huella_idempotencia(original, 7)
    conn = Connection(idempotent_rows=[venta_guardada(fingerprint)])
    with use_connection(conn):
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '13.00', 'idempotency_key': 'a' * 32})
    assert response.status_code == 409
    assert 'ya se usó para otra operación' in response.json()['detail']
    assert not conn.procedures


def test_concurrent_duplicate_insert_returns_committed_sale(client):
    role('operador')
    datos = {'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '12.50', 'cotizacion': 'a' * 64,
             'idempotency_key': 'a' * 32}
    fingerprint = main.huella_idempotencia(main.Carga(**datos), 7)
    oracle_duplicate = main.oracledb.IntegrityError(SimpleNamespace(code=1))
    conn = Connection(idempotent_rows=[None, None, venta_guardada(fingerprint)],
                      insert_error=oracle_duplicate)
    with (
        use_connection(conn),
        patch.object(main, 'cotizar', return_value=cobro_prueba()),
        patch.object(main, 'evaluar', return_value=0),
    ):
        response = client.post('/api/cargas', headers=HEADERS, json=datos)
    assert response.status_code == 201
    assert response.json()['id'] == 77
    assert not [sql for sql in conn.sql if sql.startswith('INSERT INTO carga_vehicular')]


def test_insufficient_tank_stock_rejects_dispatch_before_writing(client):
    role('operador')
    conn = Connection(stock=5)
    with use_connection(conn), patch.object(main, 'cotizar') as cotizar:
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '5.01', 'idempotency_key': 'a' * 32})
    assert response.status_code == 409
    assert response.json()['detail'] == 'Stock insuficiente: disponibles 5 L; solicitados 5.01 L.'
    assert conn.commits == 0 and conn.rollbacks == 1
    assert not [sql for sql in conn.sql if sql.startswith('INSERT')]
    cotizar.assert_not_called()


@pytest.mark.parametrize('alertas', [0, 1])
def test_dispatch_over_capacity_is_saved_and_evaluated(client, alertas):
    role('operador'); conn = Connection()
    ctx, quote = cobro_prueba()
    ctx.update(capacidad=20, unidad='L')
    quote['tramos'][0].update(cantidad=20.01, monto_bs=74.84)
    quote['total_bs'] = 74.84
    datos = {'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '20.01'}
    with use_connection(conn), patch.object(main, 'cotizar', return_value=(ctx, quote)), \
         patch.object(main.db, 'rows', return_value=[{'total': alertas}]), \
         patch.object(main, 'evaluar', return_value=alertas) as motor:
        response = client.post('/api/cargas', headers=HEADERS,
            json={**datos, 'cotizacion': 'a'*64, 'idempotency_key': 'a'*32})
    assert response.status_code == 201
    assert response.json()['exceso_capacidad'] is True
    assert response.json()['alerta_capacidad'] is bool(alertas)
    assert conn.commits == 1
    assert any(sql.startswith('INSERT INTO carga_vehicular') for sql in conn.sql)
    motor.assert_called_once()


def test_rule_pause_keeps_alerts_and_audits_actor(client):
    role('administrador'); conn = Connection()
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[{'estado':'ACTIVA'}]):
        response = client.patch('/api/admin/reglas/42/pausa', headers=HEADERS)
    assert response.status_code == 200
    assert conn.commits == 1
    assert any("UPDATE regla SET estado='INACTIVA'" in s for s in conn.sql)
    assert not any(s.startswith('DELETE') for s in conn.sql)
    evento = next(c for c in conn.calls if c[0].startswith('INSERT INTO auditoria'))
    assert evento[1]['usuario'] == 7 and evento[1]['registro'] == '42'


@pytest.mark.parametrize('perfil', ['operador','supervisor','analista'])
def test_only_admin_can_pause_rule(client, perfil):
    role(perfil)
    with patch.object(main.db, 'connection') as connection:
        response = client.patch('/api/admin/reglas/42/pausa', headers=HEADERS)
    assert response.status_code == 403
    connection.assert_not_called()


def test_dispatch_alert_is_committed_with_sale(client):
    role('operador'); conn = Connection()
    with use_connection(conn), patch.object(main, 'cotizar', return_value=cobro_prueba()), patch.object(main, 'evaluar', return_value=1):
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'cantidad': '12.50', 'cotizacion': 'a' * 64,
                  'idempotency_key': 'a' * 32})
    assert response.status_code == 201
    assert response.json()['alertas_generadas'] == 1
    assert conn.commits == 1


def test_dispatch_rejects_client_timestamp(client):
    role('operador')
    response = client.post('/api/cargas', headers=HEADERS,
        json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'precio': 1, 'cantidad': 20, 'fecha': '2026-12-09T12:00:00'})
    assert response.status_code == 422


@pytest.mark.parametrize('ruta', ['/api/admin/alta-vehiculo', '/api/operador/alta-vehiculo'])
def test_administrator_can_register_new_vehicle_with_ruat(client, ruta):
    role('administrador', station=None); conn = Connection()
    datos = dict(placa='AB-12', marca=1, categoria=2, uso=3, combustible=4, modelo='Modelo',
        anio=2026, capacidad='45.00', chasis='CH1', motor='MO1', ci='789456', nombres='Ana',
        apellidos='Prueba', inscripcion='RUAT-1')
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=[[], [{'id': 4}], []]):
        response = client.post(ruta, headers=HEADERS, json=datos)
    assert response.status_code == 201 and response.json() == {'placa': 'AB12'}
    assert any('INSERT INTO registro_ruat' in sql for sql in conn.sql)
    assert conn.commits == 1


@pytest.mark.parametrize('ruta', [
    '/api/admin/alta-vehiculo/opciones', '/api/admin/alta-vehiculo',
    '/api/operador/alta-vehiculo/opciones', '/api/operador/alta-vehiculo',
])
def test_operator_cannot_access_vehicle_registration(client, ruta):
    role('operador', station=14)
    with patch.object(main.db, 'connection') as connection:
        if ruta.endswith('opciones'):
            with patch.object(main.db, 'rows', return_value=[]):
                response = client.get(ruta)
        else:
            datos = dict(placa='AB-12', marca=1, categoria=2, uso=3, combustible=4, modelo='Modelo',
                         anio=2026, capacidad='45.00', chasis='CH1', motor='MO1', ci='789456',
                         nombres='Ana', apellidos='Prueba', inscripcion='RUAT-1')
            with patch.object(main.db, 'rows', return_value=[]):
                response = client.post(ruta, json=datos, headers=HEADERS)
    assert response.status_code == 403
    connection.assert_not_called()


def test_operator_plate_lookup_only_uses_assigned_station(client):
    role('operador', station=14)
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]) as rows:
        response = client.get('/api/operador/placas', params={'q': 'a-1%'})
    assert response.json() == []
    assert rows.call_args.kwargs == {'prefijo': 'A1\\%%', 'estacion': 14}
    assert 's.id_estacion=:estacion' in rows.call_args.args[1]


@pytest.mark.parametrize('rol_bd', ['OPERADOR_ESTACION', 'OPERADOR'])
def test_operator_role_database_alias_can_search(client, rol_bd):
    main.app.dependency_overrides[main.user] = lambda: {
        'id': 7, 'rol': rol_bd, 'estacion': 14, 'usuario': 'operador.cbba'
    }
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]):
        response = client.get('/api/operador/placas', params={'q': 'AB12'})
    assert response.status_code == 200


def test_operator_draft_returns_station_offers_and_denies_other_roles(client):
    role('administrador')
    assert client.get('/api/operador/despacho', params={'placa': 'AB-12'}).status_code == 403
    role('operador', station=14)
    ficha = {'id': 1, 'placa': 'AB12', 'estado': 'ACTIVO', 'propietario_id': 2}
    with use_connection(Connection()), patch.object(main.db, 'rows', side_effect=[[ficha], []]) as rows:
        response = client.get('/api/operador/despacho', params={'placa': 'ab-12'})
    assert response.json() == {'vehiculo': ficha, 'ofertas': []}
    assert rows.call_args_list[0].kwargs == {'placa': 'AB12', 'estacion': 14}
    assert rows.call_args_list[1].kwargs == {'vehiculo': 1, 'estacion': 14}


def test_failed_rule_evaluation_rolls_back_dispatch():
    conn = Connection()
    with (
        use_connection(conn),
        patch.object(main, 'cotizar', return_value=cobro_prueba()),
        patch.object(main, 'evaluar', side_effect=RuntimeError),
    ):
        with pytest.raises(RuntimeError):
            main.registrar(main.Carga(cobro_confirmado=True, vehiculo=1, surtidor=1, cantidad='12.50', cotizacion='a' * 64,
                                     idempotency_key='a' * 32),
                           {'id': 7, 'rol': 'operador', 'estacion': 1})
    assert conn.commits == 0 and conn.rollbacks == 1


def test_partial_load_is_not_committed():
    conn = Connection(fail_detail=True)
    with use_connection(conn), patch.object(main, 'cotizar', return_value=cobro_prueba()):
        with pytest.raises(RuntimeError):
            main.registrar(main.Carga(cobro_confirmado=True, vehiculo=1, surtidor=1, cantidad='12.50', cotizacion='a' * 64,
                                     idempotency_key='a' * 32),
                {'id': 7, 'rol': 'operador', 'estacion': 1})
    assert conn.commits == 0 and conn.rollbacks == 1


def test_dispatch_splits_tariffs_and_revalidates_quote(client):
    role('operador'); conn = Connection()
    ctx = dict(persona=2, combustible=1, beneficio=3, capacidad=60, unidad='L',
               categoria=1, uso=1, departamento=1, zona='URBANA',huella_id=4,limite_perfil=90)
    precios = [
        {'codigo': 'SUBVENCIONADO', 'id': 1, 'tarifa': 1, 'precio_bs': 3.74},
        {'codigo': 'INTERNACIONAL', 'id': 2, 'tarifa': 2, 'precio_bs': 7.5},
    ]
    filas = [[ctx], [{'id': 9, 'limite': 40, 'dias': 7}], [{'cantidad': 35}], precios]
    datos = {'vehiculo': 1, 'cobro_confirmado': True, 'huella_confirmada': True, 'surtidor': 1, 'cantidad': '10'}
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=filas):
        respuesta = client.post('/api/cargas/cotizacion', headers=HEADERS, json=datos)
    assert respuesta.status_code == 200
    cotizacion = respuesta.json()
    assert [(x['codigo'], x['cantidad'], x['monto_bs']) for x in cotizacion['tramos']] == [
        ('SUBVENCIONADO', 5, 18.7), ('INTERNACIONAL', 5, 37.5),
    ]
    assert cotizacion['total_bs'] == 56.2 and conn.commits == 0

    with (
        use_connection(conn),
        patch.object(main.db, 'rows', side_effect=filas),
        patch.object(main, 'evaluar', return_value=0),
    ):
        respuesta = client.post('/api/cargas', headers=HEADERS, json={**datos, 'cotizacion': cotizacion['cotizacion'],
            'idempotency_key': 'a' * 32})
    assert respuesta.status_code == 201 and respuesta.json()['monto_bs'] == 56.2
    assert len([sql for sql in conn.sql if sql.startswith('INSERT INTO detalle_transaccion')]) == 2
    assert conn.commits == 1

    filas[2] = [{'cantidad': 36}]
    with use_connection(conn), patch.object(main.db, 'rows', side_effect=filas):
        respuesta = client.post('/api/cargas', headers=HEADERS, json={**datos, 'cotizacion': cotizacion['cotizacion'],
            'idempotency_key': 'b' * 32})
    assert respuesta.status_code == 409
    assert conn.commits == 1


def test_other_station_denied(client):
    role('operador', station=2); conn = Connection(value=(1,))
    with use_connection(conn):
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'cobro_confirmado': True, 'surtidor': 1, 'precio': 1, 'cantidad': 10, 'idempotency_key': 'a' * 32})
    assert response.status_code == 403 and conn.commits == 0


def test_alert_transition_conflict(client):
    role('supervisor'); conn = Connection(value=('ATENDIDA',))
    with use_connection(conn):
        response = client.post('/api/alertas/1/revision', headers=HEADERS,
            json={'estado': 'CONFIRMADA', 'observacion': 'Prueba'})
    assert response.status_code == 409 and conn.commits == 0


def test_revision_commits_reviewer_and_state(client):
    role('supervisor'); conn = Connection(value=('PENDIENTE',))
    with use_connection(conn):
        response = client.post('/api/alertas/1/revision', headers=HEADERS,
            json={'estado': 'EN_REVISION', 'observacion': 'Revisión de prueba'})
    assert response.status_code == 200 and conn.commits == 1
    assert 'id_usuario_revisor' in conn.sql[-1]


def test_login_and_revocation(client):
    encoded = security.hash_password('Strong-password-123')
    conn = Connection()
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[
        {'id': 7, 'username': 'auditor', 'rol_bd': 'AUDITOR', 'password_hash': encoded}
    ]), patch.object(main.auth_events, 'record') as record:
        response = client.post('/api/login', headers=HEADERS,
            json={'usuario': 'auditor', 'clave': 'Strong-password-123'})
        assert response.status_code == 200 and 'HttpOnly' in response.headers['set-cookie']
        assert len(main.sessions) == 1
        assert client.post('/api/logout', headers=HEADERS).status_code == 200
    assert record.call_args_list[0].args[:3] == ('LOGIN_SUCCESS', 'auditor', 7)
    assert record.call_args_list[1].args[:3] == ('LOGOUT', 'auditor', 7)
    assert not main.sessions


def test_login_throttling(client):
    main.attempts['testclient'] = (10, time.time() + 300)
    with patch.object(main.auth_events, 'record') as record:
        assert client.post('/api/login', headers=HEADERS,
            json={'usuario': 'unknown', 'clave': 'wrong'}).status_code == 429
    assert record.call_args.args[:2] == ('LOGIN_FAILURE', 'unknown')


def test_access_event_uses_a_fresh_connection_not_the_pool(monkeypatch):
    conn = Connection()
    monkeypatch.setenv('DB_USER', 'FUEL_WEB')
    monkeypatch.setenv('DB_PASSWORD', 'test-password')
    monkeypatch.setenv('DB_SCHEMA', 'FUEL_APP')
    monkeypatch.setenv('DB_DSN', 'localhost/FREEPDB1')
    with patch.object(main.auth_events.oracledb, 'connect', return_value=conn) as connect, \
         patch.object(main.db, 'connection') as pooled:
        main.auth_events.record('LOGIN_SUCCESS', 'operador.cbba', 7, '127.0.0.1', 'test-agent')
    connect.assert_called_once_with(user='FUEL_WEB', password='test-password',
                                    dsn='localhost/FREEPDB1', tcp_connect_timeout=10)
    pooled.assert_not_called()
    assert conn.commits == 1 and conn.rollbacks == 0
    assert 'INSERT INTO FUEL_APP.auth_access_log' in conn.calls[1][0]
    assert conn.calls[1][1] == {
        'event': 'LOGIN_SUCCESS', 'username': 'operador.cbba', 'user_id': 7,
        'address': '127.0.0.1', 'user_agent': 'test-agent',
    }


def test_invalid_login_is_persisted_without_logging_password(client):
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]), \
         patch.object(main, 'verify_password', return_value=False), \
         patch.object(main.auth_events, 'record') as record:
        response = client.post('/api/login', headers=HEADERS,
            json={'usuario': ' Desconocido ', 'clave': 'secreto-no-registrar'})
    assert response.status_code == 401
    assert record.call_args.args[:2] == ('LOGIN_FAILURE', 'desconocido')
    assert 'secreto-no-registrar' not in str(record.call_args)


def test_static_ui_has_no_demo(client):
    response = client.get('/')
    assert response.status_code == 200
    assert 'demo.js' not in response.text
    assert 'demo2026' not in response.text
    assert client.get('/.env').status_code == 404
    assert client.get('/backend/main.py').status_code == 404


def test_connection_check_is_read_only(monkeypatch, capsys):
    from web import run
    monkeypatch.setattr('sys.argv', ['web.run', 'check'])
    conn = Connection()
    queries = []
    def query(conn, sql, **params):
        queries.append(sql)
        if 'FROM all_objects' in sql:
            return [{'status': 'VALID'}]
        return [{'servidor': 'oracle-azure', 'pdb': 'FREEPDB1'}]
    with use_connection(conn), patch.object(main.db, 'connect_pool'), patch.object(main.db, 'rows', side_effect=query):
        run.main()
    assert 'oracle-azure' in capsys.readouterr().out
    assert all(q.startswith('SELECT') for q in queries)
    assert conn.commits == 0


def test_connection_check_hides_credentials(monkeypatch, capsys):
    from web import run
    monkeypatch.setattr('sys.argv', ['web.run', 'check'])
    with patch.object(main.db, 'connect_pool', side_effect=ValueError('secret-password')):
        with pytest.raises(SystemExit) as exc:
            run.main()
    assert exc.value.code == 1
    assert 'secret-password' not in capsys.readouterr().err


def test_local_runner_binds_only_loopback(monkeypatch):
    from web import run
    monkeypatch.setattr('sys.argv', ['web.run'])
    monkeypatch.setenv('WEB_PORT', '8000')
    with patch('uvicorn.run') as start:
        run.main()
    start.assert_called_once_with('web.backend.main:app', host='127.0.0.1', port=8000, workers=1)


def test_dashboard_historico_expone_periodo_y_contexto_del_volumen(client):
    role('supervisor')
    inicio, fin = datetime(2026, 6, 1, 8), datetime(2026, 11, 30, 20)
    propietario = dict(nombre='Titular de prueba', vehiculos=2, volumen=15000,
                       unidad='L', operaciones=60, primera=inicio, ultima=fin, categorias='AUTOMOVIL, TRACTOCAMION')
    with use_connection(Connection()), patch.object(main.db, 'rows', side_effect=[
        [dict(cargas=60, pendientes=0, operaciones=0, desde=inicio, hasta=fin)],
        [], [], [propietario],
    ]) as consultas:
        response = client.get('/api/dashboard')
    assert response.status_code == 200
    datos = response.json()
    assert datos['periodo'] == {'desde': inicio.isoformat(), 'hasta': fin.isoformat()}
    assert datos['propietarios'][0] == ['Titular de prueba', 2, 15000, 'L', 60,
                                      inicio.isoformat(), fin.isoformat(), 'AUTOMOVIL, TRACTOCAMION']
    assert set(datos['totales']) == {'cargas', 'pendientes', 'operaciones'}
    sql = consultas.call_args_list[-1].args[1]
    assert 'COUNT(DISTINCT t.id_transaccion)' in sql
    assert 'AND EXISTS' in sql  # A RUAT history must not multiply detail quantities.
