#!/usr/bin/env python3
"""Diagnóstico de lectura en la VM; no configura NSG, puertos ni servicios."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import sys
from operacion_oracle import inspeccionar, guardar_json, DEFAULT_CONTAINER


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--salida',type=Path,required=True)
    a=p.parse_args();info=inspeccionar(DEFAULT_CONTAINER)
    ports=json.loads(subprocess.check_output(['docker','inspect','--format','{{json .NetworkSettings.Ports}}',DEFAULT_CONTAINER],text=True))
    publicados=[v for values in ports.values() if values for v in values]
    local=bool(publicados) and all(v['HostIp'] in ('127.0.0.1','::1') for v in publicados)
    ssh=subprocess.run(['sshd','-T'],capture_output=True,text=True)
    relevantes={x.split()[0]:' '.join(x.split()[1:]) for x in ssh.stdout.splitlines()
                if x.split() and x.split()[0] in ('passwordauthentication','pubkeyauthentication','permitrootlogin')}
    datos=dict(fecha_utc=datetime.now(timezone.utc).isoformat(),oracle_estado=info['state']['Status'],
        oracle_health=info['state'].get('Health',{}).get('Status','no_disponible'),
        imagen=info['image'],puertos_oracle=publicados,oracle_solo_loopback=local,
        ssh_configuracion=relevantes,sshd_verificado=ssh.returncode==0,
        azure_nsg='PENDIENTE: verificar desde Azure y un origen externo',
        listeners=subprocess.run(['ss','-lnt'],capture_output=True,text=True).stdout)
    guardar_json(a.salida,datos)
    print('Oracle publicado solo en loopback:',local)
    print('Diagnóstico guardado. NSG y prueba externa requieren comprobación adicional.')
    return 0 if local else 1


if __name__=='__main__':raise SystemExit(main())
