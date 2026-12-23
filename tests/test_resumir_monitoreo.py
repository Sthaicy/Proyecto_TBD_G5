import importlib.util
import json
from pathlib import Path

import pytest

spec = importlib.util.spec_from_file_location('resumen', Path('scripts/resumir_monitoreo.py'))
resumen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(resumen)


def guardar(tmp_path, nombre='captura.jsonl', horas=('10:00:05', '10:00:17')):
    ruta = tmp_path/nombre
    filas = [dict(fecha_utc=f'2026-12-23T{hora}+00:00', intervalo_segundos=intervalo,
        cpu_porcentaje=cpu, memoria_usada_porcentaje=30,
        almacenamiento=dict(usado_porcentaje=60, libre_bytes=1000), error_docker=error)
        for hora, intervalo, cpu, error in zip(horas, (5, 10), (10, 40), (None, 'sin Docker'))]
    ruta.write_text(''.join(json.dumps(f)+'\n' for f in filas))
    return ruta


def test_resumen_pondera_cpu_y_distingue_huecos(tmp_path):
    r = resumen.resumir(guardar(tmp_path))
    assert r['cpu_porcentaje']['media_muestras'] == 25
    assert r['cpu_porcentaje']['media_ponderada_intervalos'] == 30
    assert r['segundos_muestreados'] == 15
    assert r['segundos_no_muestreados_entre_registros'] == 2
    assert r['muestras_con_error_docker'] == 1


@pytest.mark.parametrize('contenido', ['', '{}\n', '{no json}\n'])
def test_no_acepta_capturas_vacias_o_incompletas(tmp_path, contenido):
    ruta = tmp_path/'mala.jsonl'; ruta.write_text(contenido)
    with pytest.raises(ValueError): resumen.resumir(ruta)


def test_no_confunde_sesiones_desordenadas_con_captura_continua(tmp_path):
    with pytest.raises(ValueError, match='fuera de orden'):
        resumen.resumir(guardar(tmp_path, horas=('10:00:17', '10:00:05')))


def test_no_admite_fases_solapadas(tmp_path):
    a = guardar(tmp_path, 'reposo.jsonl')
    b = guardar(tmp_path, 'carga.jsonl')
    with pytest.raises(ValueError, match='sin solaparse'):
        resumen.informe(dict(reposo=a, carga=b))
