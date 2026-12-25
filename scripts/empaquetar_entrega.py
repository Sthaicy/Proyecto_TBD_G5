#!/usr/bin/env python3
"""Empaqueta el proyecto o los servicios web sin credenciales ni datos de Oracle."""
import argparse
import hashlib
from pathlib import Path
import tarfile


ROOT = Path(__file__).resolve().parents[1]
PERFILES = {
    'entrega': (
        'sql', 'Datos_Oficiales', 'web', 'scripts', 'tests', 'documentacion',
        'deploy', 'Diagramas', 'Informes', 'README.md', 'docker-compose.yml',
        'compose.azure.yml', 'compose.web.yml', '.dockerignore', '.gitignore',
        '.env.example',
    ),
    # Oracle y su configuración se conservan en la VM de destino.
    'despliegue': (
        'web', 'sql', 'scripts', 'deploy', 'compose.azure.yml', '.dockerignore',
    ),
}
EXCLUIDOS = {
    '.git', '.venv', '__pycache__', '.pytest_cache', 'backups', 'evidencias',
    'node_modules',
}
PERSONALES = {
    'flujo_alertas.md', 'revision_modelo.md', 'operacion_infraestructura.md',
    'aporte_sthaicy_informe.md',
}
EXTENSIONES_PRIVADAS = {'.pem', '.key', '.pyc', '.log', '.trc', '.dmp', '.dbf', '.tar', '.gz', '.zip'}


def incluir(path, root):
    rel = path.relative_to(root)
    if set(rel.parts) & EXCLUIDOS or path.name in PERSONALES:
        return False
    if any(part.startswith('.env') and part != '.env.example' for part in rel.parts):
        return False
    if path.suffix.lower() in EXTENSIONES_PRIVADAS:
        return False
    # No seguir enlaces a archivos o directorios externos al proyecto.
    return not any((root / Path(*rel.parts[:n])).is_symlink()
                   for n in range(1, len(rel.parts) + 1))


def empaquetar(salida, perfil='entrega', root=ROOT):
    salida = Path(salida).resolve()
    root = Path(root).resolve()
    entradas = PERFILES[perfil]
    faltantes = [name for name in entradas if not (root / name).exists()]
    if faltantes:
        raise ValueError('Faltan entradas del paquete: ' + ', '.join(faltantes))
    comprobante = Path(str(salida) + '.sha256')
    if salida.exists() or comprobante.exists():
        raise ValueError('El destino o su comprobante ya existe; elige otro nombre.')
    if not salida.parent.is_dir():
        raise ValueError('El directorio de salida no existe.')

    try:
        with tarfile.open(salida, 'x:gz') as tar:
            for entrada in entradas:
                base = root / entrada
                paths = [base, *sorted(base.rglob('*'))] if base.is_dir() else [base]
                for path in paths:
                    if incluir(path, root):
                        tar.add(path, arcname=str(path.relative_to(root)), recursive=False)
        with salida.open('rb') as stream:
            checksum = hashlib.file_digest(stream, 'sha256').hexdigest()
        comprobante.write_text(checksum + '  ' + salida.name + '\n')
    except Exception:
        salida.unlink(missing_ok=True)
        raise
    return salida


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--perfil', choices=PERFILES, default='entrega')
    parser.add_argument('--salida', type=Path, default=Path('/tmp/tbd-entrega.tar.gz'))
    args = parser.parse_args()
    try:
        salida = empaquetar(args.salida, args.perfil)
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    print('Paquete creado:', salida)
    print('Perfil:', args.perfil)
    print('Comprobante:', str(salida) + '.sha256')


if __name__ == '__main__':
    main()
