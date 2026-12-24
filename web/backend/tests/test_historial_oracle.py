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
    accounts=rows(conn,"""SELECT username,password_hash FROM usuario_sistema
        WHERE username IN ('admin.prueba','analista.prueba','auditor.demo','operador.cbba') ORDER BY username""")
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
    # Personal historico separado de las cuatro cuentas de acceso.
    assert rows(conn,"SELECT COUNT(*) FROM usuario_sistema WHERE username LIKE 'historico.op.%' AND estado='INACTIVO'")[0][0]==40
    assert rows(conn,'''SELECT COUNT(*) FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
        JOIN usuario_sistema u ON u.id_usuario=t.id_usuario
        WHERE u.id_estacion IS NULL OR s.id_estacion<>u.id_estacion
        OR u.username NOT LIKE 'historico.op.%'
        OR SUBSTR(u.username,-1)<>CASE WHEN EXTRACT(HOUR FROM t.fecha_hora)<14 THEN '1' ELSE '2' END''')[0][0]==0


def test_todas_las_estaciones_operan_todo_el_periodo(oracle):
    conn=oracle['conn']
    coverage=rows(conn,'''SELECT s.id_estacion,COUNT(DISTINCT TRUNC(CAST(t.fecha_hora AS DATE))),
        COUNT(DISTINCT TO_CHAR(t.fecha_hora,'YYYY-MM')),COUNT(DISTINCT t.id_usuario)
        FROM transaccion t JOIN surtidor s ON s.id_surtidor=t.id_surtidor
        WHERE t.estado_despacho='DESPACHADA' GROUP BY s.id_estacion''')
    assert len(coverage)==20
    assert all((days,months,operators)==(183,6,2) for _,days,months,operators in coverage)
    assert rows(conn,"SELECT COUNT(DISTINCT id_persona) FROM transaccion WHERE estado_despacho='DESPACHADA'")[0][0]==1000
    assert rows(conn,"""SELECT COUNT(DISTINCT cv.id_vehiculo) FROM carga_vehicular cv
        JOIN transaccion t ON t.id_transaccion=cv.id_transaccion WHERE t.estado_despacho='DESPACHADA'""")[0][0]==1500


def test_inventario_cronologico_y_alertas_proceden_del_motor(oracle):
    conn=oracle['conn']
    # No basta con un cierre positivo: ningun movimiento intermedio debe agotar
    # el tanque o superar su capacidad. Agrupar empates evita un orden inventado.
    assert rows(conn,'''SELECT COUNT(*) FROM (
        SELECT m.id_tanque,t.capacidad,SUM(m.cantidad) OVER
        (PARTITION BY m.id_tanque ORDER BY m.fecha_hora ROWS UNBOUNDED PRECEDING) saldo
        FROM (SELECT id_tanque,fecha_hora,SUM(cantidad) cantidad FROM v_movimiento_tanque
              GROUP BY id_tanque,fecha_hora) m JOIN tanque t ON t.id_tanque=m.id_tanque)
        WHERE saldo < -0.001 OR saldo > capacidad+0.001''')[0][0]==0
    assert rows(conn,"SELECT COUNT(*) FROM alerta WHERE clave_deteccion NOT LIKE 'MOTOR:%'")[0][0]==0
    assert rows(conn,'''SELECT COUNT(*) FROM alerta a JOIN transaccion t ON t.id_transaccion=a.id_transaccion
        WHERE t.estado_despacho<>'DESPACHADA' ''')[0][0]==0


def test_operadores_historicos_no_habilitan_acceso_web(oracle):
    client=TestClient(main.app)
    response=client.post('/api/login',headers=HEADERS,
        json={'usuario':'historico.op.001.1','clave':'!HISTORICO_SIN_ACCESO!'})
    assert response.status_code==401


def test_contexto_v2_y_geografia_del_lote(oracle):
    conn=oracle['conn']
    assert rows(conn,"SELECT COUNT(*) FROM estacion_servicio WHERE origen_ubicacion='SIMULADA' AND latitud IS NOT NULL AND longitud IS NOT NULL")[0][0]==20
    assert rows(conn,'SELECT COUNT(*) FROM referencia_trayecto')[0][0]==380
    assert rows(conn,"SELECT COUNT(*) FROM transaccion WHERE origen_registro<>'HISTORICO' OR fecha_registro IS NULL")[0][0]==0
    assert rows(conn,'''SELECT COUNT(*) FROM carga_vehicular cv JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
        WHERE cv.id_titular_aplicado<>t.id_persona OR cv.id_ruat_aplicado IS NULL
        OR cv.id_tipo_aplicado IS NULL OR cv.id_uso_aplicado IS NULL OR cv.cilindrada_aplicada IS NULL''')[0][0]==0
    assert rows(conn,"SELECT COUNT(*) FROM evaluacion_regla WHERE resultado='CUMPLE'")[0][0]>0
    assert rows(conn,'''SELECT COUNT(*) FROM evaluacion_regla e WHERE e.resultado='INCUMPLE'
        AND NOT EXISTS(SELECT 1 FROM alerta a WHERE a.id_regla=e.id_regla AND a.id_transaccion=e.id_transaccion)''')[0][0]==0
    assert rows(conn,'''SELECT COUNT(*) FROM alerta a WHERE NOT EXISTS
        (SELECT 1 FROM evaluacion_regla e WHERE e.id_regla=a.id_regla
         AND e.id_transaccion=a.id_transaccion AND e.resultado='INCUMPLE')''')[0][0]==0


def test_contexto_capturado_no_sigue_cambios_del_maestro(oracle):
    conn=oracle['conn']
    tx,vehicle,usage=rows(conn,'''SELECT id_transaccion,id_vehiculo,id_uso_aplicado
        FROM carga_vehicular ORDER BY id_transaccion FETCH FIRST 1 ROW ONLY''')[0]
    other=rows(conn,'SELECT MIN(id_tipo_uso) FROM tipo_uso WHERE id_tipo_uso<>:uso',uso=usage)[0][0]
    try:
        with conn.cursor() as cur:
            cur.execute('UPDATE vehiculo SET id_tipo_uso=:uso WHERE id_vehiculo=:vehiculo',uso=other,vehiculo=vehicle)
        assert rows(conn,'SELECT id_uso_aplicado FROM carga_vehicular WHERE id_transaccion=:tx',tx=tx)[0][0]==usage
        with pytest.raises(oracledb.DatabaseError,match='ORA-20112'):
            with conn.cursor() as cur:
                cur.execute('UPDATE carga_vehicular SET id_uso_aplicado=:uso WHERE id_transaccion=:tx',uso=other,tx=tx)
    finally:
        conn.rollback()


def test_regla_evaluada_sin_alerta_tambien_conserva_su_version(oracle):
    conn=oracle['conn']
    rule=rows(conn,"SELECT MIN(id_regla) FROM evaluacion_regla WHERE resultado='CUMPLE'")[0][0]
    try:
        with pytest.raises(oracledb.DatabaseError,match='ORA-20114'):
            with conn.cursor() as cur:
                cur.execute('UPDATE regla SET valor_limite=valor_limite+1 WHERE id_regla=:id',id=rule)
    finally:
        conn.rollback()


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
        data={'vehiculo':vehicle,'cobro_confirmado': True, 'surtidor':pump,'cantidad':'40'}
        quote=operator.post('/api/cargas/cotizacion',headers=HEADERS,json=data)
        assert quote.status_code==200,quote.text
        response=operator.post('/api/cargas',headers=HEADERS,json={**data,'cotizacion':quote.json()['cotizacion'],'idempotency_key':secrets.token_hex(16)})
        assert response.status_code==201,response.text
        assert any(a['tipo']=='LIMITE_VOLUMEN' for a in response.json()['alertas']) == (i==2)
        ids.append(response.json()['id'])
    alert=next(a for a in auditor.get('/api/alertas').json() if a['operacion']==ids[-1] and a['tipo']=='LIMITE_VOLUMEN')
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
