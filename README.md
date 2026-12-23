# Proyecto TBD G5

Sistema de control y monitoreo de combustible con Oracle Free 26ai, backend
FastAPI e interfaz web. Integrantes: Alba Arrosquipa, Sthaicy Bustamante y Rogelio Cortez.

## Infraestructura e indicadores de estaciones

La instalación integrada `sql/actualizar_sistema.sql` actualiza accesos, ventas,
seguimiento de alertas, indicadores y permisos **sin borrar datos ni cuentas**.
El seguimiento recalcula la severidad de las alertas calculadas existentes.
`sql/actualizar_infraestructura.sql` instala solo la parte de indicadores y
presupone que los objetos del motor y seguimiento ya están actualizados.
El dashboard incorpora volumen, balance y actividad por día/hora con filtros independientes.
Los scripts preparan restauración aislada, monitoreo, respaldo programado/copia externa y
verificación de persistencia. Su ejecución y evidencias de Azure se completan en la VM.

## Estado de esta entrega

Se conserva la base compartida actual de Azure y las cuatro cuentas de demostración.
No se espera una nueva carga de datos para esta presentación. Obtener esta rama o
arrancar la web **no requiere vaciar tablas, recrear cuentas ni sustituir el volumen**.
Los scripts de reemplazo siguen disponibles para mantenimiento posterior, pero no
forman parte de la puesta en marcha actual. Los conteos del generador descritos abajo
no certifican el contenido instalado: se comprueban sobre la base que se utiliza.
La aplicación continúa local mediante SSH; la publicación HTTPS queda para después.

## Actualizar Azure o reemplazar los datos

Para conservar los datos actuales, detener los backends, crear un respaldo y
ejecutar como FUEL_APP en FREEPDB1:

```sql
@/workspace/sql/actualizar_sistema.sql
```

Después reiniciar el backend y ejecutar `python -m web.run check`.
No ejecutar `01_schema.sql` sobre el esquema existente. Las migraciones DDL
confirman cambios en Oracle; si una falla, revisar el error antes de continuar.

Solo si posteriormente se decide sustituir el lote, el reemplazo se ejecuta mediante
`sql/actualizar_base.sql`, previa copia de respaldo. **No ejecutarlo para esta entrega.**
El proceso **borra los datos operativos anteriores** y conserva estas cuatro
cuentas, sus contraseñas y roles:

- `admin.prueba`
- `analista.prueba`
- `auditor.demo`
- `operador.cbba`

No se crean las 1.000 cuentas de la antigua propuesta. Se crean 1.000 titulares
sin acceso web, 1.500 vehículos, 20 estaciones, 40 tanques, 80 surtidores y
50.000 operaciones entre junio y noviembre de 2026. Las alertas de patrones se
calculan mediante el motor PL/SQL; el lote incluye también intentos de exceso de
capacidad no despachados, conciliaciones, revisiones e historial.

Estos datos son de laboratorio. Las referencias, precios y beneficios no son
normativa oficial ni mediciones reales de consumo.

## Organización

| Ruta | Responsabilidad |
|---|---|
| `sql/01_schema.sql` | Estructura inicial: solo para un esquema vacío; incluye el registro persistente de accesos. |
| `sql/02_logica_negocio.sql` | Motor de alertas y procedimiento de estado de cuentas; completa 44 tablas. |
| `sql/03_permisos_web.sql` | Permisos de FUEL_WEB, incluidos registros de recepciones, mediciones y ajustes de inventario. |
| `sql/06_registro_accesos.sql` | Creación idempotente del registro de accesos en bases existentes. |
| `sql/07_idempotencia_ventas.sql` | Clave única para evitar abastecimientos duplicados en reintentos. |
| `sql/08_seguimiento_alertas.sql` | Severidades, resultados no evaluables y asignación de responsables. |
| `sql/20_unificar_signo_conciliacion.sql` | Actualiza la vista de conciliación como físico menos teórico; ejecutar manualmente como FUEL_APP en FREEPDB1. |
| `sql/actualizar_sistema.sql` | Actualización integrada de ambas partes sobre la base existente, sin reemplazar datos. |
| `sql/06_indicadores_estaciones.sql` | Vistas de despachos y movimientos para los indicadores de estaciones. |
| `sql/actualizar_base.sql` | Entrada única para reemplazar datos en una base existente. |
| `sql/reemplazar_datos.sql` | Limpieza controlada; forma parte de la entrada única. |
| `sql/05_verificar_sistema.sql` | Comprobaciones del lote definitivo. |
| `Datos_Oficiales/00_catalogos.sql` a `05_estadisticas.sql` | Carga ordenada, llamada por `cargar_todo.sql`. |
| `web/backend`, `web/frontend` | Aplicación; el módulo de inventario registra y consulta recepciones, mediciones y ajustes (solo Administrador). |
| `scripts/respaldar_volumen_oracle.sh` | Respaldo físico en frío compatible con la operación actual. |
| `web/backend/evidencias_estaciones.py` | Exportación de solo lectura de los tres indicadores, filtros y controles de balance. |
| `scripts/resumir_monitoreo.py` | Resumen local de capturas existentes, individual o por fases. |
| `documentacion/arquitectura.mmd` | Diagrama editable de la arquitectura actual: aplicación local y Oracle en Azure. |
| `web/backend/tests` | Pruebas; sus fixtures pequeños son exclusivos de pruebas. |
| `deploy` | Publicación web con HTTPS en la VM existente. |

Los instaladores `sql/00_crear_usuario.sql` y `sql/04_crear_usuario_web.sql` son
exclusivos de una instalación inicial. **No ejecutarlos sobre usuarios Oracle existentes.**
La actualización conserva FUEL_APP/FUEL_WEB, tablas y permisos; no elimina el volumen.

## Ejecutar la web local contra Azure

Con la VM y Oracle encendidos, abre el túnel en una terminal:

```bash
ssh -i ~/Descargas/key-tbd-g5.pem -N -o ExitOnForwardFailure=yes -L 127.0.0.1:1523:127.0.0.1:1522 sthaicy@IP_PUBLICA_AZURE
```

En `web/.env`: DB_USER=FUEL_WEB, DB_PASSWORD con su clave Oracle,
DB_SCHEMA=FUEL_APP y DB_DSN=127.0.0.1:1523/FREEPDB1. No publiques ese archivo.
En otra terminal, desde la raíz del repositorio:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r web/backend/requirements.txt
python -m web.run check
python -m web.run
```

Abre http://127.0.0.1:8000. Usa las cuentas y contraseñas web que ya configuraste.
Para cambiar una contraseña web de forma interactiva:

```bash
python -m web.run password admin.prueba
```

Solicita la clave Oracle de FUEL_APP y la nueva contraseña web. No cambia las
credenciales Oracle. El archivo `.env` de la raíz pertenece al contenedor Oracle,
y `web/.env` al backend: sus claves tienen propósitos distintos.

## Funciones y pruebas

Administrador: usuarios, estaciones, reglas, precios y auditoría. Operario:
cotización y registro de ventas en su estación asignada. Auditor: alertas,
evidencias y revisiones. Analista: consultas e indicadores. La consulta de alertas
se actualiza cada cinco segundos y el dashboard como máximo una vez por minuto
mientras la pestaña está visible.

```bash
pip install pytest httpx
PYTHONDONTWRITEBYTECODE=1 python -m pytest tests web/backend/tests -q -p no:cacheprovider
```

Las pruebas de infraestructura pueden ejecutarse sin Oracle:

```bash
PYTHONDONTWRITEBYTECODE=1 python -m pytest tests -q -p no:cacheprovider
node tests/test_indicadores_ui.cjs
```

Las pruebas Oracle son opt-in, exclusivamente en esquemas locales temporales
TBD_MT_/TBD_MW_. Nunca deben apuntar a Azure ni a FUEL_APP compartido.
Consulta [Dashboard de estaciones](documentacion/dashboard-estaciones.md) y
[Despliegue Azure](deploy/README.md) para la documentación técnica compartida.

Con Oracle local ya encendido, el ejecutor crea y retira sus propios esquemas
de prueba (requiere acceso a Docker):

```bash
python scripts/probar_oracle_local.py motor
python scripts/probar_oracle_local.py historico
```

El segundo modo genera el lote completo, comprueba las cuatro contraseñas,
prueba ventas nuevas por HTTP y verifica la limpieza de una base poblada.
No utiliza la conexión de Azure de `web/.env`.

## Evidencias de estaciones sobre la base actual

Con el mismo entorno virtual y túnel de la web, este comando consulta Oracle sin
modificar datos ni instalar objetos. Debe ejecutarlo quien administra la configuración
técnica del backend; no es una nueva ruta pública ni sustituye los permisos web.
Selecciona un período que exista en la base; junio–noviembre es solo un ejemplo.

```bash
python -m web.backend.evidencias_estaciones --desde 2026-06-01 --hasta 2026-11-30 --salida /tmp/tbd-estaciones-actual.json
```

Admite `--estacion ID` y `--combustible ID`. La salida conserva el período y corte,
los catálogos, volumen, balances, franjas de actividad y conciliaciones. Las cuatro
consultas y los catálogos comparten una transacción de solo lectura, igual que la
interfaz. Señala balances aritméticamente inconsistentes y saldos fuera de capacidad;
no oculta anomalías del lote ni inventa mediciones físicas. Un resultado vacío no
se presenta como conexión fallida. No suma combustibles/unidades distintos y las
100 franjas de actividad no representan necesariamente toda la actividad del período.
El archivo no contiene credenciales y se crea con permisos privados sin sobrescribir
una evidencia anterior. Puede contener nombres de estaciones; revisar antes de compartir.

## Analizar capturas ya obtenidas

Copiar los JSONL existentes a esta computadora y ejecutar, sin conexión a Azure:

```bash
python3 scripts/resumir_monitoreo.py --captura /ruta/infraestructura.jsonl --salida /tmp/tbd-monitoreo-actual.json
```

Si ya existen tres sesiones de una prueba controlada:

```bash
python3 scripts/resumir_monitoreo.py --reposo /ruta/reposo.jsonl --carga /ruta/carga.jsonl --recuperacion /ruta/recuperacion.jsonl --salida /tmp/tbd-monitoreo-fases.json
```

Valida fechas y métricas, informa mínimo/media/máximo, CPU ponderada por intervalos,
espacio libre mínimo y muestras con error de Docker. Distingue tiempo muestreado de
huecos entre registros; no agrega discos, particiones ni interfaces superpuestas.
No ejecuta carga ni configura servicios. La prueba de carga y las mediciones de
Oracle se documentan por separado; resumir un archivo no demuestra optimización SQL.

## Flujo consolidado de reglas, cargas y alertas

La actualización de esta entrega es `sql/21_actualizar_flujo_alertas.sql`.
Conserva operaciones y cuentas; instala los objetos, permisos y conciliación de
ambas ramas. `sql/22_preparar_defensa.sql` añade datos sintéticos identificados para
los escenarios, sin reemplazar el lote actual. `sql/23_preparar_trayectos_defensa.sql`
importa los antecedentes geográficos; `sql/24_verificar_defensa.sql` es de lectura.
Consultar [instalación y comprobaciones](deploy/ACTUALIZACION_FLUJO.md) antes de aplicar.

La interfaz configura unidades, acciones y períodos según la regla, admite alcance
por categoría, uso, departamento y zona, y permite pausar sin borrar evidencias.
La carga informa los tipos de alerta y las reglas no evaluables. El bloqueo físico
rechaza cantidades superiores a la capacidad registrada; el aviso preventivo puede
configurarse al 80%. CAPACIDAD_ACUMULADA evalúa varias cargas y es independiente.
Las referencias y precios de demostración no representan normativa oficial.

Para verificar los escenarios en una instalación Oracle **local temporal**, con
acceso a Docker y el entorno virtual, `python scripts/probar_oracle_local.py motor`
incluye las pruebas de los archivos de preparación y de los tipos de regla. Crea
cuentas temporales TBD_MT_/TBD_MW_ y las retira al terminar; nunca usarlo en Azure.
Las pruebas locales sin Oracle se ejecutan como antes; la suite omite explícitamente
los casos de Oracle si no se proporcionó la configuración temporal.
