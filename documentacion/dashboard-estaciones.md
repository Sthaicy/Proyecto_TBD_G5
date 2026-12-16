# Dashboard de estaciones

El mapa muestra el riesgo actual. Si una estación carece de coordenadas propias, aparece en la referencia municipal con un borde discontinuo. Al pulsar un punto compartido se puede elegir una estación. El color corresponde al riesgo más alto del grupo. Si también faltan las coordenadas municipales, la estación sigue disponible en el selector. El botón Ampliar mapa permite navegar en una vista más grande. La rueda y el doble clic acercan la zona señalada.

Los indicadores superiores, el volumen diario, los desgloses de alertas y las últimas operaciones usan el período seleccionado en hora boliviana. Los indicadores históricos nacionales conservan su propio alcance.

| Consulta GET | Alcance y datos |
| --- | --- |
| `/api/dashboard/estaciones` | Todas las estaciones con código ANH, municipio, departamento, coordenadas y estado operativo. Cuenta alertas activas distintas y surtidores afectados. |
| `/api/dashboard/analisis` | Acepta `dias` de 1 a 90, `hasta` en formato AAAA-MM-DD y los identificadores opcionales `estacion` y `surtidor`. Valida la pertenencia del surtidor. Devuelve KPI, serie diaria por unidad, desgloses, surtidores e indicadores de consumo. |
| `/api/alertas?estacion_id=…` | Lista paginada de alertas de la estación para administración y fiscalización, incluida su evidencia vinculada. |
| `/api/dashboard` | Agregados históricos nacionales por propietario, regla, tipo, nivel y estado. El perfil analítico recibe etiquetas anónimas para los propietarios. |

Las consultas SQL se encuentran en `web/backend/dashboard_mapa.py`. Se vinculan las alertas a través de la operación principal y de las transacciones documentadas en `alerta_operacion`. Una alerta asociada a dos surtidores de una estación cuenta una vez en el total de esa estación. Las alertas sin vínculo geográfico entran en el desglose nacional. El mapa considera activas las pendientes, en revisión y confirmadas. El rojo tiene prioridad cuando existe al menos una activa alta o crítica.

El volumen suma los tramos de `detalle_transaccion` únicamente para transacciones despachadas. Cada unidad tiene su propia serie. La línea normal representa el volumen de los 28 días anteriores dividido entre 28. Si existen despachos previos, los días sin despacho aportan cero. Sin historial de la unidad, la interfaz indica que falta referencia. Los puntos rojos corresponden a fechas de alerta en la selección geográfica, independientemente de la unidad mostrada. El informe por categoría usa la referencia vigente de Oracle por vehículo, uso, combustible, cilindrada y ventana temporal.

El backend autoriza la consulta nacional para administración, análisis y fiscalización. El rol Oracle AUDITOR usa el perfil interno `supervisor`. La cuenta analítica recibe agregados y el operador obtiene HTTP 403 en las rutas del dashboard. Las operaciones recientes se limitan a las últimas 30 del período para administración y fiscalización.

Leaflet se sirve desde `web/frontend/leaflet`. El fondo cartográfico se descarga de OpenStreetMap. Si el fondo falla, los marcadores y el selector siguen disponibles. Los errores de Oracle se muestran junto a la consulta afectada.

## Indicadores de operación e inventario

El bloque «Operación e inventario de estaciones» usa `/api/indicadores/estaciones`,
con `desde`, `hasta`, `estacion` y `combustible`, independientemente de los filtros
del mapa. Admite hasta 366 días. Presenta los tres indicadores de Sthaicy y los
detalles de tanques y conciliación. Requiere `sql/actualizar_infraestructura.sql`.
La conciliación expresa físico menos teórico a la fecha de la lectura. La apertura
incluye movimientos anteriores, y el stock de tanques creados en el período aparece
separado. Las consultas se ejecutan en una transacción de solo lectura consistente.
El ranking de actividad muestra hasta 100 franjas; los totales de volumen y balance
no se recortan a esas franjas. Los tres roles de consulta tienen acceso, no el operador.
La instalación aditiva se ejecuta como FUEL_APP con `sql/actualizar_infraestructura.sql`.
