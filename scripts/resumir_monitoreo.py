#!/usr/bin/env python3
"""Resume capturas JSONL existentes en esta computadora; no conecta con la VM.

Acepta una captura o tres fases: --reposo, --carga y --recuperacion.
No genera carga, no invoca Docker y no suma discos ni interfaces duplicadas.
"""
import argparse
from datetime import datetime, timezone
import json
import math
import os
from pathlib import Path
from statistics import fmean
import sys


def numero(valor, minimo=0, maximo=None):
    if isinstance(valor, bool) or not isinstance(valor, (int, float)) or not math.isfinite(valor):
        raise ValueError('Métrica no numérica o no finita.')
    if valor < minimo or (maximo is not None and valor > maximo):
        raise ValueError('Métrica fuera de rango.')
    return valor


def estadisticas(valores):
    return dict(minimo=min(valores), media_muestras=round(fmean(valores), 4), maximo=max(valores))


def resumir(ruta):
    filas = []
    for n, linea in enumerate(ruta.read_text(encoding='utf-8').splitlines(), 1):
        if not linea.strip():
            continue
        try:
            fila = json.loads(linea)
            fecha = datetime.fromisoformat(fila['fecha_utc'])
            if fecha.utcoffset() is None:
                raise ValueError('Fecha sin zona horaria.')
            intervalo = numero(fila['intervalo_segundos'])
            if intervalo <= 0:
                raise ValueError('Intervalo nulo.')
            cpu = numero(fila['cpu_porcentaje'], maximo=100)
            memoria = numero(fila['memoria_usada_porcentaje'], maximo=100)
            almacen = fila['almacenamiento']
            usado = numero(almacen['usado_porcentaje'], maximo=100)
            libre = numero(almacen['libre_bytes'])
            filas.append((fecha, intervalo, cpu, memoria, usado, libre, fila.get('error_docker')))
        except (ValueError, TypeError, KeyError) as exc:
            raise ValueError(f'{ruta.name}, línea {n}: muestra incompleta o inválida.') from exc
    if not filas:
        raise ValueError(f'{ruta.name}: no contiene muestras.')
    if any(b[0] <= a[0] for a, b in zip(filas, filas[1:])):
        raise ValueError(f'{ruta.name}: fechas repetidas o fuera de orden; separa las sesiones.')
    cpu = estadisticas([f[2] for f in filas])
    cpu['media_ponderada_intervalos'] = round(sum(f[1]*f[2] for f in filas)/sum(f[1] for f in filas), 4)
    huecos = sum(max(0, (b[0]-a[0]).total_seconds()-b[1]) for a, b in zip(filas, filas[1:]))
    return dict(archivo=ruta.name, muestras=len(filas), inicio_utc=filas[0][0].isoformat(),
        fin_utc=filas[-1][0].isoformat(), segundos_muestreados=round(sum(f[1] for f in filas), 3),
        segundos_no_muestreados_entre_registros=round(huecos, 3), cpu_porcentaje=cpu,
        memoria_usada_porcentaje=estadisticas([f[3] for f in filas]),
        almacenamiento_usado_porcentaje=estadisticas([f[4] for f in filas]),
        almacenamiento_libre_minimo_bytes=min(f[5] for f in filas),
        muestras_con_error_docker=sum(f[6] is not None for f in filas))


def informe(fases):
    resultados = {nombre: resumir(ruta) for nombre, ruta in fases.items()}
    if len(resultados) > 1:
        valores = list(resultados.values())
        if any(datetime.fromisoformat(b['inicio_utc']) <= datetime.fromisoformat(a['fin_utc'])
               for a, b in zip(valores, valores[1:])):
            raise ValueError('Las fases deben estar en orden: reposo, carga, recuperación, sin solaparse.')
    return dict(version=1, fecha_utc=datetime.now(timezone.utc).isoformat(), fases=resultados,
        limitaciones=[
            'La carga y su duración deben describirse por separado; este programa no ejecuta operaciones.',
            'Las medias corresponden a muestras; la CPU ponderada solo cubre los intervalos capturados.',
            'Los huecos incluyen el tiempo empleado en capturar Docker; no equivalen a una caída del servicio.',
            'No compara planes SQL ni certifica optimización, concurrencia o disponibilidad.',
            'Las métricas de contenedores, interfaces y discos no se suman a las del anfitrión.'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--captura', type=Path)
    for fase in ('reposo', 'carga', 'recuperacion'):
        parser.add_argument('--'+fase, type=Path)
    parser.add_argument('--salida', type=Path, required=True)
    args = parser.parse_args()
    fases = {n: getattr(args, n) for n in ('reposo', 'carga', 'recuperacion') if getattr(args, n)}
    if args.captura:
        if fases:
            parser.error('--captura no se combina con las fases.')
        fases = {'captura': args.captura}
    elif len(fases) != 3:
        parser.error('Indica --captura o las tres fases completas.')
    try:
        datos = informe(fases)
        args.salida.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        fd = os.open(args.salida, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, 'w', encoding='utf-8') as archivo:
            json.dump(datos, archivo, ensure_ascii=False, indent=2)
            archivo.write('\n')
        print(f'Resumen guardado: {args.salida}')
        return 0
    except (OSError, ValueError) as exc:
        print(f'No se generó el resumen: {exc}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
