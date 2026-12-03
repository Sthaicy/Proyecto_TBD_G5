-- Solo para un esquema de laboratorio dedicado, en una sesion sin trabajo pendiente.
SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
DECLARE n NUMBER;
BEGIN
 IF USER <> 'FUEL_APP' OR SYS_CONTEXT('USERENV','CON_NAME') <> 'FREEPDB1' THEN raise_application_error(-20200,'Usar FUEL_APP en FREEPDB1'); END IF;
 SELECT COUNT(*) INTO n FROM transaccion;
 IF n NOT IN (0,2) THEN raise_application_error(-20201,'Base no inicial o lote ya cargado. No se hicieron cambios.'); END IF;
 SELECT COUNT(*) INTO n FROM unidad_medida;
 IF n=0 THEN
INSERT INTO unidad_medida (
    id_unidad,
    nombre,
    simbolo
) VALUES (
    1,
    'Litro',
    'L'
);

INSERT INTO unidad_medida (
    id_unidad,
    nombre,
    simbolo
) VALUES (
    2,
    'Metro cubico',
    'm3'
);


-- ENTIDADES EXTERNAS

INSERT INTO entidad (id_entidad, nombre, tipo)
VALUES (1, 'ANH', 'REGULADOR');

INSERT INTO entidad (id_entidad, nombre, tipo)
VALUES (2, 'YPFB', 'PROVEEDOR');

INSERT INTO entidad (id_entidad, nombre, tipo)
VALUES (3, 'RUAT', 'DATOS');

INSERT INTO entidad (id_entidad, nombre, tipo)
VALUES (4, 'ADUANA NACIONAL', 'DATOS');

INSERT INTO entidad (id_entidad, nombre, tipo)
VALUES (5, 'BCB', 'DATOS');


-- DEPARTAMENTOS

INSERT INTO departamento (id_departamento, nombre)
VALUES (1, 'Cochabamba');

INSERT INTO departamento (id_departamento, nombre)
VALUES (2, 'Santa Cruz');

INSERT INTO departamento (id_departamento, nombre)
VALUES (3, 'La Paz');


-- MUNICIPIOS

INSERT INTO municipio (
    id_municipio, id_departamento, nombre,
    latitud, longitud, zona
) VALUES (
    1, 1, 'Cochabamba',
    -17.389500, -66.156800, 'URBANA'
);

INSERT INTO municipio (
    id_municipio, id_departamento, nombre,
    latitud, longitud, zona
) VALUES (
    2, 1, 'Quillacollo',
    -17.392300, -66.278400, 'URBANA'
);

INSERT INTO municipio (
    id_municipio, id_departamento, nombre,
    latitud, longitud, zona
) VALUES (
    3, 1, 'Sacaba',
    -17.404200, -66.040000, 'URBANA'
);

INSERT INTO municipio (
    id_municipio, id_departamento, nombre,
    latitud, longitud, zona
) VALUES (
    4, 2, 'Santa Cruz de la Sierra',
    -17.783300, -63.182100, 'URBANA'
);

INSERT INTO municipio (
    id_municipio, id_departamento, nombre,
    latitud, longitud, zona
) VALUES (
    5, 3, 'La Paz',
    -16.500000, -68.150000, 'URBANA'
);


-- MARCAS

INSERT INTO marca (id_marca, nombre)
VALUES (1, 'Toyota');

INSERT INTO marca (id_marca, nombre)
VALUES (2, 'Nissan');

INSERT INTO marca (id_marca, nombre)
VALUES (3, 'Suzuki');

INSERT INTO marca (id_marca, nombre)
VALUES (4, 'Volvo');

INSERT INTO marca (id_marca, nombre)
VALUES (5, 'King Long');


-- TIPOS DE PERIODO

INSERT INTO tipo_periodo (id_tipo_periodo, nombre, dias)
VALUES (1, 'DIARIO', 1);

INSERT INTO tipo_periodo (id_tipo_periodo, nombre, dias)
VALUES (2, 'SEMANAL', 7);

INSERT INTO tipo_periodo (id_tipo_periodo, nombre, dias)
VALUES (3, 'MENSUAL', 30);


-- TIPOS DE TARIFA

INSERT INTO tipo_tarifa (id_tipo_tarifa, codigo, descripcion)
VALUES (1, 'SUBVENCIONADO', 'Precio regulado por el Estado');

INSERT INTO tipo_tarifa (id_tipo_tarifa, codigo, descripcion)
VALUES (2, 'INTERNACIONAL', 'Precio sin subvencion');


-- TIPOS DE VEHICULO

INSERT INTO tipo_vehiculo (id_tipo_vehiculo, nombre)
VALUES (1, 'MOTO');

INSERT INTO tipo_vehiculo (id_tipo_vehiculo, nombre)
VALUES (2, 'AUTOMOVIL');

INSERT INTO tipo_vehiculo (id_tipo_vehiculo, nombre)
VALUES (3, 'CAMIONETA');

INSERT INTO tipo_vehiculo (id_tipo_vehiculo, nombre)
VALUES (4, 'CAMION');

INSERT INTO tipo_vehiculo (id_tipo_vehiculo, nombre)
VALUES (5, 'MINIBUS');


-- TIPOS DE USO

INSERT INTO tipo_uso (id_tipo_uso, nombre)
VALUES (1, 'PARTICULAR');

INSERT INTO tipo_uso (id_tipo_uso, nombre)
VALUES (2, 'TRANSPORTE PUBLICO');

INSERT INTO tipo_uso (id_tipo_uso, nombre)
VALUES (3, 'TRANSPORTE DE CARGA');


-- ROLES

INSERT INTO rol (id_rol, nombre, descripcion)
VALUES (1, 'ADMINISTRADOR', 'Gestion general del sistema');

INSERT INTO rol (id_rol, nombre, descripcion)
VALUES (2, 'OPERADOR_ESTACION', 'Registra cargas de combustible');

INSERT INTO rol (id_rol, nombre, descripcion)
VALUES (3, 'AUDITOR', 'Revisa transacciones y alertas');


-- TIPOS DE REGLA

INSERT INTO tipo_regla (
    id_tipo_regla, codigo, categoria,
    unidad_valor, descripcion
) VALUES (
    1, 'LIMITE_VOLUMEN', 'OPERACION',
    'LITROS', 'Limite de combustible por periodo'
);

INSERT INTO tipo_regla (
    id_tipo_regla, codigo, categoria,
    unidad_valor, descripcion
) VALUES (
    2, 'LIMITE_FRECUENCIA', 'ANOMALIA',
    'CARGAS', 'Cantidad maxima de cargas por periodo'
);

INSERT INTO tipo_regla (
    id_tipo_regla, codigo, categoria,
    unidad_valor, descripcion
) VALUES (
    3, 'CAPACIDAD_TANQUE', 'OPERACION',
    'PORCENTAJE', 'Control de capacidad del tanque'
);

INSERT INTO tipo_regla (
    id_tipo_regla, codigo, categoria,
    unidad_valor, descripcion
) VALUES (
    4, 'GEOLOCALIZACION', 'ANOMALIA',
    'FACTOR', 'Cargas en lugares distantes en tiempo imposible'
);

INSERT INTO tipo_regla (
    id_tipo_regla, codigo, categoria,
    unidad_valor, descripcion
) VALUES (
    5, 'MAX_VEHICULOS', 'OPERACION',
    'VEHICULOS', 'Cantidad maxima de vehiculos por persona'
);

-- COMBUSTIBLES
-- origen es la procedencia del combustible. DESCONOCIDO no inventa su procedencia.
-- origen_instalacion describe por separado el equipo del vehiculo.

INSERT INTO combustible (
    id_combustible, id_unidad, nombre,
    origen
) VALUES (
    1, 1, 'GASOLINA',
    'DESCONOCIDO'
);

INSERT INTO combustible (
    id_combustible, id_unidad, nombre,
    origen
) VALUES (
    2, 1, 'DIESEL',
    'DESCONOCIDO'
);

INSERT INTO combustible (
    id_combustible, id_unidad, nombre,
    origen
) VALUES (
    3, 2, 'GNV',
    'DESCONOCIDO'
);


-- ESTACIONES DE SERVICIO

INSERT INTO estacion_servicio (
    id_estacion, id_municipio, codigo_anh, nombre,
    direccion, latitud, longitud, estado
) VALUES (
    1, 1, 'ANH-FICT-001', 'Estacion Central Cochabamba',
    'Av. Blanco Galindo km 2',
    -17.394000, -66.178000, 'ACTIVA'
);

INSERT INTO estacion_servicio (
    id_estacion, id_municipio, codigo_anh, nombre,
    direccion, latitud, longitud, estado
) VALUES (
    2, 2, 'ANH-FICT-002', 'Estacion Quillacollo',
    'Av. Blanco Galindo km 11',
    -17.392500, -66.276000, 'ACTIVA'
);

INSERT INTO estacion_servicio (
    id_estacion, id_municipio, codigo_anh, nombre,
    direccion, latitud, longitud, estado
) VALUES (
    3, 3, 'ANH-FICT-003', 'Estacion Sacaba',
    'Av. Villazon km 8',
    -17.403000, -66.043000, 'ACTIVA'
);


-- TANQUES FICTICIOS: capacidad y stock en la unidad del combustible.
INSERT INTO tanque(id_tanque,id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio) VALUES (1,1,1,'T-01',10000,1000,TIMESTAMP '2026-11-01 00:00:00');
INSERT INTO tanque(id_tanque,id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio) VALUES (2,1,2,'T-02',10000,1000,TIMESTAMP '2026-11-01 00:00:00');
INSERT INTO tanque(id_tanque,id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio) VALUES (3,2,1,'T-03',10000,1000,TIMESTAMP '2026-11-01 00:00:00');
INSERT INTO tanque(id_tanque,id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio) VALUES (4,2,2,'T-04',10000,1000,TIMESTAMP '2026-11-01 00:00:00');
INSERT INTO tanque(id_tanque,id_estacion,id_combustible,codigo,capacidad,stock_inicial,fecha_inicio) VALUES (5,3,1,'T-05',10000,1000,TIMESTAMP '2026-11-01 00:00:00');

-- SURTIDORES

INSERT INTO surtidor (
    id_tanque, id_surtidor, id_estacion,
    id_combustible, codigo, estado
) VALUES (
    1, 1, 1, 1, 'CBBA-GAS-01', 'ACTIVO'
);

INSERT INTO surtidor (
    id_tanque, id_surtidor, id_estacion,
    id_combustible, codigo, estado
) VALUES (
    2, 2, 1, 2, 'CBBA-DIE-01', 'ACTIVO'
);

INSERT INTO surtidor (
    id_tanque, id_surtidor, id_estacion,
    id_combustible, codigo, estado
) VALUES (
    3, 3, 2, 1, 'QUI-GAS-01', 'ACTIVO'
);

INSERT INTO surtidor (
    id_tanque, id_surtidor, id_estacion,
    id_combustible, codigo, estado
) VALUES (
    4, 4, 2, 2, 'QUI-DIE-01', 'ACTIVO'
);

INSERT INTO surtidor (
    id_tanque, id_surtidor, id_estacion,
    id_combustible, codigo, estado
) VALUES (
    5, 5, 3, 1, 'SAC-GAS-01', 'ACTIVO'
);


-- FICHAS TÉCNICAS DE ADUANA

INSERT INTO ficha_aduana (
    id_ficha, id_marca, id_tipo_vehiculo,
    id_combustible, modelo, anio_modelo,
    cilindrada_cc, traccion, capacidad_tanque_lt
) VALUES (
    1, 1, 2,
    1, 'Corolla', 2020,
    1800, '4X2', 50
);

INSERT INTO ficha_aduana (
    id_ficha, id_marca, id_tipo_vehiculo,
    id_combustible, modelo, anio_modelo,
    cilindrada_cc, traccion, capacidad_tanque_lt
) VALUES (
    2, 2, 3,
    2, 'Frontier', 2021,
    2500, '4X4', 80
);

INSERT INTO ficha_aduana (
    id_ficha, id_marca, id_tipo_vehiculo,
    id_combustible, modelo, anio_modelo,
    cilindrada_cc, traccion, capacidad_tanque_lt
) VALUES (
    3, 3, 1,
    1, 'GN 125', 2022,
    125, 'CADENA', 12
);

INSERT INTO ficha_aduana (
    id_ficha, id_marca, id_tipo_vehiculo,
    id_combustible, modelo, anio_modelo,
    cilindrada_cc, traccion, capacidad_tanque_lt
) VALUES (
    4, 5, 5,
    2, 'Minibus XMQ', 2019,
    3000, '4X2', 100
);

-- PERSONAS

-- Propietario del vehículo
INSERT INTO persona (
    id_persona, ci, nombres, apellidos,
    telefono, email
) VALUES (
    1, '8765432', 'Carlos', 'Mendoza Rojas',
    '70701010', 'carlos.ficticio@email.com'
);

-- Operador de la estación
INSERT INTO persona (
    id_persona, ci, nombres, apellidos,
    telefono, email
) VALUES (
    2, '7654321', 'Maria', 'Flores Vargas',
    '70702020', 'maria.ficticia@email.com'
);


-- USUARIO DEL OPERADOR
-- La contraseña es un valor ficticio no utilizable.

INSERT INTO usuario_sistema (
    id_usuario, id_persona, id_rol,
    id_estacion, username, password_hash,
    estado, fecha_creacion
) VALUES (
    1, 2, 2,
    1, 'operador.cbba',
    'HASH_FICTICIO_NO_UTILIZABLE',
    'ACTIVO', DATE '2026-01-01'
);


-- VEHÍCULO

INSERT INTO vehiculo (
    id_vehiculo, id_ficha, id_tipo_uso,
    placa, nro_chasis, nro_motor,
    color, anio, tag_rfid, estado
) VALUES (
    1, 1, 1,
    '1234ABC', 'CHASIS-FICTICIO-001', 'MOTOR-FICTICIO-001',
    'BLANCO', 2020, 'RFID-BSISA-001', 'ACTIVO'
);

INSERT INTO vehiculo_combustible (
    id_vehiculo, id_combustible,
    capacidad_lt, origen_instalacion
) VALUES (
    1, 1,
    50, 'FABRICA'
);


-- REGISTRO RUAT Y BENEFICIO

INSERT INTO registro_ruat (
    id_registro_ruat, id_persona, id_vehiculo,
    nro_inscripcion, fecha_inicio, fecha_fin
) VALUES (
    1, 1, 1,
    'RUAT-FICTICIO-001', DATE '2025-01-01', NULL
);

INSERT INTO registro_beneficio (
    id_beneficio, id_registro_ruat, estado,
    fecha_inicio, fecha_fin, motivo
) VALUES (
    1, 1, 'HABILITADO',
    DATE '2026-01-01', NULL, 'Beneficio ficticio para pruebas'
);


-- PRECIO SUBVENCIONADO

INSERT INTO precio_combustible (
    id_precio, id_combustible, id_tipo_tarifa,
    precio_bs, precio_usd,
    vigente_desde, vigente_hasta
) VALUES (
    1, 1, 1,
    3.7400, NULL,
    DATE '2026-01-01', NULL
);


-- REGLA DE CAPACIDAD
-- El volumen no debe superar el 100 % del tanque.

INSERT INTO regla (
    id_regla, id_tipo_regla, id_tipo_periodo,
    id_tipo_vehiculo, id_tipo_uso, id_departamento,
    zona, valor_limite, tipo_limite,
    accion, descripcion,
    vigente_desde, vigente_hasta, id_usuario_crea
) VALUES (
    1, 3, NULL,
    2, 1, 1,
    'URBANA', 100, 'INDIVIDUAL',
    'GENERAR_ALERTA', 'La carga no debe superar la capacidad del tanque',
    DATE '2026-01-01', NULL, 1
);

INSERT INTO regla_combustible (
    id_regla, id_combustible
) VALUES (
    1, 1
);


-- TRANSACCIÓN 1: CARGA NORMAL DE 30 LITROS

INSERT INTO transaccion (
    id_transaccion, id_surtidor, id_persona,
    id_usuario, tipo_transaccion,
    fecha_hora, estado, estado_despacho
) VALUES (
    1, 1, 1,
    1, 'CARGA_VEHICULAR',
    TIMESTAMP '2026-11-10 10:00:00', 'APROBADA', 'DESPACHADA'
);

INSERT INTO detalle_transaccion (
    id_detalle, id_transaccion, id_combustible,
    id_tipo_tarifa, id_precio,
    id_tipo_cambio, id_regla,
    cantidad, precio_unitario_bs, monto_bs
) VALUES (
    1, 1, 1,
    1, 1,
    NULL, NULL,
    30, 3.7400, 112.20
);

INSERT INTO carga_vehicular (
    id_transaccion, id_vehiculo, id_beneficio
) VALUES (
    1, 1, 1
);


-- TRANSACCIÓN 2: CARGA OBSERVADA DE 55 LITROS
-- El vehículo tiene capacidad declarada de 50 litros.

INSERT INTO transaccion (
    id_transaccion, id_surtidor, id_persona,
    id_usuario, tipo_transaccion,
    fecha_hora, estado, estado_despacho
) VALUES (
    2, 1, 1,
    1, 'CARGA_VEHICULAR',
    TIMESTAMP '2026-11-10 17:00:00', 'OBSERVADA', 'DESPACHADA'
);

INSERT INTO detalle_transaccion (
    id_detalle, id_transaccion, id_combustible,
    id_tipo_tarifa, id_precio,
    id_tipo_cambio, id_regla,
    cantidad, precio_unitario_bs, monto_bs
) VALUES (
    2, 2, 1,
    1, 1,
    NULL, 1,
    55, 3.7400, 205.70
);

INSERT INTO carga_vehicular (
    id_transaccion, id_vehiculo, id_beneficio
) VALUES (
    2, 1, 1
);


-- ALERTA DE EJEMPLO INSERTADA MANUALMENTE PARA LA SEGUNDA CARGA

INSERT INTO alerta (
    id_alerta, id_regla, id_transaccion,
    id_vehiculo, id_usuario_revisor,
    fecha, nivel, detalle,
    estado, fecha_revision, valor_observado, valor_umbral_aplicado, id_unidad_evaluacion, inicio_ventana, fin_ventana, clave_deteccion, origen_evidencia
) VALUES (
    1, 1, 2,
    1, NULL,
    TIMESTAMP '2026-11-10 17:01:00',
    'ALTA',
    'Carga de 55 litros en vehículo con capacidad declarada de 50 litros',
    'PENDIENTE', NULL, 55, 50, 1, TIMESTAMP '2026-11-10 17:00:00', TIMESTAMP '2026-11-10 17:00:00', 'DEMO-CAPACIDAD-TX2', 'SIMULADA'
);

-- Recepcion, ajuste y medicion para comprobar el balance: 1000+500-30-55-2=1413.
INSERT INTO recepcion_combustible(id_recepcion,id_tanque,id_estacion,id_entidad,id_combustible,id_tipo_tarifa,cantidad,fecha_hora,nro_documento)
VALUES(1,1,1,2,1,1,500,TIMESTAMP '2026-11-10 08:00:00','RECEP-FICT-001');
INSERT INTO ajuste_inventario(id_ajuste,id_tanque,id_usuario,fecha_hora,cantidad,motivo)
VALUES(1,1,1,TIMESTAMP '2026-11-10 18:00:00',-2,'Merma ficticia documentada');
INSERT INTO medicion_tanque(id_medicion,id_tanque,fecha_hora,cantidad,observacion)
VALUES(1,1,TIMESTAMP '2026-11-10 19:00:00',1413,'Lectura ficticia de cierre');
-- Referencia inventada para el laboratorio; no describe consumo real ni una norma.
INSERT INTO referencia_consumo(id_referencia,id_tipo_vehiculo,id_tipo_uso,id_combustible,
  cilindrada_desde,cilindrada_hasta,cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
VALUES(1,2,1,1,1000,2000,40,1440,DATE '2026-01-01',
  'ESCENARIO SINTETICO: abastecimiento adquirido esperado de 40 L por 24 h para esta categoria. No es medicion de consumo del motor.');
-- Referencias de otras categorias: escenarios independientes, sin rangos solapados.
INSERT INTO referencia_consumo(id_referencia,id_tipo_vehiculo,id_tipo_uso,id_combustible,
  cilindrada_desde,cilindrada_hasta,cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
VALUES(2,3,3,2,2001,3000,60,1440,DATE '2026-01-01',
  'ESCENARIO SINTETICO: camioneta de carga, 60 L de diesel adquiridos por 24 h. Parametro de laboratorio, no consumo medido.');
INSERT INTO referencia_consumo(id_referencia,id_tipo_vehiculo,id_tipo_uso,id_combustible,
  cilindrada_desde,cilindrada_hasta,cantidad_esperada,periodo_minutos,vigente_desde,metodologia)
VALUES(3,1,1,1,100,250,6,1440,DATE '2026-01-01',
  'ESCENARIO SINTETICO: motocicleta particular, 6 L de gasolina adquiridos por 24 h. Parametro de laboratorio, no consumo medido.');

-- Persona y cuenta funcional ficticias para demostrar la revision de alertas.
-- El hash es un marcador sin credenciales utilizables; no habilita un inicio de sesion.
INSERT INTO persona(id_persona,ci,nombres,apellidos,telefono,email)
VALUES(3,'FICT-AUD-003','Lucia','Perez Demo',NULL,'auditor.demo@example.invalid');
INSERT INTO usuario_sistema(id_usuario,id_persona,id_rol,id_estacion,username,password_hash,estado,fecha_creacion)
VALUES(2,3,3,NULL,'auditor.demo','HASH_FICTICIO_NO_UTILIZABLE','ACTIVO',DATE '2026-01-01');

-- Regla de laboratorio: tope diario de 60 L para un patron de referencia de 40 L.
-- Se expresa en litros, igual que LIMITE_VOLUMEN. No hay motor automatico en esta carga.
INSERT INTO regla(id_regla,id_tipo_regla,id_tipo_periodo,id_tipo_vehiculo,id_tipo_uso,
  id_departamento,zona,valor_limite,tipo_limite,accion,descripcion,vigente_desde,id_usuario_crea)
VALUES(2,1,1,2,1,1,'URBANA',60,'INDIVIDUAL','GENERAR_ALERTA',
  'SIMULADA: limite diario de adquisicion de 60 L, equivalente a 1.5 veces la referencia ficticia de 40 L/24 h.',
  DATE '2026-01-01',2);
INSERT INTO regla_combustible(id_regla,id_combustible) VALUES(2,1);

-- Segunda alerta simulada: las dos cargas suman 85 L dentro de la ventana de 24 h.
INSERT INTO alerta(id_alerta,id_regla,id_transaccion,id_vehiculo,fecha,nivel,detalle,estado,
  valor_observado,valor_umbral_aplicado,id_unidad_evaluacion,inicio_ventana,fin_ventana,
  id_referencia,clave_deteccion,origen_evidencia)
VALUES(2,2,2,1,TIMESTAMP '2026-11-10 17:02:00','MEDIA',
  'SIMULADA: adquisicion de 85 L en 24 h frente al umbral ficticio de 60 L; requiere investigacion.',
  'PENDIENTE',85,60,1,TIMESTAMP '2026-11-09 17:00:00',TIMESTAMP '2026-11-10 17:00:00',
  1,'DEMO-PATRON-24H-TX2','SIMULADA');

-- Los triggers registran CREACION y REVISION en historial_alerta.
-- La alerta 1 permanece PENDIENTE para demostrar ambos casos en las consultas.
UPDATE alerta SET estado='EN_REVISION',id_usuario_revisor=2,
  fecha_revision=TIMESTAMP '2026-11-10 17:30:00',
  observacion_revision='SIMULADA: se inicia la revision de las dos cargas y del parametro diario.'
WHERE id_alerta=2;
UPDATE alerta SET estado='CONFIRMADA',id_usuario_revisor=2,
  fecha_revision=TIMESTAMP '2026-11-10 18:00:00',
  observacion_revision='SIMULADA: se verifica la suma de 85 L y la superacion del umbral de 60 L. No implica fraude demostrado.'
WHERE id_alerta=2;

-- version_esquema se registra al instalar el esquema; no se inventan versiones de negocio.

 END IF;
END;
/
-- Ejecutar como propietario del esquema, despues de 01 y 02,
-- en una sesion SQL*Plus dedicada y una base de pruebas.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  v_municipio municipio.id_municipio%TYPE;
  v_total NUMBER;
  v_codigo estacion_servicio.codigo_anh%TYPE;
  v_lat municipio.latitud%TYPE;
  v_lon municipio.longitud%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio
  WHERE codigo_anh IN ('ANH-FICT-001', 'ANH-FICT-002', 'ANH-FICT-003');

  IF v_total <> 3 THEN
    RAISE_APPLICATION_ERROR(-20061, 'Carga primero los datos base de 02_datos_ficticios.sql.');
  END IF;

  FOR r IN (
    SELECT 4 n, 'Cochabamba' depto, 'Cochabamba' localidad, 'Norte' sector FROM dual UNION ALL
    SELECT 5, 'Cochabamba', 'Cochabamba', 'Sur' FROM dual UNION ALL
    SELECT 6, 'Cochabamba', 'Cochabamba', 'Este' FROM dual UNION ALL
    SELECT 7, 'Cochabamba', 'Cochabamba', 'Oeste' FROM dual UNION ALL
    SELECT 8, 'Cochabamba', 'Cochabamba', 'Centro' FROM dual UNION ALL
    SELECT 9, 'Cochabamba', 'Quillacollo', 'Norte' FROM dual UNION ALL
    SELECT 10, 'Cochabamba', 'Quillacollo', 'Sur' FROM dual UNION ALL
    SELECT 11, 'Cochabamba', 'Quillacollo', 'Oeste' FROM dual UNION ALL
    SELECT 12, 'Cochabamba', 'Sacaba', 'Norte' FROM dual UNION ALL
    SELECT 13, 'Cochabamba', 'Sacaba', 'Sur' FROM dual UNION ALL
    SELECT 14, 'Cochabamba', 'Sacaba', 'Este' FROM dual UNION ALL
    SELECT 15, 'Santa Cruz', 'Santa Cruz de la Sierra', 'Norte' FROM dual UNION ALL
    SELECT 16, 'Santa Cruz', 'Santa Cruz de la Sierra', 'Sur' FROM dual UNION ALL
    SELECT 17, 'Santa Cruz', 'Santa Cruz de la Sierra', 'Oeste' FROM dual UNION ALL
    SELECT 18, 'La Paz', 'La Paz', 'Norte' FROM dual UNION ALL
    SELECT 19, 'La Paz', 'La Paz', 'Sur' FROM dual UNION ALL
    SELECT 20, 'La Paz', 'La Paz', 'Centro' FROM dual
  ) LOOP
    SELECT COUNT(*), MIN(m.id_municipio), MIN(m.latitud), MIN(m.longitud)
      INTO v_total, v_municipio, v_lat, v_lon
    FROM municipio m
    JOIN departamento d ON d.id_departamento = m.id_departamento
    WHERE m.nombre = r.localidad AND d.nombre = r.depto;

    IF v_total <> 1 THEN
      RAISE_APPLICATION_ERROR(-20062, 'Municipio ausente o ambiguo: ' || r.localidad);
    END IF;

    v_codigo := 'ANH-FICT-' || TO_CHAR(r.n, 'FM000');

    MERGE INTO estacion_servicio e
    USING (
      SELECT v_codigo codigo, v_municipio municipio_id,
             'Estacion ficticia ' || TO_CHAR(r.n, 'FM00') || ' - ' || r.localidad || ' ' || r.sector nombre,
             'Sector simulado: ' || r.sector direccion,
             v_lat + (MOD(r.n, 5) - 2) * 0.004 lat,
             v_lon + (MOD(r.n, 7) - 3) * 0.004 lon
      FROM dual
    ) s
    ON (e.codigo_anh = s.codigo)
    WHEN MATCHED THEN
      UPDATE SET e.latitud = NVL(e.latitud, s.lat), e.longitud = NVL(e.longitud, s.lon)
      WHERE e.id_municipio = s.municipio_id AND (e.latitud IS NULL OR e.longitud IS NULL)
    WHEN NOT MATCHED THEN
      INSERT (codigo_anh, id_municipio, nombre, direccion, latitud, longitud, estado)
      VALUES (s.codigo, s.municipio_id, s.nombre, s.direccion, s.lat, s.lon, 'ACTIVA');

    SELECT COUNT(*) INTO v_total
    FROM estacion_servicio
    WHERE codigo_anh = v_codigo AND id_municipio = v_municipio;

    IF v_total <> 1 THEN
      RAISE_APPLICATION_ERROR(-20063, 'Codigo existente asociado a otro municipio: ' || v_codigo);
    END IF;
  END LOOP;

  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c');

  IF v_total <> 20 THEN
    RAISE_APPLICATION_ERROR(-20064, 'Se esperaban 20 estaciones ficticias.');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Estaciones ficticias verificadas: ' || v_total);
END;
/

-- Completa la infraestructura e inventario inicial sin sustituir los ejemplos de 02.
DECLARE
  v_proveedor entidad.id_entidad%TYPE;
  v_tarifa tipo_tarifa.id_tipo_tarifa%TYPE;
  v_tanque tanque.id_tanque%TYPE;
  v_cap tanque.capacidad%TYPE;
  v_stock tanque.stock_inicial%TYPE;
  v_inicio tanque.fecha_inicio%TYPE;
  v_hora TIMESTAMP;
  v_hora_aj TIMESTAMP;
  v_hora_med TIMESTAMP;
  v_doc recepcion_combustible.nro_documento%TYPE;
  v_rec NUMBER;
  v_faltan NUMBER;
  v_n NUMBER;
BEGIN
  SELECT id_entidad INTO v_proveedor FROM entidad WHERE nombre = 'YPFB';
  SELECT id_tipo_tarifa INTO v_tarifa FROM tipo_tarifa WHERE codigo = 'SUBVENCIONADO';
  SELECT COUNT(*) INTO v_n FROM combustible WHERE nombre IN ('GASOLINA', 'DIESEL');
  IF v_n <> 2 THEN
    RAISE_APPLICATION_ERROR(-20065, 'Faltan los combustibles base de 02.');
  END IF;

  FOR e IN (
    SELECT id_estacion, codigo_anh
    FROM estacion_servicio
    WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c')
    ORDER BY codigo_anh
  ) LOOP
    FOR c IN (
      SELECT id_combustible, CASE nombre WHEN 'GASOLINA' THEN 'GAS' ELSE 'DIE' END sigla
      FROM combustible WHERE nombre IN ('GASOLINA', 'DIESEL')
    ) LOOP
      SELECT COUNT(*), MIN(id_tanque) INTO v_n, v_tanque
      FROM tanque
      WHERE id_estacion = e.id_estacion AND id_combustible = c.id_combustible;

      IF v_n = 0 THEN
        INSERT INTO tanque (id_estacion, id_combustible, codigo, capacidad, stock_inicial, fecha_inicio)
        VALUES (e.id_estacion, c.id_combustible, 'T-SINT-' || c.sigla,
                12000 + 1000 * MOD(TO_NUMBER(SUBSTR(e.codigo_anh, -3)), 5),
                2000, TIMESTAMP '2026-11-01 00:00:00')
        RETURNING id_tanque INTO v_tanque;
      END IF;

      SELECT COUNT(*) INTO v_n
      FROM surtidor WHERE id_tanque = v_tanque AND estado = 'ACTIVO';

      v_faltan := GREATEST(0, 2 - v_n);
      FOR j IN 1 .. v_faltan LOOP
        INSERT INTO surtidor (id_tanque, id_estacion, id_combustible, codigo, estado)
        VALUES (v_tanque, e.id_estacion, c.id_combustible,
                'M-SINT-' || c.sigla || '-' || TO_CHAR(v_n + j, 'FM00'), 'ACTIVO');
      END LOOP;

      -- Mantiene intacto el caso base de conciliacion de 1413 L.
      IF e.codigo_anh <> 'ANH-FICT-001' OR v_tanque <> 1 THEN
        SELECT capacidad, stock_inicial, fecha_inicio INTO v_cap, v_stock, v_inicio
        FROM tanque WHERE id_tanque = v_tanque;
        v_hora := v_inicio + INTERVAL '6' HOUR;
        v_hora_aj := v_inicio + INTERVAL '7' HOUR;
        v_hora_med := v_inicio + INTERVAL '8' HOUR;
        v_rec := LEAST(1500, v_cap - v_stock);
        v_doc := 'REC-SINT-' || SUBSTR(e.codigo_anh, -3) || '-' || c.sigla;

        IF v_rec <= 0 OR v_stock + v_rec < 5 THEN
          RAISE_APPLICATION_ERROR(-20066, 'Tanque sin margen para el escenario inicial: ' || v_doc);
        END IF;

        INSERT INTO recepcion_combustible
          (id_tanque, id_estacion, id_entidad, id_combustible, id_tipo_tarifa,
           cantidad, fecha_hora, nro_documento)
        SELECT v_tanque, e.id_estacion, v_proveedor, c.id_combustible, v_tarifa,
               v_rec, v_hora, v_doc FROM dual
        WHERE NOT EXISTS (
          SELECT 1 FROM recepcion_combustible WHERE nro_documento = v_doc
        );

        INSERT INTO ajuste_inventario (id_tanque, fecha_hora, cantidad, motivo)
        SELECT v_tanque, v_hora_aj, -5, 'Merma simulada de apertura' FROM dual
        WHERE NOT EXISTS (
          SELECT 1 FROM ajuste_inventario
          WHERE id_tanque = v_tanque AND fecha_hora = v_hora_aj
            AND motivo = 'Merma simulada de apertura'
        );

        INSERT INTO medicion_tanque (id_tanque, fecha_hora, cantidad, observacion)
        SELECT v_tanque, v_hora_med, v_stock + v_rec - 5,
               'Lectura simulada antes de despachos' FROM dual
        WHERE NOT EXISTS (
          SELECT 1 FROM medicion_tanque WHERE id_tanque = v_tanque AND fecha_hora = v_hora_med
        );
      END IF;

      SELECT COUNT(*) INTO v_n FROM tanque t
      WHERE t.id_tanque = v_tanque
        AND (SELECT COUNT(*) FROM surtidor s
             WHERE s.id_tanque = t.id_tanque AND s.estado = 'ACTIVO') >= 2
        AND EXISTS (SELECT 1 FROM recepcion_combustible r WHERE r.id_tanque = t.id_tanque)
        AND EXISTS (SELECT 1 FROM ajuste_inventario a WHERE a.id_tanque = t.id_tanque)
        AND EXISTS (SELECT 1 FROM medicion_tanque m WHERE m.id_tanque = t.id_tanque);
      IF v_n <> 1 THEN
        RAISE_APPLICATION_ERROR(-20067, 'Infraestructura o inventario incompleto: ' || e.codigo_anh || '/' || c.sigla);
      END IF;
    END LOOP;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('20 estaciones verificadas con infraestructura e inventario de apertura.');
END;
/

SELECT e.codigo_anh,
       (SELECT COUNT(*) FROM tanque t WHERE t.id_estacion = e.id_estacion) AS tanques,
       (SELECT COUNT(*) FROM surtidor s WHERE s.id_estacion = e.id_estacion) AS surtidores,
       (SELECT COUNT(*) FROM recepcion_combustible r WHERE r.id_estacion = e.id_estacion) AS recepciones,
       (SELECT COUNT(*) FROM medicion_tanque m JOIN tanque t ON t.id_tanque = m.id_tanque
         WHERE t.id_estacion = e.id_estacion) AS mediciones,
       (SELECT COUNT(*) FROM ajuste_inventario a JOIN tanque t ON t.id_tanque = a.id_tanque
         WHERE t.id_estacion = e.id_estacion) AS ajustes
FROM estacion_servicio e
WHERE REGEXP_LIKE(e.codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c')
ORDER BY e.codigo_anh;

SELECT d.nombre AS departamento, m.nombre AS municipio, COUNT(*) AS estaciones
FROM estacion_servicio e
JOIN municipio m ON m.id_municipio = e.id_municipio
JOIN departamento d ON d.id_departamento = m.id_departamento
WHERE REGEXP_LIKE(e.codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c')
GROUP BY d.nombre, m.nombre
ORDER BY d.nombre, m.nombre;



-- Ejecutar en SQL*Plus, en el esquema de pruebas, despues de 02 y 06.
-- Conserva las dos cuentas base y completa 1000 cuentas de aplicacion.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  v_base NUMBER;
  v_total NUMBER;
  v_operador rol.id_rol%TYPE;
  v_persona persona.id_persona%TYPE;
  v_estacion estacion_servicio.id_estacion%TYPE;
  v_ci persona.ci%TYPE;
  v_username usuario_sistema.username%TYPE;
  v_codigo estacion_servicio.codigo_anh%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_base
  FROM usuario_sistema
  WHERE username IN ('operador.cbba', 'auditor.demo');

  IF v_base <> 2 THEN
    RAISE_APPLICATION_ERROR(-20071, 'Faltan las dos cuentas de 02_datos_ficticios.sql.');
  END IF;

  SELECT COUNT(*) INTO v_total
  FROM estacion_servicio
  WHERE REGEXP_LIKE(codigo_anh, '^ANH-FICT-(00[1-9]|01[0-9]|020)$', 'c');

  IF v_total <> 20 THEN
    RAISE_APPLICATION_ERROR(-20072, 'Ejecuta primero 06_estaciones_sinteticas.sql.');
  END IF;

  SELECT id_rol INTO v_operador FROM rol WHERE nombre = 'OPERADOR_ESTACION';

  FOR n IN 1 .. 998 LOOP
    v_ci := 'CI-FICT-USR-' || TO_CHAR(n, 'FM0000');
    v_username := 'operador.fict.' || TO_CHAR(n, 'FM0000');
    v_codigo := 'ANH-FICT-' || TO_CHAR(MOD(n - 1, 20) + 1, 'FM000');

    SELECT id_estacion INTO v_estacion
    FROM estacion_servicio WHERE codigo_anh = v_codigo;

    MERGE INTO persona p
    USING (SELECT v_ci ci, 'Persona ' || TO_CHAR(n, 'FM0000') nombres FROM dual) s
    ON (p.ci = s.ci)
    WHEN NOT MATCHED THEN
      INSERT (ci, nombres, apellidos)
      VALUES (s.ci, s.nombres, 'Prueba Sintetica');

    SELECT id_persona INTO v_persona FROM persona WHERE ci = v_ci;

    MERGE INTO usuario_sistema u
    USING (SELECT v_username username FROM dual) s
    ON (u.username = s.username)
    WHEN NOT MATCHED THEN
      INSERT (id_persona, id_rol, id_estacion, username, password_hash, estado, fecha_creacion)
      VALUES (v_persona, v_operador, v_estacion, s.username,
              'HASH_FICTICIO_NO_UTILIZABLE', 'ACTIVO', DATE '2026-01-01');

    SELECT COUNT(*) INTO v_total
    FROM usuario_sistema
    WHERE username = v_username
      AND id_persona = v_persona
      AND id_rol = v_operador
      AND id_estacion = v_estacion;

    IF v_total <> 1 THEN
      RAISE_APPLICATION_ERROR(-20073, 'Cuenta existente con otra asignacion: ' || v_username);
    END IF;
  END LOOP;

  SELECT COUNT(*) INTO v_total
  FROM usuario_sistema
  WHERE REGEXP_LIKE(username, '^operador[.]fict[.](000[1-9]|00[1-9][0-9]|0[1-8][0-9]{2}|09[0-8][0-9]|099[0-8])$', 'c');

  IF v_total <> 998 THEN
    RAISE_APPLICATION_ERROR(-20074, 'Se esperaban 998 cuentas generadas.');
  END IF;

  DBMS_OUTPUT.PUT_LINE('Cuentas base: ' || v_base);
  DBMS_OUTPUT.PUT_LINE('Cuentas generadas verificadas: ' || v_total);
  DBMS_OUTPUT.PUT_LINE('Total del conjunto sintetico: ' || (v_base + v_total));
END;
/

SELECT COUNT(*) AS total_usuarios_del_esquema FROM usuario_sistema;

SELECT e.codigo_anh, COUNT(*) AS operadores_generados
FROM usuario_sistema u
JOIN estacion_servicio e ON e.id_estacion = u.id_estacion
WHERE REGEXP_LIKE(u.username, '^operador[.]fict[.](000[1-9]|00[1-9][0-9]|0[1-8][0-9]{2}|09[0-8][0-9]|099[0-8])$', 'c')
GROUP BY e.codigo_anh
ORDER BY e.codigo_anh;



-- SQL*Plus. Ejecutar en una sesion dedicada del esquema de pruebas.
-- Requiere 02_datos_ficticios.sql y 07_usuarios_sinteticos.sql.
-- Conserva la placa 1234ABC y agrega 1499 vehiculos reproducibles.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
  v_ok NUMBER;
  v_veh vehiculo.id_vehiculo%TYPE;
  v_persona persona.id_persona%TYPE;
  v_ficha ficha_aduana.id_ficha%TYPE;
  v_comb combustible.id_combustible%TYPE;
  v_cap ficha_aduana.capacidad_tanque_lt%TYPE;
  v_anio ficha_aduana.anio_modelo%TYPE;
  v_uso tipo_uso.id_tipo_uso%TYPE;
  v_suf VARCHAR2(4);
  v_placa vehiculo.placa%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_ok FROM vehiculo WHERE placa = '1234ABC';
  IF v_ok <> 1 THEN
    RAISE_APPLICATION_ERROR(-20081, 'Falta el vehiculo base del script 02.');
  END IF;

  SELECT COUNT(*) INTO v_ok FROM persona
  WHERE REGEXP_LIKE(ci, '^CI-FICT-USR-(000[1-9]|00[1-9][0-9]|0[1-8][0-9]{2}|09[0-8][0-9]|099[0-8])$', 'c');
  IF v_ok <> 998 THEN
    RAISE_APPLICATION_ERROR(-20082, 'Ejecuta primero el script 07 de usuarios.');
  END IF;

  FOR n IN 1 .. 1499 LOOP
    v_suf := TO_CHAR(n, 'FM0000');
    v_placa := 'FICT-V' || v_suf;
    -- Cuatro fichas base; uso particular, de carga o publico segun perfil.
    v_ficha := MOD(n - 1, 4) + 1;
    v_uso := CASE v_ficha WHEN 2 THEN 3 WHEN 4 THEN 2 ELSE 1 END;

    SELECT id_combustible, capacidad_tanque_lt, anio_modelo
      INTO v_comb, v_cap, v_anio
    FROM ficha_aduana WHERE id_ficha = v_ficha;

    SELECT id_persona INTO v_persona FROM persona
    WHERE ci = 'CI-FICT-USR-' || TO_CHAR(MOD(n - 1, 998) + 1, 'FM0000');

    MERGE INTO vehiculo v
    USING (SELECT v_placa placa FROM dual) s
    ON (v.placa = s.placa)
    WHEN NOT MATCHED THEN
      INSERT (id_ficha, id_tipo_uso, placa, nro_chasis, nro_motor, anio, estado)
      VALUES (v_ficha, v_uso, s.placa, 'CHASIS-FICT-V' || v_suf,
              'MOTOR-FICT-V' || v_suf, v_anio, 'ACTIVO');

    SELECT id_vehiculo INTO v_veh FROM vehiculo
    WHERE placa = v_placa AND id_ficha = v_ficha AND id_tipo_uso = v_uso
      AND nro_chasis = 'CHASIS-FICT-V' || v_suf;

    MERGE INTO vehiculo_combustible c
    USING (SELECT v_veh veh, v_comb comb FROM dual) s
    ON (c.id_vehiculo = s.veh AND c.id_combustible = s.comb)
    WHEN NOT MATCHED THEN
      INSERT (id_vehiculo, id_combustible, capacidad_lt, origen_instalacion)
      VALUES (s.veh, s.comb, v_cap, 'FABRICA');

    SELECT COUNT(*) INTO v_ok FROM vehiculo_combustible
    WHERE id_vehiculo = v_veh AND id_combustible = v_comb AND capacidad_lt = v_cap;
    IF v_ok <> 1 THEN
      RAISE_APPLICATION_ERROR(-20083, 'Configuracion incompatible: ' || v_placa);
    END IF;

    INSERT INTO registro_ruat (id_persona, id_vehiculo, nro_inscripcion, fecha_inicio)
    SELECT v_persona, v_veh, 'RUAT-FICT-V' || v_suf, DATE '2025-01-01'
    FROM dual
    WHERE NOT EXISTS (
      SELECT 1 FROM registro_ruat WHERE id_vehiculo = v_veh AND fecha_fin IS NULL
    );

    SELECT COUNT(*) INTO v_ok FROM registro_ruat
    WHERE id_vehiculo = v_veh AND id_persona = v_persona
      AND nro_inscripcion = 'RUAT-FICT-V' || v_suf AND fecha_fin IS NULL;
    IF v_ok <> 1 THEN
      RAISE_APPLICATION_ERROR(-20084, 'Titularidad abierta incompatible: ' || v_placa);
    END IF;
  END LOOP;

  SELECT COUNT(*) INTO v_ok FROM vehiculo
  WHERE placa = '1234ABC'
     OR (REGEXP_LIKE(placa, '^FICT-V[0-9]{4}$', 'c')
         AND placa BETWEEN 'FICT-V0001' AND 'FICT-V1499');
  IF v_ok <> 1500 THEN
    RAISE_APPLICATION_ERROR(-20085, 'Se esperaban 1500 vehiculos del conjunto sintetico.');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Vehiculos del conjunto sintetico verificados: ' || v_ok);
END;
/

SELECT COUNT(*) AS total_vehiculos_del_esquema FROM vehiculo;

SELECT f.modelo, f.cilindrada_cc, f.capacidad_tanque_lt, COUNT(*) AS vehiculos
FROM vehiculo v JOIN ficha_aduana f ON f.id_ficha = v.id_ficha
WHERE v.placa = '1234ABC'
   OR (REGEXP_LIKE(v.placa, '^FICT-V[0-9]{4}$', 'c')
       AND v.placa BETWEEN 'FICT-V0001' AND 'FICT-V1499')
GROUP BY f.modelo, f.cilindrada_cc, f.capacidad_tanque_lt
ORDER BY f.modelo;

SELECT cantidad_vehiculos, COUNT(*) AS titulares
FROM (
  SELECT r.id_persona, COUNT(*) AS cantidad_vehiculos
  FROM registro_ruat r JOIN vehiculo v ON v.id_vehiculo = r.id_vehiculo
  WHERE r.fecha_fin IS NULL
    AND (v.placa = '1234ABC'
         OR (REGEXP_LIKE(v.placa, '^FICT-V[0-9]{4}$', 'c')
             AND v.placa BETWEEN 'FICT-V0001' AND 'FICT-V1499'))
  GROUP BY r.id_persona
)
GROUP BY cantidad_vehiculos
ORDER BY cantidad_vehiculos;



PROMPT Generando operaciones y escenarios. Todos los parametros son ficticios.
DECLARE
 tx NUMBER; veh NUMBER; titular NUMBER; comb NUMBER; cap NUMBER; est NUMBER;
 boca NUMBER; op NUMBER; pr NUMBER; pu NUMBER; permiso NUMBER; regla_cap NUMBER;
 litros NUMBER; fh TIMESTAMP; dia NUMBER; sitio NUMBER; es_bidon BOOLEAN; exceso BOOLEAN;
 n NUMBER; v_estado VARCHAR2(10); despacho VARCHAR2(15); clase VARCHAR2(20);
BEGIN
 SELECT COUNT(*) INTO n FROM transaccion WHERE id_transaccion IN (1,2);
 IF n<>2 THEN raise_application_error(-20202,'Falta la demostracion base esperada'); END IF;

 INSERT INTO huella_digital(id_persona,plantilla_hash,fecha_registro,estado)
 SELECT id_persona,RAWTOHEX(STANDARD_HASH('NO-BIOMETRICA:'||ci,'SHA256')),DATE '2026-10-01','ACTIVA'
 FROM persona WHERE ci LIKE 'CI-FICT-USR-%';
 INSERT INTO tipo_cambio(id_entidad,fecha,valor_bs_usd)
 SELECT 5,DATE '2026-11-01'+LEVEL-1,7 FROM dual CONNECT BY LEVEL<=181;
 INSERT INTO tiempo_viaje VALUES(1,2,14,30,DATE '2026-10-01');
 INSERT INTO tiempo_viaje VALUES(2,1,14,30,DATE '2026-10-01');
 INSERT INTO permiso_bidon(id_persona,id_combustible,id_entidad,id_tipo_periodo,motivo,cantidad_maxima,fecha_inicio,fecha_fin,estado)
 VALUES(1,1,1,1,'Uso de laboratorio: equipo estacionario',20,DATE '2026-11-01',DATE '2027-05-01','VIGENTE')
 RETURNING id_permiso INTO permiso;
 INSERT INTO regla(id_tipo_regla,valor_limite,tipo_limite,accion,descripcion,vigente_desde,id_usuario_crea)
 VALUES(3,100,'INDIVIDUAL','GENERAR_ALERTA','LAB-6M: capacidad individual de cualquier vehiculo, sin filtro geografico',DATE '2026-11-01',2)
 RETURNING id_regla INTO regla_cap;
 FOR c IN 1..2 LOOP
   INSERT INTO regla_combustible(id_regla,id_combustible) VALUES(regla_cap,c);
   INSERT INTO precio_combustible(id_combustible,id_tipo_tarifa,precio_bs,vigente_desde)
   VALUES(c,2,CASE c WHEN 1 THEN 8 ELSE 9 END,DATE '2026-11-01');
 END LOOP;

 FOR i IN 1..49998 LOOP
   dia:=FLOOR((i-1)*181/49998);
   fh:=TIMESTAMP '2026-11-01 09:00:00'+NUMTODSINTERVAL(dia,'DAY')
       +NUMTODSINTERVAL(((i-1)-CEIL(dia*49998/181))*175,'SECOND');
   sitio:=1+MOD(i-1+TRUNC((i-1)/20),20);
   IF sitio=1 AND dia<=9 THEN sitio:=2; END IF; -- conserva la medicion original del tanque 1
   SELECT id_estacion INTO est FROM estacion_servicio WHERE codigo_anh='ANH-FICT-'||TO_CHAR(sitio,'FM000');
   SELECT MIN(id_usuario) INTO op FROM usuario_sistema WHERE id_estacion=est AND estado='ACTIVO';
   es_bidon:=MOD(i,1000)=0;
   IF es_bidon THEN
     comb:=1; titular:=1; litros:=10; clase:='COMPRA_BIDON'; exceso:=FALSE;
   ELSE
     SELECT v.id_vehiculo,r.id_persona,c.id_combustible,c.capacidad_lt
       INTO veh,titular,comb,cap FROM vehiculo v
       JOIN registro_ruat r ON r.id_vehiculo=v.id_vehiculo AND r.fecha_fin IS NULL
       JOIN vehiculo_combustible c ON c.id_vehiculo=v.id_vehiculo
       WHERE v.placa='FICT-V'||TO_CHAR(1+MOD(i-1,1499),'FM0000');
     litros:=CASE WHEN MOD(i,211)=0 THEN cap+5 ELSE ROUND(cap*(25+MOD(i,50))/100,2) END;
     exceso:=litros>cap; clase:='CARGA_VEHICULAR';
   END IF;
   IF exceso THEN v_estado:='OBSERVADA'; despacho:='NO_DESPACHADA';
   ELSE v_estado:='APROBADA'; despacho:='DESPACHADA'; END IF;
   SELECT CASE MOD(i,2) WHEN 0 THEN MIN(id_surtidor) ELSE MAX(id_surtidor) END INTO boca
     FROM surtidor WHERE id_estacion=est AND id_combustible=comb AND estado='ACTIVO';
   SELECT id_precio,precio_bs INTO pr,pu FROM precio_combustible
    WHERE id_combustible=comb AND id_tipo_tarifa=2 AND vigente_desde<=CAST(fh AS DATE)
      AND (vigente_hasta IS NULL OR vigente_hasta>CAST(fh AS DATE));
   INSERT INTO transaccion(id_surtidor,id_persona,id_usuario,tipo_transaccion,fecha_hora,estado,estado_despacho)
   VALUES(boca,titular,op,clase,fh,v_estado,despacho) RETURNING id_transaccion INTO tx;
   IF es_bidon THEN
     INSERT INTO compra_bidon(id_transaccion,id_permiso,nro_bidones,capacidad_bidon_lt) VALUES(tx,permiso,1,10);
   ELSE
     INSERT INTO carga_vehicular(id_transaccion,id_vehiculo) VALUES(tx,veh);
   END IF;
   INSERT INTO detalle_transaccion(id_transaccion,id_combustible,id_tipo_tarifa,id_precio,cantidad,precio_unitario_bs,monto_bs)
   VALUES(tx,comb,2,pr,litros,pu,ROUND(litros*pu,2));
 END LOOP;

 -- Deteccion a partir de los datos almacenados, no del numero de iteracion.
 INSERT INTO alerta(id_regla,id_transaccion,id_vehiculo,fecha,nivel,detalle,estado,
   valor_observado,valor_umbral_aplicado,id_unidad_evaluacion,clave_deteccion,origen_evidencia)
 SELECT regla_cap,t.id_transaccion,c.id_vehiculo,t.fecha_hora,'ALTA','Solicitud mayor que capacidad capturada; despacho retenido.',
 'PENDIENTE',d.cantidad,c.capacidad_aplicada_lt,c.id_unidad_capacidad,'LAB6-CAP-'||t.id_transaccion,'CALCULADA'
 FROM transaccion t JOIN carga_vehicular c ON c.id_transaccion=t.id_transaccion
 JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
 WHERE t.id_transaccion NOT IN (1,2) AND d.cantidad>c.capacidad_aplicada_lt;

 -- Conciliacion: reponer al cierre exactamente lo efectivamente despachado (escenario controlado).
 FOR r IN (
 SELECT s.id_tanque,s.id_estacion,t.id_combustible,TRUNC(CAST(t.fecha_hora AS DATE)) fecha,SUM(d.cantidad) salida
 FROM transaccion t JOIN detalle_transaccion d ON d.id_transaccion=t.id_transaccion
 JOIN surtidor s ON s.id_surtidor=t.id_surtidor
 WHERE t.id_transaccion NOT IN (1,2) AND t.estado_despacho='DESPACHADA'
 GROUP BY s.id_tanque,s.id_estacion,t.id_combustible,TRUNC(CAST(t.fecha_hora AS DATE))
 ) LOOP
   SELECT cantidad INTO n FROM medicion_tanque WHERE id_tanque=r.id_tanque
   ORDER BY fecha_hora FETCH FIRST 1 ROW ONLY;
   IF r.salida>n THEN raise_application_error(-20203,'Salida diaria superior al saldo de apertura'); END IF;
   INSERT INTO recepcion_combustible(id_tanque,id_estacion,id_entidad,id_combustible,id_tipo_tarifa,cantidad,fecha_hora,nro_documento)
   VALUES(r.id_tanque,r.id_estacion,2,r.id_combustible,2,r.salida,r.fecha+23/24,'LAB6-'||r.id_tanque||'-'||TO_CHAR(r.fecha,'YYYYMMDD'));
   INSERT INTO medicion_tanque(id_tanque,fecha_hora,cantidad,observacion)
   VALUES(r.id_tanque,r.fecha+23.5/24,n,'Cierre simulado tras reposicion');
 END LOOP;
 INSERT INTO auditoria(id_usuario,tabla,operacion,id_registro,valor_nuevo,fecha_hora)
 VALUES(2,'TRANSACCION','INSERT','LAB-6M','Carga sintetica integral',TIMESTAMP '2027-04-30 23:59:00');
END;
/
SET CONSTRAINTS ALL IMMEDIATE;
DECLARE
 n NUMBER;
 PROCEDURE comprobar(obtenido NUMBER, esperado NUMBER, etiqueta VARCHAR2) IS
 BEGIN IF obtenido<>esperado THEN raise_application_error(-20204,etiqueta||': esperado '||esperado||', obtenido '||obtenido); END IF; END;
BEGIN
 SELECT COUNT(*) INTO n FROM transaccion; comprobar(n,50000,'Operaciones');
 SELECT COUNT(*) INTO n FROM detalle_transaccion; comprobar(n,50000,'Detalles');
 SELECT COUNT(*) INTO n FROM usuario_sistema; comprobar(n,1000,'Usuarios');
 SELECT COUNT(*) INTO n FROM vehiculo; comprobar(n,1500,'Vehiculos');
 SELECT COUNT(*) INTO n FROM estacion_servicio; comprobar(n,20,'Estaciones');
 SELECT COUNT(DISTINCT TRUNC(CAST(fecha_hora AS DATE))) INTO n FROM transaccion
 WHERE fecha_hora>=DATE '2026-11-01' AND fecha_hora<DATE '2027-05-01'; comprobar(n,181,'Dias');
 SELECT COUNT(*) INTO n FROM alerta WHERE clave_deteccion LIKE 'LAB6-CAP-%'; comprobar(n,236,'Alertas calculadas');
 SELECT COUNT(*) INTO n FROM compra_bidon; comprobar(n,49,'Compras en bidon');
 SELECT COUNT(*) INTO n FROM unidad_medida WHERE ROWNUM=1; comprobar(n,1,'Cobertura unidad_medida');
 SELECT COUNT(*) INTO n FROM entidad WHERE ROWNUM=1; comprobar(n,1,'Cobertura entidad');
 SELECT COUNT(*) INTO n FROM marca WHERE ROWNUM=1; comprobar(n,1,'Cobertura marca');
 SELECT COUNT(*) INTO n FROM departamento WHERE ROWNUM=1; comprobar(n,1,'Cobertura departamento');
 SELECT COUNT(*) INTO n FROM tipo_periodo WHERE ROWNUM=1; comprobar(n,1,'Cobertura tipo_periodo');
 SELECT COUNT(*) INTO n FROM tipo_regla WHERE ROWNUM=1; comprobar(n,1,'Cobertura tipo_regla');
 SELECT COUNT(*) INTO n FROM tipo_tarifa WHERE ROWNUM=1; comprobar(n,1,'Cobertura tipo_tarifa');
 SELECT COUNT(*) INTO n FROM tipo_vehiculo WHERE ROWNUM=1; comprobar(n,1,'Cobertura tipo_vehiculo');
 SELECT COUNT(*) INTO n FROM tipo_uso WHERE ROWNUM=1; comprobar(n,1,'Cobertura tipo_uso');
 SELECT COUNT(*) INTO n FROM rol WHERE ROWNUM=1; comprobar(n,1,'Cobertura rol');
 SELECT COUNT(*) INTO n FROM persona WHERE ROWNUM=1; comprobar(n,1,'Cobertura persona');
 SELECT COUNT(*) INTO n FROM municipio WHERE ROWNUM=1; comprobar(n,1,'Cobertura municipio');
 SELECT COUNT(*) INTO n FROM combustible WHERE ROWNUM=1; comprobar(n,1,'Cobertura combustible');
 SELECT COUNT(*) INTO n FROM estacion_servicio WHERE ROWNUM=1; comprobar(n,1,'Cobertura estacion_servicio');
 SELECT COUNT(*) INTO n FROM tanque WHERE ROWNUM=1; comprobar(n,1,'Cobertura tanque');
 SELECT COUNT(*) INTO n FROM medicion_tanque WHERE ROWNUM=1; comprobar(n,1,'Cobertura medicion_tanque');
 SELECT COUNT(*) INTO n FROM ajuste_inventario WHERE ROWNUM=1; comprobar(n,1,'Cobertura ajuste_inventario');
 SELECT COUNT(*) INTO n FROM surtidor WHERE ROWNUM=1; comprobar(n,1,'Cobertura surtidor');
 SELECT COUNT(*) INTO n FROM ficha_aduana WHERE ROWNUM=1; comprobar(n,1,'Cobertura ficha_aduana');
 SELECT COUNT(*) INTO n FROM vehiculo WHERE ROWNUM=1; comprobar(n,1,'Cobertura vehiculo');
 SELECT COUNT(*) INTO n FROM vehiculo_combustible WHERE ROWNUM=1; comprobar(n,1,'Cobertura vehiculo_combustible');
 SELECT COUNT(*) INTO n FROM registro_ruat WHERE ROWNUM=1; comprobar(n,1,'Cobertura registro_ruat');
 SELECT COUNT(*) INTO n FROM registro_beneficio WHERE ROWNUM=1; comprobar(n,1,'Cobertura registro_beneficio');
 SELECT COUNT(*) INTO n FROM huella_digital WHERE ROWNUM=1; comprobar(n,1,'Cobertura huella_digital');
 SELECT COUNT(*) INTO n FROM usuario_sistema WHERE ROWNUM=1; comprobar(n,1,'Cobertura usuario_sistema');
 SELECT COUNT(*) INTO n FROM regla WHERE ROWNUM=1; comprobar(n,1,'Cobertura regla');
 SELECT COUNT(*) INTO n FROM regla_combustible WHERE ROWNUM=1; comprobar(n,1,'Cobertura regla_combustible');
 SELECT COUNT(*) INTO n FROM tipo_cambio WHERE ROWNUM=1; comprobar(n,1,'Cobertura tipo_cambio');
 SELECT COUNT(*) INTO n FROM precio_combustible WHERE ROWNUM=1; comprobar(n,1,'Cobertura precio_combustible');
 SELECT COUNT(*) INTO n FROM transaccion WHERE ROWNUM=1; comprobar(n,1,'Cobertura transaccion');
 SELECT COUNT(*) INTO n FROM detalle_transaccion WHERE ROWNUM=1; comprobar(n,1,'Cobertura detalle_transaccion');
 SELECT COUNT(*) INTO n FROM permiso_bidon WHERE ROWNUM=1; comprobar(n,1,'Cobertura permiso_bidon');
 SELECT COUNT(*) INTO n FROM recepcion_combustible WHERE ROWNUM=1; comprobar(n,1,'Cobertura recepcion_combustible');
 SELECT COUNT(*) INTO n FROM referencia_consumo WHERE ROWNUM=1; comprobar(n,1,'Cobertura referencia_consumo');
 SELECT COUNT(*) INTO n FROM alerta WHERE ROWNUM=1; comprobar(n,1,'Cobertura alerta');
 SELECT COUNT(*) INTO n FROM carga_vehicular WHERE ROWNUM=1; comprobar(n,1,'Cobertura carga_vehicular');
 SELECT COUNT(*) INTO n FROM compra_bidon WHERE ROWNUM=1; comprobar(n,1,'Cobertura compra_bidon');
 SELECT COUNT(*) INTO n FROM auditoria WHERE ROWNUM=1; comprobar(n,1,'Cobertura auditoria');
 SELECT COUNT(*) INTO n FROM tiempo_viaje WHERE ROWNUM=1; comprobar(n,1,'Cobertura tiempo_viaje');
 SELECT COUNT(*) INTO n FROM historial_alerta WHERE ROWNUM=1; comprobar(n,1,'Cobertura historial_alerta');
 SELECT COUNT(*) INTO n FROM version_esquema WHERE ROWNUM=1; comprobar(n,1,'Cobertura version_esquema');
END;
/
SELECT TO_CHAR(fecha_hora,'YYYY-MM') mes,COUNT(*) operaciones,
 SUM(CASE WHEN estado_despacho='DESPACHADA' THEN 1 ELSE 0 END) despachadas,
 SUM(CASE WHEN estado_despacho='NO_DESPACHADA' THEN 1 ELSE 0 END) retenidas
 FROM transaccion GROUP BY TO_CHAR(fecha_hora,'YYYY-MM') ORDER BY mes;
SELECT origen_evidencia,COUNT(*) alertas FROM alerta GROUP BY origen_evidencia;
COMMIT;
PROMPT CARGA INTEGRAL CONFIRMADA
EXIT SUCCESS

