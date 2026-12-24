"""El alta administrativa no debe admitir operadores, incluso por la URL anterior."""
from unittest.mock import patch

import pytest
from fastapi import HTTPException

from web.backend import main, operador


@pytest.mark.parametrize('path', [
    '/api/admin/alta-vehiculo/opciones', '/api/admin/alta-vehiculo',
    '/api/operador/alta-vehiculo/opciones', '/api/operador/alta-vehiculo',
])
@pytest.mark.parametrize('rol', ['operador', 'analista', 'supervisor'])
def test_alta_rechaza_roles_no_administradores_antes_de_acceder_a_oracle(path, rol):
    route = next(r for r in operador.router(main.user, main.allowed).routes if getattr(r, 'path', None) == path)
    account = dict(id=1, rol=rol, estacion=1, usuario='prueba')
    with patch('web.backend.operador.db.connection') as connection:
        with pytest.raises(HTTPException) as error:
            if 'POST' in route.methods:
                route.endpoint(data=None, account=account)
            else:
                route.endpoint(account=account)
    assert error.value.status_code == 403
    connection.assert_not_called()


def test_administrador_puede_consultar_catalogos_sin_estacion_asignada():
    route = next(r for r in operador.router(main.user, main.allowed).routes if getattr(r, 'path', None) == '/api/admin/alta-vehiculo/opciones')
    with patch('web.backend.operador.db.connection'), patch('web.backend.operador.db.rows', return_value=[dict(id=1,nombre='Opcion')]):
        result = route.endpoint(account=dict(id=1,rol='administrador',estacion=None,usuario='admin'))
    assert set(result) == {'marca', 'categoria', 'uso', 'combustible'}
    assert all(result.values())
