"""Crear 20 cuentas de prueba sin cambiar operarios ni ventas existentes.
VM: python -m web.backend.crear_operadores_estaciones --dsn 127.0.0.1:1522/FREEPDB1
Solicita claves con getpass; nunca crea usuarios de Oracle ni imprime contrasenas.
"""
import argparse
import getpass
import os
import re
import oracledb
from . import config
from .security import hash_password


def crear_cuentas(conn, password):
    # Validar aun cuando la ejecucion posterior no deba modificar cuentas existentes.
    hash_password(password)
    result = []
    try:
        with conn.cursor() as cur:
            cur.execute("ALTER SESSION SET TIME_ZONE='-04:00'")
            cur.execute('LOCK TABLE usuario_sistema IN EXCLUSIVE MODE NOWAIT')
            cur.execute('''SELECT e.id_estacion,e.codigo_anh,e.nombre,h.id_persona,h.id_rol
                FROM estacion_servicio e JOIN usuario_sistema h
                  ON h.id_estacion=e.id_estacion
                 AND h.username='historico.op.'||SUBSTR(e.codigo_anh,-3)||'.1'
                JOIN rol r ON r.id_rol=h.id_rol AND r.nombre IN ('OPERADOR_ESTACION','OPERADOR')
                WHERE REGEXP_LIKE(e.codigo_anh,'^ANH-FICT-(00[1-9]|01[0-9]|020)$')
                ORDER BY e.codigo_anh''')
            stations = cur.fetchall()
            if len(stations) != 20 or len({row[1] for row in stations}) != 20:
                raise ValueError('Se requieren las 20 estaciones y el primer operario historico de cada una.')
            for station, code, name, person, role in stations:
                username = 'operador.est.' + code[-3:]
                cur.execute('SELECT id_persona,id_rol,id_estacion,estado FROM usuario_sistema WHERE username=:usuario',usuario=username)
                existing = cur.fetchone()
                if existing:
                    if tuple(existing) != (person, role, station, 'ACTIVO'):
                        raise ValueError(f'{username} ya existe con otra asignacion o estado; no se cambia automaticamente.')
                    action = 'conservada'
                else:
                    cur.execute('''INSERT INTO usuario_sistema(id_persona,id_rol,id_estacion,username,password_hash,estado,fecha_creacion)
                        VALUES(:persona,:rol,:estacion,:usuario,:clave,'ACTIVO',CURRENT_DATE)''',
                        persona=person,rol=role,estacion=station,usuario=username,clave=hash_password(password))
                    action = 'creada'
                result.append((username,code,name,action))
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dsn',default=os.getenv('DB_DSN','127.0.0.1:1522/FREEPDB1'))
    args=parser.parse_args()
    owner=os.getenv('DB_SCHEMA','FUEL_APP').upper()
    if not re.fullmatch(r'[A-Z][A-Z0-9_]{0,29}',owner):
        raise SystemExit('Esquema invalido.')
    owner_password=getpass.getpass(f'Contrasena Oracle de {owner}: ')
    password=getpass.getpass('Contrasena web de prueba comun para las 20 cuentas (12-128 caracteres): ')
    if password != getpass.getpass('Repite la contrasena web: '):
        raise SystemExit('Las contrasenas no coinciden; no se cambio nada.')
    with oracledb.connect(user=owner,password=owner_password,dsn=args.dsn,tcp_connect_timeout=10) as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT SYS_CONTEXT('USERENV','CON_NAME') FROM dual")
            if cur.fetchone()[0] != 'FREEPDB1':
                raise SystemExit('Se requiere FREEPDB1.')
        for row in crear_cuentas(conn,password):
            print(' | '.join(row))
    print('Finalizado. No se modificaron los operarios historicos, transacciones ni claves de cuentas existentes.')


if __name__=='__main__':
    main()
