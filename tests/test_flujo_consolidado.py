"""Regresiones del flujo; no utiliza Azure ni credenciales externas."""
from decimal import Decimal
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

from web.backend.admin_operaciones import Regla
from web.backend.main import resumen_evaluacion
from web.backend.tarifas_despacho import cotizar


def test_resumen_distingue_alertas_y_falta_de_referencia():
    cur = MagicMock()
    cur.fetchall.side_effect = [[('LIMITE_VOLUMEN', 'ALTA', 50, 40)],
                              [('GEOLOCALIZACION', 'Falta tiempo de viaje')]]
    r = resumen_evaluacion(cur, 42)
    assert r['alertas'][0]['observado'] == 50
    assert r['no_evaluables'][0]['tipo'] == 'GEOLOCALIZACION'
    assert all(call.kwargs == {'tx': 42} for call in cur.execute.call_args_list)


def test_exceso_capacidad_se_cotiza_sin_bloquear_evaluacion_posterior():
    ctx = dict(unidad='L', capacidad=60, categoria=1, uso=1, departamento=1,
               zona='URBANA', combustible=1, persona=2, beneficio=None,
               huella_id=None, limite_perfil=90)
    precios = [dict(codigo='INTERNACIONAL', id=2, tarifa=2, precio_bs=8)]
    with patch('web.backend.tarifas_despacho.db.rows', side_effect=[
        [ctx], [], [dict(cantidad=0)], precios
    ]):
        contexto, quote = cotizar(None, SimpleNamespace(vehiculo=1, surtidor=2,
            cantidad=Decimal('60.01')), 3)
    assert contexto['capacidad'] == 60
    assert quote['tramos'][0]['cantidad'] == Decimal('60.01')
    assert quote['total_bs'] == Decimal('480.08')


def test_alcance_se_puede_configurar_y_vaciar_expresamente():
    regla = Regla(tipo=1, umbral=80, accion='GENERAR_ALERTA', tipo_limite='INDIVIDUAL',
                  estado='ACTIVA', desde='2026-12-23T10:00:00', uso=5, departamento=1, zona='RURAL')
    assert (regla.uso, regla.departamento, regla.zona) == (5, 1, 'RURAL')
    otra = regla.model_copy(update={'uso': None})
    assert otra.uso is None


def test_grants_integrados_no_reintroducen_directos_si_hay_roles():
    from pathlib import Path
    s = Path('sql/03_permisos_web.sql').read_text()
    assert "CASE WHEN n=3 THEN p_rol ELSE 'FUEL_WEB' END" in s
    assert "conceder('auth_access_log','INSERT','FUEL_WEB_WRITE_R')" in s
    assert "conceder('evaluar_alertas_venta','EXECUTE','FUEL_WEB_EXEC_R')" in s
