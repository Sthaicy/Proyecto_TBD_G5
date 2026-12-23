"""Consultas contra un libro pequeño y conocido; no utiliza Oracle ni web/.env.
SQLite adapta únicamente NVL, TRUNC, EXTRACT y FETCH. Oracle se verifica en la VM.
"""
from datetime import date, datetime
import sqlite3

import pytest
from fastapi import HTTPException
from web.backend.indicadores_estaciones import VOLUMEN, BALANCE, CONCILIACION, ACTIVIDAD, periodo, resumir_balances


@pytest.fixture
def libro():
    c=sqlite3.connect(':memory:');c.row_factory=sqlite3.Row
    c.create_function('NVL',2,lambda a,b:b if a is None else a)
    def trunc(value, unidad=None):
        d=datetime.fromisoformat(value).date()
        return d.toordinal()-(d.weekday() if unidad=='IW' else 0)
    c.create_function('TRUNC',1,trunc);c.create_function('TRUNC',2,trunc)
    c.executescript('''
    CREATE TABLE estacion_servicio(id_estacion INTEGER,nombre TEXT);
    CREATE TABLE combustible(id_combustible INTEGER,nombre TEXT,id_unidad INTEGER);
    CREATE TABLE unidad_medida(id_unidad INTEGER,simbolo TEXT);
    CREATE TABLE tanque(id_tanque INTEGER,id_estacion INTEGER,id_combustible INTEGER,codigo TEXT,capacidad NUMERIC,stock_inicial NUMERIC,fecha_inicio TEXT);
    CREATE TABLE surtidor(id_surtidor INTEGER,id_estacion INTEGER,id_tanque INTEGER);
    CREATE TABLE transaccion(id_transaccion INTEGER,fecha_hora TEXT,id_surtidor INTEGER,id_combustible INTEGER,estado_despacho TEXT);
    CREATE TABLE detalle_transaccion(id_transaccion INTEGER,cantidad NUMERIC,monto_bs NUMERIC);
    CREATE TABLE recepcion_combustible(id_tanque INTEGER,fecha_hora TEXT,cantidad NUMERIC);
    CREATE TABLE ajuste_inventario(id_tanque INTEGER,fecha_hora TEXT,cantidad NUMERIC);
    CREATE TABLE medicion_tanque(id_medicion INTEGER,id_tanque INTEGER,fecha_hora TEXT,cantidad NUMERIC);
    INSERT INTO estacion_servicio VALUES(1,'Uno'),(2,'Dos');
    INSERT INTO combustible VALUES(1,'GASOLINA',1),(2,'DIESEL',1);
    INSERT INTO unidad_medida VALUES(1,'L');
    INSERT INTO tanque VALUES(1,1,1,'GAS',1000,100,'2026-06-01 00:00:00'),
      (2,1,2,'DIE',1000,200,'2026-06-01 00:00:00'),(3,2,1,'NUEVO',500,50,'2026-06-10 10:00:00');
    INSERT INTO surtidor VALUES(1,1,1),(2,1,2),(3,2,3);
    INSERT INTO transaccion VALUES(1,'2026-06-09 10:00:00',1,1,'DESPACHADA'),
      (2,'2026-06-10 11:00:00',1,1,'DESPACHADA'),(3,'2026-06-10 12:00:00',2,2,'DESPACHADA'),
      (4,'2026-06-10 13:00:00',1,1,'NO_DESPACHADA'),(5,'2026-06-11 00:00:00',1,1,'DESPACHADA');
    INSERT INTO detalle_transaccion VALUES(1,20,100),(2,10,50),(2,20,200),(3,40,200),(4,999,4995),(5,10,50);
    INSERT INTO recepcion_combustible VALUES(1,'2026-06-10 09:00:00',50),(1,'2026-06-11 00:00:00',300);
    INSERT INTO ajuste_inventario VALUES(1,'2026-06-10 09:30:00',-2);
    INSERT INTO medicion_tanque VALUES(1,1,'2026-06-10 10:00:00',127),
      (2,1,'2026-06-11 00:00:00',999);
    ''')
    from pathlib import Path
    fuente=Path('sql/04_indicadores_estaciones.sql').read_text()
    for nombre in ('v_despacho_estacion','v_movimiento_tanque'):
        inicio=fuente.index('CREATE OR REPLACE VIEW '+nombre)
        sentencia=fuente[inicio:fuente.index(';',inicio)+1].replace('CREATE OR REPLACE VIEW','CREATE VIEW')
        c.executescript(sentencia)
    yield c
    c.close()


def consultar(c,consulta,**filtros):
    consulta=consulta.replace('CAST(v.fecha_hora AS DATE)','v.fecha_hora')
    consulta=consulta.replace('EXTRACT(HOUR FROM v.fecha_hora)',"CAST(strftime('%H',v.fecha_hora) AS INTEGER)")
    consulta=consulta.replace('FETCH FIRST 100 ROWS ONLY','LIMIT 100')
    params=dict(inicio='2026-06-10 00:00:00',corte='2026-06-11 00:00:00',estacion=None,combustible=None)
    params.update(filtros)
    return [dict(r) for r in c.execute(consulta,params)]


def test_volumen_no_mezcla_combustibles_ni_duplica_tarifas(libro):
    filas=consultar(libro,VOLUMEN)
    assert len(filas)==2
    assert {x['combustible']:(x['operaciones'],x['volumen']) for x in filas}=={'GASOLINA':(1,30),'DIESEL':(1,40)}


def test_balance_apertura_inicial_en_periodo_y_corte_exclusivo(libro):
    tanques=consultar(libro,BALANCE);grupos=resumir_balances(tanques)
    gas=next(x for x in tanques if x['id_tanque']==1)
    assert (gas['apertura'],gas['recibido'],gas['ajustes'],gas['vendido'],gas['cierre'])==(80,50,-2,30,98)
    nuevo=next(x for x in tanques if x['id_tanque']==3)
    assert (nuevo['apertura'],nuevo['inicial_periodo'],nuevo['cierre'])==(0,50,50)
    for g in grupos:
        assert g['cierre']==g['apertura']+g['inicial_periodo']+g['recibido']+g['ajustes']-g['vendido']


def test_medicion_se_compara_a_su_instante_no_con_saldo_final(libro):
    fila=consultar(libro,CONCILIACION)[0]
    assert fila['medicion']==127 and fila['teorico_a_medicion']==128
    assert fila['medicion']-fila['teorico_a_medicion']==-1


def test_actividad_cuenta_ventas_no_tramos(libro):
    filas=consultar(libro,ACTIVIDAD)
    assert sum(x['operaciones'] for x in filas)==2
    assert all(x['dia_semana']==3 for x in filas)  # Miércoles, independiente de NLS.


def test_saldo_negativo_se_identifica_sin_ocultarlo(libro):
    libro.execute("INSERT INTO transaccion VALUES(6,'2026-06-10 14:00:00',1,1,'DESPACHADA')")
    libro.execute('INSERT INTO detalle_transaccion VALUES(6,200,1000)')
    filas=consultar(libro,BALANCE);resumir_balances(filas)
    assert next(x for x in filas if x['id_tanque']==1)['fuera_rango']


def test_periodo_actual_no_incluye_movimientos_futuros():
    assert periodo(date(2026,12,1),date(2026,12,15),datetime(2026,12,15,10,30))[1]==datetime(2026,12,15,10,30)


@pytest.mark.parametrize('desde,hasta',[(date(2026,12,2),date(2026,12,1)),
    (date(2026,12,1),date(2027,1,1)),(date(2020,1,1),date(2026,12,1))])
def test_periodos_invalidos(desde,hasta):
    with pytest.raises(HTTPException):periodo(desde,hasta,datetime(2026,12,15))


def test_filtro_combustible_se_aplica_a_los_tres_indicadores(libro):
    for consulta in (VOLUMEN,BALANCE,ACTIVIDAD):
        filas=consultar(libro,consulta,combustible=2)
        assert filas and all(x['combustible']=='DIESEL' for x in filas)


def test_estacion_sin_ventas_conserva_su_inventario(libro):
    assert consultar(libro,VOLUMEN,estacion=2)==[]
    assert consultar(libro,BALANCE,estacion=2)[0]['cierre']==50


def test_operador_no_accede_a_indicadores_ni_abre_conexion():
    from unittest.mock import patch
    from web.backend.indicadores_estaciones import router
    from web.backend.main import allowed
    endpoint=router(lambda: None,allowed).routes[0].endpoint
    with patch('web.backend.indicadores_estaciones.db.connection') as conexion:
        with pytest.raises(HTTPException) as error:
            endpoint(desde=None,hasta=None,estacion=None,combustible=None,account={'rol':'operador'})
        assert error.value.status_code==403
        conexion.assert_not_called()
