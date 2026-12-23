import secrets
"""Validación opt-in del lote definitivo, SOLO en esquemas temporales locales."""
import json
import os
import subprocess
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo
import oracledb
import pytest
from fastapi.testclient import TestClient
from web.backend import main, db

CONFIG=os.getenv('HISTORICO_TEST_CONFIG')
pytestmark=pytest.mark.skipif(not CONFIG,reason='Requiere lote aislado de Oracle local')
HEADERS={'X-Requested-With':'fuel-app'}

@pytest.fixture(scope='module')
def oracle():
    cfg=json.loads(Path(CONFIG).read_text())
    assert cfg['owner'].startswith('TBD_MT_') and cfg['runtime'].startswith('TBD_MW_')
    keys=['DB_USER','DB_PASSWORD','DB_SCHEMA','DB_DSN']
    old={k:os.environ.get(k) for k in keys}
    os.environ.update(DB_USER=cfg['runtime'],DB_PASSWORD=cfg['password'],DB_SCHEMA=cfg['owner'],DB_DSN='127.0.0.1:1522/FREEPDB1')
    db.connect_pool(); main.sessions.clear(); main.app.dependency_overrides.clear()
    conn=oracledb.connect(user=cfg['owner'],password=cfg['password'],dsn='127.0.0.1:1522/FREEPDB1')
    cfg.pop('password');cfg['conn']=conn
    yield cfg
    conn.close();db.pool.close(force=True);db.pool=None;main.sessions.clear()
    for k,v in old.items():
        if v is None: os.environ.pop(k,None)
        else: os.environ[k]=v

def rows(conn,sql,**params):
    with conn.cursor() as cur:
        cur.execute(sql,params)
        return cur.fetchall()

def login(name):
    client=TestClient(main.app)
    response=client.post('/api/login',headers=HEADERS,json={'usuario':name,'clave':'Prueba-Carga-2026'})
    assert response.status_code==200,response.text
    return client

def test_lote_y_cuentas_conservadas(oracle):
    conn=oracle['conn']
    accounts=rows(conn,'SELECT username,password_hash FROM usuario_sistema ORDER BY username')
    assert {r[0] for r in accounts}=={'admin.prueba','analista.prueba','auditor.demo','operador.cbba'}
    assert all(r[1]==oracle['hash'] for r in accounts)
    assert rows(conn,'SELECT COUNT(*) FROM transaccion')[0][0]==50000
    assert rows(conn,'SELECT COUNT(*) FROM vehiculo')[0][0]==1500
    assert rows(conn,"SELECT COUNT(*) FROM persona WHERE ci LIKE 'SIM-%'")[0][0]==1000
    months=rows(conn,"SELECT TO_CHAR(fecha_hora,'YYYY-MM'),COUNT(*) FROM transaccion GROUP BY TO_CHAR(fecha_hora,'YYYY-MM')")
    assert {r[0] for r in months}=={'2026-06','2026-07','2026-08','2026-09','2026-10','2026-11'}
    assert rows(conn,"SELECT COUNT(*) FROM alerta WHERE clave_deteccion LIKE 'MOTOR:%'")[0][0]>0
    assert rows(conn,"SELECT COUNT(*) FROM user_objects WHERE status='INVALID'")[0][0]==0
    assert rows(conn,"SELECT COUNT(*) FROM user_triggers WHERE status<>'ENABLED'")[0][0]==0
    # Verify historical assignment evidence, not the operator's present station.
    assert rows(conn,'''SELECT COUNT(*) FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
        WHERE s.id_estacion<>(SELECT TO_NUMBER(SUBSTR(a.valor_nuevo,10)) FROM auditoria a
         WHERE a.tabla='USUARIO_SISTEMA' AND a.id_registro=TO_CHAR(t.id_usuario)
         AND a.valor_nuevo LIKE 'ESTACION:%' AND a.fecha_hora<=t.fecha_hora
         ORDER BY a.fecha_hora DESC FETCH FIRST 1 ROW ONLY)''')[0][0]==0


def test_interfaz_historial_y_venta_nueva(oracle):
    conn=oracle['conn']; auditor=login('auditor.demo'); admin=login('admin.prueba')
    for path in ['/api/dashboard','/api/alertas?desde=2026-06-01T00:00:00&hasta=2026-12-01T00:00:00']:
        response=auditor.get(path);assert response.status_code==200,response.text
    rule_type=rows(conn,"SELECT id_tipo_regla FROM tipo_regla WHERE codigo='LIMITE_VOLUMEN'")[0][0]
    period=rows(conn,"SELECT id_tipo_periodo FROM tipo_periodo WHERE nombre='DIARIO_ACTUAL'")[0][0]
    category=rows(conn,"SELECT id_tipo_vehiculo FROM tipo_vehiculo WHERE nombre='AUTOMOVIL'")[0][0]
    fuel=rows(conn,"SELECT id_combustible FROM combustible WHERE nombre='GASOLINA'")[0][0]
    vehicle=rows(conn,'''SELECT v.id_vehiculo FROM vehiculo v JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
        WHERE f.id_tipo_vehiculo=:category AND f.id_combustible=:fuel AND f.capacidad_tanque_lt>=45
        ORDER BY v.id_vehiculo FETCH FIRST 1 ROW ONLY''',category=category,fuel=fuel)[0][0]
    pump=rows(conn,'''SELECT s.id_surtidor FROM surtidor s JOIN usuario_sistema u ON u.id_estacion=s.id_estacion
        WHERE u.username='operador.cbba' AND s.id_combustible=:fuel ORDER BY s.id_surtidor FETCH FIRST 1 ROW ONLY''',fuel=fuel)[0][0]
    start=(datetime.now(ZoneInfo('America/La_Paz'))-timedelta(minutes=5)).replace(tzinfo=None).isoformat()
    response=admin.post('/api/admin/reglas',headers=HEADERS,json={'tipo':rule_type,'periodo':period,'categoria':category,
        'combustible':fuel,'umbral':100,'tipo_limite':'INDIVIDUAL','accion':'GENERAR_ALERTA','estado':'ACTIVA',
        'desde':start,'descripcion':'Prueba actual sobre lote definitivo'})
    assert response.status_code==201,response.text
    operator=login('operador.cbba'); ids=[]
    for i in range(3):
        data={'vehiculo':vehicle,'surtidor':pump,'cantidad':'40'}
        quote=operator.post('/api/cargas/cotizacion',headers=HEADERS,json=data)
        assert quote.status_code==200,quote.text
        response=operator.post('/api/cargas',headers=HEADERS,json={**data,'cotizacion':quote.json()['cotizacion'],'idempotency_key':secrets.token_hex(16)})
        assert response.status_code==201,response.text
        assert response.json()['alertas_generadas']==(1 if i==2 else 0)
        ids.append(response.json()['id'])
    alert=next(a for a in auditor.get('/api/alertas').json() if a['operacion']==ids[-1])
    evidence=auditor.get(f"/api/alertas/{alert['id']}/operaciones").json()
    assert {r['id'] for r in evidence}==set(ids)
    assert evidence[0]['valor_observado']==120 and evidence[0]['valor_umbral_aplicado']==100
    history=auditor.get(f"/api/alertas/{alert['id']}/historial").json()
    assert history[0]['actor']=='operador.cbba'
    assert login('analista.prueba').get('/api/alertas').status_code==403
    assert operator.get('/api/alertas').status_code==403


def test_limpieza_se_detiene_si_falta_una_cuenta(oracle):
    conn=oracle['conn'];before=rows(conn,'SELECT COUNT(*) FROM transaccion')[0][0]
    private=json.loads(Path(CONFIG).read_text())
    assert private['remote'].startswith('/tmp/tbd-')
    with conn.cursor() as cur:
        cur.execute("UPDATE usuario_sistema SET username='qa.admin.retirado' WHERE username='admin.prueba'")
    conn.commit()
    try:
        source=f"SET ECHO OFF\nWHENEVER SQLERROR EXIT FAILURE ROLLBACK\nCONNECT {private['owner']}/{private['password']}@//localhost:1521/FREEPDB1\n@{private['remote']}/sql/mantenimiento/vaciar_datos.sql\nEXIT SUCCESS\n"
        result=subprocess.run(['docker','exec','-i','fuel-oracle-oficial','sqlplus','-L','-s','/','as','sysdba'],
                              input=source,text=True,capture_output=True)
        assert result.returncode!=0
        assert rows(conn,'SELECT COUNT(*) FROM transaccion')[0][0]==before
        assert rows(conn,"SELECT status FROM user_triggers WHERE trigger_name='TRG_HIST_ALERTA_INMUTABLE'")[0][0]=='ENABLED'
    finally:
        with conn.cursor() as cur:
            cur.execute("UPDATE usuario_sistema SET username='admin.prueba' WHERE username='qa.admin.retirado'")
        conn.commit()
