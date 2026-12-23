"""Desde la raíz: python -m web.run [serve|check|password USUARIO|init-accounts]."""
import argparse
import os
import sys
from .backend import config


def main():
    parser = argparse.ArgumentParser(description='Aplicación local con Oracle remoto por SSH')
    parser.add_argument('action', nargs='?', choices=['serve', 'check', 'password', 'init-accounts'], default='serve')
    parser.add_argument('username', nargs='?')
    args = parser.parse_args()
    if args.action == 'serve':
        import uvicorn
        uvicorn.run('web.backend.main:app', host='127.0.0.1',
                    port=int(os.getenv('WEB_PORT', '8000')), workers=1)
    elif args.action == 'check':
        from .backend import db
        try:
            db.connect_pool()
            with db.connection() as conn:
                row = db.rows(conn, "SELECT SYS_CONTEXT('USERENV','SERVER_HOST') servidor, SYS_CONTEXT('USERENV','CON_NAME') pdb FROM dual")[0]
                # Confirma acceso al esquema, no solo al listener.
                db.rows(conn, 'SELECT event_type,event_at FROM auth_access_log WHERE 1=0')
                db.rows(conn, 'SELECT capacidad_aplicada_lt,id_unidad_capacidad FROM carga_vehicular WHERE 1=0')
                db.rows(conn, 'SELECT id_usuario FROM usuario_sistema WHERE 1=0')
                db.rows(conn, 'SELECT id_transaccion,idempotency_key,idempotency_fingerprint FROM transaccion WHERE 1=0')
                db.rows(conn, 'SELECT id_alerta,id_usuario_responsable FROM alerta WHERE 1=0')
                db.rows(conn, 'SELECT id_alerta FROM alerta_operacion WHERE 1=0')
                db.rows(conn, 'SELECT id_transaccion FROM v_despacho_estacion WHERE 1=0')
                db.rows(conn, 'SELECT id_tanque FROM v_movimiento_tanque WHERE 1=0')
                db.rows(conn, 'SELECT id_evaluacion FROM evaluacion_regla WHERE 1=0')
                for tabla in ('estacion_servicio', 'combustible', 'unidad_medida', 'tanque', 'medicion_tanque',
                              'v_balance_tanque', 'v_conciliacion_tanque'):
                    db.rows(conn, f'SELECT 1 FROM {tabla} WHERE 1=0')
                motor = db.rows(conn, """SELECT status FROM all_objects
                    WHERE owner=:owner AND object_name='EVALUAR_ALERTAS_VENTA'
                    AND object_type='PROCEDURE'""", owner=os.getenv('DB_SCHEMA', 'FUEL_APP').upper())
                if not motor or motor[0]['status'] != 'VALID':
                    print('Conexión accesible, pero falta un motor válido. Ejecuta sql/reinstalar_logica.sql como FUEL_APP sobre el modelo final.', file=sys.stderr)
                    raise SystemExit(1)
                print(f"Conexión correcta. Servidor Oracle: {row['servidor']}; PDB: {row['pdb']}; esquema accesible.")
        except Exception as exc:
            from .backend.diagnostics import describe_error
            code, hint = describe_error(exc)
            print(f'No se pudo validar Oracle ({code}). {hint}', file=sys.stderr)
            raise SystemExit(1)
        finally:
            if db.pool is not None:
                db.pool.close(force=True)
    elif args.action == 'init-accounts':
        from .backend.initialize_accounts import main as initialize_accounts
        initialize_accounts()
    else:
        if not args.username:
            parser.error('Indica el username existente: password usuario')
        from .backend.manage_password import main as set_password
        sys.argv = ['manage_password', args.username]
        set_password()


if __name__ == '__main__':
    main()
