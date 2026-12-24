SET ECHO ON
SET FEEDBACK ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

BEGIN
    IF USER <> 'FUEL_APP' OR SYS_CONTEXT('USERENV', 'CON_NAME') <> 'FREEPDB1' THEN
        RAISE_APPLICATION_ERROR(-20000, 'Conectate como FUEL_APP a FREEPDB1.');
    END IF;
END;
/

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
    direccion, latitud, longitud, estado, origen_ubicacion,fuente_ubicacion,fecha_ubicacion
) VALUES (
    1, 1, 'ANH-FICT-001', 'Estacion Central Cochabamba',
    'Av. Blanco Galindo km 2',
    -17.394000, -66.178000, 'ACTIVA', 'APROXIMADA','Fixture geografico de laboratorio',DATE '2026-05-31'
);

INSERT INTO estacion_servicio (
    id_estacion, id_municipio, codigo_anh, nombre,
    direccion, latitud, longitud, estado, origen_ubicacion,fuente_ubicacion,fecha_ubicacion
) VALUES (
    2, 2, 'ANH-FICT-002', 'Estacion Quillacollo',
    'Av. Blanco Galindo km 11',
    -17.392500, -66.276000, 'ACTIVA', 'APROXIMADA','Fixture geografico de laboratorio',DATE '2026-05-31'
);

INSERT INTO estacion_servicio (
    id_estacion, id_municipio, codigo_anh, nombre,
    direccion, latitud, longitud, estado, origen_ubicacion,fuente_ubicacion,fecha_ubicacion
) VALUES (
    3, 3, 'ANH-FICT-003', 'Estacion Sacaba',
    'Av. Villazon km 8',
    -17.403000, -66.043000, 'ACTIVA', 'APROXIMADA','Fixture geografico de laboratorio',DATE '2026-05-31'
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
    'BAJA',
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
COMMIT;
