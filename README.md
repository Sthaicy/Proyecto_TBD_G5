# Proyecto TBD G5

Sistema de control y monitoreo de combustible con Oracle Free 26ai, backend
FastAPI e interfaz web. Integrantes: Alba Arrosquipa, Sthaicy Bustamante y Rogelio Cortez.

## Ruta única para actualizar Azure

Sigue [Reemplazar datos y demostrar el flujo](documentacion/flujo_alertas.md).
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
| `sql/actualizar_base.sql` | Entrada única para reemplazar datos en una base existente. |
| `sql/reemplazar_datos.sql` | Limpieza controlada; forma parte de la entrada única. |
| `sql/05_verificar_sistema.sql` | Comprobaciones del lote definitivo. |
| `Datos_Oficiales/00_catalogos.sql` a `05_estadisticas.sql` | Carga ordenada, llamada por `cargar_todo.sql`. |
| `web/backend`, `web/frontend` | Aplicación; el módulo de inventario registra y consulta recepciones, mediciones y ajustes (solo Administrador). |
| `scripts/respaldar_volumen_oracle.sh` | Respaldo frío del volumen antes del reemplazo. |
| `web/backend/tests` | Pruebas; sus fixtures pequeños son exclusivos de pruebas. |
| `deploy` | Publicación web con HTTPS en la VM existente. |

Los instaladores `sql/00_crear_usuario.sql` y `sql/04_crear_usuario_web.sql` son
exclusivos de una instalación inicial. **No ejecutarlos sobre usuarios Oracle existentes.**
La actualización conserva FUEL_APP/FUEL_WEB, tablas y permisos; no elimina el volumen.

## Ejecutar la web local contra Azure

Con la VM y Oracle encendidos, abre el túnel en una terminal:

```bash
ssh -i ~/Descargas/key-tbd-g5.pem -N -o ExitOnForwardFailure=yes -L 1523:127.0.0.1:1522 sthaicy@IP_PUBLICA_AZURE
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
evidencias y revisiones. Analista: consultas e indicadores. Alertas y dashboard
se actualizan cada cinco segundos mientras la pestaña está visible.

```bash
pip install pytest httpx
PYTHONDONTWRITEBYTECODE=1 python -m pytest web/backend/tests -q -p no:cacheprovider
```

Las pruebas Oracle son opt-in, exclusivamente en esquemas locales temporales
TBD_MT_/TBD_MW_. Nunca deben apuntar a Azure ni a FUEL_APP compartido.
Consulta [Modelo y reglas](documentacion/revision_modelo.md) para la semántica de
las alertas y [Despliegue Azure](deploy/README.md) para publicar la web.

Con Oracle local ya encendido, el ejecutor crea y retira sus propios esquemas
de prueba (requiere acceso a Docker):

```bash
python scripts/probar_oracle_local.py motor
python scripts/probar_oracle_local.py historico
```

El segundo modo genera el lote completo, comprueba las cuatro contraseñas,
prueba ventas nuevas por HTTP y verifica la limpieza de una base poblada.
No utiliza la conexión de Azure de `web/.env`.
