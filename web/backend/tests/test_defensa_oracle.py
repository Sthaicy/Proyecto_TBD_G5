"""Escenarios reales opt-in SOLO con las cuentas temporales del ejecutor local.

Se ejecuta mediante scripts/probar_oracle_local.py motor, nunca contra Azure.
"""
import os
from datetime import datetime, timedelta
from pathlib import Path
import secrets
from zoneinfo import ZoneInfo

import pytest

from web.backend.security import hash_password
from web.backend.tests.test_motor_oracle import oracle, login, scalar

pytestmark = pytest.mark.skipif(not os.getenv('MOTOR_TEST_CONFIG'), reason='Requiere Oracle local temporal')
HEADERS = {'X-Requested-With': 'fuel-app'}


def ejecutar_preparacion(conn, archivo, owner):
    """Ejecuta solo estos scripts de datos del repositorio, sin comandos SQL*Plus."""
    assert owner.startswith('TBD_MT_')
    texto = Path('sql', archivo).read_text().replace('FUEL_APP', owner)
    buffer = []
    bloque = False
    with conn.cursor() as cur:
        for linea in texto.splitlines():
            limpia = linea.strip()
            if not limpia or limpia.startswith('--') or limpia.startswith(('SET ', 'WHENEVER ', 'PROMPT ')):
                continue
            if not buffer:
                bloque = limpia.startswith(('DECLARE', 'BEGIN'))
            if limpia == '/':
                cur.execute('\n'.join(buffer)); buffer = []; bloque = False
            else:
                buffer.append(linea)
                if not bloque and limpia.endswith(';'):
                    cur.execute('\n'.join(buffer).rstrip().rstrip(';')); buffer = []
                    if cur.description: cur.fetchall()
    assert not buffer


def test_todos_los_escenarios_conservan_cuentas_y_generan_alertas(oracle):
    conn = oracle['conn']
    assert oracle['owner'].startswith('TBD_MT_')
    with conn.cursor() as cur:
        cur.execute('''INSERT INTO usuario_sistema(id_persona,id_rol,username,password_hash,estado,fecha_creacion)
            SELECT id_persona,id_rol,'admin.prueba',password_hash,'ACTIVO',CURRENT_DATE
            FROM usuario_sistema WHERE username='admin.motor' ''')
        cur.execute("UPDATE usuario_sistema SET password_hash=:h WHERE username='operador.cbba'",
                    h=hash_password('Prueba-Motor-2026'))
    conn.commit()
    cuentas = scalar(conn, 'SELECT COUNT(*) FROM usuario_sistema')
    for _ in range(2):
        ejecutar_preparacion(conn, 'demo/preparar_datos.sql', oracle['owner'])
    assert scalar(conn, 'SELECT COUNT(*) FROM usuario_sistema') == cuentas
    admin, operador, auditor = login('admin.motor'), login('operador.cbba'), login('auditor.motor')
    combustible = scalar(conn, "SELECT id_combustible FROM combustible WHERE nombre='DEMO_GASOLINA'")
    pump = scalar(conn, '''SELECT s.id_surtidor FROM surtidor s JOIN usuario_sistema u ON u.id_estacion=s.id_estacion
        WHERE u.username='operador.cbba' AND s.codigo='DEFENSA-01' ''')
    periodo = scalar(conn, "SELECT id_tipo_periodo FROM tipo_periodo WHERE nombre='DEFENSA_24H'")
    def regla(codigo, categoria, umbral):
        respuesta = admin.post('/api/admin/reglas', headers=HEADERS, json=dict(
            tipo=scalar(conn, 'SELECT id_tipo_regla FROM tipo_regla WHERE codigo=:c', c=codigo),
            categoria=scalar(conn, 'SELECT id_tipo_vehiculo FROM tipo_vehiculo WHERE nombre=:c', c='DEF_'+categoria),
            combustible=combustible, periodo=None if codigo in ('CAPACIDAD_TANQUE','MAX_VEHICULOS') else scalar(conn,"SELECT id_tipo_periodo FROM tipo_periodo WHERE nombre='DEFENSA_SEMANAL'") if codigo=='CUPO_SUBVENCIONADO' else periodo,
            umbral=umbral, tipo_limite='INDIVIDUAL', estado='ACTIVA',
            accion='COBRAR_EXCEDENTE' if codigo=='CUPO_SUBVENCIONADO' else 'GENERAR_ALERTA',
            desde=(datetime.now(ZoneInfo('America/La_Paz')).replace(tzinfo=None)-timedelta(minutes=5)).isoformat()))
        assert respuesta.status_code == 201, respuesta.text
    def venta(placa, cantidad):
        data = dict(vehiculo=scalar(conn, 'SELECT id_vehiculo FROM vehiculo WHERE placa=:p', p=placa),
                    surtidor=pump, cobro_confirmado=True, huella_confirmada=placa.startswith('DEFCUP'), cantidad=str(cantidad))
        quote = operador.post('/api/cargas/cotizacion', headers=HEADERS, json=data)
        assert quote.status_code == 200, quote.text
        r = operador.post('/api/cargas', headers=HEADERS,
            json={**data, 'cotizacion':quote.json()['cotizacion'], 'idempotency_key':secrets.token_hex(16)})
        assert r.status_code == 201, r.text
        return r.json()
    casos = [('CAPACIDAD_TANQUE','CAP',80,[('DEFCAP1',30),('DEFCAP1',50)],50,48),
        ('LIMITE_VOLUMEN','VOL',40,[('DEFVOL1',20),('DEFVOL1',25)],45,40),
        ('LIMITE_FRECUENCIA','FRE',1,[('DEFFRE1',10),('DEFFRE1',10)],2,1),
        ('MAX_VEHICULOS','MAX',1,[('DEFMAX1',10)],2,1),
        ('CAPACIDAD_ACUMULADA','ACU',200,[('DEFACU1',45)]*3,135,120),
        ('CONSUMO_ESPERADO','ESP',50,[('DEFESP1',20),('DEFESP1',15)],35,30),
        ('CONCENTRACION_PROPIETARIO','CON',40,[('DEFCON1',20),('DEFCON2',25)],45,40)]
    for codigo, cat, umbral, cargas, observado, limite in casos:
        regla(codigo, cat, umbral)
        for placa, cantidad in cargas: resultado = venta(placa, cantidad)
        alerta = next(a for a in resultado['alertas'] if a['tipo']==codigo)
        assert (alerta['observado'], alerta['umbral']) == (observado, limite)
    regla('GEOLOCALIZACION','GEO',1)
    ejecutar_preparacion(conn, 'demo/preparar_trayectos.sql', oracle['owner'])
    geo = venta('DEFGEO1', 10)
    assert any(a['tipo']=='GEOLOCALIZACION' for a in geo['alertas'])
    regla('MULTIPLES_ESTACIONES','EST',1)
    est = venta('DEFEST1',10)
    assert any(a['tipo']=='MULTIPLES_ESTACIONES' and a['observado']==2 for a in est['alertas'])
    regla('CUPO_SUBVENCIONADO','CUP',20)
    cupo = venta('DEFCUP1',30)
    assert cupo['monto_bs'] == 160
    alertas = auditor.get('/api/alertas').json()
    assert any(a['operacion']==geo['id'] for a in alertas)
    assert scalar(conn, 'SELECT COUNT(*) FROM usuario_sistema') == cuentas
