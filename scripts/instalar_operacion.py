#!/usr/bin/env python3
"""Instala unidades en la VM. El respaldo automático se activa expresamente."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
from operacion_oracle import ROOT, comprobar_destino

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--activar-respaldos',action='store_true')
a=p.parse_args()
if os.geteuid()!=0:p.error('Ejecutar con sudo en la VM.')
config=Path('/etc/fuel-operacion.json')
if not config.exists():
    shutil.copyfile(ROOT/'deploy/operacion.example.json',config);config.chmod(0o600)
if a.activar_respaldos:
    cfg=json.loads(config.read_text());comprobar_destino(cfg.get('destino_ssh',''))
    if not shutil.which('rsync'):p.error('Instalar rsync antes de activar los respaldos.')
destino=Path('/opt/fuel-operacion')
destino.mkdir(mode=0o755,exist_ok=True)
for nombre in ('operacion_oracle.py','monitorear_infraestructura.py'):
    archivo=destino/nombre
    shutil.copyfile(ROOT/'scripts'/nombre,archivo)
    archivo.chmod(0o644);os.chown(archivo,0,0)
datos_docker=subprocess.check_output(['docker','info','--format','{{.DockerRootDir}}'],text=True).strip()
for fuente in (ROOT/'deploy/systemd').iterdir():
    contenido=fuente.read_text().replace('@DATA@',datos_docker)
    Path('/etc/systemd/system',fuente.name).write_text(contenido)
subprocess.run(['systemctl','daemon-reload'],check=True)
subprocess.run(['systemctl','enable','--now','fuel-monitor.service'],check=True)
if a.activar_respaldos:
    subprocess.run(['systemctl','enable','--now','fuel-backup.timer'],check=True)
print('Monitoreo instalado. Timer de respaldo:', 'activado' if a.activar_respaldos else 'no activado por este comando')
