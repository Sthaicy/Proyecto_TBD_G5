# Flujo de venta y detección mediante PL/SQL

El backend guarda la operación y sus tramos de cobro, llama a
`FUEL_APP.evaluar_alertas_venta` y confirma una sola transacción. Oracle calcula
los patrones y guarda las alertas y sus operaciones de respaldo. Si falla el
motor, se revierte también la venta. Una alerta señala un caso para investigar;
no demuestra fraude ni anula automáticamente una venta despachada.

## 1. Instalar en la base existente de Azure

Estos cambios están en el repositorio local. Todavía hay que llevarlos a la VM y
ejecutar la migración allí para que funcionen contra la base compartida.

Desde la raíz del proyecto **en tu computadora**, con la IP pública actual:

```bash
tar -czf /tmp/tbd-motor-sql.tar.gz sql/07_estado_usuario_web.sql sql/08_administracion_web.sql sql/09_operador_despacho.sql sql/10_cupo_subvencionado.sql sql/11_motor_alertas.sql Datos_Oficiales/12_demo_motor_alertas.sql
scp -i ~/Descargas/key-tbd-g5.pem /tmp/tbd-motor-sql.tar.gz sthaicy@IP_PUBLICA_AZURE:~/
ssh -i ~/Descargas/key-tbd-g5.pem sthaicy@IP_PUBLICA_AZURE
```

En la terminal **de la VM**, entra en la carpeta del proyecto que contiene
`docker-compose.yml` (ajusta la ruta si tu clon está en otra carpeta):

```bash
cd ~/Proyecto_TBD_G5
tar -xzf ~/tbd-motor-sql.tar.gz
sudo docker compose start oracle
sudo docker compose ps
sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Escribe la contraseña Oracle de FUEL_APP. Dentro de `SQL>`:

```sql
SHOW USER
SHOW CON_NAME
@/workspace/sql/07_estado_usuario_web.sql
@/workspace/sql/08_administracion_web.sql
@/workspace/sql/09_operador_despacho.sql
@/workspace/sql/10_cupo_subvencionado.sql
@/workspace/sql/11_motor_alertas.sql
SELECT object_name, object_type FROM user_objects WHERE status='INVALID';
```

Se espera `Motor PL/SQL instalado: evaluar_alertas_venta. Sin COMMIT interno.` y
cero objetos inválidos. Los scripts 07 a 10 pueden repetirse para asegurar los
permisos existentes. El 11 añade una tabla: el esquema pasa de 41 a **42 tablas**.
No repitas `01_schema.sql`, `02_datos_ficticios.sql` ni la carga integral sobre
la base poblada. Las comprobaciones antiguas 04/05 corresponden al modelo inicial
y sus cantidades/reglas de prueba no verifican esta migración.

Si aparece un error, conserva el mensaje y detente antes de continuar. El DDL
Oracle tiene confirmaciones implícitas; un error de instalación no deshace todo
lo anterior. Repetir el 11 es válido después de corregir la causa.

## 2. Cargar los datos adicionales de demostración

El único archivo de datos nuevo es
`Datos_Oficiales/12_demo_motor_alertas.sql`. Añade una categoría y uso DEMO_MOTOR,
dos vehículos de 60 L del mismo titular, tres estaciones con stock, surtidores,
una referencia ficticia de 40 L/24 h, un período de 24 h y cinco cuentas web.
Conserva los precios vigentes; si falta uno internacional de gasolina crea uno
ficticio de 8 Bs/L. No crea ventas ni alertas: se generan usando la interfaz.

La carpeta Datos_Oficiales no se monta dentro del contenedor. Desde otra terminal
SSH, estando en la raíz del proyecto de la VM, copia el archivo:

```bash
sudo docker compose cp Datos_Oficiales/12_demo_motor_alertas.sql oracle:/tmp/12_demo_motor_alertas.sql
sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Dentro de SQL*Plus:

```sql
@/tmp/12_demo_motor_alertas.sql
EXIT
```

Es repetible: conserva cuentas, contraseñas y ventas anteriores. Requiere al
menos un municipio ya cargado. No ejecuta una limpieza de datos.

## 3. Preparar las contraseñas y arrancar la aplicación local

En tu computadora, mantén abierto el túnel SSH habitual:

```bash
ssh -i ~/Descargas/key-tbd-g5.pem -N -o ExitOnForwardFailure=yes -L 1523:127.0.0.1:1522 sthaicy@IP_PUBLICA_AZURE
```

Esto presupone el puerto de Oracle 1522 de la VM. Usa el puerto real si lo
cambiaste. En `web/.env` deben seguir DB_USER=FUEL_WEB, su contraseña Oracle,
DB_SCHEMA=FUEL_APP y DB_DSN=127.0.0.1:1523/FREEPDB1.

En otra terminal local, desde la raíz del proyecto:

```bash
source .venv/bin/activate
python -m web.run check
python -m web.run password admin.motor
python -m web.run password auditor.motor
python -m web.run password operador.motor.01
python -m web.run password operador.motor.02
python -m web.run password operador.motor.03
python -m web.run
```

Cada comando `password` solicita primero la clave Oracle de FUEL_APP y después
la nueva contraseña web elegida por ti (12 a 128 caracteres), dos veces. No son
usuarios Oracle nuevos ni usan la clave de FUEL_WEB para entrar a la interfaz.
Las cuentas de demostración no pueden iniciar sesión hasta asignarles contraseña.
Abre http://127.0.0.1:8000. Las cuentas previas conservan sus contraseñas y roles.

Si publicaste la web en Azure, actualiza también el código y reconstruye el
backend siguiendo `deploy/README.md`; instalar SQL no actualiza el contenedor web.

## 4. Demostrar el flujo completo

1. Entra como **admin.motor**. En Reglas → Crear regla selecciona
   LIMITE_VOLUMEN, combustible GASOLINA, categoría DEMO_MOTOR, período
   DEMO_24_HORAS, umbral **100**, límite INDIVIDUAL, acción GENERAR_ALERTA y
   estado ACTIVA. Usa una fecha inicial anterior a las ventas (por ejemplo,
   unos minutos antes de la demostración); deja el fin vacío.
2. Mantén **auditor.motor** en Alertas, en otro navegador/perfil. Las pestañas
   del mismo perfil comparten la cuenta. El listado se actualiza cada **5 s**
   mientras la pestaña está visible; conserva los filtros. Deja el estado sin
   filtro o PENDIENTE. El dashboard también se actualiza cada 5 s.
3. Como **operador.motor.01**, busca DEMO-M01 y registra **40 L** desde su
   surtidor DEMO-GAS-01. Cotiza y confirma el despacho.
4. Como **operador.motor.02**, registra otros **40 L** del mismo vehículo en
   su estación. Como **operador.motor.03**, registra **30 L**. Usa sesiones
   separadas o cierra sesión entre operadores.
5. La tercera operación completa **110 L en 24 h**, mayor que el umbral 100.
   El operador recibe confirmación de venta y número de alertas generadas.
   El auditor ve la nueva alerta en el siguiente refresco: origen CALCULADA,
   valor 110, umbral 100 y las tres operaciones/estaciones al abrir el detalle.
6. El auditor pasa la alerta a EN_REVISION, agrega una observación y continúa
   con los estados permitidos por la interfaz. El historial queda en Oracle.
   El analista puede consultar; la revisión corresponde al auditor o administrador.
7. Recarga o vuelve a entrar: ventas, reglas, alertas e historial persisten.

Los filtros activos pueden ocultar una alerta nueva. Las cargas anteriores se
acumulan durante 24 h: repetir los pasos sobre el mismo vehículo no reinicia el
contador y puede generar alertas antes de la tercera venta. Usa DEMO-M02 para
una segunda demostración; no borres el historial para simular una primera prueba.
Reglas globales previas podrían generar alertas adicionales o cruzarse con una
nueva regla del mismo tipo: revisa su alcance/vigencia en Administración.

## Reglas implementadas

| Tipo | Valor que configura el administrador | Condición |
|---|---|---|
| LIMITE_VOLUMEN | Litros por período | Suma del vehículo en todas las estaciones > límite. |
| CAPACIDAD_ACUMULADA | Porcentaje, p. ej. 200 | Litros en la ventana > capacidad aplicada × 2. |
| CAPACIDAD_TANQUE | Porcentaje por venta | Cantidad de una venta > porcentaje de la capacidad. La validación física previa sigue rechazando ventas mayores al tanque completo. |
| LIMITE_FRECUENCIA | Número entero de cargas | Número de ventas > límite, sin duplicar tramos de tarifa. |
| MULTIPLES_ESTACIONES | Número entero de estaciones | Estaciones distintas del vehículo en la ventana > límite. |
| GEOLOCALIZACION | Factor, p. ej. 1 | Minutos desde la venta anterior < mínimo de viaje × factor. Requiere municipios diferentes y ruta vigente en tiempo_viaje. |
| CONSUMO_ESPERADO | Porcentaje adicional, p. ej. 50 | Adquisiciones > referencia proporcional al período × 1.5. Requiere referencia vigente para categoría, uso, combustible y cilindrada. |
| MAX_VEHICULOS | Número entero | Vehículos vigentes del titular en RUAT > límite. |
| CONCENTRACION_PROPIETARIO | Litros por período | Compra del mismo titular en dos o más vehículos > límite. |
| CUPO_SUBVENCIONADO | Litros por período | Conserva la cotización existente: COBRAR_EXCEDENTE a precio internacional. No es una regla de alerta. |

Los períodos se configuran en días positivos del catálogo existente. Los límites
se disparan al **superarse**, no al igualarse; geolocalización usa el criterio
inverso de tiempo insuficiente. No se comparan litros con m³. Si falta una ruta o
referencia válida, ese cálculo no genera alerta; no se inventa evidencia.
Los datos de demo usan el mismo municipio en las tres estaciones: el caso de
geolocalización requiere preparar una ruta y estaciones en municipios distintos.

El motor evalúa nuevas ventas vehiculares registradas por `/api/cargas`.
No es un trabajo retroactivo sobre la carga masiva ni evalúa compras de bidón.
Guarda valor, umbral, versión asociada, ventana y referencia de cada detección;
repetir su ejecución sobre la misma venta/regla no duplica la alerta. Para cambiar
una regla ya usada, crea una nueva versión desde la interfaz.

## Validación realizada

Se probaron el backend y las consultas PL/SQL en Oracle Free 26ai local, con
esquemas temporales aislados y FUEL_WEB equivalente con sus permisos reales.
Las pruebas cubren el flujo HTTP completo, acumulación entre estaciones,
frecuencia, capacidad acumulada, referencia esperada, varios vehículos,
concentración del titular, viaje imposible, exclusión de datos futuros,
idempotencia, revisión y versiones. No se conectaron estas pruebas a Azure.
La instalación y prueba final sobre tu VM quedan pendientes hasta ejecutar los
pasos anteriores.
