#!/usr/bin/env python3
"""Crea un paquete de código para la VM, sin secretos, datos Oracle ni evidencias."""
import argparse
from pathlib import Path
import tarfile
from operacion_oracle import ROOT, digest

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--salida',type=Path,default=Path('/tmp/tbd-infraestructura.tar.gz'))
a=p.parse_args();salida=a.salida.resolve()
if salida.exists():p.error('El destino ya existe; elegir otro nombre o retirar el paquete anterior.')
permitidos=['sql','Datos_Oficiales','web','scripts','tests','documentacion','deploy','README.md',
            'docker-compose.yml','compose.azure.yml','compose.web.yml','.dockerignore','.gitignore','.env.example']
personales={'flujo_alertas.md','revision_modelo.md','operacion_infraestructura.md','aporte_sthaicy_informe.md'}
excluidos={'.git','.venv','__pycache__','.pytest_cache','backups','evidencias','node_modules'}
with tarfile.open(salida,'w:gz') as tar:
    for entrada in permitidos:
        raiz=ROOT/entrada
        paths=[raiz]+sorted(raiz.rglob('*')) if raiz.is_dir() else [raiz]
        for path in paths:
            rel=path.relative_to(ROOT)
            if path.is_symlink() or set(rel.parts)&excluidos or path.name in personales:continue
            if path.name.startswith('.env') and path.name!='.env.example':continue
            if path.suffix.lower() in {'.pem','.key','.pyc','.log','.dmp','.dbf','.tar','.gz','.zip'}:continue
            tar.add(path,arcname=str(rel),recursive=False)
Path(str(salida)+'.sha256').write_text(digest(salida)+'  '+salida.name+'\n')
print('Paquete creado:',salida)
