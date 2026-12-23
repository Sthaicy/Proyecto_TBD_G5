"""Evidencias locales: datos conocidos y conexión simulada, sin Azure."""
from contextlib import contextmanager
from datetime import date
from decimal import Decimal
import json
from unittest.mock import patch

import pytest

from web.backend.evidencias_estaciones import guardar_nuevo, preparar_evidencia
from web.backend.indicadores_estaciones import consultar_indicadores


def test_evidencia_conserva_anomalias_y_no_certifica_mediciones_ausentes():
    datos = dict(tanques=[dict(id_tanque=4, apertura=10, inicial_periodo=0,
        recibido=0, ajustes=0, vendido=15, cierre=-5, fuera_rango=True)],
        volumen=[{'volumen': 15}], conciliacion=[])
    r = preparar_evidencia(datos, {})
    assert r['controles'] == dict(tanques_fuera_rango=[4], balances_inconsistentes=[])
    assert len(r['advertencias']) == 2
    assert r['resultados']['tanques'][0]['cierre'] == -5


def test_evidencia_detecta_balance_roto():
    datos = dict(tanques=[dict(id_tanque=7, apertura=10, inicial_periodo=0,
        recibido=0, ajustes=0, vendido=5, cierre=10, fuera_rango=False)], volumen=[], conciliacion=[])
    assert preparar_evidencia(datos, {})['controles']['balances_inconsistentes'] == [7]


def test_salida_no_sobrescribe_y_conserva_precision(tmp_path):
    salida = tmp_path/'evidencia.json'
    guardar_nuevo(salida, {'fecha': date(2026, 12, 23), 'valor': Decimal('123.456789')})
    assert json.loads(salida.read_text())['valor'] == '123.456789'
    assert salida.stat().st_mode & 0o777 == 0o600
    with pytest.raises(FileExistsError):
        guardar_nuevo(salida, {})
    assert json.loads(salida.read_text())['fecha'] == '2026-12-23'


def test_exportador_y_endpoint_usan_una_lectura_consistente():
    eventos = []
    class Cursor:
        def __enter__(self): return self
        def __exit__(self, *args): pass
        def execute(self, sql): eventos.append(sql)
    class Conn:
        def cursor(self): return Cursor()
    conn = Conn()
    @contextmanager
    def conexion():
        yield conn
    def filas(c, sql, **params):
        assert c is conn
        assert eventos == ['SET TRANSACTION READ ONLY']
        if 'id_estacion id' in sql: return [{'id': 1}]
        if 'id_combustible id' in sql: return [{'id': 2}]
        return []
    with patch('web.backend.indicadores_estaciones.db.connection', conexion), \
         patch('web.backend.indicadores_estaciones.db.rows', filas):
        r = consultar_indicadores(date(2026, 6, 1), date(2026, 6, 2), 1, 2)
    assert r['volumen'] == [] and r['tanques'] == []
    assert r['catalogos']['estaciones'] == [{'id': 1}]
