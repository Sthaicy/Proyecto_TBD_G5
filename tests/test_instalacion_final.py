"""Comprueba el recorrido de instalación y que la preparación no sustituya cuentas."""
from pathlib import Path
import re
from unittest.mock import MagicMock

import pytest

from web.backend.initialize_accounts import ACCOUNTS, create_accounts


ROOT = Path(__file__).resolve().parents[1]


def expand_sql(path, stack=()):
    """SQL*Plus: @@ resuelve respecto al archivo; /workspace es el montaje del proyecto."""
    assert path not in stack, f'Include circular: {path}'
    source = path.read_text()
    chunks = []
    for line in source.splitlines():
        match = re.match(r'^(@@?)(\S+\.sql)\s*$', line)
        if not match:
            chunks.append(line)
            continue
        mode, target = match.groups()
        if target.startswith('/workspace/'):
            child = ROOT / target.removeprefix('/workspace/')
        elif mode == '@@':
            child = path.parent / target
        else:
            child = ROOT / target
        child = child.resolve()
        assert child.is_relative_to(ROOT), f'Include fuera del proyecto: {child}'
        assert child.is_file(), f'Include inexistente: {child}'
        chunks.append(expand_sql(child, (*stack, path)))
    return '\n'.join(chunks)


def test_todas_las_entradas_sql_resuelven_sus_dependencias():
    for path in (ROOT / 'sql').rglob('*.sql'):
        expand_sql(path)
    expand_sql(ROOT / 'Datos_Oficiales/cargar_todo.sql')


def test_instalador_crea_un_modelo_completo_sin_migraciones_ni_borrados():
    source = expand_sql(ROOT / 'sql/instalar_sistema.sql')
    tables = re.findall(r'^CREATE TABLE (\w+)', source, re.M | re.I)
    assert len(tables) == len(set(tables)) == 44
    assert {'alerta_operacion', 'evaluacion_regla', 'auth_access_log'} <= set(tables)
    assert not re.search(r'EXECUTE IMMEDIATE\s+\x27CREATE TABLE', source, re.I)
    assert not re.search(r'^\s*(DROP|TRUNCATE)\s+(TABLE|USER)', source, re.M | re.I)
    assert source.index('CREATE OR REPLACE VIEW v_balance_tanque') < source.index('CREATE OR REPLACE PROCEDURE bloquear_stock_surtidor')
    assert 'preparar_trayectos.sql' not in source


def connection_with_count(count):
    conn = MagicMock()
    cur = conn.cursor.return_value.__enter__.return_value
    cur.fetchone.return_value = (count,)
    cur.rowcount = 1
    return conn, cur


def passwords():
    return {name: 'Clave-Privada-Prueba-2026' for name, _ in ACCOUNTS}


def test_inicializacion_rechaza_cuentas_existentes_sin_escribir():
    conn, cur = connection_with_count(4)
    with pytest.raises(ValueError, match='Ya existen cuentas'):
        create_accounts(conn, passwords())
    assert len(cur.execute.call_args_list) == 2  # Solo bloqueo y lectura de conteo.
    conn.commit.assert_not_called()
    conn.rollback.assert_called_once()


def test_cuatro_cuentas_se_guardan_juntas_sin_claves_en_claro():
    conn, cur = connection_with_count(0)
    create_accounts(conn, passwords())
    calls = [call for call in cur.execute.call_args_list if 'INSERT INTO usuario_sistema' in call.args[0]]
    assert {call.kwargs['nombre'] for call in calls} == {name for name, _ in ACCOUNTS}
    assert all(call.kwargs['clave'] != passwords()[call.kwargs['nombre']] for call in calls)
    conn.commit.assert_called_once()
    conn.rollback.assert_not_called()


def test_error_en_segunda_cuenta_revierte_toda_la_preparacion():
    conn, cur = connection_with_count(0)
    inserted = 0
    def execute(statement, **kwargs):
        nonlocal inserted
        if 'INSERT INTO usuario_sistema' in statement:
            inserted += 1
            if inserted == 2:
                raise RuntimeError('Fallo de almacenamiento')
    cur.execute.side_effect = execute
    with pytest.raises(RuntimeError):
        create_accounts(conn, passwords())
    assert inserted == 2
    conn.commit.assert_not_called()
    conn.rollback.assert_called_once()
