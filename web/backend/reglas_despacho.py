"""El motor vive en Oracle; comparte la transacción de la venta."""
import oracledb


def evaluar(cursor, transaccion):
    generadas = cursor.var(oracledb.NUMBER)
    cursor.callproc('evaluar_alertas_venta', [transaccion, generadas])
    return int(generadas.getvalue() or 0)
