#!/usr/bin/env python3
"""Métricas nativas Linux y Docker. JSON por muestra, sin credenciales ni SQL."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import shutil
import subprocess
import time


def contadores():
    cpu = [int(x) for x in Path('/proc/stat').read_text().splitlines()[0].split()[1:9]]
    memoria = {}
    for linea in Path('/proc/meminfo').read_text().splitlines():
        k,v,*_ = linea.split()
        memoria[k.rstrip(':')] = int(v)*1024
    redes = {}
    for linea in Path('/proc/net/dev').read_text().splitlines()[2:]:
        nombre, valores = linea.split(':');campos = valores.split()
        if nombre.strip() != 'lo':
            redes[nombre.strip()] = [int(campos[0]),int(campos[8])]
    discos = {}
    for linea in Path('/proc/diskstats').read_text().splitlines():
        x = linea.split()
        if not x[2].startswith(('loop','ram')):
            discos[x[2]] = dict(lecturas=int(x[3]),escrituras=int(x[7]),
                               bytes_leidos=int(x[5])*512,bytes_escritos=int(x[9])*512,ocupado_ms=int(x[12]))
    return dict(cpu=cpu,memoria=memoria,redes=redes,discos=discos)


def muestra(antes, despues, segundos, ruta):
    delta = [b-a for a,b in zip(antes['cpu'],despues['cpu'])]
    cpu = 100*(1-(delta[3]+delta[4])/sum(delta)) if sum(delta)>0 else 0
    mem = despues['memoria']; disco = shutil.disk_usage(ruta)
    redes = {n: dict(rx_bytes_s=(v[0]-antes['redes'][n][0])/segundos,
                     tx_bytes_s=(v[1]-antes['redes'][n][1])/segundos)
             for n,v in despues['redes'].items() if n in antes['redes']}
    io = {n: {k:(v[k]-antes['discos'][n][k])/segundos for k in v}
          for n,v in despues['discos'].items() if n in antes['discos']}
    try:
        p = subprocess.run(['docker','stats','--no-stream','--format','{{json .}}'],
                           capture_output=True,text=True,timeout=15)
        contenedores = [json.loads(x) for x in p.stdout.splitlines()] if p.returncode == 0 else []
        error = None if p.returncode == 0 else 'Docker no accesible con los permisos actuales.'
    except (OSError,subprocess.TimeoutExpired):
        contenedores=[];error='Docker no disponible o excedió 15 segundos.'
    return dict(fecha_utc=datetime.now(timezone.utc).isoformat(),intervalo_segundos=segundos,
        cpu_porcentaje=round(cpu,2),memoria_total_bytes=mem['MemTotal'],
        memoria_disponible_bytes=mem['MemAvailable'],
        memoria_usada_porcentaje=round(100*(1-mem['MemAvailable']/mem['MemTotal']),2),
        almacenamiento=dict(ruta=str(ruta),total_bytes=disco.total,libre_bytes=disco.free,
                            usado_porcentaje=round(100*disco.used/disco.total,2)),
        red=redes,io_por_dispositivo=io,contenedores=contenedores,error_docker=error)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--intervalo',type=float,default=15)
    parser.add_argument('--muestras',type=int,default=4)
    parser.add_argument('--continuo',action='store_true')
    parser.add_argument('--ruta',type=Path,default=Path(__file__).resolve().parent.parent)
    parser.add_argument('--salida',type=Path)
    a=parser.parse_args()
    if a.intervalo<1 or a.muestras<1:parser.error('Intervalo y muestras deben ser positivos (intervalo mínimo: 1 s).')
    if a.salida:a.salida.parent.mkdir(parents=True,exist_ok=True)
    i=0
    while a.continuo or i<a.muestras:
        antes=contadores();inicio=time.monotonic();time.sleep(a.intervalo)
        datos=muestra(antes,contadores(),time.monotonic()-inicio,a.ruta)
        linea=json.dumps(datos,ensure_ascii=False)
        print(linea,flush=True)
        if a.salida:
            with a.salida.open('a') as f:f.write(linea+'\n')
        i+=1


if __name__=='__main__':
    try:main()
    except KeyboardInterrupt:pass
