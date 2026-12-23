from datetime import datetime
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Request

from . import db


VIGENCIA = """CASE WHEN vigente_desde>CURRENT_DATE THEN 'PROGRAMADA'
    WHEN vigente_hasta<=CURRENT_DATE THEN 'VENCIDA' ELSE 'VIGENTE' END"""

MODULOS = {
    'estaciones': ("""
        SELECT e.id_estacion id,e.codigo_anh codigo,e.nombre,d.nombre departamento,m.nombre municipio,
            e.direccion,e.latitud,e.longitud,e.estado,
            (SELECT COUNT(*) FROM surtidor s WHERE s.id_estacion=e.id_estacion) surtidores,
            (SELECT LISTAGG(DISTINCT c.nombre, ', ') WITHIN GROUP (ORDER BY c.nombre)
             FROM surtidor s JOIN combustible c ON c.id_combustible=s.id_combustible
             WHERE s.id_estacion=e.id_estacion AND s.estado='ACTIVO') combustible
        FROM estacion_servicio e JOIN municipio m ON m.id_municipio=e.id_municipio
        JOIN departamento d ON d.id_departamento=m.id_departamento
    """, 'nombre,id', 'nombre,codigo,municipio,departamento', 'estado,municipio,departamento,combustible'),
    'vehiculos': ("""
        SELECT v.id_vehiculo id,v.placa,m.nombre marca,f.modelo,COALESCE(v.anio,f.anio_modelo) anio,
            tv.nombre categoria,tu.nombre uso,f.cilindrada_cc cilindrada,f.capacidad_tanque_lt capacidad,
            (SELECT LISTAGG(c.nombre, ', ') WITHIN GROUP (ORDER BY c.nombre)
             FROM vehiculo_combustible vc JOIN combustible c ON c.id_combustible=vc.id_combustible
             WHERE vc.id_vehiculo=v.id_vehiculo) combustible,
            p.nombres||' '||p.apellidos propietario,v.estado,v.color,v.nro_chasis chasis,v.nro_motor motor,
            rr.nro_inscripcion inscripcion,rr.fecha_inicio titular_desde,rr.fecha_fin titular_hasta
        FROM vehiculo v JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
        JOIN marca m ON m.id_marca=f.id_marca JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo
        JOIN tipo_uso tu ON tu.id_tipo_uso=v.id_tipo_uso
        LEFT JOIN registro_ruat rr ON rr.id_vehiculo=v.id_vehiculo AND rr.fecha_inicio<=CURRENT_DATE
            AND (rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE)
        LEFT JOIN persona p ON p.id_persona=rr.id_persona
    """, 'placa,id', 'placa,marca,modelo,propietario', 'categoria,combustible,cilindrada,propietario,estado'),
    'propietarios': ("""
        SELECT p.id_persona id,p.nombres||' '||p.apellidos propietario,p.ci documento,p.telefono,p.email,
            NVL(v.vehiculos,0) vehiculos,v.placas,
            CASE WHEN v.vehiculos>0 THEN 'VIGENTE' ELSE 'SIN_TITULARIDAD_VIGENTE' END estado,
            (SELECT LISTAGG(TO_CHAR(x.cantidad)||' '||x.unidad, ', ') WITHIN GROUP (ORDER BY x.unidad)
             FROM (SELECT t.id_persona,um.simbolo unidad,SUM(dt.cantidad) cantidad
                 FROM transaccion t JOIN detalle_transaccion dt ON dt.id_transaccion=t.id_transaccion
                 JOIN combustible c ON c.id_combustible=dt.id_combustible
                 JOIN unidad_medida um ON um.id_unidad=c.id_unidad
                 WHERE t.estado_despacho='DESPACHADA' AND t.tipo_transaccion='CARGA_VEHICULAR'
                 GROUP BY t.id_persona,um.simbolo) x WHERE x.id_persona=p.id_persona) volumen
        FROM persona p LEFT JOIN (
            SELECT rr.id_persona,COUNT(DISTINCT rr.id_vehiculo) vehiculos,
                LISTAGG(v.placa, ', ' ON OVERFLOW TRUNCATE) WITHIN GROUP (ORDER BY v.placa) placas
            FROM registro_ruat rr JOIN vehiculo v ON v.id_vehiculo=rr.id_vehiculo
            WHERE rr.fecha_inicio<=CURRENT_DATE AND (rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE)
            GROUP BY rr.id_persona
        ) v ON v.id_persona=p.id_persona
        WHERE EXISTS (SELECT 1 FROM registro_ruat rr WHERE rr.id_persona=p.id_persona)
    """, 'propietario,id', 'propietario,documento', ''),
    'auditoria': ("""
        SELECT a.id_auditoria id,a.fecha_hora fecha,u.username usuario,r.nombre rol_actual,
            CASE UPPER(a.tabla) WHEN 'USUARIO_SISTEMA' THEN 'Usuarios'
                WHEN 'REGLA' THEN 'Reglas' WHEN 'PRECIO_COMBUSTIBLE' THEN 'Precios'
                WHEN 'ESTACION_SERVICIO' THEN 'Estaciones' WHEN 'VEHICULO' THEN 'Vehículos'
                WHEN 'ALERTA' THEN 'Alertas' WHEN 'TRANSACCION' THEN 'Abastecimientos'
                ELSE INITCAP(REPLACE(a.tabla,'_',' ')) END objeto,a.tabla tabla_oracle,
            CASE UPPER(a.operacion) WHEN 'INSERT' THEN 'Inserción' WHEN 'UPDATE' THEN 'Actualización'
                WHEN 'DELETE' THEN 'Eliminación' WHEN 'LOGIN' THEN 'Inicio de sesión'
                WHEN 'LOGOUT' THEN 'Cierre de sesión' ELSE a.operacion END operacion,
            a.operacion codigo_operacion,
            a.id_registro registro,a.valor_anterior anterior,a.valor_nuevo nuevo
        FROM auditoria a LEFT JOIN usuario_sistema u ON u.id_usuario=a.id_usuario
        LEFT JOIN rol r ON r.id_rol=u.id_rol
    """, 'fecha DESC,id DESC', 'id,usuario,rol_actual,objeto,tabla_oracle,operacion,codigo_operacion,anterior,nuevo', 'usuario,objeto,operacion'),
    'accesos_web': ("""
        SELECT id_evento id,event_at fecha,username usuario,event_type resultado,
            remote_address direccion
        FROM auth_access_log
    """, 'fecha DESC,id DESC', 'usuario,direccion', 'usuario,resultado'),
    'reglas': (f"""
        SELECT r.id_regla id,r.descripcion,tr.codigo tipo,tr.categoria categoria_regla,
            tp.nombre periodo,tv.nombre alcance,r.valor_limite umbral,tr.unidad_valor unidad,
            r.tipo_limite,r.accion,r.vigente_desde,r.vigente_hasta,r.estado,
            r.id_tipo_regla,r.id_tipo_periodo,r.id_tipo_vehiculo,r.id_tipo_uso,r.id_departamento,
            (SELECT CASE WHEN COUNT(*)=1 THEN MIN(rc.id_combustible) END
                FROM regla_combustible rc WHERE rc.id_regla=r.id_regla) id_combustible,
            (SELECT COUNT(*) FROM regla_combustible rc WHERE rc.id_regla=r.id_regla) combustibles_asociados,
            CASE WHEN r.estado='INACTIVA' THEN 'INACTIVA' ELSE {VIGENCIA} END vigencia,
            r.version_num version,r.id_regla_anterior regla_anterior,u.username creador,
            d.nombre departamento,tu.nombre uso,r.zona,
            (SELECT LISTAGG(c.nombre, ', ') WITHIN GROUP (ORDER BY c.nombre)
             FROM regla_combustible rc JOIN combustible c ON c.id_combustible=rc.id_combustible
             WHERE rc.id_regla=r.id_regla) combustible
        FROM regla r JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
        LEFT JOIN tipo_periodo tp ON tp.id_tipo_periodo=r.id_tipo_periodo
        LEFT JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=r.id_tipo_vehiculo
        LEFT JOIN tipo_uso tu ON tu.id_tipo_uso=r.id_tipo_uso
        LEFT JOIN departamento d ON d.id_departamento=r.id_departamento
        LEFT JOIN usuario_sistema u ON u.id_usuario=r.id_usuario_crea
    """, 'vigente_desde DESC,id DESC', 'id,descripcion,tipo', 'tipo,combustible,alcance,estado,vigencia'),
    'precios': (f"""
        SELECT pc.id_precio id,c.nombre combustible,tt.codigo tarifa,um.simbolo unidad,
            pc.precio_bs,pc.precio_usd,pc.id_combustible,pc.id_tipo_tarifa,
            pc.vigente_desde,pc.vigente_hasta,{VIGENCIA} vigencia
        FROM precio_combustible pc JOIN combustible c ON c.id_combustible=pc.id_combustible
        JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=pc.id_tipo_tarifa
        JOIN unidad_medida um ON um.id_unidad=c.id_unidad
    """, 'vigente_desde DESC,id DESC', 'combustible,tarifa', 'combustible,tarifa,vigencia'),
}


def filtros(params, columnas, campos):
    condiciones, valores = [], {}
    for campo in campos.split(','):
        valor = params.get(campo, '').strip()
        if valor:
            if campo in {'cilindrada', 'dias'}:
                if not valor.isascii() or not valor.isdecimal() or len(valor) > 10:
                    raise HTTPException(422, 'Escribe un número entero válido.')
                condiciones.append(f'{campo}=:{campo}')
                valores[campo] = int(valor)
            elif campo in {'estado', 'vigencia', 'nivel', 'operacion', 'objeto', 'resultado',
                           'departamento', 'municipio'}:
                condiciones.append(f'UPPER({campo})=:{campo}')
                valores[campo] = valor.upper()
            else:
                condiciones.append(f'INSTR(UPPER({campo}),UPPER(:{campo}))>0')
                valores[campo] = valor
    texto = params.get('q', '').strip()
    if texto and columnas:
        condiciones.append('(' + ' OR '.join(
            f'INSTR(UPPER({columna}),UPPER(:q))>0' for columna in columnas.split(',')
        ) + ')')
        valores['q'] = texto
    return condiciones, valores


def fechas(desde, hasta, columna='fecha'):
    if any(f and f.tzinfo is not None for f in (desde, hasta)):
        raise HTTPException(422, 'Usa fecha y hora local de Bolivia.')
    if desde and hasta and desde > hasta:
        raise HTTPException(422, 'La fecha inicial debe ser anterior o igual a la fecha final.')
    condiciones, valores = [], {}
    for nombre, operador, valor in (('desde', '>=', desde), ('hasta', '<=', hasta)):
        if valor is not None:
            condiciones.append(f'{columna}{operador}:{nombre}')
            valores[nombre] = valor
    return condiciones, valores


def listar(conn, sql, condiciones, valores, orden, offset):
    where = ' WHERE ' + ' AND '.join(condiciones) if condiciones else ''
    return db.rows(conn, f'SELECT * FROM ({sql}){where} ORDER BY {orden} '
                   'OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY', offset=offset, **valores)


def router(user, allowed):
    api = APIRouter(prefix='/api/admin')

    def admin(account=Depends(user)):
        allowed(account, 'administrador')
        return account

    @api.get('/listados/{modulo}')
    def listados(modulo: Literal['estaciones', 'vehiculos', 'propietarios', 'auditoria', 'accesos_web',
                                'reglas', 'precios'], request: Request,
                 offset: Annotated[int, Query(ge=0)] = 0,
                 desde: datetime | None = None, hasta: datetime | None = None,
                 fecha: datetime | None = None, account=Depends(user)):
        if modulo == 'accesos_web':
            allowed(account, 'administrador', 'supervisor')
        else:
            allowed(account, 'administrador')
        sql, orden, columnas, campos = MODULOS[modulo]
        condiciones, valores = filtros(request.query_params, columnas, campos)
        if modulo in {'auditoria', 'accesos_web'}:
            rango, datos = fechas(desde, hasta)
            condiciones.extend(rango)
            valores.update(datos)
        if modulo in {'precios', 'reglas'} and fecha:
            _, datos = fechas(fecha, None)
            condiciones.extend(['vigente_desde<=:desde', '(vigente_hasta IS NULL OR vigente_hasta>:desde)'])
            valores.update(datos)
        with db.connection() as conn:
            return listar(conn, sql, condiciones, valores, orden, offset)

    from .admin_operaciones import registrar_rutas
    registrar_rutas(api, admin)
    return api
