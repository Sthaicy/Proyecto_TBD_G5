import os
import re
from contextlib import contextmanager
import oracledb
from . import config  # Carga únicamente web/.env, nunca el .env administrativo.

pool = None


def connect_pool():
    global pool
    if not os.getenv('DB_USER') or not os.getenv('DB_PASSWORD'):
        raise ValueError('Configura DB_USER y DB_PASSWORD en web/.env.')
    schema = os.environ.get('DB_SCHEMA', 'FUEL_APP')
    if not re.fullmatch(r'[A-Z][A-Z0-9_]{0,29}', schema):
        raise ValueError('DB_SCHEMA invalido')
    pool = oracledb.create_pool(user=os.environ['DB_USER'], password=os.environ['DB_PASSWORD'],
        dsn=os.environ.get('DB_DSN', '127.0.0.1:1523/FREEPDB1'), min=0, max=4, increment=1,
        getmode=oracledb.POOL_GETMODE_TIMEDWAIT, wait_timeout=10000,
        tcp_connect_timeout=10)


@contextmanager
def connection():
    with pool.acquire() as conn:
        conn.call_timeout = 15000
        with conn.cursor() as cur:
            cur.execute("ALTER SESSION SET TIME_ZONE = '-04:00'")
            cur.execute('ALTER SESSION SET CURRENT_SCHEMA = ' + os.environ.get('DB_SCHEMA', 'FUEL_APP'))
        try:
            yield conn
        except BaseException:
            conn.rollback()
            raise
        finally:
            conn.rollback()


def rows(conn, sql, **params):
    with conn.cursor() as cur:
        cur.execute(sql, params)
        names = [c[0].lower() for c in cur.description]
        return [dict(zip(names, row)) for row in cur]
