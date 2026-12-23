"""Exportación local de indicadores existentes; no instala objetos ni escribe en Oracle.

Desde la raíz: python -m web.backend.evidencias_estaciones --help
Utiliza la cuenta técnica configurada en web/.env, igual que el backend.
"""
import argparse
from datetime import date, datetime, timezone
from decimal import Decimal
import json
import os
from pathlib import Path
import sys

from fastapi import HTTPException

from . import db
from .diagnostics import describe_error
from .indicadores_estaciones import consultar_indicadores, periodo


def serializar(valor):
    if isinstance(valor, (date, datetime)):
        return valor.isoformat()
    if isinstance(valor, Decimal):
        return str(valor)  # Conserva la precisión del valor recibido de Oracle.
    raise TypeError(f'Tipo no serializable: {type(valor).__name__}')


def preparar_evidencia(datos, filtros):
    """No certifica la realidad del inventario: conserva las anomalías observadas."""
    campos = ('apertura', 'inicial_periodo', 'recibido', 'ajustes', 'vendido', 'cierre')
    errores_balance = []
    for tanque in datos['tanques']:
        v = {k: Decimal(str(tanque[k])) for k in campos}
        diferencia = v['cierre'] - (v['apertura'] + v['inicial_periodo'] + v['recibido']
                                  + v['ajustes'] - v['vendido'])
        if abs(diferencia) > Decimal('0.000001'):
            errores_balance.append(tanque['id_tanque'])
    advertencias = []
    fuera = [t['id_tanque'] for t in datos['tanques'] if t['fuera_rango']]
    if fuera:
        advertencias.append('Hay saldos teóricos negativos o mayores a la capacidad; revisar los datos.')
    if not datos['volumen']:
        advertencias.append('Sin despachos en la selección; no representa una falla de conexión.')
    if not datos['conciliacion']:
        advertencias.append('Sin mediciones en la selección; no se puede afirmar conciliación física.')
    return dict(
        version=1, fecha_utc=datetime.now(timezone.utc).isoformat(),
        origen='Oracle consultado mediante la configuración privada del backend',
        zona_horaria='America/La_Paz', filtros=filtros,
        alcance='Tres indicadores de estaciones; operaciones DESPACHADA y corte exclusivo.',
        controles=dict(tanques_fuera_rango=fuera, balances_inconsistentes=errores_balance),
        advertencias=advertencias, resultados=datos)


def guardar_nuevo(salida, datos):
    salida.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    contenido = json.dumps(datos, default=serializar, ensure_ascii=False, indent=2) + '\n'
    # No sobrescribe otras evidencias ni un archivo privado elegido por error.
    fd = os.open(salida, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, 'w', encoding='utf-8') as archivo:
        archivo.write(contenido)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--desde', required=True, type=date.fromisoformat)
    parser.add_argument('--hasta', required=True, type=date.fromisoformat)
    parser.add_argument('--estacion', type=int)
    parser.add_argument('--combustible', type=int)
    parser.add_argument('--salida', type=Path, required=True)
    args = parser.parse_args()
    for nombre in ('estacion', 'combustible'):
        if getattr(args, nombre) is not None and getattr(args, nombre) <= 0:
            parser.error(f'--{nombre} debe ser positivo.')
    if args.salida.exists():
        parser.error('La salida ya existe; elige otro nombre.')
    try:
        periodo(args.desde, args.hasta)  # Rechaza filtros inválidos antes de abrir Oracle.
        db.connect_pool()
        datos = consultar_indicadores(args.desde, args.hasta, args.estacion, args.combustible)
        evidencia = preparar_evidencia(datos, dict(desde=args.desde, hasta=args.hasta,
            estacion=args.estacion, combustible=args.combustible))
        guardar_nuevo(args.salida, evidencia)
        print(f'Evidencia de solo lectura guardada: {args.salida}')
        for aviso in evidencia['advertencias']:
            print('Observación:', aviso)
        return 1 if evidencia['controles']['balances_inconsistentes'] else 0
    except HTTPException as exc:
        print(exc.detail, file=sys.stderr)
    except (OSError, ValueError):
        # No imprime DSN, credenciales ni el texto de errores de conexión.
        print('No se pudo generar la evidencia. Revisa configuración y ruta de salida.', file=sys.stderr)
    except Exception as exc:
        code, hint = describe_error(exc)
        print(f'No se pudo consultar Oracle ({code}). {hint}', file=sys.stderr)
    finally:
        if db.pool is not None:
            db.pool.close(force=True)
    return 1


if __name__ == '__main__':
    raise SystemExit(main())
