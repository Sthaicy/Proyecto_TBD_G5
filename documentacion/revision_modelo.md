# Modelo y reglas del sistema

El modelo inicial tiene 43 tablas. `sql/02_logica_negocio.sql` añade
`alerta_operacion`, para un total de 44. `sql/08_seguimiento_alertas.sql`
actualiza de forma idempotente las evaluaciones y responsables de alertas antes
de instalar el motor. `sql/06_registro_accesos.sql` crea de forma idempotente el
registro de accesos al actualizar bases existentes. No se necesita otra VM ni otra base.
Los procedimientos PL/SQL residen en el Oracle que guarda los datos; el backend
los invoca y confirma la venta y las alertas en una única transacción.

| Grupo | Tablas principales |
|---|---|
| Personas y acceso | persona, usuario_sistema, rol, huella_digital |
| Vehículos | ficha_aduana, vehiculo, vehiculo_combustible, registro_ruat, registro_beneficio |
| Estaciones e inventario | estacion_servicio, tanque, surtidor, recepcion_combustible, medicion_tanque, ajuste_inventario |
| Operaciones | transaccion, carga_vehicular, compra_bidon, detalle_transaccion |
| Configuración | regla, tipo_regla, regla_combustible, tipo_periodo, referencia_consumo, tiempo_viaje |
| Precios | tipo_tarifa, precio_combustible, tipo_cambio |
| Seguimiento | alerta, alerta_operacion, evaluacion_regla, historial_alerta, auditoria |

La severidad se calcula por proporción del exceso: BAJA hasta 10%, MEDIA hasta
25%, ALTA hasta 50% y CRÍTICA por encima de 50%. En reglas de geolocalización,
la proporción se mide inversamente respecto al tiempo mínimo. Las evaluaciones
sin información suficiente se guardan en `evaluacion_regla`, separadas de las
alertas de incumplimiento. El responsable se guarda aparte del revisor efectivo;
solo cuentas activas de Administrador, Auditor o Supervisor pueden asignarse.

## Semántica del motor

Se evalúan ventas vehiculares DESPACHADAS con sus detalles completos. Las ventanas
son `(inicio, fin]`, con desempate por identificador; no incorporan ventas futuras.
Las tarifas partidas se suman y no duplican la frecuencia. Repetir una evaluación
no duplica una alerta de la misma venta/regla. Se conservan umbral, valor observado,
ventana, regla/version y referencia. Las reglas ya utilizadas requieren versionado.

| Tipo | Significado del umbral |
|---|---|
| LIMITE_VOLUMEN | Litros del vehículo en todas las estaciones dentro del período. |
| CAPACIDAD_TANQUE | Porcentaje de la capacidad por venta; 100 = capacidad completa. |
| CAPACIDAD_ACUMULADA | Porcentaje de capacidad adquirido en la ventana; 200 = doble. |
| LIMITE_FRECUENCIA | Número entero de cargas del vehículo por período. |
| MULTIPLES_ESTACIONES | Número entero de estaciones distintas del vehículo en la ventana. |
| CONSUMO_ESPERADO | Porcentaje adicional sobre la referencia proporcional al período; 50 = +50 %. |
| GEOLOCALIZACION | Factor del tiempo mínimo de viaje entre municipios; 1 = 100 %. |
| MAX_VEHICULOS | Cantidad de vehículos vigentes del titular en RUAT. |
| CONCENTRACION_PROPIETARIO | Litros del titular cuando compra en al menos dos vehículos. |
| CUPO_SUBVENCIONADO | Litros subvencionados por vehículo/período; COBRAR_EXCEDENTE conserva la cotización internacional. |

Las alertas se disparan al superar el límite; geolocalización compara tiempo
observado menor al mínimo aplicable. Las referencias comparan adquisiciones,
no consumo físico medido. Si falta una referencia/ruta válida, el cálculo
correspondiente no genera evidencia ficticia. Se comparan cantidades en unidades
compatibles. Los períodos del catálogo se expresan en días positivos.

## Carga y controles

`Datos_Oficiales/cargar_todo.sql` coordina la carga definitiva. Los usuarios del
sistema se distinguen de los 1.000 titulares sin cuenta. Los datos de laboratorio
no representan operaciones reales de las estaciones cuyos nombres sirven de referencia.

El historial incluye seis meses de ventas, bidones, excesos no despachados,
recepciones y conciliaciones. El motor calcula patrones en cada venta despachada;
las alertas se vinculan a todas sus operaciones de respaldo. Las revisiones son
sintéticas y muestran pendientes, revisión, confirmación, descarte y atención.

`sql/05_verificar_sistema.sql` verifica el lote. Las pruebas automatizadas del
backend están en `web/backend/tests`; las pruebas Oracle solo usan esquemas
locales temporales. Los pequeños archivos de `tests/fixtures` nunca se cargan en Azure.
Para el reemplazo con conservación de cuentas, sigue `documentacion/flujo_alertas.md`.
