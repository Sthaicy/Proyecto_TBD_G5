"""Diagnósticos de conexión sin publicar mensajes que puedan contener secretos."""
import re


def describe_error(exc):
    error = exc.args[0] if exc.args else None
    full_code = getattr(error, 'full_code', '')
    if not isinstance(full_code, str) or not re.fullmatch(r'(?:ORA|DPY|DPI)-\d+', full_code):
        number = getattr(error, 'code', 0)
        full_code = f'ORA-{number:05d}' if isinstance(number, int) and number > 0 else 'CONEXION'
    # Examine messages only to classify the failure; never return/log their contents.
    text = str(exc).lower()
    if 'connection refused' in text or 'errno 111' in text or 'winerror 10061' in text:
        hint = 'Conexión rechazada: comprueba que el túnel SSH esté abierto y que Oracle esté encendido en Azure.'
    elif 'timed out' in text or 'timeout' in text or full_code in ('DPY-4005', 'DPY-4024'):
        hint = 'Tiempo de conexión agotado: comprueba el túnel SSH, la VM y el estado de Oracle.'
    elif full_code == 'ORA-01017':
        hint = 'Usuario o contraseña Oracle incorrectos: revisa DB_USER y DB_PASSWORD en web/.env.'
    elif full_code in ('ORA-28000', 'ORA-28001'):
        hint = 'La cuenta Oracle está bloqueada o su contraseña expiró; debe revisarla el administrador.'
    elif full_code in ('ORA-06550', 'ORA-04063', 'ORA-04043', 'ORA-06508'):
        hint = 'Falta instalar o compilar el motor/procedimientos Oracle. Aplica sql/reinstalar_logica.sql como FUEL_APP y revisa USER_ERRORS.'
    elif full_code in ('ORA-00942', 'ORA-01031'):
        hint = 'Faltan permisos o tablas del esquema: revisa los permisos de FUEL_WEB sobre FUEL_APP. Comprueba sql/verificar_sistema.sql y reinstala los permisos con sql/03_permisos_web.sql.'
    elif full_code == 'ORA-00904':
        hint = 'Faltan columnas o la consulta no corresponde al esquema instalado. Compara el esquema con sql/01_schema.sql y la versión del backend; reinstalar la lógica no añade columnas.'
    elif full_code in ('DPY-6001', 'ORA-12514'):
        hint = 'El servicio Oracle no está disponible: comprueba FREEPDB1 y que esté abierto.'
    else:
        hint = 'No se pudo consultar Oracle. Revisa el túnel SSH, web/.env, permisos y esquema.'
    return full_code, hint
