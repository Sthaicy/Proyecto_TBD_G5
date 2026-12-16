#!/usr/bin/env python3
"""Operación administrativa local a la VM. No lee ni imprime archivos .env."""
import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import signal
import subprocess
import sys
import tarfile
import time
import uuid

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CONTAINER = 'fuel-oracle-oficial'


def ejecutar(args, entrada=None, env=None, timeout=None):
    try:
        p = subprocess.run(args, input=entrada, text=True, capture_output=True, env=env, timeout=timeout)
    except subprocess.TimeoutExpired as exc:
        raise RuntimeError(f'{args[0]} excedió el tiempo de espera.') from exc
    if p.returncode:
        # Docker/SSH errors are useful; SQL uses fixed statements, never credentials.
        raise RuntimeError(f'Falló {args[0]}: {(p.stderr or p.stdout)[-1800:]}')
    return p.stdout.strip()


def docker(*args):
    return ejecutar(['docker', *args])


def inspeccionar(contenedor):
    formato = '{"state":{{json .State}},"mounts":{{json .Mounts}},"image":{{json .Image}},"hostname":{{json .Config.Hostname}}}'
    return json.loads(docker('inspect', '--format', formato, contenedor))


def volumen_datos(info):
    candidatos = [m['Name'] for m in info['mounts']
                  if m['Destination'] == '/opt/oracle/oradata' and m['Type'] == 'volume']
    if len(candidatos) != 1:
        raise RuntimeError('No se identificó un único volumen Oracle. No se modificó nada.')
    return candidatos[0]


def guardar_json(path, datos):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    temporal = path.with_name(path.name + '.partial')
    with temporal.open('w', encoding='utf-8') as f:
        os.chmod(temporal, 0o600)
        json.dump(datos, f, indent=2, ensure_ascii=False)
        f.write('\n')
    temporal.replace(path)


@contextmanager
def bloqueo(carpeta):
    carpeta.mkdir(parents=True, exist_ok=True, mode=0o700)
    with (carpeta / '.operacion.lock').open('a') as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError('Hay otra operación de respaldo/restauración en curso.')
        yield


def digest(path):
    h = hashlib.sha256()
    with Path(path).open('rb') as f:
        for bloque in iter(lambda: f.read(1024*1024), b''):
            h.update(bloque)
    return h.hexdigest()


def sql(contenedor, cuerpo):
    fuente = '''SET HEADING OFF
SET FEEDBACK OFF
SET PAGESIZE 0
SET LINESIZE 32767
SET TRIMSPOOL ON
WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET CONTAINER=FREEPDB1;
SET SERVEROUTPUT OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
''' + cuerpo + '\nEXIT SUCCESS\n'
    return ejecutar(['docker','exec','-i',contenedor,'sqlplus','-L','-s','/','as','sysdba'], fuente, timeout=45)



def esperar_pdb(contenedor, segundos=900):
    limite = time.monotonic()+segundos
    while True:
        try:
            salida = sql(contenedor, "SELECT 'LISTO|'||open_mode FROM v$pdbs WHERE name='FREEPDB1';")
            if 'LISTO|READ WRITE' in salida:
                return
        except RuntimeError:
            pass
        if time.monotonic() >= limite:
            raise RuntimeError('FREEPDB1 no quedó disponible dentro del tiempo; revisar el contenedor.')
        time.sleep(5)


def referencia(contenedor):
    salida = sql(contenedor, """
DECLARE n NUMBER;
BEGIN
 FOR t IN (SELECT table_name FROM all_tables WHERE owner='FUEL_APP' ORDER BY table_name) LOOP
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM FUEL_APP."'||t.table_name||'"' INTO n;
  DBMS_OUTPUT.PUT_LINE('TABLA|'||t.table_name||'|'||n);
 END LOOP;
END;
/
SELECT 'INVALIDOS|'||COUNT(*) FROM all_objects WHERE owner='FUEL_APP' AND status='INVALID';
SELECT 'RESTRICCIONES|'||COUNT(*) FROM all_constraints WHERE owner='FUEL_APP' AND (status<>'ENABLED' OR validated<>'VALIDATED');
SELECT 'PDB|'||open_mode FROM v$pdbs WHERE name='FREEPDB1';
SELECT 'TX|'||t.id_transaccion||'|'||TO_CHAR(t.fecha_hora,'YYYY-MM-DD HH24:MI:SS.FF6')||'|'||t.estado_despacho
 ||'|'||(SELECT TO_CHAR(NVL(SUM(d.cantidad),0),'TM9','NLS_NUMERIC_CHARACTERS=''.,''') FROM FUEL_APP.detalle_transaccion d WHERE d.id_transaccion=t.id_transaccion)
 ||'|'||(SELECT TO_CHAR(NVL(SUM(d.monto_bs),0),'TM9','NLS_NUMERIC_CHARACTERS=''.,''') FROM FUEL_APP.detalle_transaccion d WHERE d.id_transaccion=t.id_transaccion)
 FROM (SELECT id_transaccion,fecha_hora,estado_despacho FROM FUEL_APP.transaccion ORDER BY id_transaccion DESC) t WHERE ROWNUM<=5;
""")
    datos = {'tablas': {}, 'muestra_transacciones': []}
    for linea in salida.splitlines():
        campos = linea.strip().split('|')
        if campos[0] == 'TABLA':
            datos['tablas'][campos[1]] = int(campos[2])
        elif campos[0] == 'TX':
            datos['muestra_transacciones'].append(linea.strip())
        elif campos[0] in ('INVALIDOS','RESTRICCIONES'):
            datos[campos[0].lower()] = int(campos[1])
        elif campos[0] == 'PDB':
            datos['pdb'] = campos[1]
    if datos.get('pdb') != 'READ WRITE':
        raise RuntimeError('FREEPDB1 no está disponible en modo READ WRITE.')
    if not datos['tablas']:
        raise RuntimeError('No se recibieron conteos de FUEL_APP. Revisar tablas y DBMS_OUTPUT en FREEPDB1.')
    if datos.get('invalidos') != 0 or datos.get('restricciones') != 0:
        raise RuntimeError('Hay objetos inválidos o restricciones sin validar.')
    return datos


def respaldar(contenedor, carpeta, ref=None):
    info = inspeccionar(contenedor)
    if info['state']['Status'] != 'exited':
        raise RuntimeError('Primero detener Oracle de forma limpia: docker compose stop oracle')
    if info['state'].get('OOMKilled') or info['state'].get('ExitCode') not in (0, 143):
        raise RuntimeError('La última detención fue anormal. Revisar Oracle antes de respaldar.')
    volumen = volumen_datos(info)
    fecha = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')
    nombre = f'oracle_pre_reemplazo_{fecha}_{uuid.uuid4().hex[:6]}.tar.gz'
    archivo = carpeta / nombre
    helper = 'fuel-copia-' + uuid.uuid4().hex[:12]
    try:
        docker('run','--rm','--name',helper,'--pull','never','--network','none','--user','0','--entrypoint','/bin/bash',
        '--mount',f'type=volume,source={volumen},target=/opt/oracle/oradata,readonly',
        '--mount',f'type=bind,source={carpeta},target=/backup',
        '-e',f'TBD_BACKUP_FILE={nombre}',info['image'],'-c',
        'set -eu; umask 077; tar -czf "/backup/$TBD_BACKUP_FILE.partial" -C /opt/oracle/oradata .; '
        'tar -tzf "/backup/$TBD_BACKUP_FILE.partial" >/dev/null; '
        'mv "/backup/$TBD_BACKUP_FILE.partial" "/backup/$TBD_BACKUP_FILE"')
    finally:
        # Detener también el proceso de copia si se interrumpe el cliente Docker.
        subprocess.run(['docker','rm','-f',helper],capture_output=True)
    sha = digest(archivo)
    datos = dict(version=1, archivo=nombre, sha256=sha, fecha_utc=fecha,
                 volumen_origen=volumen, contenedor_origen=contenedor, imagen=info['image'], hostname=info.get('hostname',''))
    if ref is not None:
        datos['referencia'] = ref
    guardar_json(str(archivo)+'.json', datos)
    Path(str(archivo)+'.sha256').write_text(f'{sha}  {nombre}\n')
    os.chmod(str(archivo)+'.sha256', 0o600)
    print(f'Respaldo creado: {archivo}\nImagen exacta: {info["image"]}', flush=True)
    return archivo


def validar_archivo(archivo, datos):
    if datos.get('version') != 1 or datos.get('archivo') != archivo.name or digest(archivo) != datos.get('sha256'):
        raise RuntimeError('El archivo no coincide con su manifiesto SHA-256.')
    if not re.fullmatch(r'sha256:[a-f0-9]{64}', datos.get('imagen','')):
        raise RuntimeError('El manifiesto no indica una imagen exacta válida.')
    # Impide que un archivo alterado extraiga archivos fuera del volumen de prueba.
    with tarfile.open(archivo, 'r:gz') as tar:
        for m in tar:
            if m.name.startswith('/') or '..' in Path(m.name).parts or m.isdev() or m.isfifo():
                raise RuntimeError('El respaldo contiene rutas o tipos de archivo no admitidos.')
            if m.issym() or m.islnk():
                destino = m.linkname
                if destino.startswith('/opt/oracle/oradata/'):
                    destino = destino[len('/opt/oracle/oradata/'):]
                if destino.startswith('/') or '..' in Path(destino).parts:
                    raise RuntimeError('El respaldo contiene un enlace fuera del volumen.')


def restaurar(archivo, salida, espera):
    archivo = archivo.resolve()
    if salida.resolve() in {archivo, Path(str(archivo)+'.json'), Path(str(archivo)+'.sha256')}:
        raise RuntimeError('La evidencia debe guardarse en otro archivo.')
    datos = json.loads(Path(str(archivo)+'.json').read_text())
    validar_archivo(archivo, datos)
    docker('image','inspect',datos['imagen'])  # No descarga ni cambia la versión.
    sufijo = uuid.uuid4().hex[:12]
    volumen = 'fuel-restauracion-' + sufijo
    contenedor = volumen
    red = 'fuel-restauracion-red-' + sufijo
    red_creada = False
    creado = False
    informe = dict(archivo=archivo.name, sha256=datos['sha256'], imagen=datos['imagen'],
                   volumen_prueba=volumen, contenedor_prueba=contenedor, red_prueba=red, resultado='ERROR')
    try:
        # Nombre aleatorio; Docker volume create es idempotente, se comprueba antes.
        existente = subprocess.run(['docker','volume','inspect',volumen],capture_output=True).returncode == 0
        if existente or volumen == datos['volumen_origen']:
            raise RuntimeError('El destino ya existe. No se sobrescribió ningún volumen.')
        docker('volume','create','--label','fuel.proposito=prueba-restauracion',volumen)
        docker('run','--rm','--pull','never','--network','none','--user','0','--entrypoint','/bin/bash',
            '--mount',f'type=volume,source={volumen},target=/opt/oracle/oradata',
            '--mount',f'type=bind,source={archivo.parent},target=/backup,readonly',
            '-e',f'TBD_BACKUP_FILE={archivo.name}',datos['imagen'],'-c',
            'set -eu; tar -xpf "/backup/$TBD_BACKUP_FILE" -C /opt/oracle/oradata')
        # Oracle requiere una IP no loopback para iniciar. La red interna no
        # tiene salida externa y no se publican puertos del contenedor de prueba.
        docker('network','create','--internal','--driver','bridge',
               '--label','fuel.proposito=prueba-restauracion',red)
        red_creada = True
        # La imagen puede restablecer claves administrativas únicamente en la copia.
        hostname = datos.get('hostname') or contenedor
        if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]{0,252}', hostname):
            raise RuntimeError('Hostname no válido en el manifiesto.')
        entorno = dict(os.environ, ORACLE_PWD='Restore'+secrets.token_hex(20))
        ejecutar(['docker','run','-d','--pull','never','--network',red,'--shm-size','1g',
            '--name',contenedor,'--hostname',hostname,
            '--label','fuel.proposito=prueba-restauracion',
            '--mount',f'type=volume,source={volumen},target=/opt/oracle/oradata',
            '-e','ORACLE_PWD',datos['imagen']],env=entorno)
        creado = True
        esperar_pdb(contenedor, espera)
        actual = referencia(contenedor)
        informe['comprobacion'] = actual
        if 'referencia' in datos and actual != datos['referencia']:
            raise RuntimeError('La base abrió, pero los conteos/muestra no coinciden con la referencia del respaldo.')
        informe['comparacion_referencia'] = 'COINCIDE' if 'referencia' in datos else 'SIN_REFERENCIA_PREVIA'
        informe['resultado'] = 'OK'
        print('Restauración abierta y verificada en el contenedor aislado.', flush=True)
    except Exception as exc:
        informe['error'] = str(exc)
        raise
    finally:
        error_detencion = None
        if creado:
            try:
                docker('stop','--time','120',contenedor)
            except RuntimeError as exc:
                error_detencion = exc
                informe['error_detencion'] = str(exc)
                informe['resultado'] = 'ERROR'
        if red_creada and error_detencion is None:
            try:
                if creado:
                    docker('network','disconnect',red,contenedor)
                docker('network','rm',red)
            except RuntimeError as exc:
                informe['error_limpieza_red'] = str(exc)
        informe['fecha_utc'] = datetime.now(timezone.utc).isoformat()
        guardar_json(salida, informe)
        print(f'Evidencia: {salida}. Se conserva el volumen de prueba: {volumen}', flush=True)
        if error_detencion is not None:
            raise error_detencion


def comprobar_destino(destino):
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.@-]*:/[A-Za-z0-9_./-]+', destino or '') or '..' in destino.split('/'):
        raise RuntimeError('Configura destino_ssh como cuenta@servidor:/ruta/absoluta, sin espacios ni rutas relativas.')


def programado(config):
    cfg = json.loads(config.read_text())
    destino = cfg.get('destino_ssh','')
    comprobar_destino(destino)
    if not shutil.which('rsync'):
        raise RuntimeError('Instala rsync y configura la clave SSH de respaldo antes de activar el timer.')
    retencion = int(cfg.get('retencion_dias',14))
    if retencion < 2:
        raise RuntimeError('La retención mínima es de dos días.')
    contenedor = cfg.get('contenedor', DEFAULT_CONTAINER)
    carpeta = Path(cfg.get('directorio',str(ROOT/'backups'))).resolve()
    with bloqueo(carpeta):
        activo = inspeccionar(contenedor)['state']['Running']
        if not activo:
            raise RuntimeError('Oracle ya estaba detenido; el respaldo programado no cambia su estado.')
        try:
            docker('stop','--time','120',contenedor)
            archivo = respaldar(contenedor,carpeta)
        finally:
            docker('start',contenedor)
            esperar_pdb(contenedor)
        # No borra copias remotas. No elimina copias locales si falla la transferencia.
        ejecutar(['rsync','-a','--protect-args','-e','ssh -o BatchMode=yes -o StrictHostKeyChecking=yes','--',
            str(archivo),str(archivo)+'.json',str(archivo)+'.sha256',destino.rstrip('/')+'/'])
        guardar_json(str(archivo)+'.externo.json',dict(destino=destino,transferido_utc=datetime.now(timezone.utc).isoformat()))
        limite = time.time()-retencion*86400
        for anterior in carpeta.glob('oracle_pre_reemplazo_*.tar.gz'):
            if anterior != archivo and anterior.stat().st_mtime<limite and Path(str(anterior)+'.externo.json').exists():
                for extra in ('','.json','.sha256','.externo.json'):
                    Path(str(anterior)+extra).unlink(missing_ok=True)
        print('Copia externa completada y retención local aplicada.')


def interrumpir(signum, frame):
    raise InterruptedError('Operación interrumpida; se ejecuta la recuperación del servicio.')


def main():
    signal.signal(signal.SIGTERM, interrumpir)
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='accion',required=True)
    p = sub.add_parser('respaldo');p.add_argument('--contenedor',default=DEFAULT_CONTAINER)
    p.add_argument('--directorio',type=Path,default=ROOT/'backups');p.add_argument('--referencia',type=Path)
    p = sub.add_parser('referencia');p.add_argument('--contenedor',default=DEFAULT_CONTAINER)
    p.add_argument('--salida',type=Path,required=True)
    p = sub.add_parser('restaurar');p.add_argument('archivo',type=Path)
    p.add_argument('--salida',type=Path,required=True);p.add_argument('--espera',type=int,default=900)
    p = sub.add_parser('backup-programado');p.add_argument('--config',type=Path,required=True)
    p = sub.add_parser('verificar');p.add_argument('--contenedor',default=DEFAULT_CONTAINER)
    p.add_argument('--salida',type=Path,required=True);p.add_argument('--reiniciar',action='store_true')
    args = parser.parse_args()
    try:
        if args.accion == 'respaldo':
            with bloqueo(args.directorio.resolve()):
                ref = json.loads(args.referencia.read_text()) if args.referencia else None
                respaldar(args.contenedor,args.directorio.resolve(),ref)
        elif args.accion == 'referencia':
            guardar_json(args.salida,referencia(args.contenedor))
        elif args.accion == 'restaurar':
            with bloqueo(args.archivo.resolve().parent):
                restaurar(args.archivo,args.salida,args.espera)
        elif args.accion == 'backup-programado':
            programado(args.config)
        else:
            antes = referencia(args.contenedor)
            if args.reiniciar:
                docker('restart','--time','120',args.contenedor)
                esperar_pdb(args.contenedor)
                despues = referencia(args.contenedor)
                resultado = 'COINCIDE' if antes == despues else 'DIFERENCIA'
            else:
                despues = antes;resultado = 'SIN_REINICIO'
            guardar_json(args.salida,dict(antes=antes,despues=despues,resultado=resultado,
                                         fecha_utc=datetime.now(timezone.utc).isoformat()))
            if resultado == 'DIFERENCIA':
                raise RuntimeError('Los registros cambiaron; revisar escrituras concurrentes antes de atribuir pérdida de datos.')
            print('Comprobación guardada:',resultado)
    except (RuntimeError,OSError,ValueError,tarfile.TarError) as exc:
        print(str(exc),file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
