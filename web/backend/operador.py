from decimal import Decimal
from typing import Annotated

import oracledb
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from . import db
from .admin_operaciones import auditar


PLACA = "REPLACE(REPLACE(UPPER({}), '-', ''), ' ', '')"
TITULAR_VIGENTE = '''rr.fecha_inicio<=CURRENT_DATE
    AND (rr.fecha_fin IS NULL OR rr.fecha_fin>CURRENT_DATE)'''
ALCANCE = '''(EXISTS (
        SELECT 1 FROM vehiculo_combustible vc JOIN surtidor s ON s.id_combustible=vc.id_combustible
        WHERE vc.id_vehiculo=v.id_vehiculo AND s.id_estacion=:estacion AND s.estado='ACTIVO'
    ) OR EXISTS (
        SELECT 1 FROM carga_vehicular cv JOIN transaccion t ON t.id_transaccion=cv.id_transaccion
        JOIN surtidor s ON s.id_surtidor=t.id_surtidor
        WHERE cv.id_vehiculo=v.id_vehiculo AND s.id_estacion=:estacion
    ))'''
FICHA = f'''SELECT v.id_vehiculo id,v.placa,m.nombre marca,f.modelo,COALESCE(v.anio,f.anio_modelo) anio,
    tv.nombre categoria,f.cilindrada_cc cilindrada,f.capacidad_tanque_lt capacidad,v.estado,
    p.id_persona propietario_id,p.nombres||' '||p.apellidos propietario,p.ci ci,
    rr.nro_inscripcion inscripcion,rr.fecha_inicio titular_desde,rr.fecha_fin titular_hasta,
    (SELECT LISTAGG(c.nombre, ', ') WITHIN GROUP (ORDER BY c.nombre)
        FROM vehiculo_combustible vc JOIN combustible c ON c.id_combustible=vc.id_combustible
        WHERE vc.id_vehiculo=v.id_vehiculo) combustible
    FROM vehiculo v JOIN ficha_aduana f ON f.id_ficha=v.id_ficha
    JOIN marca m ON m.id_marca=f.id_marca JOIN tipo_vehiculo tv ON tv.id_tipo_vehiculo=f.id_tipo_vehiculo
    LEFT JOIN registro_ruat rr ON rr.id_vehiculo=v.id_vehiculo AND {TITULAR_VIGENTE}
    LEFT JOIN persona p ON p.id_persona=rr.id_persona
    WHERE {ALCANCE}'''

OFERTAS = '''SELECT s.id_surtidor surtidor,s.codigo,pc.id_precio precio,c.nombre combustible,
    tt.codigo tarifa,pc.precio_bs,um.simbolo unidad,
    CASE WHEN um.simbolo='L' THEN vc.capacidad_lt END capacidad
    FROM surtidor s JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
    JOIN vehiculo_combustible vc ON vc.id_combustible=s.id_combustible AND vc.id_vehiculo=:vehiculo
    JOIN combustible c ON c.id_combustible=s.id_combustible
    JOIN unidad_medida um ON um.id_unidad=c.id_unidad
    JOIN precio_combustible pc ON pc.id_combustible=s.id_combustible
    JOIN tipo_tarifa tt ON tt.id_tipo_tarifa=pc.id_tipo_tarifa
    WHERE s.id_estacion=:estacion AND s.estado='ACTIVO' AND e.estado='ACTIVA'
      AND pc.vigente_desde<=CURRENT_DATE AND (pc.vigente_hasta IS NULL OR pc.vigente_hasta>CURRENT_DATE)
    ORDER BY s.codigo,tt.codigo,pc.vigente_desde DESC,pc.id_precio'''

COMBUSTIBLES_ESTACION = '''SELECT c.id_combustible id,c.nombre FROM combustible c
    WHERE EXISTS (SELECT 1 FROM surtidor s JOIN estacion_servicio e ON e.id_estacion=s.id_estacion
        WHERE s.id_combustible=c.id_combustible AND s.id_estacion=:estacion
        AND s.estado='ACTIVO' AND e.estado='ACTIVA')'''


class VehiculoNuevo(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra='forbid')

    placa: Annotated[str, StringConstraints(min_length=2, max_length=20, pattern=r'^[A-Za-z0-9 -]+$')]
    marca: int = Field(gt=0)
    categoria: int = Field(gt=0)
    uso: int = Field(gt=0)
    combustible: int = Field(gt=0)
    modelo: str = Field(min_length=1, max_length=80)
    anio: int = Field(ge=1886, le=9999)
    cilindrada: int | None = Field(default=None, gt=0, le=999999)
    capacidad: Decimal = Field(gt=0, max_digits=6, decimal_places=2)
    chasis: str = Field(min_length=1, max_length=30)
    motor: str = Field(min_length=1, max_length=30)
    color: str | None = Field(default=None, max_length=30)
    ci: str = Field(min_length=1, max_length=20)
    nombres: str = Field(min_length=1, max_length=100)
    apellidos: str = Field(min_length=1, max_length=100)
    inscripcion: str = Field(min_length=1, max_length=30)


def insertar_id(cursor, sql, **params):
    nuevo = cursor.var(oracledb.NUMBER)
    cursor.execute(sql, **params, nuevo=nuevo)
    return int(nuevo.getvalue()[0])


def normalizar_placa(placa):
    return placa.strip().upper().replace('-', '').replace(' ', '')


def coincide(columna, bind):
    return (f"INSTR(TRANSLATE(UPPER({columna}), 'ÁÉÍÓÚÜÑ', 'AEIOUUN'), "
            f"TRANSLATE(UPPER(:{bind}), 'ÁÉÍÓÚÜÑ', 'AEIOUUN'))>0")


def router(user, allowed):
    api = APIRouter(prefix='/api/operador')

    def operador(account=Depends(user)):
        allowed(account, 'operador')
        if account['estacion'] is None:
            raise HTTPException(403, 'Tu cuenta requiere una estación asignada.')
        return account

    @api.get('/estacion')
    def estacion(account=Depends(operador)):
        with db.connection() as conn:
            estaciones = db.rows(conn, '''SELECT nombre,codigo_anh codigo,estado FROM estacion_servicio
                WHERE id_estacion=:id''', id=account['estacion'])
        if not estaciones:
            raise HTTPException(403, 'Revisa la estación asignada a tu cuenta.')
        return estaciones[0]

    @api.get('/placas')
    def placas(q: str = Query(min_length=2, max_length=20), account=Depends(operador)):
        termino = normalizar_placa(q)
        if len(termino) < 2:
            return []
        with db.connection() as conn:
            return db.rows(conn, f'''SELECT v.placa FROM vehiculo v
                WHERE {PLACA.format('v.placa')} LIKE :prefijo ESCAPE '\\' AND {ALCANCE}
                ORDER BY v.placa FETCH FIRST 8 ROWS ONLY''',
                prefijo=termino.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') + '%',
                estacion=account['estacion'])

    @api.get('/vehiculos')
    def vehiculos(placa: str = Query('', max_length=20), marca: str = Query('', max_length=60),
                  categoria: str = Query('', max_length=40),
                  combustible: str = Query('', max_length=30), estado: str = Query('', max_length=10),
                  offset: int = Query(0, ge=0), account=Depends(operador)):
        parametros = {'estacion': account['estacion'], 'offset': offset}
        condiciones = []
        if termino := normalizar_placa(placa):
            condiciones.append(f"INSTR({PLACA.format('placa')},:placa)>0")
            parametros['placa'] = termino
        for campo, valor in (('marca', marca), ('categoria', categoria), ('combustible', combustible), ('estado', estado)):
            if valor.strip():
                condiciones.append('UPPER(estado)=UPPER(:estado)' if campo == 'estado' else coincide(campo, campo))
                parametros[campo] = valor.strip()
        if not condiciones:
            return []
        with db.connection() as conn:
            return db.rows(conn, f'''SELECT * FROM ({FICHA}) WHERE {' AND '.join(condiciones)}
                ORDER BY placa,id OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''', **parametros)

    @api.get('/despacho')
    def despacho(placa: str = Query(min_length=2, max_length=20), account=Depends(operador)):
        with db.connection() as conn:
            fichas = db.rows(conn, f'''{FICHA} AND {PLACA.format('v.placa')}=:placa
                FETCH FIRST 2 ROWS ONLY''', placa=normalizar_placa(placa), estacion=account['estacion'])
            if not fichas:
                raise HTTPException(404, 'No hay un vehículo con esa placa para tu estación.')
            if len(fichas) != 1:
                raise HTTPException(409, 'Hay más de una ficha para esa placa. Solicita una revisión.')
            ficha = fichas[0]
            ofertas = db.rows(conn, OFERTAS, vehiculo=ficha['id'], estacion=account['estacion']) if (
                ficha['estado'] == 'ACTIVO' and ficha['propietario_id'] is not None
            ) else []
        return {'vehiculo': ficha, 'ofertas': ofertas}

    @api.get('/alta-vehiculo/opciones')
    def opciones_alta(account=Depends(user)):
        allowed(account, 'administrador', 'operador')
        with db.connection() as conn:
            combustible_sql = ('SELECT id_combustible id,nombre FROM combustible ORDER BY nombre'
                               if account['rol'] == 'administrador'
                               else COMBUSTIBLES_ESTACION + ' ORDER BY c.nombre')
            return {
                'marca': db.rows(conn, 'SELECT id_marca id,nombre FROM marca ORDER BY nombre'),
                'categoria': db.rows(conn, 'SELECT id_tipo_vehiculo id,nombre FROM tipo_vehiculo ORDER BY nombre'),
                'uso': db.rows(conn, 'SELECT id_tipo_uso id,nombre FROM tipo_uso ORDER BY nombre'),
                'combustible': db.rows(conn, combustible_sql,
                                       estacion=account['estacion'] if account['rol'] == 'operador' else None)
                               if account['rol'] == 'operador'
                               else db.rows(conn, combustible_sql),
            }

    @api.post('/alta-vehiculo', status_code=201)
    def alta_vehiculo(data: VehiculoNuevo, account=Depends(user)):
        allowed(account, 'administrador', 'operador')
        if account['rol'] == 'operador' and account['estacion'] is None:
            raise HTTPException(403, 'Tu cuenta requiere una estación asignada.')
        placa = normalizar_placa(data.placa)
        if not 2 <= len(placa) <= 15:
            raise HTTPException(422, 'La placa debe tener entre 2 y 15 letras o números.')
        with db.connection() as conn:
            if db.rows(conn, f"SELECT id_vehiculo FROM vehiculo WHERE {PLACA.format('placa')}=:placa", placa=placa):
                raise HTTPException(409, 'La placa ya está registrada. Usa la búsqueda para consultar el vehículo.')
            if account['rol'] == 'operador':
                valido = db.rows(conn, COMBUSTIBLES_ESTACION + ' AND c.id_combustible=:combustible',
                                 estacion=account['estacion'], combustible=data.combustible)
            else:
                valido = db.rows(conn, 'SELECT id_combustible FROM combustible WHERE id_combustible=:combustible',
                                 combustible=data.combustible)
            if not valido:
                raise HTTPException(409, 'El combustible no existe o no está disponible en tu estación.')
            titulares = db.rows(conn, 'SELECT id_persona id,nombres,apellidos FROM persona WHERE ci=:ci', ci=data.ci.upper())
            with conn.cursor() as cur:
                if titulares:
                    titular = titulares[0]
                    if (titular['nombres'].casefold(), titular['apellidos'].casefold()) != (
                        data.nombres.casefold(), data.apellidos.casefold()
                    ):
                        raise HTTPException(409, 'El CI ya está registrado. Verifica los nombres y apellidos del titular.')
                    persona = titular['id']
                else:
                    persona = insertar_id(cur, '''INSERT INTO persona(ci,nombres,apellidos)
                        VALUES(:ci,:nombres,:apellidos) RETURNING id_persona INTO :nuevo''',
                        ci=data.ci.upper(), nombres=data.nombres, apellidos=data.apellidos)
                ficha = insertar_id(cur, '''INSERT INTO ficha_aduana(id_marca,id_tipo_vehiculo,id_combustible,
                    modelo,anio_modelo,cilindrada_cc,capacidad_tanque_lt)
                    VALUES(:marca,:categoria,:combustible,:modelo,:anio,:cilindrada,:capacidad)
                    RETURNING id_ficha INTO :nuevo''', marca=data.marca, categoria=data.categoria,
                    combustible=data.combustible, modelo=data.modelo, anio=data.anio, cilindrada=data.cilindrada,
                    capacidad=data.capacidad)
                vehiculo = insertar_id(cur, '''INSERT INTO vehiculo(id_ficha,id_tipo_uso,placa,nro_chasis,nro_motor,
                    color,anio,estado) VALUES(:ficha,:uso,:placa,:chasis,:motor,:color,:anio,'ACTIVO')
                    RETURNING id_vehiculo INTO :nuevo''', ficha=ficha, uso=data.uso, placa=placa,
                    chasis=data.chasis.upper(), motor=data.motor.upper(), color=data.color, anio=data.anio)
                cur.execute('''INSERT INTO vehiculo_combustible(id_vehiculo,id_combustible,capacidad_lt,origen_instalacion)
                    VALUES(:vehiculo,:combustible,:capacidad,'DESCONOCIDO')''',
                    vehiculo=vehiculo, combustible=data.combustible, capacidad=data.capacidad)
                cur.execute('''INSERT INTO registro_ruat(id_persona,id_vehiculo,nro_inscripcion,fecha_inicio)
                    VALUES(:persona,:vehiculo,:inscripcion,CURRENT_DATE)''',
                    persona=persona, vehiculo=vehiculo, inscripcion=data.inscripcion)
                cur.execute('''MERGE INTO huella_digital h USING(SELECT :persona id_persona FROM dual) x
                    ON(h.id_persona=x.id_persona) WHEN NOT MATCHED THEN
                    INSERT(id_persona,plantilla_hash,fecha_registro,estado)
                    VALUES(x.id_persona,'SIM-'||RAWTOHEX(SYS_GUID()),CURRENT_DATE,'ACTIVA')''',persona=persona)
            auditar(conn, account, 'VEHICULO', 'INSERT', vehiculo,
                    f'Alta operativa de placa {placa} por {account["usuario"]}')
            conn.commit()
        return {'placa': placa}

    @api.get('/propietarios')
    def propietarios(q: str = Query(min_length=2, max_length=120), offset: int = Query(0, ge=0),
                     account=Depends(operador)):
        termino = q.strip()
        if len(termino) < 2:
            return []
        with db.connection() as conn:
            return db.rows(conn, f'''WITH fichas AS ({FICHA})
                SELECT propietario_id id,propietario,ci,COUNT(DISTINCT id) vehiculos
                FROM fichas WHERE propietario_id IN (
                    SELECT propietario_id FROM fichas
                    WHERE {coincide('propietario', 'q')} OR INSTR(UPPER(ci),UPPER(:q))>0
                        OR (:placa IS NOT NULL AND INSTR({PLACA.format('placa')},:placa)>0)
                )
                GROUP BY propietario_id,propietario,ci
                ORDER BY propietario,propietario_id OFFSET :offset ROWS FETCH NEXT 100 ROWS ONLY''',
                q=termino, placa=normalizar_placa(termino) or None, estacion=account['estacion'], offset=offset)

    @api.get('/propietarios/{id_persona}/vehiculos')
    def vinculados(id_persona: int, account=Depends(operador)):
        with db.connection() as conn:
            return db.rows(conn, f'''{FICHA} AND p.id_persona=:persona ORDER BY v.placa''',
                           persona=id_persona, estacion=account['estacion'])

    return api
