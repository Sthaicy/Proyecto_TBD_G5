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


def test_sql_habilita_dbms_output_en_la_pdb_destino():
    # El búfer PL/SQL debe habilitarse después de cambiar de contenedor.
    with patch.object(op,'ejecutar',return_value='TABLA|TRANSACCION|5') as ejecutar:
        assert op.sql('prueba',"BEGIN DBMS_OUTPUT.PUT_LINE('TABLA|TRANSACCION|5'); END;\n/") == 'TABLA|TRANSACCION|5'
    fuente = ejecutar.call_args.args[1]
    cambio = fuente.index('ALTER SESSION SET CONTAINER=FREEPDB1;')
    deshabilitar = fuente.index('SET SERVEROUTPUT OFF')
    habilitar = fuente.index('SET SERVEROUTPUT ON SIZE UNLIMITED')
    assert cambio < deshabilitar < habilitar < fuente.index('BEGIN DBMS_OUTPUT')


def test_referencia_sin_dbms_output_no_acusa_pdb_cerrada():
    with patch.object(op,'sql',return_value='INVALIDOS|0\nRESTRICCIONES|0\nPDB|READ WRITE\nTX|1|2026-11-30|DESPACHADA|5|40'):
        with pytest.raises(RuntimeError,match='DBMS_OUTPUT'):
            op.referencia('prueba')


def test_referencia_conteos_y_muestra():
    with patch.object(op,'sql',return_value='TABLA|TRANSACCION|42\nINVALIDOS|0\nRESTRICCIONES|0\nPDB|READ WRITE\nTX|1|2026-11-30|DESPACHADA|5|40'):
        datos = op.referencia('prueba')
    assert datos['tablas'] == {'TRANSACCION': 42}
    assert datos['pdb'] == 'READ WRITE'
    assert len(datos['muestra_transacciones']) == 1


@pytest.mark.parametrize('falla_arranque',[False,True])
def test_restauracion_red_interna_y_limpieza(tmp_path,falla_arranque):
    p,datos = archivo(tmp_path)
    ref = {'tablas': {'TRANSACCION': 42}, 'pdb': 'READ WRITE'}
    datos.update(volumen_origen='volumen-produccion',hostname='oracle-original',referencia=ref)
    Path(str(p)+'.json').write_text(json.dumps(datos))
    salida = tmp_path/'resultado.json'
    with patch.object(op.subprocess,'run') as run, \
         patch.object(op,'docker') as docker, \
         patch.object(op,'ejecutar') as ejecutar, \
         patch.object(op,'esperar_pdb',side_effect=RuntimeError('falló arranque') if falla_arranque else None), \
         patch.object(op,'referencia',return_value=ref):
        run.return_value.returncode = 1
        if falla_arranque:
            with pytest.raises(RuntimeError,match='falló arranque'):
                op.restaurar(p,salida,1)
        else:
            op.restaurar(p,salida,1)
    informe = json.loads(salida.read_text())
    red = informe['red_prueba']
    contenedor = informe['contenedor_prueba']
    argumentos = ejecutar.call_args.args[0]
    assert argumentos[argumentos.index('--network')+1] == red
    assert '--add-host' not in argumentos
    assert '-p' not in argumentos and '--publish' not in argumentos
    llamadas = [call.args for call in docker.call_args_list]
    assert ('network','create','--internal','--driver','bridge','--label','fuel.proposito=prueba-restauracion',red) in llamadas
    assert llamadas[-3:] == [('stop','--time','120',contenedor),('network','disconnect',red,contenedor),('network','rm',red)]
    assert informe['resultado'] == ('ERROR' if falla_arranque else 'OK')
    if not falla_arranque:
        assert informe['comparacion_referencia'] == 'COINCIDE'
