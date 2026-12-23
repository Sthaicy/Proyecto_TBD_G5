"""Crea las cuatro cuentas web solo en una instalación nueva, sin claves predeterminadas."""
import getpass
import os

import oracledb

from . import config
from .security import hash_password


ACCOUNTS = (
    ('admin.prueba', 'ADMINISTRADOR'),
    ('analista.prueba', 'ANALISTA'),
    ('auditor.demo', 'AUDITOR'),
    ('operador.cbba', 'OPERADOR_ESTACION'),
)


def create_accounts(conn, passwords):
    """Una sola transacción; nunca reemplaza personas, usuarios o contraseñas existentes."""
    if set(passwords) != {name for name, _ in ACCOUNTS}:
        raise ValueError('Se requieren contraseñas para las cuatro cuentas.')
    try:
        with conn.cursor() as cur:
            cur.execute('LOCK TABLE usuario_sistema IN EXCLUSIVE MODE NOWAIT')
            cur.execute('SELECT COUNT(*) FROM usuario_sistema')
            if cur.fetchone()[0] != 0:
                raise ValueError('Ya existen cuentas web. No se cambió ninguna cuenta ni contraseña.')
            # Comprobar todas las claves antes de insertar la primera cuenta.
            encoded = {name: hash_password(passwords[name]) for name, _ in ACCOUNTS}
            for name, role in ACCOUNTS:
                cur.execute('''MERGE INTO rol r USING (SELECT :nombre nombre FROM dual) s
                    ON (r.nombre=s.nombre) WHEN NOT MATCHED THEN
                    INSERT(nombre,descripcion) VALUES(s.nombre,'Perfil web de demostración')''', nombre=role)
                cur.execute('''INSERT INTO persona(ci,nombres,apellidos)
                    VALUES(:ci,'Cuenta sintética',:nombre)''', ci='WEB-'+name, nombre=name)
                cur.execute('''INSERT INTO usuario_sistema
                    (id_persona,id_rol,username,password_hash,estado,fecha_creacion)
                    SELECT p.id_persona,r.id_rol,:nombre,:clave,'ACTIVO',DATE '2026-05-25'
                    FROM persona p CROSS JOIN rol r WHERE p.ci=:ci AND r.nombre=:rol''',
                    nombre=name, clave=encoded[name], ci='WEB-'+name, rol=role)
                if cur.rowcount != 1:
                    raise ValueError('No se pudo crear exactamente una cuenta; se revierte la preparación.')
        conn.commit()
    except Exception:
        conn.rollback()
        raise


def main():
    owner = os.getenv('DB_SCHEMA', 'FUEL_APP').upper()
    if owner != 'FUEL_APP':
        raise SystemExit('Este comando inicializa FUEL_APP; no usar con otro esquema.')
    owner_password = getpass.getpass('Contraseña Oracle de FUEL_APP: ')
    with oracledb.connect(user=owner, password=owner_password,
            dsn=os.getenv('DB_DSN', '127.0.0.1:1523/FREEPDB1'), tcp_connect_timeout=10) as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT SYS_CONTEXT('USERENV','CON_NAME') FROM dual")
            if cur.fetchone()[0] != 'FREEPDB1':
                raise SystemExit('Se requiere FREEPDB1.')
            cur.execute('SELECT COUNT(*) FROM usuario_sistema')
            if cur.fetchone()[0] != 0:
                raise SystemExit('Ya existen cuentas web. No necesitas inicializarlas ni cambiar sus claves.')
        passwords = {}
        for name, _ in ACCOUNTS:
            password = getpass.getpass(f'Nueva contraseña web de {name} (12-128 caracteres): ')
            if not 12 <= len(password) <= 128:
                raise SystemExit('Se requieren de 12 a 128 caracteres. No se creó ninguna cuenta.')
            if password != getpass.getpass('Repite la contraseña: '):
                raise SystemExit('Las contraseñas no coinciden. No se creó ninguna cuenta.')
            passwords[name] = password
        create_accounts(conn, passwords)
    print('Cuatro cuentas creadas. Fechas y personas sintéticas para el historial de laboratorio.')
    print('Cargar Datos_Oficiales/cargar_todo.sql para asignar la estación del operador y el historial.')


if __name__ == '__main__':
    main()
