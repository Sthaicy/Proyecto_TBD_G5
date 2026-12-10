from types import SimpleNamespace
import unittest
from web.backend.diagnostics import describe_error


class DiagnosticsTests(unittest.TestCase):
    def test_classification_hides_original_messages(self):
        cases = [
            ('DPY-6005', 'Connection refused: secret-password', 'Conexión rechazada'),
            ('DPY-6005', 'timed out: secret-password', 'Tiempo de conexión agotado'),
            ('ORA-01017', 'secret-password', 'contraseña Oracle incorrectos'),
            ('ORA-00942', 'secret-password', 'Faltan permisos'),
            ('ORA-28000', 'secret-password', 'bloqueada'),
        ]
        for code, message, expected in cases:
            with self.subTest(code=code, message=message):
                exc = Exception(SimpleNamespace(full_code=code, code=0, message=message))
                actual, hint = describe_error(exc)
                self.assertEqual(actual, code)
                self.assertIn(expected, hint)
                self.assertNotIn('secret-password', actual + hint)

    def test_unknown_error_hides_message(self):
        code, hint = describe_error(ValueError('secret-password'))
        self.assertEqual(code, 'CONEXION')
        self.assertNotIn('secret-password', code + hint)
