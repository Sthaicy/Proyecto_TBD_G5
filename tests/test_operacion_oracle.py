"""Protecciones de archivos y restauración, sin acceder al daemon Docker."""
import importlib.util
import io
import json
from pathlib import Path
import tarfile
from unittest.mock import patch

import pytest

spec=importlib.util.spec_from_file_location('operacion_oracle',Path('scripts/operacion_oracle.py'))
op=importlib.util.module_from_spec(spec);spec.loader.exec_module(op)


def archivo(tmp_path,nombre='datos.dbf',enlace=None):
    p=tmp_path/'prueba.tar.gz'
    with tarfile.open(p,'w:gz') as t:
        m=tarfile.TarInfo(nombre)
        if enlace:m.type=tarfile.SYMTYPE;m.linkname=enlace;t.addfile(m)
        else:m.size=3;t.addfile(m,io.BytesIO(b'abc'))
    datos=dict(version=1,archivo=p.name,sha256=op.digest(p),imagen='sha256:'+'a'*64)
    return p,datos


def test_respaldo_exige_detencion_limpia(tmp_path):
    info=dict(state=dict(Status='running'))
    with patch.object(op,'inspeccionar',return_value=info),patch.object(op,'docker') as d:
        with pytest.raises(RuntimeError,match='detener'):op.respaldar('oracle',tmp_path)
        d.assert_not_called()


def test_no_respalda_despues_de_oom(tmp_path):
    with patch.object(op,'inspeccionar',return_value=dict(state=dict(Status='exited',OOMKilled=True))):
        with pytest.raises(RuntimeError,match='anormal'):op.respaldar('oracle',tmp_path)


def test_validacion_sha(tmp_path):
    p,d=archivo(tmp_path);op.validar_archivo(p,d)
    d['sha256']='0'*64
    with pytest.raises(RuntimeError,match='SHA'):op.validar_archivo(p,d)


@pytest.mark.parametrize('nombre,enlace',[('../fuera',None),('/etc/passwd',None),
    ('enlace','../../etc'),('enlace','/etc/passwd')])
def test_rechaza_traversal_y_enlaces_externos(tmp_path,nombre,enlace):
    p,d=archivo(tmp_path,nombre,enlace)
    with pytest.raises(RuntimeError):op.validar_archivo(p,d)


def test_admite_enlace_interno_de_oracle(tmp_path):
    p,d=archivo(tmp_path,'spfile','/opt/oracle/oradata/dbconfig/FREE/spfileFREE.ora')
    op.validar_archivo(p,d)


@pytest.mark.parametrize('destino',['','host:relativo','-host:/backup','host:/a/../b','host:/a;comando'])
def test_destino_externo_invalido(destino):
    with pytest.raises(RuntimeError):op.comprobar_destino(destino)


def test_sin_destino_externo_no_detiene_oracle(tmp_path):
    config=tmp_path/'config.json';config.write_text(json.dumps(dict(destino_ssh='')))
    with patch.object(op,'docker') as d:
        with pytest.raises(RuntimeError):op.programado(config)
        d.assert_not_called()


def test_siempre_reinicia_oracle_si_falla_la_copia_programada(tmp_path):
    config=tmp_path/'config.json'
    config.write_text(json.dumps(dict(destino_ssh='cuenta@otro:/respaldo',directorio=str(tmp_path/'copias'))))
    with patch.object(op.shutil,'which',return_value='/usr/bin/rsync'), \
         patch.object(op,'inspeccionar',return_value=dict(state=dict(Running=True))), \
         patch.object(op,'respaldar',side_effect=RuntimeError('sin espacio')), \
         patch.object(op,'esperar_pdb'),patch.object(op,'docker') as d:
        with pytest.raises(RuntimeError,match='sin espacio'):op.programado(config)
        assert d.call_args_list[0].args==('stop','--time','120',op.DEFAULT_CONTAINER)
        assert d.call_args_list[-1].args==('start',op.DEFAULT_CONTAINER)


def test_restaurar_no_toca_docker_si_falla_sha(tmp_path):
    p,datos=archivo(tmp_path);datos['sha256']='0'*64
    Path(str(p)+'.json').write_text(json.dumps(datos))
    with patch.object(op,'docker') as d:
        with pytest.raises(RuntimeError,match='SHA'):op.restaurar(p,tmp_path/'resultado.json',1)
        d.assert_not_called()


def test_espera_pdb_exige_apertura_read_write():
    with patch.object(op,'sql',side_effect=['LISTO|MOUNTED','LISTO|READ WRITE']),patch.object(op.time,'sleep'):
        op.esperar_pdb('prueba',10)
