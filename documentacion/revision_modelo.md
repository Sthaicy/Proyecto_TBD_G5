# Modelo de datos

El esquema contiene **41 tablas**: 40 de negocio y `version_esquema` para control
tecnico. El escenario utiliza datos ficticios de estaciones y abastecimiento de
combustible. Las tablas expresan la estructura; la aplicacion y los procesos de
analisis deben ejecutar los flujos correspondientes.

## Organizacion

| Area | Tablas |
|---|---|
| Catalogos y ubicacion | `unidad_medida`, `entidad`, `marca`, `departamento`, `municipio`, `tipo_periodo`, `tipo_regla`, `tipo_tarifa`, `tipo_vehiculo`, `tipo_uso`, `combustible` |
| Estaciones e inventario | `estacion_servicio`, `tanque`, `surtidor`, `recepcion_combustible`, `medicion_tanque`, `ajuste_inventario` |
| Personas, vehiculos y beneficios | `persona`, `ficha_aduana`, `vehiculo`, `vehiculo_combustible`, `registro_ruat`, `registro_beneficio`, `huella_digital` |
| Cuentas y trazabilidad | `rol`, `usuario_sistema`, `auditoria` |
| Parametros y precios | `regla`, `regla_combustible`, `referencia_consumo`, `tipo_cambio`, `precio_combustible`, `tiempo_viaje` |
| Operaciones y alertas | `transaccion`, `detalle_transaccion`, `carga_vehicular`, `compra_bidon`, `permiso_bidon`, `alerta`, `historial_alerta` |
| Control tecnico | `version_esquema` |

## Controles principales

- `referencia_consumo`: categoria, uso, combustible, cilindrada, cantidad, periodo,
  vigencias y metodologia. Los rangos y fechas no pueden producir referencias
  simultaneas ambiguas para la misma categoria, uso y combustible.
- `regla`: estado, version y relacion con la version anterior. Los parametros de
  reglas utilizadas en alertas se conservan para explicar la evaluacion original.
- `alerta`: valor observado, umbral aplicado, unidad, ventana, referencia, origen
  y clave de deteccion. La evidencia original se conserva al revisar la alerta.
- `historial_alerta`: creacion y revisiones registradas por triggers. Cada cambio
  de estado requiere revisor, fecha y observacion y respeta las transiciones
  permitidas. El historial admite adicion, sin actualizacion ni eliminacion.
- `carga_vehicular`: conserva la capacidad aplicada a la carga y su unidad.
  La capacidad del ejemplo se captura desde la relacion vehiculo-combustible.
- `transaccion.estado_despacho`: distingue DESPACHADA, NO_DESPACHADA y POR_CONFIRMAR.
  Las vistas de inventario descuentan las operaciones DESPACHADA, incluso si su
  estado de investigacion es OBSERVADA.
- `registro_ruat`: evita periodos de propiedad superpuestos para un vehiculo.
  Se utilizan intervalos [inicio, fin): un periodo puede comenzar cuando termina otro.
- Las claves foraneas y restricciones vinculan combustible, surtidor, precio,
  tarifa y subtipo de operacion. La transaccion y su subtipo se insertan juntos
  antes de confirmar la transaccion SQL.
- `version_esquema`: registra la version tecnica instalada y su fecha y usuario;
  la instalacion lo completa automaticamente.

`v_balance_tanque` calcula el saldo con los movimientos registrados desde el inicio
del tanque. `v_conciliacion_tanque` compara el saldo y la lectura fisica a la fecha
de la ultima medicion. Las unidades se conservan por combustible.

## Datos de demostracion

`sql/02_datos_ficticios.sql` contiene tres referencias: automovil particular
(40 L de gasolina/24 h), camioneta de carga (60 L de diesel/24 h) y motocicleta
particular (6 L de gasolina/24 h). Son parametros inventados de abastecimiento
adquirido; no son normas ni mediciones de consumo del motor.

Las dos operaciones del automovil son de 30 y 55 L. La primera alerta conserva
la comparacion de 55 L contra la capacidad de 50 L y queda PENDIENTE. La segunda
compara 85 L adquiridos en 24 horas contra un limite ficticio de 60 L, vinculado
con la referencia de 40 L y un factor documentado de 1,5. Su revision pasa por
EN_REVISION hasta CONFIRMADA. Confirmar el umbral superado no demuestra fraude.

Los triggers generan cuatro eventos de historial: dos creaciones y dos revisiones.
La cuenta `auditor.demo` es ficticia y su hash es un marcador inutilizable para
iniciar sesion. Los ejemplos permiten consultar los flujos sin un motor automatico.

## Verificacion y alcance

`sql/04_pruebas_integridad.sql` verifica estructura y ejemplos con 49 comprobaciones.
`sql/05_pruebas_modelo.sql` verifica otros 31 controles con datos temporales que
se revierten. Las consultas estan en `sql/03_consultas_prueba.sql`.

La proteccion del historial es logica: el propietario del esquema puede cambiar
objetos. La separacion de cuentas, permisos y auditoria nativa debe implementarse
como parte de la seguridad del sistema. La tabla `auditoria` no sustituye por si
sola la auditoria nativa de Oracle.

La carga masiva, el motor automatico de reglas, los procedimientos operativos,
el dashboard, Cloud y la validacion de normalizacion, diagramas y diccionario
forman parte del desarrollo del proyecto. El conjunto de ejemplos permite probar
la estructura y no declara terminados esos entregables.
