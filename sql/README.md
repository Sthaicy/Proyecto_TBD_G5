# Instalación del sistema

Procedimiento para una instalación nueva del modelo de 43 tablas, sobre un volumen
y un esquema vacíos. Para una base existente, usar la comprobación de conexión
del README y los procedimientos de mantenimiento al final de esta guía. No
ejecutar el esquema inicial ni la carga sobre una base en uso.

## 1. Preparar Oracle

Desde la raíz del repositorio en la máquina que alojará Oracle:

```bash
cp .env.example .env
```

Editar `.env` y configurar una contraseña Oracle propia. En una instalación nueva,
no reutilizar el nombre de un volumen de otra base que se quiera conservar.

```bash
docker compose up -d oracle
docker compose ps
```

Esperar a que esté `healthy`. El puerto se publica solo en 127.0.0.1; no se abre
Oracle a Internet. Copiar todo `sql/` y `Datos_Oficiales/` si se instala en una VM.
No copiar archivos privados de otro equipo.

## 2. Crear ambas cuentas Oracle

En la máquina de Oracle:

```bash
docker compose exec -w /workspace/sql oracle sqlplus -L / as sysdba
```

Dentro de SQL*Plus:

```sql
@/workspace/sql/00_crear_usuarios.sql
```

Solicita dos contraseñas Oracle distintas. Usar 16 o más letras y números, según
las solicitudes de SQL*Plus. Crea FUEL_APP (propietario) y FUEL_WEB (runtime); se detiene si alguna
ya existe. SQL*Plus se cierra al terminar este paso.

## 3. Instalar el modelo y la lógica

```bash
docker compose exec -w /workspace/sql oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Dentro de SQL*Plus:

```sql
@/workspace/sql/instalar_sistema.sql
EXIT
```

Instala las 43 tablas y sus controles, cuatro vistas de indicadores, el motor
PL/SQL y los permisos. El orden interno es estructura → cupo semanal → contexto
histórico → vistas → motor → permisos → verificación. Las tablas todavía están
vacías; las cuentas web y el historial se crean en los pasos siguientes. Oracle confirma DDL: un fallo no se revierte por completo con ROLLBACK.
Conservar el error y resolverlo antes de continuar; no repetir a ciegas el esquema.

## 4. Crear las cuatro cuentas web

En el equipo que ejecutará la aplicación, configurar `web/.env` a partir de
`web/.env.example`: FUEL_WEB, su contraseña, esquema FUEL_APP y DSN correspondiente.
Con Azure, abrir el túnel indicado en el README. Para Oracle local, el DSN habitual
es `127.0.0.1:1522/FREEPDB1`.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r web/backend/requirements.txt
python -m web.run init-accounts
```

Solicita la contraseña Oracle de FUEL_APP y luego una contraseña web por cuenta,
con confirmación. No las escribe en archivos ni establece claves predeterminadas.
Solo funciona si no existe ninguna cuenta web y guarda las cuatro en una transacción.
Las personas y fecha de alta son sintéticas para el historial del laboratorio.
En Azure existente **se omite este paso**: las cuentas y claves ya están configuradas.

## 5. Generar el historial

Volver a SQL*Plus como FUEL_APP y ejecutar:

```sql
@/workspace/Datos_Oficiales/cargar_todo.sql
@/workspace/sql/verificar_sistema.sql
EXIT
```

La carga genera 50.000 operaciones, evalúa las reglas y verifica el lote. Requiere
datos operativos vacíos y las cuatro cuentas iniciales; no se repite sobre un
historial existente. Las ventas posteriores se registran desde la interfaz.

Los 1.000 usuarios del conjunto son titulares/compradores en `persona`, no cuentas
de autenticación. El historial usa además 40 operadores con sede fija y dos turnos
por estación, registrados en el modelo existente y deshabilitados para iniciar
sesión. Las cuatro cuentas originales mantienen sus contraseñas. Cada estación
debe tener despachos los 183 días y cada titular y vehículo debe participar.
`Datos_Oficiales/verificar_lote.sql` comprueba esas condiciones antes de confirmar
el historial y vuelve a ejecutarse al terminar la carga. Las 50.000 operaciones son ventas vehiculares despachadas con uno o dos tramos
de precio; el total despachado descuenta inventario. Las referencias de consumo y los tiempos
entre centros municipales son aproximaciones sintéticas, no parámetros oficiales.

Los scripts `sql/demo/` son opcionales y quedan fuera del recorrido de instalación.
El flujo habitual utiliza los vehículos, combustibles y estaciones del lote. La
regla geográfica puede comprobarse registrando la misma placa en dos estaciones
distintas, con sus respectivas cuentas de operador.

## 6. Cuentas por estación

En la VM, con dependencias del backend instaladas, ejecutar desde el proyecto:

```bash
source .venv/bin/activate
python -m web.backend.crear_operadores_estaciones --dsn 127.0.0.1:1522/FREEPDB1
```

Solicita credenciales del propietario Oracle y una contraseña web común de prueba.
Crea `operador.est.001` hasta `operador.est.020`, vinculadas a las personas del
primer operario de cada sede. Repetirlo no cambia claves ni duplica cuentas.
El historial conserva a sus actores originales. No se crean usuarios de Oracle.

## 7. Probar la web

```bash
python -m web.run check
python -m web.run
```

Abrir http://127.0.0.1:8000. Usar perfiles de navegador independientes para
administrador, operador y auditor. Crear reglas y realizar las cargas descritas
en [Operación del sistema](../documentacion/operacion.md); comprobar el ID de
operación y sus evidencias, además de la actualización de alertas cada cinco segundos.

## Seguridad y mantenimiento

Los scripts [de seguridad](seguridad/README.md) se ejecutan con cuentas específicas
cuando corresponde; no son parches de la lógica ni se ejecutan por orden alfabético.
Configurar y verificar los perfiles, roles y auditoría antes de habilitar el
acceso público. La existencia de los scripts no confirma que los controles estén
instalados en una VM concreta.

`reinstalar_logica.sql` vuelve a compilar vistas y motor y aplica permisos sobre
el modelo final. No reemplaza datos ni añade columnas a modelos anteriores.
`mantenimiento/vaciar_datos.sql` es destructivo y queda fuera de toda instalación
normal: reservarlo para mantenimiento planificado con respaldo y clientes detenidos.
La reconstrucción del estado exacto de Azure se realiza desde un respaldo, no desde
el generador sintético.
