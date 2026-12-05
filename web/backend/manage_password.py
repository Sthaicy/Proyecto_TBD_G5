"""Run interactively: python -m web.backend.manage_password existing.username
Uses owner credentials prompted independently of the runtime DB account.
"""
import getpass
import os
import sys
import oracledb
from .security import hash_password
from . import config


def main():
    if len(sys.argv) != 2:
        raise SystemExit('Uso: python -m web.backend.manage_password usuario_existente')
    username = sys.argv[1]
    owner = os.getenv('DB_SCHEMA', 'FUEL_APP')
    owner_password = getpass.getpass(f'Contraseña Oracle de {owner}: ')
    password = getpass.getpass('Nueva contraseña web (12-128 caracteres): ')
    if password != getpass.getpass('Repite la nueva contraseña web: '):
        raise SystemExit('Las contraseñas no coinciden.')
    encoded = hash_password(password)
    with oracledb.connect(user=owner, password=owner_password,
            dsn=os.getenv('DB_DSN', '127.0.0.1:1523/FREEPDB1'), tcp_connect_timeout=10) as conn:
        with conn.cursor() as cur:
            cur.execute('''UPDATE usuario_sistema SET password_hash=:hash
                WHERE username=:username AND estado='ACTIVO' ''', hash=encoded, username=username)
            if cur.rowcount != 1:
                conn.rollback()
                raise SystemExit('No existe exactamente una cuenta activa con ese usuario. No se cambió nada.')
        conn.commit()
    print('Contraseña web actualizada. No se cambió el rol ni la contraseña de Oracle.')


if __name__ == '__main__':
    main()
