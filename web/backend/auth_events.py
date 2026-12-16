import os
import re

import oracledb

from . import config


def record(event, username, user_id=None, address=None, user_agent=None):
    schema = os.environ.get('DB_SCHEMA', 'FUEL_APP')
    if not re.fullmatch(r'[A-Z][A-Z0-9_]{0,29}', schema):
        raise ValueError('DB_SCHEMA invalido')
    user = os.getenv('DB_USER')
    password = os.getenv('DB_PASSWORD')
    if not user or not password:
        raise ValueError('Configura DB_USER y DB_PASSWORD en web/.env.')

    conn = oracledb.connect(
        user=user,
        password=password,
        dsn=os.environ.get('DB_DSN', '127.0.0.1:1523/FREEPDB1'),
        tcp_connect_timeout=10,
    )
    try:
        conn.call_timeout = 15000
        with conn.cursor() as cur:
            cur.execute("ALTER SESSION SET TIME_ZONE = '-04:00'")
            cur.execute(
                f'''INSERT INTO {schema}.auth_access_log
                    (event_type, username, id_usuario, remote_address, user_agent, event_at)
                    VALUES (:event, :username, :user_id, :address, :user_agent, LOCALTIMESTAMP)''',
                event=event,
                username=username[:40] if username else None,
                user_id=user_id,
                address=address[:45] if address else None,
                user_agent=user_agent[:400] if user_agent else None,
            )
        conn.commit()
    except BaseException:
        conn.rollback()
        raise
    finally:
        conn.close()
