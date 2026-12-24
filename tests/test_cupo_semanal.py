from decimal import Decimal
from unittest.mock import patch,MagicMock
import pytest
from fastapi import HTTPException
from web.backend.main import Carga,registrar,huella_idempotencia
from web.backend.tarifas_despacho import cotizar
from web.backend.crear_operadores_estaciones import crear_cuentas


def quote(confirmed=True,used='45',limit='50',quantity='12',finger_id=9):
    ctx=dict(combustible=1,persona=2,capacidad=60,unidad='L',categoria=1,uso=1,
        departamento=1,zona='URBANA',beneficio=4,huella_id=finger_id,limite_perfil=Decimal(limit))
    prices=[dict(id=1,tarifa=1,codigo='SUBVENCIONADO',precio_bs=3),
            dict(id=2,tarifa=2,codigo='INTERNACIONAL',precio_bs=8)]
    with patch('web.backend.tarifas_despacho.db.rows',side_effect=[[ctx],[],[{'cantidad':Decimal(used)}],prices]):
        return cotizar(None,Carga(vehiculo=1,surtidor=1,cantidad=quantity,huella_confirmada=confirmed),1)[1]


def test_cinco_litros_restantes_separan_el_cobro():
    r=quote()
    assert [(t['codigo'],t['cantidad']) for t in r['tramos']]==[('SUBVENCIONADO',Decimal('5')),('INTERNACIONAL',Decimal('7'))]
    assert r['total_bs']==Decimal('71.00')


@pytest.mark.parametrize('confirmed,finger',[(False,9),(True,None)])
def test_sin_confirmacion_o_sin_codigo_no_se_subvenciona(confirmed,finger):
    r=quote(confirmed=confirmed,finger_id=finger)
    assert len(r['tramos'])==1 and r['tramos'][0]['codigo']=='INTERNACIONAL'
    assert r['total_bs']==Decimal('96.00')


def test_cupo_agotado_no_bloquea_la_venta():
    r=quote(used='50')
    assert r['tramos'][0]['cantidad']==12 and r['tramos'][0]['codigo']=='INTERNACIONAL'


def test_cambio_de_huella_invalida_cotizacion_e_idempotencia():
    assert quote(confirmed=True)['cotizacion']!=quote(confirmed=False)['cotizacion']
    a=Carga(vehiculo=1,surtidor=1,cantidad=12,huella_confirmada=False,cobro_confirmado=True)
    b=a.model_copy(update={'huella_confirmada':True})
    assert huella_idempotencia(a,1)!=huella_idempotencia(b,1)


def test_no_guarda_ventas_sin_confirmar_cobro():
    with patch('web.backend.main.db.connection') as conn:
        with pytest.raises(HTTPException) as e:
            registrar(Carga(vehiculo=1,surtidor=1,cantidad=12),dict(rol='operador',id=1,estacion=1))
        assert e.value.status_code==422
        conn.assert_not_called()


def test_cuentas_nuevas_usan_personas_de_primer_operario_sin_modificar_historial():
    conn=MagicMock();cur=conn.cursor.return_value.__enter__.return_value
    stations=[(n,f'ANH-FICT-{n:03d}',f'Estacion {n}',100+n,7) for n in range(1,21)]
    cur.fetchall.return_value=stations;cur.fetchone.return_value=None
    with patch('web.backend.crear_operadores_estaciones.hash_password',return_value='HASH-PRUEBA'):
        results=crear_cuentas(conn,'ClaveComun-2026!')
    writes=[c for c in cur.execute.call_args_list if 'INSERT INTO usuario_sistema' in c.args[0]]
    assert len(writes)==20 and len(results)==20
    assert [c.kwargs['persona'] for c in writes]==list(range(101,121))
    assert not any('UPDATE' in c.args[0] or 'INSERT INTO persona' in c.args[0] for c in cur.execute.call_args_list)
    conn.commit.assert_called_once()


def test_cuentas_repetidas_no_cambian_claves_ni_duplican():
    conn=MagicMock();cur=conn.cursor.return_value.__enter__.return_value
    cur.fetchall.return_value=[(n,f'ANH-FICT-{n:03d}',f'Estacion {n}',100+n,7) for n in range(1,21)]
    cur.fetchone.side_effect=[(100+n,7,n,'ACTIVO') for n in range(1,21)]
    with patch('web.backend.crear_operadores_estaciones.hash_password',return_value='HASH-PRUEBA'):
        results=crear_cuentas(conn,'ClaveComun-2026!')
    assert all(row[-1]=='conservada' for row in results)
    assert not any('INSERT INTO' in c.args[0] or 'UPDATE' in c.args[0] for c in cur.execute.call_args_list)


def test_historial_usa_estacion_y_no_usuario_que_registro():
    from web.backend.main import cargas
    with patch('web.backend.main.db.connection'),patch('web.backend.main.db.rows',return_value=[]) as rows:
        cargas(offset=0,account=dict(id=99,rol='operador',estacion=15),q='',campo='todos',desde=None,hasta=None,
            combustible='',categoria='',estado='',placa='',titular='')
    sql=rows.call_args.args[1]
    assert 's.id_estacion=:station' in sql
    assert rows.call_args.kwargs['station']==15
    assert 't.id_usuario=:' not in sql


def test_backend_impide_vender_en_surtidor_ajeno():
    conn=MagicMock();cur=conn.cursor.return_value.__enter__.return_value
    cur.fetchone.return_value=(15,)
    with patch('web.backend.main.db.connection') as pool:
        pool.return_value.__enter__.return_value=conn
        with pytest.raises(HTTPException) as e:
            registrar(Carga(vehiculo=1,surtidor=55,cantidad=5,cobro_confirmado=True,
                cotizacion='a'*64,idempotency_key='b'*32),dict(id=99,rol='operador',estacion=1))
        assert e.value.status_code==403
    conn.commit.assert_not_called()
    assert not any('INSERT' in call.args[0] for call in cur.execute.call_args_list)


def test_saldo_semanal_incluye_otras_estaciones_y_excluye_domingo_y_futuro():
    import sqlite3
    from web.backend.tarifas_despacho import CONSUMIDO
    c=sqlite3.connect(':memory:')
    c.create_function('NVL',2,lambda value,default:default if value is None else value)
    c.executescript('''
    CREATE TABLE carga_vehicular(id_transaccion INT,id_vehiculo INT);
    CREATE TABLE transaccion(id_transaccion INT,estado_despacho TEXT,fecha_hora TEXT,estacion INT);
    CREATE TABLE detalle_transaccion(id_transaccion INT,id_combustible INT,id_tipo_tarifa INT,cantidad NUMERIC);
    CREATE TABLE tipo_tarifa(id_tipo_tarifa INT,codigo TEXT);
    INSERT INTO tipo_tarifa VALUES(1,'SUBVENCIONADO'),(2,'INTERNACIONAL');
    INSERT INTO carga_vehicular VALUES(1,1),(2,1),(3,1),(4,1),(5,1);
    INSERT INTO transaccion VALUES
      (1,'DESPACHADA','2026-12-20 23:59:59',1),
      (2,'DESPACHADA','2026-12-21 00:00:00',1),
      (3,'DESPACHADA','2026-12-22 12:00:00',15),
      (4,'DESPACHADA','2026-12-24 12:00:00',1),
      (5,'DESPACHADA','2026-12-22 12:00:00',1);
    INSERT INTO detalle_transaccion VALUES(1,1,1,100),(2,1,1,5),(3,1,1,10),(4,1,1,50),(5,1,2,30);
    ''')
    # Oracle supplies the ISO-Monday/timezone clock; use fixed instants for this ledger.
    sql=CONSUMIDO.replace("TRUNC(CAST(LOCALTIMESTAMP AS DATE),'IW')",':inicio').replace('LOCALTIMESTAMP',':ahora')
    try:
        value=c.execute(sql,dict(vehiculo=1,combustible=1,inicio='2026-12-21 00:00:00',ahora='2026-12-23 12:00:00')).fetchone()[0]
        assert value==15
    finally:
        c.close()
