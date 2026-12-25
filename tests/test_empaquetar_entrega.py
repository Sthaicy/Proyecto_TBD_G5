"""Los paquetes incluyen el código previsto y excluyen archivos privados."""
import hashlib
from pathlib import Path
import tarfile

import pytest

from scripts.empaquetar_entrega import PERFILES, empaquetar


def proyecto(root):
    for name in PERFILES['entrega']:
        path = root / name
        if path.suffix or name.startswith('.'):
            path.write_text('ejemplo\n')
        else:
            path.mkdir()
    (root / 'web' / '.env').write_text('PRIVADO')
    (root / 'web' / '.env.example').write_text('DB_PASSWORD=')
    (root / 'web' / 'key.pem').write_text('PRIVADO')
    (root / 'web' / 'cache').mkdir()
    (root / 'web' / 'cache' / '.env.backup').write_text('PRIVADO')
    (root / 'web' / '__pycache__').mkdir()
    (root / 'web' / '__pycache__' / 'archivo.pyc').write_bytes(b'cache')
    (root / 'web' / 'enlace').symlink_to(root / 'web' / '.env')
    (root / 'web' / 'backend.py').write_text('codigo')
    (root / 'Diagramas' / 'G5_E-R.pdf').write_bytes(b'diagrama')
    (root / 'Informes' / 'G5_Investigacion.pdf').write_bytes(b'informe')


@pytest.mark.parametrize('perfil', ['entrega', 'despliegue'])
def test_perfiles_y_exclusion_de_credenciales(tmp_path, perfil):
    root = tmp_path / 'proyecto'
    root.mkdir()
    proyecto(root)
    salida = tmp_path / 'paquete.tar.gz'
    empaquetar(salida, perfil, root)
    with tarfile.open(salida) as tar:
        names = set(tar.getnames())
        assert all(not member.issym() for member in tar.getmembers())
    assert 'web/backend.py' in names
    assert 'web/.env.example' in names
    assert not {'web/.env', 'web/key.pem', 'web/enlace',
                'web/cache/.env.backup', 'web/__pycache__/archivo.pyc'} & names
    if perfil == 'entrega':
        assert {'Diagramas/G5_E-R.pdf', 'Informes/G5_Investigacion.pdf',
                'docker-compose.yml', '.env.example'} <= names
    else:
        assert not {'Diagramas', 'Informes', 'docker-compose.yml', '.env.example'} & names
    digest = hashlib.sha256(salida.read_bytes()).hexdigest()
    assert Path(str(salida) + '.sha256').read_text() == digest + '  paquete.tar.gz\n'
    with pytest.raises(ValueError, match='ya existe'):
        empaquetar(salida, perfil, root)
    assert hashlib.sha256(salida.read_bytes()).hexdigest() == digest


def test_entrada_faltante_no_deja_un_paquete_incompleto(tmp_path):
    root = tmp_path / 'proyecto'
    root.mkdir()
    salida = tmp_path / 'paquete.tar.gz'
    with pytest.raises(ValueError, match='Faltan entradas'):
        empaquetar(salida, root=root)
    assert not salida.exists()
