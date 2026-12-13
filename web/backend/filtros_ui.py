from . import db
from .admin import MODULOS


# Catálogo territorial nacional. Un departamento sin municipios cargados sigue siendo seleccionable.
DEPARTAMENTOS = ('Beni', 'Chuquisaca', 'Cochabamba', 'La Paz', 'Oruro', 'Pando', 'Potosí', 'Santa Cruz', 'Tarija')


def opciones_filtros(conn, rol):
    def nombres(sql):
        return [fila['nombre'] for fila in db.rows(conn, sql)]

    opciones = {}
    if rol in ('administrador', 'operador'):
        opciones['combustible'] = nombres('SELECT nombre FROM combustible ORDER BY nombre')
        opciones['categoria'] = nombres('SELECT nombre FROM tipo_vehiculo ORDER BY nombre')
    if rol in ('administrador', 'supervisor'):
        opciones['tipo'] = nombres('SELECT codigo nombre FROM tipo_regla ORDER BY codigo')
        opciones['departamento'] = DEPARTAMENTOS
        opciones['municipio'] = db.rows(conn, '''SELECT m.nombre,d.nombre departamento
            FROM municipio m JOIN departamento d ON d.id_departamento=m.id_departamento ORDER BY m.nombre''')
    if rol == 'administrador':
        opciones['estado'] = nombres('SELECT DISTINCT estado nombre FROM transaccion ORDER BY estado')
        sql = MODULOS['auditoria'][0]
        for campo in ('objeto', 'operacion'):
            opciones[campo] = nombres(f'SELECT DISTINCT {campo} nombre FROM ({sql}) ORDER BY nombre')
    return opciones
