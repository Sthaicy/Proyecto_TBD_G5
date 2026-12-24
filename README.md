# Control y monitoreo de combustible — Grupo 5

Oracle Free 26ai, backend FastAPI e interfaz web. Integrantes: Alba Arrosquipa,
Sthaicy Bustamante y Rogelio Cortez.

## Usar la instalación actual

La base está en el contenedor Oracle de Azure y la aplicación puede ejecutarse
localmente. Esta rama utiliza el modelo V3 (43 tablas): si Azure conserva las 44
tablas anteriores, aplicar primero la migración externa y la recarga planificada,
con respaldo. No ejecutar el instalador inicial sobre las tablas existentes.
Se conservan las cuatro cuentas y el volumen Oracle.

En una terminal, abrir el túnel:

```bash
ssh -i ~/Descargas/key-tbd-g5.pem -N -o ExitOnForwardFailure=yes -L 127.0.0.1:1523:127.0.0.1:1522 sthaicy@IP_PUBLICA_AZURE
```

En otra terminal, desde la raíz del proyecto:

```bash
source .venv/bin/activate
python -m web.run check
python -m web.run
```

Abrir http://127.0.0.1:8000. `web/.env` contiene la cuenta Oracle FUEL_WEB,
DB_SCHEMA=FUEL_APP y DB_DSN=127.0.0.1:1523/FREEPDB1. Las contraseñas web son las
que ya se configuraron. `.env` de la raíz configura Docker; no es la clave de acceso web.

| Cuenta web | Función |
|---|---|
| `admin.prueba` | Reglas, precios, inventario, directorios y administración. |
| `operador.cbba` | Cotizar y confirmar cargas en su estación asignada. |
| `auditor.demo` | Consultar evidencias, revisar alertas y registrar su seguimiento. |
| `analista.prueba` | Consultar indicadores y datos analíticos. |

El comando `python -m web.backend.crear_operadores_estaciones --dsn 127.0.0.1:1522/FREEPDB1`
crea las 20 cuentas `operador.est.001` a `operador.est.020` usando el primer operario
histórico de cada sede. Solicita una contraseña de prueba común, no cambia claves
existentes y no modifica las ventas. La distribución es 7 Cochabamba, 7 Santa Cruz
y 6 La Paz. Cada cuenta opera y consulta únicamente su estación.

El cupo subvencionado se renueva el lunes a las 00:00 de Bolivia y se comparte
entre estaciones. Se calcula en `sql/06_cupo_semanal.sql`: público 5 tanques,
carga 4, motos 2, particulares 1.5/2/2.5 según cilindrada. Sin confirmación manual
de huella simulada se cobra todo internacional; con confirmación, el excedente
se cobra internacional. El operador confirma el cobro antes de guardar.
El conjunto sintético asigna como máximo dos vehículos por titular; no se impone
ese límite como restricción de la aplicación. Todos los precios y puntos son de prueba.

## Archivos definitivos

| Ubicación | Contenido |
|---|---|
| `sql/01_schema.sql` | Modelo completo: 43 tablas, índices, restricciones y triggers de integridad. Solo para esquema vacío. |
| `sql/02_logica_negocio.sql` | PL/SQL: reglas, evaluación, generación e historial de alertas, estado de cuentas y bloqueo de stock. |
| `sql/03_permisos_web.sql` | Contrato de permisos del backend, con roles técnicos si ya están instalados. |
| `sql/04_indicadores_estaciones.sql` | Vistas de balance, conciliación, despachos y movimientos. |
| `sql/06_cupo_semanal.sql` | Función compartida para calcular el cupo semanal por perfil. |
| `sql/05_contexto_historico.sql` | Captura histórica, protección de versiones y vigencias de trayectos. |
| `sql/instalar_sistema.sql` | Entrada de instalación desde cero, con FUEL_APP/FUEL_WEB ya creados. |
| `sql/verificar_sistema.sql` | Verificación de estructura, objetos, restricciones y permisos de indicadores. |
| `Datos_Oficiales/` | Generador ordenado del historial sintético y comprobación del lote. |
| `sql/demo/` | Datos identificados de demostración, antecedentes de trayectos y consultas de verificación. |
| `sql/seguridad/` | Roles, perfiles, auditoría Oracle y pruebas de privilegios. |
| `sql/diagnostico/` | Comprobaciones específicas de indicadores. |
| `sql/mantenimiento/` | Vaciado operativo explícito, excluido de la instalación normal. |
| `web/frontend/` y `web/backend/` | Interfaz y API. |
| `scripts/` | Respaldo, restauración aislada, monitoreo, empaquetado y pruebas locales. |
| `deploy/` | Servicios operativos y publicación web con HTTPS. |
| `tests/` y `web/backend/tests/` | Pruebas de aplicación, consultas e infraestructura. |

Los scripts incrementales anteriores se integraron en el modelo y los objetos
finales. No se deben ejecutar las instrucciones de migraciones antiguas de otras
revisiones del repositorio.

## Recrear el sistema

Seguir [Instalación desde cero](sql/README.md). El procedimiento crea las cuentas
Oracle, instala el modelo completo, solicita las claves de las cuatro cuentas web
y genera el historial con sus alertas. La preparación de los escenarios está
separada para no consumir antes de tiempo la ventana geográfica de la defensa.

El generador produce 1.000 titulares, 1.500 vehículos, 20 estaciones y 50.000
operaciones de junio a noviembre de 2026. Las 20 estaciones despachan durante los
183 días; cada una tiene dos operadores históricos con sede fija y turnos simulados.
Los 1.000 titulares participan en operaciones y no reciben cuentas web. Las 40
identidades de operadores históricos quedan inactivas, sin credenciales utilizables;
las cuatro cuentas de acceso se conservan. No se agrega una tabla de operadores:
se reutilizan `usuario_sistema`, `rol`, `persona` y la estación asignada.
Las alertas de ventas se calculan con PL/SQL, no se insertan manualmente.
Son datos de laboratorio; los escenarios
añaden otros registros identificados. Recrear ese lote **no recupera las ventas,
reglas o revisiones introducidas después en Azure**. Para recuperar exactamente
el estado de esa base se necesita su respaldo y una restauración verificada.

Para recompilar únicamente los objetos de una base que ya tenga el modelo final,
con clientes detenidos y respaldo previo, ejecutar como FUEL_APP:

```sql
@/workspace/sql/reinstalar_logica.sql
```

No añade columnas ni migra esquemas antiguos. No elimina operaciones, cambia
contraseñas o recalcula las severidades de alertas históricas.

## Flujo funcional

El administrador crea una regla con alcance, umbral y vigencia. El operador
cotiza y confirma una carga; el backend guarda la venta y llama al motor PL/SQL
en la misma transacción. El auditor ve las alertas y sus evidencias al actualizarse
la consulta cada cinco segundos mientras la pestaña está visible. El dashboard
se actualiza aproximadamente cada minuto.

La capacidad física bloquea una carga superior a la capacidad registrada. Una
regla preventiva CAPACIDAD_TANQUE al 80% permite demostrar una alerta sin vender
por encima del tanque. Pausar una regla conserva sus evidencias. La conciliación
es medición física menos saldo teórico: un valor negativo indica faltante.

Ver [Preparación de la demostración](sql/demo/README.md),
[Indicadores](documentacion/dashboard-estaciones.md),
[Arquitectura](documentacion/arquitectura.mmd) y [Publicación web](deploy/README.md).

## Pruebas

Si el entorno todavía no está instalado:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r web/backend/requirements.txt
pip install pytest httpx
```

Pruebas sin Oracle ni cambios en Azure:

```bash
PYTHONDONTWRITEBYTECODE=1 python -m pytest tests web/backend/tests -q -p no:cacheprovider
node --test tests/*.cjs
```

Las pruebas Oracle se omiten si no se configuró un esquema temporal. Con Docker
local disponible, estos comandos crean y retiran cuentas TBD_MT_/TBD_MW_; nunca
se deben dirigir al FUEL_APP compartido de Azure:

```bash
python scripts/probar_oracle_local.py motor
python scripts/probar_oracle_local.py historico
```

## Operación y evidencias

Se conservan los servicios y scripts de respaldo, restauración y monitoreo. Las
configuraciones privadas, claves SSH, datos del volumen, respaldos y evidencias
locales están excluidos de Git.

```bash
python -m web.backend.evidencias_estaciones --desde 2026-06-01 --hasta 2026-11-30 --salida /tmp/tbd-estaciones.json
python scripts/resumir_monitoreo.py --captura /ruta/infraestructura.jsonl --salida /tmp/tbd-monitoreo.json
```

El primer comando es de lectura sobre Oracle; el segundo analiza capturas locales.
Los resultados y la disponibilidad real se comprueban sobre la VM. La aprobación
de pruebas locales no certifica la configuración de Azure.
