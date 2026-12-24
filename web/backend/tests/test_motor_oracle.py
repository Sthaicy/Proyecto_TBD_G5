import secrets
"""Pruebas opt-in SOLO en cuentas Oracle locales temporales TBD_MT_/TBD_MW_.
MOTOR_TEST_CONFIG apunta al JSON privado generado para el entorno aislado.
Nunca ejecutar contra el esquema del proyecto compartido.
"""
import json
import os
import uuid
from pathlib import Path
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import oracledb
import pytest
from fastapi.testclient import TestClient
from web.backend import main, db
from web.backend.security import hash_password

CONFIG = os.getenv('MOTOR_TEST_CONFIG')
pytestmark = pytest.mark.skipif(not CONFIG, reason='Requiere Oracle local temporal aislado')
HEADERS = {'X-Requested-With': 'fuel-app'}


@pytest.fixture(scope='module')
def oracle():
    cfg = json.loads(Path(CONFIG).read_text())
    assert cfg['owner'].startswith('TBD_MT_') and cfg['runtime'].startswith('TBD_MW_')
    cfg['dsn'] = '127.0.0.1:1522/FREEPDB1'
    keys = ['DB_USER','DB_PASSWORD','DB_SCHEMA','DB_DSN']
    old = {k: os.environ.get(k) for k in keys}
    os.environ.update(DB_USER=cfg['runtime'], DB_PASSWORD=cfg['password'], DB_SCHEMA=cfg['owner'], DB_DSN=cfg['dsn'])
    db.connect_pool()
    with oracledb.connect(user=cfg['owner'], password=cfg['password'], dsn=cfg['dsn']) as conn:
        with conn.cursor() as cur:
            cur.execute("ALTER SESSION SET TIME_ZONE='-04:00'")
            cur.execute("UPDATE usuario_sistema SET password_hash=:h WHERE username LIKE '%.motor%'", h=hash_password('Prueba-Motor-2026'))
        conn.commit()
        cfg['conn'] = conn
        cfg.pop('password')  # Keep secrets out of pytest fixture representations.
        yield cfg
    db.pool.close(force=True)
    db.pool = None
    main.sessions.clear()
    main.app.dependency_overrides.clear()
    for k,v in old.items():
        if v is None: os.environ.pop(k, None)
        else: os.environ[k] = v


def login(username):
    client = TestClient(main.app)
    r = client.post('/api/login', headers=HEADERS, json={'usuario':username,'clave':'Prueba-Motor-2026'})
    assert r.status_code==200, r.text
    return client


def scalar(conn, sql, **params):
    with conn.cursor() as cur:
        cur.execute(sql, params)
        return cur.fetchone()[0]


def crear_surtidor_prueba(conn, stock):
    base = scalar(conn, """SELECT s.id_surtidor FROM surtidor s
        JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
        WHERE e.codigo_anh='DEMO-MOTOR-01'""")
    with conn.cursor() as cur:
        cur.execute('SELECT id_estacion,id_combustible FROM surtidor WHERE id_surtidor=:id', id=base)
        estacion, combustible = cur.fetchone()
        sufijo = uuid.uuid4().hex[:12]
        tanque = cur.var(oracledb.NUMBER)
        surtidor = cur.var(oracledb.NUMBER)
        cur.execute('''INSERT INTO tanque(id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio)
            VALUES(:estacion,:combustible,:codigo,1000,:stock,LOCALTIMESTAMP)
            RETURNING id_tanque INTO :id''',
            estacion=estacion, combustible=combustible, codigo=f'QA-MT-{sufijo}',
            stock=stock, id=tanque)
        cur.execute('''INSERT INTO surtidor(id_tanque,id_estacion,id_combustible,codigo,estado)
            VALUES(:tanque,:estacion,:combustible,:codigo,'ACTIVO')
            RETURNING id_surtidor INTO :id''',
            tanque=tanque.getvalue()[0], estacion=estacion, combustible=combustible,
            codigo=f'QA-MP-{sufijo}', id=surtidor)
    conn.commit()
    return int(surtidor.getvalue()[0])


def clave_idempotencia(prefijo):
    return f'{prefijo:08x}{uuid.uuid4().hex[8:]}'


def vender(client, vehiculo, surtidor, cantidad, clave):
    data = {'vehiculo': vehiculo, 'cobro_confirmado': True, 'surtidor': surtidor, 'cantidad': str(cantidad)}
    quote = client.post('/api/cargas/cotizacion', headers=HEADERS, json=data)
    assert quote.status_code == 200, quote.text
    return client.post('/api/cargas', headers=HEADERS,
        json={**data, 'cotizacion': quote.json()['cotizacion'], 'idempotency_key': clave})


def test_flujo_administrador_tres_estaciones_y_auditor(oracle):
    conn=oracle['conn']; admin=login('admin.motor')
    tipo=scalar(conn,"SELECT id_tipo_regla FROM tipo_regla WHERE codigo='LIMITE_VOLUMEN'")
    periodo=scalar(conn,"SELECT id_tipo_periodo FROM tipo_periodo WHERE nombre='DEMO_24_HORAS'")
    categoria=scalar(conn,"SELECT id_tipo_vehiculo FROM tipo_vehiculo WHERE nombre='DEMO_MOTOR'")
    combustible=scalar(conn,"SELECT id_combustible FROM combustible WHERE nombre='GASOLINA'")
    now=datetime.now(ZoneInfo('America/La_Paz')).replace(tzinfo=None)
    body=dict(tipo=tipo,periodo=periodo,categoria=categoria,combustible=combustible,umbral=100,
        tipo_limite='INDIVIDUAL',accion='GENERAR_ALERTA',estado='ACTIVA',desde=(now-timedelta(minutes=5)).isoformat(),
        descripcion='Prueba integrada 100 L en 24 h')
    r=admin.post('/api/admin/reglas',headers=HEADERS,json=body)
    assert r.status_code==201,r.text
    txs=[]
    veh=scalar(conn,"SELECT id_vehiculo FROM vehiculo WHERE placa='DEMO-M01'")
    for i,quantity in [(1,40),(2,40),(3,30)]:
        client=login(f'operador.motor.0{i}')
        surtidor=scalar(conn,"SELECT s.id_surtidor FROM surtidor s JOIN estacion_servicio e ON e.id_estacion=s.id_estacion WHERE e.codigo_anh=:code",code=f'DEMO-MOTOR-0{i}')
        data={'vehiculo':veh,'cobro_confirmado': True, 'surtidor':surtidor,'cantidad':str(quantity)}
        quote=client.post('/api/cargas/cotizacion',headers=HEADERS,json=data)
        assert quote.status_code==200,quote.text
        r=client.post('/api/cargas',headers=HEADERS,json={**data,'cotizacion':quote.json()['cotizacion'],'idempotency_key':secrets.token_hex(16)})
        assert r.status_code==201,r.text
        assert r.json()['alertas_generadas']==(1 if i==3 else 0)
        txs.append(r.json()['id'])
    auditor=login('auditor.motor')
    alerts=auditor.get('/api/alertas').json()
    alert=next(a for a in alerts if a['operacion']==txs[-1])
    operations=auditor.get(f"/api/alertas/{alert['id']}/operaciones")
    assert operations.status_code==200,operations.text
    assert {r['id'] for r in operations.json()}==set(txs)
    assert operations.json()[0]['valor_observado']==110
    assert operations.json()[0]['valor_umbral_aplicado']==100
    assert alert['nivel']=='BAJA'
    with conn.cursor() as cur:
        count=cur.var(oracledb.NUMBER)
        cur.callproc('evaluar_alertas_venta',[txs[-1],count])
        assert count.getvalue()==0
    conn.rollback()
    r=auditor.post(f"/api/alertas/{alert['id']}/revision",headers=HEADERS,
        json={'estado':'EN_REVISION','observacion':'Se verifican las tres estaciones.'})
    assert r.status_code==200,r.text
    history=auditor.get(f"/api/alertas/{alert['id']}/historial").json()
    assert history[0]['actor']=='operador.motor.03'
    assert history[-1]['estado']=='EN_REVISION'
    assert history[-1]['actor']=='auditor.motor'
    assert history[-1]['nota']=='Se verifican las tres estaciones.'
    assert scalar(conn,'SELECT estado FROM alerta WHERE id_alerta=:id',id=alert['id'])=='EN_REVISION'
    assert scalar(conn,'SELECT observacion_revision FROM alerta WHERE id_alerta=:id',id=alert['id'])=='Se verifican las tres estaciones.'
    assert login('operador.motor.01').get('/api/alertas').status_code==403
    oracle['txs']=txs;oracle['veh']=veh;oracle['periodo']=periodo;oracle['categoria']=categoria
    oracle['alert']=alert['id']
    oracle['rule_body']=body
    oracle['rule']=scalar(conn,'SELECT id_regla FROM alerta WHERE id_alerta=:id',id=alert['id'])


def test_datos_insuficientes_quedan_registrados(oracle):
    conn=oracle['conn']; tx=oracle['txs'][0]
    with conn.cursor() as cur:
        regla=cur.var(oracledb.NUMBER)
        count=cur.var(oracledb.NUMBER)
        cur.execute('''INSERT INTO regla(id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,valor_limite,
            tipo_limite,accion,vigente_desde,estado)
            VALUES((SELECT id_tipo_regla FROM tipo_regla WHERE codigo='CONCENTRACION_PROPIETARIO'),
            :periodo,:categoria,1000,'INDIVIDUAL','GENERAR_ALERTA',CURRENT_DATE-1,'ACTIVA')
            RETURNING id_regla INTO :id''',
            periodo=oracle['periodo'],categoria=oracle['categoria'],id=regla)
        rid=regla.getvalue()[0]
        cur.callproc('evaluar_alertas_venta',[tx,count])
        reason=scalar(conn,'SELECT motivo FROM evaluacion_regla WHERE id_regla=:id AND id_transaccion=:tx',
                      id=rid,tx=tx)
        assert 'al menos dos vehículos' in reason
        assert scalar(conn,'SELECT COUNT(*) FROM alerta WHERE id_regla=:id AND id_transaccion=:tx',
                      id=rid,tx=tx)==0
    conn.commit()
    results=login('admin.motor').get('/api/alertas/no-evaluables')
    assert results.status_code==200,results.text
    row=next(item for item in results.json() if item['tipo']=='CONCENTRACION_PROPIETARIO'
             and item['operacion']==tx)
    assert 'al menos dos vehículos' in row['motivo']


def test_responsable_alerta_requiere_cuenta_operativa(oracle):
    conn=oracle['conn']; alert=oracle['alert']; admin=login('admin.motor')
    auditor=scalar(conn,"SELECT id_usuario FROM usuario_sistema WHERE username='auditor.motor'")
    operador=scalar(conn,"SELECT id_usuario FROM usuario_sistema WHERE username='operador.motor.01'")
    response=admin.put(f'/api/alertas/{alert}/responsable',headers=HEADERS,json={'id_usuario':auditor})
    assert response.status_code==200,response.text
    assert response.json()['username']=='auditor.motor'
    assert scalar(conn,'SELECT id_usuario_responsable FROM alerta WHERE id_alerta=:id',id=alert)==auditor
    assert scalar(conn,'''SELECT COUNT(*) FROM auditoria WHERE tabla='ALERTA' AND operacion='UPDATE'
        AND id_registro=:id AND valor_nuevo=:nuevo''',
        id=str(alert),nuevo=f'id_usuario={auditor}')==1
    listed=admin.get('/api/alertas',headers=HEADERS)
    assert listed.status_code==200,listed.text
    row=next(item for item in listed.json() if item['id']==alert)
    assert row['responsable']=='auditor.motor'
    rejected=admin.put(f'/api/alertas/{alert}/responsable',headers=HEADERS,json={'id_usuario':operador})
    assert rejected.status_code==422,rejected.text
    assert scalar(conn,'SELECT id_usuario_responsable FROM alerta WHERE id_alerta=:id',id=alert)==auditor


def test_reintento_de_venta_no_duplica_y_rechaza_cambio_de_payload(oracle):
    conn=oracle['conn']
    client=login('operador.motor.01')
    vehiculo=scalar(conn,"SELECT id_vehiculo FROM vehiculo WHERE placa='DEMO-M01'")
    surtidor=scalar(conn,"""SELECT s.id_surtidor FROM surtidor s
        JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
        WHERE e.codigo_anh='DEMO-MOTOR-01'""")
    key=clave_idempotencia(0xA1100001)
    first=vender(client,vehiculo,surtidor,10,key)
    assert first.status_code==201,first.text
    retry=vender(client,vehiculo,surtidor,10,key)
    assert retry.status_code==201,retry.text
    assert retry.json()['id']==first.json()['id']
    changed=vender(client,vehiculo,surtidor,11,key)
    assert changed.status_code==409,changed.text
    tx=first.json()['id']
    assert scalar(conn,'SELECT COUNT(*) FROM transaccion WHERE idempotency_key=:key',key=key)==1
    assert scalar(conn,'SELECT COUNT(*) FROM carga_vehicular WHERE id_transaccion=:id',id=tx)==1
    assert scalar(conn,'SELECT COUNT(*) FROM detalle_transaccion WHERE id_transaccion=:id',id=tx)>0


def test_falta_de_stock_no_registra_venta(oracle):
    conn=oracle['conn']
    client=login('operador.motor.01')
    vehiculo=scalar(conn,"SELECT id_vehiculo FROM vehiculo WHERE placa='DEMO-M01'")
    surtidor=crear_surtidor_prueba(conn,5)
    key=clave_idempotencia(0xA1100002)
    response=vender(client,vehiculo,surtidor,6,key)
    assert response.status_code==409,response.text
    assert 'Stock insuficiente' in response.text
    assert scalar(conn,'SELECT COUNT(*) FROM transaccion WHERE idempotency_key=:key',key=key)==0


def test_conciliacion_es_fisico_menos_teorico(oracle):
    conn=oracle['conn']
    diferencias=[]
    for cantidad_fisica in (90,110):
        surtidor=crear_surtidor_prueba(conn,100)
        tanque=scalar(conn,'SELECT id_tanque FROM surtidor WHERE id_surtidor=:id',id=surtidor)
        with conn.cursor() as cur:
            cur.execute('''INSERT INTO medicion_tanque(id_tanque,fecha_hora,cantidad,observacion)
                VALUES(:tanque,LOCALTIMESTAMP,:cantidad,'QA signo físico menos teórico')''',
                tanque=tanque,cantidad=cantidad_fisica)
        conn.commit()
        diferencias.append(scalar(conn,
            'SELECT diferencia FROM v_conciliacion_tanque WHERE id_tanque=:id',id=tanque))
    assert diferencias == [-10,10]


def test_ventas_concurrentes_respetan_stock_compartido(oracle):
    from concurrent.futures import ThreadPoolExecutor

    conn=oracle['conn']
    surtidor=crear_surtidor_prueba(conn,15)
    vehiculos=[
        scalar(conn,"SELECT id_vehiculo FROM vehiculo WHERE placa='DEMO-M01'"),
        scalar(conn,"SELECT id_vehiculo FROM vehiculo WHERE placa='DEMO-M02'"),
    ]
    clients=[login('operador.motor.01'),login('operador.motor.01')]
    keys=[clave_idempotencia(0xA1100003),clave_idempotencia(0xA1100004)]
    with ThreadPoolExecutor(max_workers=2) as pool:
        responses=list(pool.map(
            lambda args: vender(args[0],args[1],surtidor,10,args[2]),
            zip(clients,vehiculos,keys)))
    assert sorted(response.status_code for response in responses)==[201,409]
    assert sum(scalar(conn,'SELECT COUNT(*) FROM transaccion WHERE idempotency_key=:key',key=key)
               for key in keys)==1
    assert scalar(conn,'''SELECT saldo_teorico FROM v_balance_tanque
        WHERE id_tanque=(SELECT id_tanque FROM surtidor WHERE id_surtidor=:id)''',id=surtidor)==5


def test_calculos_sql_y_vigencias(oracle):
    conn=oracle['conn'];tx=oracle['txs'][-1]
    cases=[('CAPACIDAD_ACUMULADA',150,110,90),('LIMITE_FRECUENCIA',2,3,2),
           ('MULTIPLES_ESTACIONES',2,3,2),('CONSUMO_ESPERADO',50,110,60),('MAX_VEHICULOS',1,2,1)]
    with conn.cursor() as cur:
        for codigo,threshold,observado,umbral in cases:
            out=cur.var(oracledb.NUMBER)
            cur.execute('''INSERT INTO regla(id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,valor_limite,tipo_limite,
                accion,vigente_desde,estado) VALUES((SELECT id_tipo_regla FROM tipo_regla WHERE codigo=:code),
                :periodo,:categoria,:threshold,'INDIVIDUAL','GENERAR_ALERTA',CURRENT_DATE-1,'ACTIVA') RETURNING id_regla INTO :new''',
                code=codigo,periodo=oracle['periodo'],categoria=oracle['categoria'],threshold=threshold,new=out)
            rule=out.getvalue()[0]
            count=cur.var(oracledb.NUMBER)
            cur.callproc('evaluar_alertas_venta',[tx,count])
            cur.execute('SELECT valor_observado,valor_umbral_aplicado FROM alerta WHERE id_regla=:id AND id_transaccion=:tx',id=rule,tx=tx)
            assert cur.fetchone()==(observado,umbral),codigo
        expected_levels={100:'BAJA',90:'MEDIA',80:'ALTA',70:'CRITICA'}
        for threshold,level in expected_levels.items():
            cur.execute('''INSERT INTO regla(id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,valor_limite,tipo_limite,
                accion,vigente_desde,estado) VALUES((SELECT id_tipo_regla FROM tipo_regla WHERE codigo='LIMITE_VOLUMEN'),
                :periodo,:categoria,:threshold,'INDIVIDUAL','GENERAR_ALERTA',CURRENT_DATE-1,'ACTIVA') RETURNING id_regla INTO :new''',
                periodo=oracle['periodo'],categoria=oracle['categoria'],threshold=threshold,new=out)
            rule=out.getvalue()[0]
            cur.callproc('evaluar_alertas_venta',[tx,count])
            assert scalar(conn,'SELECT nivel FROM alerta WHERE id_regla=:id AND id_transaccion=:tx',
                          id=rule,tx=tx)==level
        # A rule starting after the sale cannot evaluate it.
        cur.execute('''INSERT INTO regla(id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,valor_limite,tipo_limite,
            accion,vigente_desde) VALUES((SELECT id_tipo_regla FROM tipo_regla WHERE codigo='LIMITE_VOLUMEN'),
            :periodo,:categoria,1,'INDIVIDUAL','GENERAR_ALERTA',CURRENT_DATE+1) RETURNING id_regla INTO :new''',
            periodo=oracle['periodo'],categoria=oracle['categoria'],new=out)
        future=out.getvalue()[0]
        cur.callproc('evaluar_alertas_venta',[tx,count])
        assert scalar(conn,'SELECT COUNT(*) FROM alerta WHERE id_regla=:id',id=future)==0
    conn.rollback()
    assert scalar(conn,'SELECT COUNT(*) FROM alerta WHERE id_transaccion=:id',id=tx)==1


def test_missing_geographic_reference_is_recorded_separately(oracle):
    conn=oracle['conn']; tx=oracle['txs'][-1]; previous=oracle['txs'][-2]
    with conn.cursor() as cur:
        current_station=scalar(conn,'SELECT id_estacion FROM surtidor s JOIN transaccion t ON t.id_surtidor=s.id_surtidor WHERE t.id_transaccion=:id',id=tx)
        previous_municipality=scalar(conn,'''SELECT e.id_municipio FROM transaccion t
            JOIN surtidor s ON s.id_surtidor=t.id_surtidor JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
            WHERE t.id_transaccion=:id''',id=previous)
        destination=scalar(conn,'SELECT MIN(id_municipio) FROM municipio WHERE id_municipio<>:id',id=previous_municipality)
        cur.execute('UPDATE estacion_servicio SET id_municipio=:destino WHERE id_estacion=:estacion',
                    destino=destination,estacion=current_station)
        cur.execute('DELETE FROM tiempo_viaje WHERE id_origen=:origen AND id_destino=:destino',
                    origen=previous_municipality,destino=destination)
        out=cur.var(oracledb.NUMBER); count=cur.var(oracledb.NUMBER)
        cur.execute('''INSERT INTO regla(id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,valor_limite,tipo_limite,
            accion,vigente_desde,estado) VALUES((SELECT id_tipo_regla FROM tipo_regla WHERE codigo='GEOLOCALIZACION'),
            :periodo,:categoria,1,'INDIVIDUAL','GENERAR_ALERTA',CURRENT_DATE-1,'ACTIVA') RETURNING id_regla INTO :new''',
            periodo=oracle['periodo'],categoria=oracle['categoria'],new=out)
        rule=out.getvalue()[0]
        cur.callproc('evaluar_alertas_venta',[tx,count])
        reason=scalar(conn,'SELECT motivo FROM evaluacion_regla WHERE id_regla=:id AND id_transaccion=:tx',
                      id=rule,tx=tx)
        assert 'tiempo de viaje' in reason
    conn.rollback()


def test_concentracion_geografia_y_datos_futuros(oracle):
    conn=oracle['conn']; tx=oracle['txs'][-1]
    with conn.cursor() as cur:
        out=cur.var(oracledb.NUMBER); count=cur.var(oracledb.NUMBER)
        def rule(code, threshold):
            cur.execute('''INSERT INTO regla(id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,valor_limite,
                tipo_limite,accion,vigente_desde) VALUES(
                (SELECT id_tipo_regla FROM tipo_regla WHERE codigo=:code),:periodo,:categoria,:threshold,
                'INDIVIDUAL','GENERAR_ALERTA',CURRENT_DATE-1) RETURNING id_regla INTO :new''',
                code=code,periodo=oracle['periodo'],categoria=oracle['categoria'],threshold=threshold,new=out)
            return out.getvalue()[0]

        # A fresh sale for the second vehicle; historical vehicle snapshots stay immutable.
        client=login('operador.motor.01')
        veh=scalar(conn,"SELECT id_vehiculo FROM vehiculo WHERE placa='DEMO-M02'")
        pump=scalar(conn,"SELECT s.id_surtidor FROM surtidor s JOIN estacion_servicio e ON e.id_estacion=s.id_estacion WHERE e.codigo_anh='DEMO-MOTOR-01'")
        data={'vehiculo':veh,'cobro_confirmado': True, 'surtidor':pump,'cantidad':'10'}
        quote=client.post('/api/cargas/cotizacion',headers=HEADERS,json=data)
        assert quote.status_code==200,quote.text
        sale=client.post('/api/cargas',headers=HEADERS,json={**data,'cotizacion':quote.json()['cotizacion'],'idempotency_key':secrets.token_hex(16)})
        assert sale.status_code==201,sale.text
        rid=rule('CONCENTRACION_PROPIETARIO',100)
        cur.callproc('evaluar_alertas_venta',[sale.json()['id'],count])
        assert scalar(conn,'SELECT valor_observado FROM alerta WHERE id_regla=:id',id=rid)==120
        assert scalar(conn,'SELECT COUNT(*) FROM alerta_operacion ao JOIN alerta a ON a.id_alerta=ao.id_alerta WHERE a.id_regla=:id',id=rid)==4
        conn.rollback()

        # The immediately preceding sale is in another municipality; travel takes >=45 minutes.
        cur.execute("UPDATE estacion_servicio SET id_municipio=2 WHERE codigo_anh='DEMO-MOTOR-02'")
        cur.execute('''MERGE INTO tiempo_viaje t USING(SELECT 2 origen,1 destino FROM dual) s
            ON(t.id_origen=s.origen AND t.id_destino=s.destino)
            WHEN MATCHED THEN UPDATE SET tiempo_min_minutos=45,fecha_actualizacion=CURRENT_DATE-1
            WHEN NOT MATCHED THEN INSERT(id_origen,id_destino,distancia_km,tiempo_min_minutos,fecha_actualizacion)
                VALUES(2,1,15,45,CURRENT_DATE-1)''')
        rid=rule('GEOLOCALIZACION',1)
        cur.callproc('evaluar_alertas_venta',[tx,count])
        observed=scalar(conn,'SELECT valor_observado FROM alerta WHERE id_regla=:id',id=rid)
        assert 0<=observed<45
        assert scalar(conn,'SELECT COUNT(*) FROM alerta_operacion ao JOIN alerta a ON a.id_alerta=ao.id_alerta WHERE a.id_regla=:id',id=rid)==2
        conn.rollback()

        # Future operations must not leak into an earlier window.
        cur.execute('UPDATE transaccion SET fecha_hora=LOCALTIMESTAMP+INTERVAL \'1\' DAY WHERE id_transaccion=:id',id=oracle['txs'][0])
        rid=rule('LIMITE_VOLUMEN',80)
        cur.callproc('evaluar_alertas_venta',[tx,count])
        assert scalar(conn,'SELECT COUNT(*) FROM alerta WHERE id_regla=:id',id=rid)==0
        conn.rollback()


def test_regla_invalida_y_version_historica(oracle):
    admin=login('admin.motor'); body=oracle['rule_body']; rid=oracle['rule']
    invalid=admin.post('/api/admin/reglas',headers=HEADERS,json={**body,'accion':'BLOQUEAR'})
    assert invalid.status_code==409,invalid.text
    edit=admin.put(f'/api/admin/reglas/{rid}',headers=HEADERS,json={**body,'umbral':120})
    assert edit.status_code==409,edit.text
    tomorrow=(datetime.now(ZoneInfo('America/La_Paz'))+timedelta(days=1)).replace(tzinfo=None).isoformat()
    version=admin.put(f'/api/admin/reglas/{rid}',headers=HEADERS,
        json={**body,'umbral':120,'desde':tomorrow,'versionar':True})
    assert version.status_code==200,version.text
    conn=oracle['conn']
    assert scalar(conn,'SELECT valor_umbral_aplicado FROM alerta WHERE id_alerta=:id',id=oracle['alert'])==100
    assert scalar(conn,'SELECT valor_limite FROM regla WHERE id_regla_anterior=:id AND version_num=2',id=rid)==120
