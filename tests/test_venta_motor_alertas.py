"""Una venta normal debe ejecutar el motor antes de su COMMIT."""
from datetime import datetime
from decimal import Decimal
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest

from web.backend import main


@pytest.mark.parametrize('falla_motor', [False, True])
def test_venta_normal_evalua_reglas_y_no_confirma_si_falla_el_motor(falla_motor):
    conn = MagicMock()
    cur = conn.cursor.return_value.__enter__.return_value
    cur.fetchone.side_effect = [(7,), (910003,)]
    valores = [7, 'L', 1000, [910019], [datetime(2026,12,24,15,30)], 1]
    cur.var.side_effect = [SimpleNamespace(getvalue=lambda v=v: v) for v in valores]
    eventos = []
    def procedimiento(nombre, argumentos):
        eventos.append(nombre)
        if falla_motor and nombre == 'evaluar_alertas_venta':
            raise RuntimeError('Error del motor')
    cur.callproc.side_effect = procedimiento
    conn.commit.side_effect = lambda: eventos.append('commit')
    data = main.Carga(vehiculo=910003,surtidor=910004,cantidad=10,
        huella_confirmada=True,cobro_confirmado=True,
        cotizacion='a'*64,idempotency_key='b'*32)
    contexto = dict(persona=910002,combustible=1,capacidad=50,unidad='L',
                    beneficio=1,huella_valida=True,limite_perfil=75)
    cobro = dict(cotizacion='a'*64,total_bs=Decimal('37.40'),regla=None,
                 limite_subvencionado=75,tramos=[dict(codigo='SUBVENCIONADO',tarifa=1,
                 precio=1,cantidad=10,precio_bs=Decimal('3.74'),monto_bs=Decimal('37.40'))])
    with patch.object(main.db,'connection') as connection, \
         patch.object(main,'resultado_venta_existente',return_value=None), \
         patch.object(main,'cotizar',return_value=(contexto,cobro)), \
         patch.object(main,'resumen_evaluacion',return_value={'alertas':[],'no_evaluables':[]}):
        connection.return_value.__enter__.return_value = conn
        if falla_motor:
            with pytest.raises(RuntimeError,match='Error del motor'):
                main.registrar(data,dict(id=90,rol='operador',estacion=7))
            conn.commit.assert_not_called()
        else:
            resultado = main.registrar(data,dict(id=90,rol='operador',estacion=7))
            assert resultado['alertas_generadas'] == 1
            assert resultado['id'] == 910019
            assert eventos.index('evaluar_alertas_venta') < eventos.index('commit')
    assert any(c.args[0]=='evaluar_alertas_venta' and c.args[1][0]==910019
               for c in cur.callproc.call_args_list)
