# Proyecto TBD G5

Sistema de control y monitoreo de combustible para Taller de Base de Datos.

El flujo de ventas y alertas automáticas mediante PL/SQL está implementado.
Para actualizar la base existente de Azure, cargar los datos adicionales y
demostrar administrador → operador → auditor, sigue
[Instalar y demostrar el motor de alertas](documentacion/flujo_alertas.md).
La migración `sql/11_motor_alertas.sql` añade una tabla al modelo inicial
(42 en total). La interfaz consulta nuevas alertas cada cinco segundos.

- Arrosquipa Arnez Alba Jhessica
- Bustamante Escobar Jhosselin Sthaicy
- Cortez Ramirez Rogelio Jose

## Base de datos y datos de ejemplo

El modelo contiene **41 tablas** (40 de negocio y una de control de version),
dos vistas de inventario, identificadores automaticos y restricciones de integridad.
Consulta [Modelo de datos](documentacion/revision_modelo.md) para las responsabilidades
de las tablas y los controles principales.

La instalacion utiliza la imagen oficial
`container-registry.oracle.com/database/free:23.26.3.0`, el contenedor
`fuel-oracle-oficial`, el volumen `fuel-oracle-oficial-data` y el servicio Oracle
`FREEPDB1`. El puerto publicado es `127.0.0.1:1522`.

Los ejemplos incluyen dos transacciones, dos alertas, tres referencias de
abastecimiento, cuatro eventos de historial de alertas, cinco tanques y un caso
de recepcion, merma y medicion. `version_esquema` se completa al crear el esquema.
Las alertas de los scripts de ejemplo son simuladas: esos scripts no ejecutan un motor automatico ni
constituyen la carga masiva de 50.000 operaciones del proyecto final.
Las ventas nuevas de la interfaz sí ejecutan el motor después de instalar la
migración 11; las alertas originales conservan su origen SIMULADA.

Estos pasos permiten que cada integrante instale la misma estructura y los mismos
ejemplos en una **base nueva**. `01_schema.sql` crea las 41 tablas, indices, triggers
y vistas en un solo archivo;
`02_datos_ficticios.sql` carga los ejemplos. Los scripts estan disponibles mediante
el montaje `/workspace/sql` del contenedor.
Si ya tienes las tablas y datos, no repitas la creacion ni la carga inicial.

## Scripts SQL

| Archivo | Uso |
|---|---|
| `00_crear_usuario.sql` | Crear FUEL_APP una sola vez, como administrador. |
| `01_schema.sql` | Crear las 41 tablas y sus controles en el esquema vacio. |
| `02_datos_ficticios.sql` | Cargar los datos de ejemplo una sola vez. |
| `03_consultas_prueba.sql` | Consultar operaciones, referencias, alertas e inventario. |
| `04_pruebas_integridad.sql` | Verificar la estructura y los datos iniciales (49 comprobaciones). |
| `05_pruebas_modelo.sql` | Probar los controles del modelo con datos temporales (31 comprobaciones). |

## 1 Preparar Debian

Abre el proyecto con Visual Studio Code y utiliza su terminal integrada.
Todos los comandos de terminal se ejecutan desde la carpeta que contiene
`docker-compose.yml`:

```bash
cd "/ruta/donde/clonaste/Proyecto_TBD_G5"
docker --version
docker compose version
```

Necesitas espacio para imagen y datos (al menos 13 GB libres, preferiblemente
mas) y memoria disponible para Oracle (al menos 2 GB, ademas del sistema).

Crea `.env` solo si no existe:

```bash
if [ ! -f .env ]; then cp .env.example .env; fi
chmod 600 .env
code .env
```

Define `ORACLE_PWD` con una clave propia y conserva `DB_PORT=1522`.
`APP_USER` y `APP_USER_PASSWORD` no crean usuarios en esta imagen.
No publiques `.env`. Cambiarlo no cambia las claves de una base ya inicializada.

## 2 Descargar y arrancar Oracle

```bash
docker compose config --quiet
docker compose pull oracle
docker compose up -d oracle
docker compose ps
docker compose logs -f oracle
```

Espera `DATABASE IS READY TO USE!` y estado `healthy`. `Ctrl+C` sale del visor
de registros sin detener la base. El primer inicio puede tardar varios minutos.

Si falla la descarga, conserva el mensaje exacto:

- `unauthorized` o `denied`: revisa el acceso y los terminos del repositorio
  oficial; si corresponde, ejecuta `docker login container-registry.oracle.com`
  y repite la descarga. No compartas tokens ni contrasenas.
- `no such host`, `timeout` o errores TLS: comprobar DNS, conexion, proxy y hora
  del equipo; no desactivar la validacion TLS.
- `manifest unknown`: comprobar la etiqueta; no cambiar silenciosamente a `latest`.
- `no matching manifest`: comprobar arquitectura con `uname -m` y las etiquetas
  compatibles del registro.
- `no space left on device`: revisar `df -h` y `docker system df`; no borrar
  volumenes de bases para liberar espacio.

Fuentes oficiales: [Oracle Container Registry](https://container-registry.oracle.com/ords/ocr/ba/database/free),
[Oracle Free](https://www.oracle.com/database/free/),
[scripts de Oracle](https://github.com/oracle/docker-images/tree/main/OracleDatabase/SingleInstance).
El software se distribuye bajo los terminos publicados por Oracle.

## 3 Crear el usuario una sola vez

Desde la terminal de Debian:

```bash
docker compose exec oracle sqlplus -L / as sysdba @/workspace/sql/00_crear_usuario.sql
```

Escribe una clave para `FUEL_APP` cuando se solicite. Usa una clave diferente de
la administrativa, con al menos 16 letras y numeros, sin `&` ni comillas dobles.
No se muestra al escribirla. Este usuario crea objetos de su esquema y dispone
de 100 MB de cuota, sin recibir `DBA`. La cuota debe revisarse para la carga final.

Si el usuario ya existe, no lo borres ni repitas los pasos a ciegas: inspecciona
sus tablas. Para una cuenta nueva son necesarios los permisos de tablas,
vistas, triggers y secuencias concedidos por este script.

## 4 Crear esquema y cargar ejemplos

Desde la terminal:

```bash
docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Escribe la clave de `FUEL_APP`. Cuando aparezca `SQL>`, ejecuta:

```sql
SHOW USER
SHOW CON_NAME
SELECT COUNT(*) FROM user_tables;
```

Debe ser `FUEL_APP`, `FREEPDB1` y **0 tablas** para una instalacion nueva.
Luego, en esa misma consola SQL:

```sql
@/workspace/sql/01_schema.sql
SELECT COUNT(*) AS total_tablas FROM user_tables;
SELECT object_name, object_type FROM user_objects WHERE status = 'INVALID';
@/workspace/sql/02_datos_ficticios.sql
EXIT;
```

Se esperan **41 tablas**, cero objetos invalidos, dos transacciones y dos alertas.
Si un script falla, detente: SQL*Plus sale con error. Oracle confirma el DDL de
forma implicita, por lo que un fallo al crear objetos puede dejar un esquema
parcial. No repetir el esquema sobre objetos existentes.

## 5 Consultar y comprobar la base

Abre una conexion nueva:

```bash
docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Dentro de SQL*Plus:

```sql
@/workspace/sql/03_consultas_prueba.sql
@/workspace/sql/04_pruebas_integridad.sql
@/workspace/sql/05_pruebas_modelo.sql
SELECT * FROM v_balance_tanque;
SELECT * FROM v_conciliacion_tanque;
EXIT;
```

Se esperan 49 comprobaciones correctas de integridad y 31 de controles del modelo,
sin errores. Comprueban valores invalidos, coherencia de combustible/precio/surtidor,
subtipos, identidades y conciliacion. Revierten sus registros de prueba. Las
identidades consumidas dejan saltos normales; las pruebas pueden repetirse.

Para el tanque 1 se esperan: inicial 1000, recibido 500, vendido 85, ajuste -2,
saldo teorico **1413** y diferencia fisica **0**. Ambas cargas se entregaron en este ejemplo:
`estado_despacho=DESPACHADA` descuenta existencias aunque la operacion este OBSERVADA.
La alerta 1 queda PENDIENTE y la alerta 2 CONFIRMADA despues de dos revisiones.
El historial se registra mediante triggers al crear y revisar las alertas.

## 6 Conexion grafica

En DBeaver o SQL Developer: host `127.0.0.1`, puerto `1522`, nombre de servicio
`FREEPDB1`, usuario `FUEL_APP` y su clave. Dentro del contenedor se utiliza el
puerto `1521`. Esta configuracion solo publica Oracle en el propio equipo.

## 7 Detener e iniciar conservando datos

```bash
docker compose stop oracle
docker compose start oracle
docker compose ps
```

No recrees el usuario ni vuelvas a cargar los scripts tras un reinicio. Comprueba:

```sql
SELECT COUNT(*) FROM user_tables;
SELECT COUNT(*) FROM transaccion;
SELECT COUNT(*) FROM alerta;
```

Deben conservarse 41, 2 y 2 en la instalacion de ejemplo. El volumen no sustituye un respaldo. No ejecutar
`docker compose down -v`. Para un respaldo fisico con Oracle detenido se dispone de
`scripts/respaldar_volumen_oracle.sh`. Los archivos quedan en `backups/`, fuera
del control de versiones. La restauracion, el acceso Cloud y la seguridad avanzada
requieren sus procedimientos y validacion correspondientes.

## Reglas para desarrollo

- `combustible.origen` indica procedencia; `DESCONOCIDO` no afirma nacionalidad.
  Es un atributo de catalogo; si la procedencia cambia por entrega se debera
  modelar por lote/recepcion. `vehiculo_combustible.origen_instalacion` indica
  si el equipo es de fabrica o convertido. La capacidad pertenece al vehiculo y
  a su instalacion de combustible.
- Precios canonicos en Bs: `precio_bs` es obligatorio y el detalle conserva la
  tarifa y el precio exacto mediante FK compuesta. `precio_usd` es informativo;
  esta version no hace conversion monetaria automatica. Para cambiar precio,
  crear una nueva version; no reescribir los precios referenciados.
- Tanques, recepciones, mediciones y ajustes usan la unidad del combustible.
  No sumar litros con m3. Los ajustes pueden ser positivos o negativos, pero
  nunca cero. Una medicion puede ser cero. Las distancias dentro del mismo
  municipio pueden ser cero; entre municipios distintos deben ser positivas.
- El trigger completa el combustible y la referencia al subtipo de una
  transaccion. Insertar transaccion y subtipo en **la misma transaccion SQL**;
  hacer `COMMIT` solo al terminar ambos. Las FK diferidas impiden confirmar
  una transaccion sin su subtipo. No usar autocommit entre esos pasos.
- Cada ID simple admite generacion automatica al omitirlo o pasar NULL.
  Las identidades comienzan en 1.000.000 para separar los ejemplos manuales.
  Reservar IDs explicitos inferiores a ese valor; las importaciones con IDs
  mayores requieren sincronizar la identidad. Los subtipos reutilizan el ID
  de la transaccion y las claves compuestas no generan un ID independiente.
- Los indices cubren prefijos de FK; su rendimiento debe medirse
  con la carga final y los planes de ejecucion, no inferirse del numero de indices.
- La conciliacion compara a la fecha de la ultima medicion; el saldo operativo
  incluye todos los movimientos registrados desde el inicio del tanque.
  Son reportes de control; no hay bloqueo automatico por existencias negativas.


## Escenario simulado y desarrollo

`referencia_consumo` contiene parametros ficticios para un automovil particular,
una camioneta de carga y una motocicleta. La referencia de 40 L por 24 horas del
automovil describe abastecimiento adquirido esperado, no consumo medido del motor.
El catalogo incluye GNV; las referencias y el control de capacidad de estos ejemplos
se limitan a litros. No se suman litros y metros cubicos.

`regla` conserva estado y versiones. `alerta` guarda valores, unidad, ventana,
referencia y origen de la evidencia. `historial_alerta` conserva la creacion y las
revisiones; `carga_vehicular`, la capacidad aplicada en el momento de la carga.
El estado del despacho determina el movimiento fisico de inventario.

La base puede evolucionar durante el proyecto. Cada modificacion debe tener su
script numerado, actualizar la instalacion nueva y conservar coherencia con los
datos, pruebas, diccionario y diagramas. Antes de aplicarla sobre datos existentes,
realiza un respaldo y comprueba el resultado en una copia.

## Aplicación local conectada a Oracle de Azure

La aplicación se ejecuta en tu computadora. Oracle permanece en Azure. No necesitas
Docker local ni desplegar la interfaz en Azure para este modo.

```text
Navegador localhost:8000 → backend local → túnel SSH localhost:1523
                                         → VM localhost:1522 → Oracle:1521/FREEPDB1
```

```text
web/
├── frontend/       Pantallas, estilos, gráficos y llamadas a /api
├── backend/        API, conexión Oracle, autenticación y pruebas
├── .env.example    Modelo de configuración local sin secretos
└── run.py          Arranque, comprobación de conexión y contraseñas web
```

El backend sirve el frontend en el mismo origen. No abras index.html directamente
ni uses Live Server: entra a la dirección que entrega el backend. Las credenciales
Oracle nunca se envían al navegador. Se retiraron los datos y el login simulados.

### 1. Preparar tu computadora Debian

Desde la raíz de este repositorio, en la terminal local:

```bash
sudo apt update
sudo apt install -y python3-venv
python3 -m venv .venv
.venv/bin/python -m pip install -r web/backend/requirements.txt
cp -n web/.env.example web/.env
chmod 600 web/.env
```

No reemplaces el `.env` de la raíz: se reserva para Docker/Oracle. La aplicación
local lee `web/.env`; las variables exportadas en la terminal tienen prioridad.

### 2. Abrir el túnel desde tu computadora

En otra terminal local, reemplaza IP_PUBLICA_AZURE y la ruta de la clave si difieren:

```bash
ssh -i ~/Descargas/key-tbd-g5.pem -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -L 127.0.0.1:1523:127.0.0.1:1522 sthaicy@IP_PUBLICA_AZURE
```

Déjala abierta. La VM y el contenedor Oracle deben estar encendidos. El túnel no
muestra un prompt; Ctrl+C lo cierra. No hace falta abrir 1521/1522 en el NSG.
Si SSH falla, revisa IP pública de la VM, clave y la regla de acceso al puerto 22.
Si aparece "Address already in use", ya hay algo escuchando en 1523: utiliza un
puerto local libre y cambia DB_DSN en consecuencia.

### 3. Cuenta técnica Oracle y configuración

Es preferible usar FUEL_WEB (permisos limitados) y no SYS/SYSTEM/FUEL_APP para la
aplicación. Si ya creaste FUEL_WEB, no repitas CREATE USER.
Si todavía no existe, copia el script desde tu computadora:

```bash
scp -i ~/Descargas/key-tbd-g5.pem sql/06_usuario_web.sql sthaicy@IP_PUBLICA_AZURE:~/Proyecto_TBD_G5/sql/
```

En una sesión SSH de la VM, desde `~/Proyecto_TBD_G5`, ejecuta una sola vez:

```bash
sudo docker compose exec oracle sqlplus -L / as sysdba @/workspace/sql/06_usuario_web.sql
```

El script pide una clave propia para FUEL_WEB y concede los permisos necesarios
sobre las tablas existentes. No crea, elimina ni vuelve a poblar el esquema.
Si el usuario ya existe, el administrador debe revisar los permisos en vez de
borrarlo. No vuelvas a ejecutar los scripts 01/02 sobre tu base existente.

### Módulos de administración

Después de provisionar `FUEL_WEB`, aplica [08_administracion_web.sql](sql/08_administracion_web.sql)
como `FUEL_APP` en Oracle antes de arrancar esta versión. El script concede permisos
para leer y gestionar las tablas del modelo final.

```bash
sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1 @/workspace/sql/08_administracion_web.sql
```

### Despacho y consultas del operador

Ejecuta también [09_operador_despacho.sql](sql/09_operador_despacho.sql) como `FUEL_APP`
en la misma PDB. Vuelve a ejecutarlo si instalaste una versión anterior. Ese paso
habilita el alta de vehículos y la evaluación de alertas durante el despacho,
y registra una unidad de conteo si el catálogo todavía no tiene una.

```bash
sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1 @/workspace/sql/09_operador_despacho.sql
```

Para cotizar el cobro por tramos, ejecuta también
[10_cupo_subvencionado.sql](sql/10_cupo_subvencionado.sql) como `FUEL_APP`.
El script habilita la lectura de beneficios y agrega el tipo de regla del cupo.
En **Reglas**, configura una regla activa de tipo `CUPO_SUBVENCIONADO`, límite
`INDIVIDUAL`, acción `COBRAR_EXCEDENTE`, combustible, límite en litros,
período y vigencia aprobados. En **Precios**, registra las tarifas
`SUBVENCIONADO` e `INTERNACIONAL` vigentes para el combustible.

```bash
sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1 @/workspace/sql/10_cupo_subvencionado.sql
```

La interfaz usa los componentes JavaScript y CSS existentes. La cabecera identifica
la estación asignada, la cuenta y el rol. Las consultas de vehículos y propietarios
se limitan a vehículos compatibles con un surtidor activo de esa estación o que ya
tienen historial ahí. El servidor toma la estación de la sesión.

| Pestaña | Flujo y datos |
| --- | --- |
| Registrar abastecimiento | Escribe dos caracteres para sugerencias por placa. Busca para cargar el vehículo, titular vigente y ofertas, o usa Registrar vehículo nuevo para cargar la ficha y su inscripción RUAT. Elige el surtidor e ingresa la cantidad para ver el cobro por tarifa y el total en bolivianos. Al guardar, la vista muestra el ID, monto y la fecha de Oracle. |
| Consultar vehículo | Busca por placa, marca, combustible o estado. La tabla muestra placa, marca, modelo, año, categoría, combustible, cilindrada, capacidad, titular vigente, CI y estado. Desde el detalle se puede abrir el despacho para un vehículo activo con titular vigente. |
| Consultar propietario | Busca por CI, nombre o placa asociada. El modal muestra los vehículos con titularidad vigente en RUAT, fechas de vigencia, combustible, capacidad y estado. |
| Historial de estación | Filtra por fechas, placa, CI o nombre, combustible y estado. Muestra ID, fecha, placa, propietario registrado, CI, combustible, cantidad, monto, surtidor, estado y despacho. |

Las tablas admiten **Buscar**, **Limpiar**, paginación y detalle al seleccionar una fila.
Tras un error de conexión al enviar un despacho, verifica el Historial de estación
antes de volver a registrarlo.

Los endpoints `GET /api/operador/estacion`, `/placas`, `/despacho`, `/vehiculos`,
`/propietarios` y `/propietarios/{id}/vehiculos` consultan el catálogo, RUAT y
las ofertas en [operador.py](web/backend/operador.py). `GET /api/cargas` devuelve
el historial y `POST /api/cargas` valida titular, surtidor, combustible, precio y capacidad.
`POST /api/cargas/cotizacion` calcula el saldo del cupo por vehículo y combustible,
descontando los litros ya despachados a precio subvencionado en la ventana móvil
del período configurado. Aplica ese saldo a la cantidad solicitada y cobra el
excedente a precio internacional. Con beneficio habilitado en litros se requiere
un cupo aplicable. Sin beneficio habilitado, la cotización aplica precio
internacional. Una tarifa necesaria sin precio vigente bloquea la cotización.
Al confirmar se vuelve a calcular el cobro y se valida la huella de la cotización
mostrada. Oracle guarda una transacción con un detalle por tarifa utilizada.
`GET /api/operador/alta-vehiculo/opciones` carga los catálogos del formulario,
y `POST /api/operador/alta-vehiculo` guarda ficha, vehículo, combustible y titularidad
en una sola transacción. El titular existente se reutiliza únicamente cuando coinciden
el CI, los nombres y los apellidos.

[reglas_despacho.py](web/backend/reglas_despacho.py) evalúa reglas activas y vigentes
de alcance compatible, con tipo de límite `INDIVIDUAL` y acción `GENERAR_ALERTA`.
Evalúa capacidad en litros, volumen en litros y frecuencia por vehículo y
combustible en la ventana móvil del período, y cantidad de vehículos con
titularidad vigente. Si la cantidad en litros supera la capacidad, se bloquea el
despacho antes de insertar. Si la evaluación de reglas produce una alerta, se
revierte la transacción completa, incluida la alerta provisional, y se muestra el
aviso en pantalla. Así el historial conserva los despachos efectivamente guardados.
La geolocalización y otras acciones de regla quedan fuera de esta evaluación.

### Pantallas de administración

La interfaz usa la barra lateral de [index.html](web/frontend/index.html), una tabla
reutilizable en [app.js](web/frontend/app.js) y los filtros y formularios en
[admin.js](web/frontend/admin.js). Pulsa una fila o su primera celda con
el teclado para abrir el detalle. Ordena la página visible pulsando el encabezado.

| Módulo | Filtros y resultado |
| --- | --- |
| Dashboard | Indicadores de cargas y alertas, y acceso a los dos informes de consumo. |
| Abastecimientos | Fechas, combustible, categoría, estado y texto. Muestra cantidad en su unidad, monto, surtidor, operador y propietario registrado. El registro de cargas corresponde al rol Operador. |
| Estaciones | Nombre o código ANH, ubicación, estado y combustible. Muestra surtidores y combustibles disponibles. |
| Vehículos | Placa, marca, modelo, categoría, combustible, cilindrada, propietario y estado. Incluye ficha técnica y titularidad vigente. |
| Propietarios | Búsqueda por nombre o CI. Muestra teléfono, cantidad de vehículos vinculados vigentes y volumen despachado por unidad. |
| Alertas | Fechas, tipo, nivel, estado, placa, estación, analista y días transcurridos. El modal incluye evidencia, historial y revisión según el rol. |
| Reportes | Fechas, combustible, nivel (categoría vehicular) y estación. Consumo diario por cilindrada y comparación por categoría. El CSV contiene la página seleccionada. |
| Auditoría | Búsqueda por texto en los cambios, fechas, cuenta, datos afectados y operación. El detalle conserva el ID del registro y el nombre de la tabla de Oracle. |
| Reglas | Tipo, combustible, alcance, estado y vigencia. Crea o edita reglas y registra nuevas versiones con el vínculo a la original. |
| Precios | Combustible, tarifa y fecha o estado de vigencia. Permite registrar un precio y programar su reemplazo. |

Buscar aplica los filtros desde la primera página. Limpiar restablece los filtros y
recarga esa página. Las fechas ingresadas son horas de Bolivia. Para reglas y precios
el inicio se incluye y el fin se excluye. Los cambios pasan por Oracle en una
transacción y los cruces de vigencia devuelven HTTP 409. Las reglas que ya generaron
alertas conservan su significado mediante una nueva versión. La comparación de
consumo usa las referencias de `referencia_consumo` aplicables a la fecha de despacho,
con una expectativa por vehículo y ventana con actividad. Las ventanas parciales
conservan la expectativa completa.

Los listados administrativos consultan `GET /api/admin/listados/{modulo}`, y las
vistas analíticas `GET /api/admin/reportes/{cilindrada|esperado}`. Ambos aceptan
`offset` y devuelven hasta 100 filas. Los contratos de escritura para reglas, precios,
estados aparecen en `/docs` cuando FastAPI está en ejecución. Las
consultas parametrizadas y las transacciones están en
[admin.py](web/backend/admin.py) y [admin_operaciones.py](web/backend/admin_operaciones.py).

### Configuración local de la conexión

En tu computadora, abre `web/.env`:

```bash
nano web/.env
```

```dotenv
DB_USER=FUEL_WEB
DB_PASSWORD=REEMPLAZA_CON_LA_CLAVE_ORACLE_DE_FUEL_WEB
DB_SCHEMA=FUEL_APP
DB_DSN=127.0.0.1:1523/FREEPDB1
WEB_PORT=8000
COOKIE_SECURE=false
```

La contraseña técnica solo se guarda en tu computadora, fuera de Git. No la envíes
por chat. DB_PASSWORD no es la contraseña del usuario que inicia sesión en la web.
COOKIE_SECURE=false permite localhost HTTP; una publicación pública requiere HTTPS
con COOKIE_SECURE=true. No uses `oracle:1521` en modo local: ese host solo existe
dentro de la red Docker de la VM.

### 4. Comprobar y arrancar (terminal local, raíz del proyecto)

```bash
.venv/bin/python -m web.run check
.venv/bin/python -m web.run
```

El primer comando comprueba el servidor/PDB y acceso a las tablas de usuarios,
transacciones y alertas sin escribir registros. El segundo inicia el servidor.
Abre `http://127.0.0.1:8000` y deja las dos terminales abiertas: túnel y aplicación.
Ctrl+C en la terminal del backend lo detiene sin apagar Oracle.

También puedes comprobar `http://127.0.0.1:8000/api/health`. Si la conexión falla,
no se sustituyen los datos por ejemplos: revisa túnel, credenciales y permisos.
Los cambios en web/.env requieren reiniciar el backend.

### 5. Usuarios para iniciar sesión

Las cuentas deben existir en usuario_sistema, vinculadas con personas y roles.
Los hashes ficticios de los ejemplos no sirven para iniciar sesión. Con el túnel
abierto, asigna una contraseña a un usuario existente desde tu terminal local:

```bash
.venv/bin/python -m web.run password operador.cbba
.venv/bin/python -m web.run password auditor.demo
```

Esos nombres solo existen si cargaste los ejemplos. Puedes indicar cualquier otro
username activo que hayan cargado tus scripts. El comando solicita la contraseña
Oracle del propietario FUEL_APP y luego la nueva contraseña web (12-128 caracteres),
sin mostrarlas. Modifica únicamente el hash del usuario indicado. No crea usuarios,
personas ni roles. Si aún no hay datos, espera la carga de esos registros para
iniciar sesión; no repitas 02 sobre datos existentes.

### Funciones y límites actuales

- Login real con scrypt, cookies HttpOnly, caducidad de 8 horas, control de intentos
  y permisos revisados en servidor. Las sesiones se pierden al reiniciar; usar
  una instancia/un worker como está configurado.
- ADMINISTRADOR accede a todos los paneles; OPERADOR_ESTACION registra y consulta
  cargas de su estación; AUDITOR/SUPERVISOR revisa alertas; ANALISTA solo consulta.
  Los operadores requieren id_estacion asignado.
- Cargas guardadas con precio vigente y usuario del servidor. Transacción, subtipo
  y detalle comparten un único COMMIT; si falla, se revierte la operación completa.
- Listas de cargas y alertas con páginas de 100 filas; la búsqueda por ID de cargas
  filtra la página visible. Actualizar datos vuelve a leer Oracle y catálogos vigentes.
- Historial y revisión de alertas existentes respetando transiciones del esquema.
- Tres indicadores agregados en Oracle. El ranking por comprador/unidad muestra
  hasta 100 filas y cuenta vehículos abastecidos, no todos los de su propiedad.
- Pendientes: evaluación automática de geolocalización, CRUD de usuarios/propietarios/
  vehículos, seis indicadores más y auditoría general. No hay bloqueo por stock negativo.
- Los datos que registres desde localhost se guardan en la base REAL de Azure.

### Pruebas

```bash
.venv/bin/python -m pip install httpx pytest
.venv/bin/python -m pytest web/backend/tests -q
```

Las pruebas de contrato usan Oracle simulado. No reemplazan la comprobación real
con la base, triggers y permisos restringidos. No se requieren credenciales para ellas.

### Despliegue opcional posterior en la VM

`compose.web.yml` y `web/backend/Dockerfile` se conservan para un despliegue futuro.
No son necesarios para ejecutar localmente. Combinado con el Compose raíz, el
backend utiliza DB_DSN=oracle:1521/FREEPDB1 y las variables del `.env` raíz de la VM.
Su entrada es `web.backend.main:app`; el comando de contraseñas dentro del contenedor
es `python -m web.backend.manage_password USERNAME`. Configura HTTPS antes de abrir
la aplicación a Internet. Los puertos de Oracle permanecen restringidos.

Para una prueba pública en la VM existente, consulta
[Despliegue temporal en Azure con HTTPS](deploy/README.md).
