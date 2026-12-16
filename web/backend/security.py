"""Password format stored in usuario_sistema.password_hash; no demo fallback."""
import hashlib
import hmac
import secrets


def hash_password(password):
    if not 12 <= len(password) <= 128:
        raise ValueError('Usa una contraseña de 12 a 128 caracteres.')
    salt = secrets.token_hex(16)
    digest = hashlib.scrypt(password.encode(), salt=salt.encode(), n=16384, r=8, p=1).hex()
    return f'scrypt${salt}${digest}'


def verify_password(password, encoded):
    try:
        algorithm, salt, expected = encoded.split('$')
        if algorithm != 'scrypt' or len(salt) != 32 or len(expected) != 128 or len(password) > 128:
            return False
        actual = hashlib.scrypt(password.encode(), salt=salt.encode(), n=16384, r=8, p=1).hex()
        return hmac.compare_digest(actual, expected)
    except (ValueError, AttributeError):
        return False


ROLES = {'ADMINISTRADOR': 'administrador', 'OPERADOR_ESTACION': 'operador',
         'OPERADOR': 'operador', 'AUDITOR': 'supervisor', 'SUPERVISOR': 'supervisor',
         'ANALISTA': 'analista'}


def rol_aplicacion(nombre):
    clave = str(nombre or '').strip().upper().replace('-', '_').replace(' ', '_')
    return ROLES.get(clave)
TRANSITIONS = {'PENDIENTE': ['EN_REVISION', 'CONFIRMADA', 'DESCARTADA'],
               'EN_REVISION': ['CONFIRMADA', 'DESCARTADA'],
               'CONFIRMADA': ['ATENDIDA', 'EN_REVISION'],
               'DESCARTADA': ['EN_REVISION'], 'ATENDIDA': ['EN_REVISION']}
