# Control y monitoreo de combustible — Grupo 5

Sistema de registro de ventas, control de cupos y detección de operaciones
irregulares. Utiliza Oracle AI Database Free en Docker, una API FastAPI y una
interfaz web. Integrantes: Alba Arrosquipa, Sthaicy Bustamante y Rogelio Cortez.

## Arquitectura

El modelo contiene 43 tablas. `FUEL_APP` administra sus objetos y `FUEL_WEB`
conecta la aplicación con permisos limitados. Oracle conserva los datos en un
volumen persistente y publica su listener únicamente en la interfaz local del servidor.

La aplicación admite dos formas de ejecución:

- **Local con Oracle en Azure:** FastAPI y el navegador se conectan a la VM mediante un túnel SSH.
- **Web en Azure:** el backend accede a Oracle por la red Docker y Caddy publica la interfaz mediante HTTPS.

La configuración de despliegue está en [deploy/README.md](deploy/README.md).
El diagrama de infraestructura está en [documentacion/arquitectura.mmd](documentacion/arquitectura.mmd).

## Ejecutar con la base existente

Requisitos: Python 3.11 o posterior, acceso SSH a la VM y credenciales Oracle de
`FUEL_WEB`. Desde la raíz del repositorio, preparar el entorno una sola vez:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r web/backend/requirements.txt
```

Si `web/.env` no existe, copiar `web/.env.example` y configurar:

```dotenv
DB_USER=FUEL_WEB
DB_PASSWORD="CONTRASENA_ORACLE_DE_FUEL_WEB"
DB_SCHEMA=FUEL_APP
DB_DSN=127.0.0.1:1523/FREEPDB1
WEB_PORT=8000
COOKIE_SECURE=false
```

El `.env` de la raíz configura Docker; `web/.env` configura el backend.
Ambos son privados. Para Oracle en la misma computadora, el DSN habitual es
`127.0.0.1:1522/FREEPDB1` y no se necesita túnel.

Para conectarse a Azure, mantener abierta una terminal con:

```bash
ssh -i ~/Descargas/key-tbd-g5.pem -N \
  -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:1523:127.0.0.1:1522 sthaicy@IP_PUBLICA_AZURE
```

En otra terminal, desde el proyecto:

```bash
source .venv/bin/activate
python -m web.run check
python -m web.run
```

Abrir http://127.0.0.1:8000. Una instalación existente no requiere volver a
crear cuentas, cargar datos ni ejecutar el esquema inicial.

## Cuentas y permisos

| Cuenta | Función |
|---|---|
| `admin.prueba` | Reglas, precios, inventario, directorios y registro de vehículos. |
| `analista.prueba` | Consulta de indicadores y análisis. |
| `auditor.demo` | Consulta de operaciones, evidencias y seguimiento de alertas. |
| `operador.cbba` | Ventas e historial de su estación. |
| `operador.est.001` a `operador.est.020` | Una cuenta operativa por estación; ventas e historial limitados a su sede. |

Las contraseñas se establecen durante la creación de cuentas. No hay claves
predeterminadas en el código. Los 40 operadores históricos se conservan inactivos;
las cuatro cuentas iniciales y las veinte cuentas de estación forman los accesos
previstos para la instalación completa. Los 1000 titulares del lote son compradores,
no cuentas de inicio de sesión.

El procedimiento de creación está en [sql/README.md](sql/README.md).
Las cuentas web utilizan `usuario_sistema`; no se crea un usuario Oracle por estación.

## Operación y reglas

El administrador configura el alcance, umbral y vigencia de las reglas. El operador
selecciona una placa, cotiza los litros y confirma el cobro. El backend guarda la
venta y ejecuta el motor PL/SQL antes del mismo `COMMIT`. El auditor consulta la
alerta, sus operaciones de respaldo y su historial de revisión.

- El cupo subvencionado es semanal, compartido entre estaciones y se renueva el lunes a las 00:00 de Bolivia.
- El saldo disponible se cobra a precio subvencionado y el excedente a precio internacional.
- Sin confirmación de huella y un código activo del titular, toda la carga se cobra a precio internacional. La confirmación es manual; no hay un lector integrado.
- La capacidad física y el stock se comprueban antes de guardar. El administrador registra vehículos; el operador no puede hacerlo.
- Las reglas de volumen, frecuencia, capacidad acumulada, consumo esperado, concentración y trayectos evalúan las ventas aplicables. Una venta puede generar varias alertas o ninguna.
- Las alertas se consultan cada cinco segundos mientras la pestaña está visible. El dashboard se actualiza aproximadamente cada minuto.

El generador asigna como máximo dos vehículos por titular; ese máximo no se impone
como restricción de registro en la aplicación. Los precios, coordenadas y tiempos
de trayecto del lote son sintéticos.

Ver [Operación del sistema](documentacion/operacion.md) e
[Indicadores](documentacion/dashboard-estaciones.md).

## Estructura del repositorio

| Ubicación | Contenido |
|---|---|
| `sql/01_schema.sql` | Tablas, relaciones, índices y controles de integridad. |
| `sql/02_logica_negocio.sql` | Evaluación de reglas, alertas, historial y procedimientos operativos. |
| `sql/03_permisos_web.sql` | Permisos del backend. |
| `sql/04_indicadores_estaciones.sql` | Vistas de despachos, movimientos, balance y conciliación. |
| `sql/05_contexto_historico.sql` | Contexto histórico y protección de versiones. |
| `sql/06_cupo_semanal.sql` | Cálculo del cupo por tipo, uso y cilindrada. |
| `sql/instalar_sistema.sql` | Instalación sobre un esquema vacío. |
| `sql/reinstalar_logica.sql` | Recompilación sobre el modelo completo existente. |
| `sql/verificar_sistema.sql` | Comprobación de estructura, restricciones, objetos y permisos. |
| `sql/seguridad/` | Roles, perfiles, auditoría y comprobaciones de privilegios. |
| `sql/diagnostico/` | Diagnóstico de indicadores. |
| `sql/rendimiento/` | Comparación de consultas, planes ejecutados y mediciones antes/después. |
| `sql/mantenimiento/` | Vaciado operativo, fuera de la instalación normal. |
| `sql/demo/` | Casos aislados opcionales con datos DEF. No se requieren para operar. |
| `Datos_Oficiales/` | Generación y verificación del lote sintético. |
| `web/frontend/` y `web/backend/` | Interfaz y API. |
| `scripts/` | Operación, respaldo, recuperación, monitoreo y empaquetado. |
| `deploy/` | Publicación HTTPS y servicios de operación. |
| `tests/` y `web/backend/tests/` | Pruebas automatizadas. |
| `Diagramas/` e `Informes/` | Archivos académicos versionados. |
| `documentacion/` | Arquitectura, operación e indicadores. |

## Instalación desde cero

Seguir [sql/README.md](sql/README.md). El generador produce 1000 titulares,
1500 vehículos, 20 estaciones y 50.000 operaciones entre junio y noviembre de 2026.
Cada estación tiene operaciones durante los 183 días y dos operadores históricos
con sede fija. La distribución es 7 estaciones en Cochabamba, 7 en Santa Cruz y
6 en La Paz. Las alertas del historial se calculan con PL/SQL.

La generación requiere datos operativos vacíos y las cuatro cuentas iniciales.
Las veinte cuentas de estación se crean después. Las ventas nuevas incrementan
el total de operaciones y afectan los saldos; no se vuelve a ejecutar la carga.

## Pruebas

En el entorno virtual:

```bash
pip install pytest httpx
PYTHONDONTWRITEBYTECODE=1 python -m pytest tests web/backend/tests -q -p no:cacheprovider
node --test tests/*.cjs
```

Las pruebas unitarias y de API utilizan datos en memoria y conexiones sustituidas.
Las pruebas de integración Oracle se omiten si no se configuró un esquema temporal.
Con un contenedor Oracle local disponible:

```bash
python scripts/probar_oracle_local.py motor
python scripts/probar_oracle_local.py historico
```

Estos comandos crean y eliminan cuentas temporales `TBD_MT_` y `TBD_MW_`.
Ejecutarlos únicamente contra el contenedor local de pruebas.

## Rendimiento SQL

La [comparación del reporte diario de ventas](sql/rendimiento/README.md) mide dos
consultas equivalentes sobre el mismo historial. Conserva resultados, tiempos,
CPU, buffers y planes reales. Se ejecuta en una sesión administrativa dedicada
sin cambiar datos, índices ni permisos del backend.

## Operación y paquetes

Los respaldos, archivos privados, claves SSH y evidencias locales están excluidos
de Git. El estado exacto de una base se recupera desde su respaldo; el generador
no reconstruye las ventas ni las revisiones realizadas después de la carga inicial.

```bash
python -m web.backend.evidencias_estaciones --desde 2026-06-01 --hasta 2026-11-30 --salida /tmp/tbd-estaciones.json
python scripts/resumir_monitoreo.py --captura /ruta/infraestructura.jsonl --salida /tmp/tbd-monitoreo.json
```

Para empaquetar el repositorio, incluidos los diagramas e informes versionados:

```bash
python scripts/empaquetar_entrega.py --perfil entrega --salida /tmp/tbd-entrega.tar.gz
```

Para trasladar únicamente los componentes web a la VM existente:

```bash
python scripts/empaquetar_entrega.py --perfil despliegue --salida /tmp/tbd-web-azure.tar.gz
```

Cada paquete incluye un comprobante SHA-256 y excluye credenciales, volúmenes,
respaldos y evidencias locales. El perfil de despliegue conserva el
`docker-compose.yml` y el `.env` administrativo de la VM. Los documentos
almacenados fuera del repositorio no se incorporan al paquete.
