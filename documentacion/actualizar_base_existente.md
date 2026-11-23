# Actualizar la base existente y continuar evolucionando

La ampliacion del modelo agrega dos tablas de negocio (`referencia_consumo` e
`historial_alerta`) y una de control (`version_esquema`). El proyecto pasa de 38 a
41 tablas. Se conservan las tablas y registros anteriores mediante ALTER TABLE,
restricciones, indices y reemplazo de vistas/triggers. No se recrea tu volumen.

## Escenario simulado acordado para esta etapa

Se utilizan exclusivamente datos ficticios. Las referencias de abastecimiento
son parametros inventados para experimentar, no valores oficiales de consumo ni
prueba de lo que un motor realmente quemo. El ejemplo nuevo considera 40 L por
24 horas para una categoria concreta; otros valores se definiran al poblar datos.

- Los controles de capacidad y las referencias de esta version se limitan a
  combustibles medidos en litros. El catalogo puede mantener GNV, pero no se
  compara automaticamente m3 con litros; esas capacidades se marcan NO_APLICA.
- El despacho fisico y la revision de anomalias son independientes. Una operacion
  OBSERVADA puede estar DESPACHADA y debe descontarse del inventario.
- La capacidad aplicada se captura al crear la carga; cambiar la capacidad actual
  no cambia la evidencia de operaciones anteriores.
- Las revisiones generan historial automaticamente. Es una proteccion logica,
  no una sustitucion de la separacion de cuentas, permisos y auditoria nativa.
- Se conservan las versiones de reglas/referencias utilizadas. La generacion
  automatica de alertas y los calculos de consumo esperado siguen siendo trabajo
  del motor PL/SQL/backend; la ampliacion deja los datos preparados para ello.

## Antes de empezar

Todos los comandos de terminal se ejecutan desde el repositorio:

```bash
cd "/home/sthaicy/Documentos/PROYECTO TBD-GASOLINA/Proyecto_TBD_G5"
```

Los archivos `sql/` ya se montan en `/workspace/sql` como solo lectura. Actualizar
los archivos no aplica cambios a Oracle por si solo: debes ejecutar la migracion.
No es necesario reconstruir la imagen ni cambiar la contrasena.

No ejecutes `00_crear_usuario.sql`, `01_schema.sql` ni `02_datos_ficticios.sql`
sobre tu base existente. No ejecutes `docker compose down -v`.

Coordina una ventana sin otros integrantes, aplicaciones ni escritores.

## 1 Respaldar el volumen antes del cambio

En la terminal de Debian:

```bash
docker compose stop oracle
bash scripts/respaldar_volumen_oracle.sh
```

El script solo admite un contenedor detenido. Usa la imagen local exacta y monta
el volumen de datos como solo lectura. Guarda un archivo comprimido y su SHA-256
bajo `backups/`, que esta excluido de Git. Necesitas espacio libre para el respaldo.
Comprueba que termine sin errores y conserva el archivo fuera de Git. Un archivo
`.partial` indica una copia incompleta; no sirve como respaldo confirmado.

Es una copia fria del volumen completo: no es un script SQL ni un archivo Data
Pump. Para recuperar se debe restaurar en un volumen separado, con Oracle detenido
y la misma imagen. La validacion del archivo no sustituye una prueba de restauracion
real. No extraigas una copia encima de una base abierta ni borres el volumen original.

## 2 Iniciar y diagnosticar

En la terminal:

```bash
docker compose start oracle
docker compose ps
```

Espera a `healthy`. Puedes revisar el arranque con:

```bash
docker compose logs -f oracle
```

`Ctrl+C` sale de los registros y deja Oracle encendido. Abre SQL*Plus:

```bash
docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Escribe tu clave. Cuando aparezca `SQL>`:

```sql
@/workspace/sql/05_diagnostico_migracion.sql
```

La version anterior prevista tiene 38 tablas. Si muestra 35, faltan las tablas de
inventario de aquella version y **esta migracion no corresponde**. No borres ni
recrees la base: identifica primero la version que tienes.

El diagnostico muestra periodos de propiedad solapados, combinaciones de carga
incompatibles y posibles errores de objetos. Si aparecen inconsistencias, revisalas
antes de continuar. La migracion valida sus precondiciones y se detiene ante
inconsistencias conocidas. Tambien admite una instalacion de 38 tablas que hubiera
quedado parcialmente terminada por el indice repetido ORA-01408 del script anterior.

## 3 Aplicar la migracion

En esa conexion nueva de SQL*Plus, sin trabajo pendiente:

```sql
@/workspace/sql/migraciones/001_evolucion_3_1.sql
```

Oracle confirma las operaciones DDL de forma implicita. No hay un unico ROLLBACK
que deshaga todo el cambio de estructura. Por eso el respaldo se hace primero.

El archivo comprueba la cuenta/PDB y consistencia inicial, agrega objetos faltantes,
completa datos historicos sin inventar despachos, recompone vistas y triggers,
verifica objetos validos y conserva los conteos de transacciones, detalles, cargas
y alertas. Al terminar registra la migracion 1 en `version_esquema`.

Si falla, guarda el error y revisa su causa. La misma migracion puede reintentarse
tras resolver el problema: no vuelve a agregar columnas ni duplica la importacion
del historial. Esa capacidad no sustituye el respaldo ni valida cambios manuales
arbitrarios en la estructura. No ejecutes una migracion antigua sobre versiones futuras.

## 4 Verificar

En SQL*Plus:

```sql
@/workspace/sql/07_verificar_migracion.sql
@/workspace/sql/06_pruebas_evolucion.sql
EXIT;
```

Se esperan 41 tablas en un esquema que solo contiene este proyecto, la version 1
registrada, cero objetos invalidos y 31 comprobaciones de evolucion correctas.
Las pruebas crean su propio fixture y lo revierten; no requieren tus IDs de ejemplo.
Las identidades consumidas dejan saltos normales aunque los registros se reviertan.

No uses `04_pruebas_integridad.sql` como verificacion universal de una base migrada:
ese archivo comprueba los datos exactos de una instalacion nueva, incluido su saldo.

## 5 Revisar lo que la migracion no puede conocer

```sql
SELECT id_transaccion, estado, estado_despacho
FROM transaccion WHERE estado_despacho = 'POR_CONFIRMAR';

SELECT id_transaccion, capacidad_aplicada_lt, origen_capacidad
FROM carga_vehicular;
```

- Una antigua APROBADA se importa como DESPACHADA, siguiendo la convencion anterior.
- Una antigua RECHAZADA, CANCELADA o ANULADA se importa como NO_DESPACHADA.
- OBSERVADA y estados desconocidos quedan POR_CONFIRMAR: no se inventa el despacho.
- Las capacidades antiguas se marcan RECONSTRUIDA porque se obtienen del valor
  actual, no de un dato historico que antes no existia.
- El historial de alertas antiguas comienza con IMPORTACION. No inventa revisiones
  previas ni rellena calculos que no se documentaron.
- No se insertan referencias ficticias automaticamente en tu base migrada.

Solo cuando hayas establecido el escenario de una operacion concreta puedes
clasificarla, sustituyendo el identificador de este ejemplo:

```sql
UPDATE transaccion SET estado_despacho = 'DESPACHADA'
WHERE id_transaccion = 2 AND estado_despacho = 'POR_CONFIRMAR';
COMMIT;
```

Este ejemplo corresponde a decidir que la carga ficticia 2 efectivamente se entrego.
No lo apliques sin comprobar que ese ID representa ese caso en tu base. Las lecturas
fisicas antiguas se conservan: si aparece una diferencia de inventario, debe
explicarse o registrarse una nueva medicion, no alterarse para forzar coincidencia.

## Como seguir cambiando la base durante el proyecto

Si, es posible y es lo esperado durante el desarrollo:

1. Definir el cambio y su motivo en requerimientos/modelo.
2. Crear `002_...sql`, luego `003_...sql`, sin reescribir una migracion ya compartida.
3. Probar sobre un entorno separado con datos normales y anormales.
4. Respaldar y coordinar una ventana de aplicacion.
5. Aplicar la migracion en cada laptop/servidor y registrar su version.
6. Actualizar la creacion desde cero, datos de ejemplo, pruebas, diccionario y diagrama.
7. Versionar scripts y evidencias en Git. Cada integrante conserva su contribucion.

Agregar una columna o tabla suele ser mas sencillo que eliminar o renombrar objetos.
Los cambios posteriores pueden afectar consultas, procedimientos y aplicacion; hay
que actualizarlos juntos. Los datos ficticios permiten crear escenarios ideales,
pero deben seguir respetando las claves y las reglas que se pretenden demostrar.

## Limites de esta entrega

Se preparan estructura, integridad, trazabilidad y migracion. No se afirma que ya
esten terminados el motor de reglas, el dashboard, permisos operativos, auditoria
nativa, Cloud o la poblacion masiva. La revision de 3FN sigue abierta para las
redundancias controladas por FK del esquema anterior; se conservan por compatibilidad.
La prueba del respaldo usa un volumen desechable, no una restauracion de tu base.
