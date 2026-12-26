# Operación del sistema

## Perfiles

- **Administrador:** configura reglas, precios, estaciones e inventario; administra cuentas y registra vehículos.
- **Operador:** consulta el historial de su estación, cotiza cargas y confirma ventas en sus surtidores.
- **Auditor:** consulta operaciones y alertas, contrasta evidencias y registra la revisión.
- **Analista:** consulta el dashboard y sus indicadores.

Para utilizar varias cuentas al mismo tiempo, abrir perfiles de navegador distintos.
Dos pestañas del mismo perfil comparten la sesión.

## Registrar una venta

1. Iniciar sesión con la cuenta de la estación.
2. Buscar la placa y revisar titular, combustible, capacidad y estado del vehículo.
3. Seleccionar un surtidor de la estación e ingresar los litros.
4. Marcar la confirmación de huella cuando corresponda.
5. Revisar los litros subvencionados, internacionales y el total a cobrar.
6. Confirmar el cobro y registrar la venta.
7. Conservar el ID devuelto y comprobar la operación en el historial.

La fecha se asigna en el servidor. Superar la capacidad registrada no bloquea la venta:
el motor PL/SQL evalúa la operación y genera una alerta si existe una regla activa
aplicable. El stock insuficiente sí rechaza la venta. Si falla la evaluación de reglas, tampoco
se confirma la venta. Un reintento con la misma clave de idempotencia devuelve
la operación guardada sin duplicar el despacho.

La huella se confirma contra un código activo del titular en la base. El checkbox
no representa una lectura de un dispositivo biométrico. La confirmación de cobro
es manual; no hay integración con una pasarela de pagos.

## Cupo semanal y precios

El cupo se comparte entre estaciones y se renueva el lunes a las 00:00 de Bolivia.
La función `fn_cupo_semanal` aplica estos factores sobre la capacidad registrada:

| Perfil | Factor |
|---|---:|
| Transporte público | 5 |
| Transporte de carga | 4 |
| Moto particular | 2 |
| Particular de hasta 1600 cc | 1,5 |
| Particular de 1601 a 2500 cc | 2 |
| Particular de más de 2500 cc | 2,5 |

Con huella confirmada y código activo, el sistema cobra los litros disponibles a
precio subvencionado y el resto a precio internacional. Sin esa confirmación,
todos los litros se cobran a precio internacional. Solo el tramo subvencionado
consume cupo. Ambos tramos pertenecen a una misma operación.

Una regla `CUPO_SUBVENCIONADO` puede establecer una excepción a la política por
perfil. Requiere acción `COBRAR_EXCEDENTE` y un período semanal; no genera una
alerta por sí misma. Revisar el alcance y las reglas vigentes antes de crearla.

## Reglas y alertas

En Administrador → Reglas se configura tipo, alcance, umbral, acción y vigencia.
Una regla debe estar activa y dentro de sus fechas para evaluar una venta nueva.
Guardar una regla no genera alertas sobre las ventas anteriores.

El lote instala estos controles actuales con ventana móvil de 24 horas:

| Tipo | Parámetro del lote | Condición de alerta |
|---|---:|---|
| `CAPACIDAD_ACUMULADA` | 200 % | Litros acumulados superiores al doble de la capacidad. |
| `CONSUMO_ESPERADO` | 50 % adicional | Compras superiores a la referencia aplicable más ese porcentaje. |
| `GEOLOCALIZACION` | Factor 1 | Intervalo entre compras inferior al mínimo de trayecto entre estaciones. |
| `CONCENTRACION_PROPIETARIO` | 150 L | Compras del mismo titular, con dos o más vehículos y el mismo combustible, superiores al umbral. |
| `LIMITE_FRECUENCIA` | 3 compras | La cuarta compra supera el límite. |

Son los valores iniciales de `Datos_Oficiales/04_operacion_actual.sql`. La
configuración guardada en Oracle puede cambiar desde la aplicación y es la que
rige cada venta. `DIARIO_ACTUAL` es una ventana móvil de 24 horas; no se reinicia
a medianoche. El cupo semanal utiliza un período diferente.

Para consultar las reglas vigentes, conectar como `FUEL_APP` en `FREEPDB1`:

```sql
ALTER SESSION SET TIME_ZONE='-04:00';
SELECT r.id_regla, tr.codigo, r.valor_limite, tp.nombre periodo,
       r.vigente_desde, r.vigente_hasta
FROM regla r
JOIN tipo_regla tr ON tr.id_tipo_regla=r.id_tipo_regla
LEFT JOIN tipo_periodo tp ON tp.id_tipo_periodo=r.id_tipo_periodo
WHERE r.estado='ACTIVA'
  AND r.vigente_desde<=CURRENT_DATE
  AND (r.vigente_hasta IS NULL OR r.vigente_hasta>CURRENT_DATE)
ORDER BY r.id_regla;
```

## Comprobar una regla desde la interfaz

Un ejemplo de volumen utiliza dos ventas válidas sobre la misma placa:

1. Revisar que la placa no tenga compras previas en las últimas 24 horas y que su capacidad sea al menos 15 L.
2. Crear una regla `LIMITE_VOLUMEN` de 25 L, período `DIARIO_ACTUAL`, acción `GENERAR_ALERTA`, límite `INDIVIDUAL` e inicio vigente. Seleccionar el combustible, categoría y uso de ese vehículo.
3. Registrar una venta de 15 L y luego otra de 12 L con la misma placa y combustible.
4. En Auditor → Alertas, buscar la placa y el tipo. La segunda venta debe mostrar 27 L observados frente a 25 L de umbral.
5. Abrir la evidencia y contrastar los dos IDs de operación. Otras reglas vigentes también pueden producir alertas.

Para comprobar un trayecto, usar dos cuentas de estación distintas. Registrar la
misma placa y combustible en ambas sedes con un intervalo inferior al mínimo
configurado en `referencia_trayecto`. La segunda venta debe generar la alerta
geográfica si la regla está vigente y su alcance corresponde. No se necesitan
antecedentes importados ni cambios en las horas de las ventas.

Los ensayos consumen stock y cupo y quedan en el historial. Repetirlos puede cambiar
el punto en que aparece una alerta. No borrar ventas ni alterar fechas para
reiniciar un caso. Los datos DEF de `sql/demo/` quedan reservados para pruebas
aisladas y no son necesarios para este flujo.

## Revisar una alerta

Buscar por placa, tipo y período, y abrir el detalle. Contrastar observado, umbral,
regla aplicada, operaciones vinculadas e historial. Registrar el estado y la
observación de revisión. Pausar una regla conserva las alertas ya generadas.

- `CUMPLE`: la condición evaluada no se excede.
- `INCUMPLE`: la condición se excede y el motor genera la alerta correspondiente.
- `NO_APLICA`: la operación no reúne los supuestos de la regla.
- `NO_EVALUABLE`: falta información para completar el cálculo.

Las alertas se refrescan con la pestaña visible. Si no aparece la esperada,
comprobar primero vigencia, alcance, filtros, ventana temporal y referencias.
Una alerta indica una condición que debe investigarse; no confirma por sí sola
un fraude.

## Indicadores y consultas

El historial inicial abarca del 1 de junio al 30 de noviembre de 2026. Seleccionar
ese período para consultar el lote completo; seleccionar el día actual para las
ventas nuevas. Cada tabla muestra diez filas y se recorre con Anterior/Siguiente.
Los filtros de fecha, estación y combustible delimitan los resultados.

El saldo de inventario es teórico: apertura más entradas y ajustes menos ventas.
La conciliación requiere una medición física comparable en el mismo instante.
Las referencias de consumo, coordenadas y tiempos de viaje son datos sintéticos
del proyecto, no lecturas de sensores ni rutas oficiales.
