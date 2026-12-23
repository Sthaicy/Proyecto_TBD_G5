#!/usr/bin/env python3
"""Pruebas reales aisladas: python scripts/probar_oracle_local.py [motor|historico].
Usa SOLO el contenedor local fuel-oracle-oficial ya encendido; nunca Azure.
Crea y elimina cuentas temporales. El modo historico genera las 50000 operaciones.
"""
import argparse
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parent.parent
CONTAINER='fuel-oracle-oficial'


def docker_sql(source):
    return subprocess.run(['docker','exec','-i',CONTAINER,'sqlplus','-L','-s','/','as','sysdba'],
                          input=source,text=True,capture_output=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('modo',choices=['motor','historico'],nargs='?',default='motor')
    args=parser.parse_args()
    state=subprocess.run(['docker','inspect','--format','{{.State.Running}}',CONTAINER],capture_output=True,text=True)
    if state.returncode or state.stdout.strip()!='true':
        raise SystemExit('Inicia primero Oracle local y espera a que este healthy. No se usa la nube.')
    sys.path.insert(0,str(ROOT))
    from web.backend.security import hash_password
    token=secrets.token_hex(3).upper();owner='TBD_MT_'+token;runtime='TBD_MW_'+token
    secret='A'+secrets.token_hex(18);temp=Path(tempfile.mkdtemp(prefix='tbd-prueba-'));remote='/tmp/tbd-prueba-'+token
    config=temp/'config.json';status=1
    try:
        for directory in ['sql','Datos_Oficiales']:
            shutil.copytree(ROOT/directory,temp/directory)
        shutil.copytree(ROOT/'web/backend/tests/fixtures',temp/'fixtures')
        for path in temp.rglob('*.sql'):
            path.write_text(path.read_text().replace('FUEL_APP',owner).replace('FUEL_WEB',runtime).replace('/workspace',remote))
        subprocess.run(['docker','exec','--user','0',CONTAINER,'mkdir','-p',remote],check=True)
        subprocess.run(['docker','cp',str(temp)+'/.',CONTAINER+':'+remote],check=True)
        subprocess.run(['docker','exec','--user','0',CONTAINER,'chmod','755',remote],check=True)
        entrada='instalar_sistema.sql' if args.modo=='historico' else '01_schema.sql'
        source=f'''SET ECHO OFF
SET VERIFY OFF
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
ALTER SESSION SET CONTAINER=FREEPDB1;
CREATE USER {owner} IDENTIFIED BY {secret} DEFAULT TABLESPACE USERS QUOTA 512M ON USERS;
GRANT CREATE SESSION,CREATE TABLE,CREATE VIEW,CREATE TRIGGER,CREATE SEQUENCE,CREATE PROCEDURE TO {owner};
CREATE USER {runtime} IDENTIFIED BY {secret};
GRANT CREATE SESSION TO {runtime};
CONNECT {owner}/{secret}@//localhost:1521/FREEPDB1
@{remote}/sql/{entrada}
SET ECHO OFF
'''
        encoded=hash_password('Prueba-Carga-2026')
        if args.modo=='historico':
            for username,role in [('admin.prueba','ADMINISTRADOR'),('analista.prueba','ANALISTA'),('auditor.demo','AUDITOR'),('operador.cbba','OPERADOR_ESTACION')]:
                source+=f"INSERT INTO rol(nombre) VALUES('{role}');\nINSERT INTO persona(ci,nombres,apellidos) VALUES('QA-{username}','Prueba','Carga');\nINSERT INTO usuario_sistema(id_persona,id_rol,username,password_hash,estado,fecha_creacion) VALUES((SELECT id_persona FROM persona WHERE ci='QA-{username}'),(SELECT id_rol FROM rol WHERE nombre='{role}'),'{username}','{encoded}','ACTIVO',CURRENT_DATE);\n"
            source+=f'COMMIT;\n@{remote}/Datos_Oficiales/cargar_todo.sql\n'
        else:
            source+=f'@{remote}/fixtures/base_motor.sql\n@{remote}/sql/reinstalar_logica.sql\n@{remote}/fixtures/demo_motor.sql\n'
        source+='EXIT SUCCESS\n'
        print('Preparando Oracle temporal. El historial completo puede tardar varios minutos.',flush=True)
        result=docker_sql(source)
        log=temp/'resultado.log';log.write_text(result.stdout.replace(secret,'<oculto>')+result.stderr.replace(secret,'<oculto>'));log.chmod(0o600)
        if result.returncode:
            print(log.read_text()[-5000:]);return 1
        config.write_text(json.dumps(dict(owner=owner,runtime=runtime,password=secret,hash=encoded,remote=remote)));config.chmod(0o600)
        variable='HISTORICO_TEST_CONFIG' if args.modo=='historico' else 'MOTOR_TEST_CONFIG'
        test='test_historial_oracle.py' if args.modo=='historico' else 'test_motor_oracle.py'
        env=dict(os.environ,**{variable:str(config),'PYTHONDONTWRITEBYTECODE':'1'})
        status=subprocess.run([sys.executable,'-m','pytest',str(ROOT/'web/backend/tests'/test),
            *([str(ROOT/'web/backend/tests/test_defensa_oracle.py')] if args.modo=='motor' else []),
            '-q','-p','no:cacheprovider'],env=env,cwd=ROOT).returncode
        if status==0 and args.modo=='historico':
            # Verify that the destructive entry can clean an already populated history safely.
            clean=docker_sql(f"WHENEVER SQLERROR EXIT FAILURE ROLLBACK\nCONNECT {owner}/{secret}@//localhost:1521/FREEPDB1\n@{remote}/sql/mantenimiento/vaciar_datos.sql\nDECLARE n NUMBER; BEGIN SELECT COUNT(*) INTO n FROM transaccion; IF n<>0 THEN RAISE_APPLICATION_ERROR(-20850,'Quedaron operaciones'); END IF; SELECT COUNT(*) INTO n FROM usuario_sistema WHERE password_hash='{encoded}'; IF n<>4 THEN RAISE_APPLICATION_ERROR(-20850,'No se conservaron las cuentas'); END IF; END;\n/\nEXIT SUCCESS\n")
            if clean.returncode:
                print(clean.stdout.replace(secret,'<oculto>')[-4000:]);status=1
            else: print('Limpieza del lote poblado y conservacion de contrasenas verificadas.')
        return status
    finally:
        cleanup=docker_sql(f'WHENEVER SQLERROR EXIT FAILURE\nALTER SESSION SET CONTAINER=FREEPDB1;\nDROP USER {runtime} CASCADE;\nDROP USER {owner} CASCADE;\nEXIT SUCCESS\n')
        if cleanup.returncode:
            print('Revisar limpieza de las cuentas temporales:',owner,runtime,file=sys.stderr)
        subprocess.run(['docker','exec','--user','0',CONTAINER,'rm','-rf',remote],check=False)
        shutil.rmtree(temp)

if __name__=='__main__':
    raise SystemExit(main())
