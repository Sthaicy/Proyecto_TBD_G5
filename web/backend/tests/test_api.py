"""Contract/security tests. Oracle integration must also run against the deployed schema."""
from contextlib import contextmanager
from unittest.mock import patch
import time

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


def test_private_routes_require_session(client):
    assert client.get('/api/cargas').status_code == 401
    assert client.get('/api/catalogos').status_code == 401
    assert client.get('/api/dashboard').status_code == 401


@pytest.mark.parametrize('name', ['operador', 'supervisor', 'analista'])
def test_directory_requires_administrator(client, name):
    role(name)
    with patch.object(main.db, 'connection') as connection:
        assert client.get('/api/directorio/usuarios').status_code == 403
    connection.assert_not_called()


@pytest.mark.parametrize('resource, record', [
    ('usuarios', {'usuario': 'prueba', 'nombre': 'Nombre Prueba', 'rol': 'ANALISTA',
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


def test_analyst_cannot_register(client):
    role('analista')
    assert client.post('/api/cargas', headers=HEADERS,
        json={'vehiculo': 1, 'surtidor': 1, 'precio': 1, 'cantidad': 12}).status_code == 403


@pytest.mark.parametrize('cantidad', [0, -1, 'NaN', 'Infinity', '1.001', '100000000'])
def test_invalid_amounts(client, cantidad):
    role('operador')
    assert client.post('/api/cargas', headers=HEADERS,
        json={'vehiculo': 1, 'surtidor': 1, 'precio': 1, 'cantidad': cantidad}).status_code == 422


class Output:
    def getvalue(self): return [1000001]


class Cursor:
    def __init__(self, conn): self.conn = conn
    def __enter__(self): return self
    def __exit__(self, *args): pass
    def var(self, kind): return Output()
    def execute(self, sql, *args, **kwargs):
        self.conn.sql.append(sql)
        if self.conn.fail_detail and sql.startswith('INSERT INTO detalle'):
            raise RuntimeError('detail failure')
    def fetchone(self): return self.conn.value


class Connection:
    def __init__(self, value=(1,), fail_detail=False):
        self.value, self.fail_detail = value, fail_detail
        self.sql = []; self.commits = 0; self.rollbacks = 0
    def cursor(self): return Cursor(self)
    def commit(self): self.commits += 1
    def rollback(self): self.rollbacks += 1


def use_connection(conn):
    @contextmanager
    def fake():
        try: yield conn
        except BaseException:
            conn.rollback(); raise
    return patch.object(main.db, 'connection', fake)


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
    role('analista')
    with use_connection(Connection()), patch.object(main.db, 'rows', return_value=[]) as rows:
        response = client.get('/api/cargas', params={'q': '2458'})
    assert response.status_code == 200
    assert 'TO_CHAR(t.id_transaccion)=:q' in rows.call_args.args[1]
    assert rows.call_args.kwargs == {'offset': 0, 'q': '2458'}


def test_load_search_rejects_unknown_fields_and_long_terms(client):
    role('analista')
    assert client.get('/api/cargas', params={'campo': 'fecha', 'q': 'hoy'}).status_code == 422
    assert client.get('/api/cargas', params={'q': 'a' * 121}).status_code == 422


def test_registration_is_single_transaction(client):
    role('operador'); conn = Connection()
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[{'persona': 2, 'combustible': 1, 'tarifa': 1, 'precio_bs': 3.74}]):
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'surtidor': 1, 'precio': 1, 'cantidad': '12.50'})
    assert response.status_code == 201
    assert response.json()['id'] == 1000001
    assert conn.commits == 1
    inserts = [sql for sql in conn.sql if sql.startswith('INSERT')]
    assert len(inserts) == 3
    assert 'carga_vehicular' in inserts[1]


def test_partial_load_is_not_committed():
    conn = Connection(fail_detail=True)
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[{'persona': 2, 'combustible': 1, 'tarifa': 1, 'precio_bs': 3.74}]):
        with pytest.raises(RuntimeError):
            main.registrar(main.Carga(vehiculo=1, surtidor=1, precio=1, cantidad=10),
                {'id': 7, 'rol': 'operador', 'estacion': 1})
    assert conn.commits == 0 and conn.rollbacks == 1


def test_other_station_denied(client):
    role('operador', station=2); conn = Connection(value=(1,))
    with use_connection(conn):
        response = client.post('/api/cargas', headers=HEADERS,
            json={'vehiculo': 1, 'surtidor': 1, 'precio': 1, 'cantidad': 10})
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
    with use_connection(conn), patch.object(main.db, 'rows', return_value=[{'id': 7, 'rol_bd': 'AUDITOR', 'password_hash': encoded}]):
        response = client.post('/api/login', headers=HEADERS,
            json={'usuario': 'auditor', 'clave': 'Strong-password-123'})
    assert response.status_code == 200 and 'HttpOnly' in response.headers['set-cookie']
    assert len(main.sessions) == 1
    assert client.post('/api/logout', headers=HEADERS).status_code == 200
    assert not main.sessions


def test_login_throttling(client):
    main.attempts['testclient'] = (10, time.time() + 300)
    assert client.post('/api/login', headers=HEADERS,
        json={'usuario': 'unknown', 'clave': 'wrong'}).status_code == 429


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
