"""Validacion opt-in del comparador SQL, en un propietario temporal de Docker local."""
import os
from pathlib import Path
import secrets
import subprocess

import pytest

ROOT = Path(__file__).resolve().parents[3]
pytestmark = pytest.mark.skipif(
    os.getenv('RENDIMIENTO_TEST_ORACLE') != '1',
    reason='Requiere Docker Oracle local para crear y eliminar un esquema temporal',
)


def sql(source):
    return subprocess.run(
        ['docker', 'exec', '-i', 'fuel-oracle-oficial', 'sqlplus', '-L', '-s', '/', 'as', 'sysdba'],
        input=source, text=True, capture_output=True, timeout=120,
    )


def test_comparador_real_planes_resultados_y_seleccion_vacia():
    # Evitar ejecutar este ensayo mediante un daemon Docker remoto.
    assert not os.getenv('DOCKER_HOST')
    endpoint = subprocess.run(
        ['docker', 'context', 'inspect', '--format', '{{.Endpoints.docker.Host}}'],
        capture_output=True, text=True, check=True,
    ).stdout.strip()
    assert endpoint.startswith('unix://'), 'Usar un contexto Docker local'
    owner = 'TBD_MT_PF_' + secrets.token_hex(4).upper()
    fixture = (ROOT / 'web/backend/tests/fixtures/rendimiento.sql').read_text()
    comparator = (ROOT / 'sql/rendimiento/comparar_ventas.sql').read_text()
    comparator = comparator.replace('CURRENT_SCHEMA=FUEL_APP', 'CURRENT_SCHEMA=' + owner)
    try:
        setup = sql(f'''WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET CONTAINER=FREEPDB1;
CREATE USER {owner} NO AUTHENTICATION DEFAULT TABLESPACE USERS QUOTA 100M ON USERS;
ALTER SESSION SET CURRENT_SCHEMA={owner};
{fixture}
EXIT SUCCESS
''')
        assert setup.returncode == 0, setup.stdout + setup.stderr
        result = sql(comparator)
        assert result.returncode == 0, result.stdout + result.stderr
        assert 'Transacciones en la base: 50000' in result.stdout
        assert 'RESULTADOS_IGUALES: SI; operaciones=6; litros=30.000; monto Bs=177.600' in result.stdout
        assert 'OPTIMIZACION_SQL: COMPARACION COMPLETADA' in result.stdout
        for marker in ['PLAN REAL ANTES', 'PLAN REAL DESPUES', 'A-Rows', 'Buffers']:
            assert marker in result.stdout
        assert result.stdout.count('Ejecuciones medidas=20') == 2
        assert 'ORA-' not in result.stdout
        # Guardar la ejecucion real para inspeccionar los planes sin inventar cifras.
        evidence = Path('/tmp/g5_rendimiento_validacion_local.log')
        evidence.write_text(result.stdout + result.stderr)
        evidence.chmod(0o600)
        empty = sql(comparator.replace("DATE '2026-11-15'", "DATE '2027-01-01'"))
        assert empty.returncode != 0
        assert 'ORA-20963' in empty.stdout
        assert 'COMPARACION COMPLETADA' not in empty.stdout
        counts = sql(f'''SET HEADING OFF FEEDBACK OFF PAGESIZE 0
WHENEVER SQLERROR EXIT FAILURE
ALTER SESSION SET CONTAINER=FREEPDB1;
SELECT 'FILAS|'||COUNT(*) FROM {owner}.transaccion;
EXIT
''')
        assert counts.returncode == 0
        assert 'FILAS|50000' in counts.stdout
    finally:
        cleanup = sql(f'''WHENEVER SQLERROR EXIT FAILURE
ALTER SESSION SET CONTAINER=FREEPDB1;
DROP USER {owner} CASCADE;
EXIT
''')
        assert cleanup.returncode == 0, cleanup.stdout + cleanup.stderr
