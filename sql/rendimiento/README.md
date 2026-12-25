# Optimización del reporte diario de ventas

Responsable: Rogelio. El caso compara dos formas de consultar operaciones,
litros e importe de una estación y combustible durante un día. La técnica es
reescribir el filtro temporal para aprovechar el índice existente.

## Qué se compara

La consulta inicial convierte la fecha de cada registro a texto:

```sql
AND TO_CHAR(t.fecha_hora,'YYYY-MM-DD') = :dia
```

La consulta optimizada delimita el mismo día mediante valores TIMESTAMP:

```sql
AND t.fecha_hora >= :inicio
AND t.fecha_hora < :corte
```

`inicio` es la medianoche del día elegido y `corte` la del día siguiente. El límite
superior exclusivo incluye todas las fracciones de segundo del día sin incluir
operaciones del día siguiente.

El modelo ya contiene `IX_TX_SURTIDOR_FECHA (id_surtidor, fecha_hora)`. Oracle puede
usar la estación para obtener sus surtidores y acotar las fechas dentro del índice.
La variante inicial también puede usar la primera columna del índice; lo que se
compara es dónde se aplica la fecha, no la mera presencia de `INDEX RANGE SCAN`.
No se fuerzan planes ni se crean, eliminan o deshabilitan índices.

Este caso es una comparación del reporte. Las consultas actuales de la API ya
emplean rangos temporales; no se sustituye su implementación por la variante inicial.

## Preparación

El contenedor debe estar saludable y tener el historial del proyecto cargado.
Los valores iniciales del archivo `comparar_ventas.sql` son:

| Parámetro | Valor |
|---|---|
| Estación | `ANH-FICT-001` |
| Día | `2026-11-15` |
| Combustible | `GASOLINA` |
| Repeticiones medidas por variante | 20 |

Para cambiar el caso, editar las constantes `c_estacion`, `c_dia`, `c_combustible`
y `c_repeticiones` al comienzo del bloque PL/SQL. Debe existir al menos una venta
para la selección. No se necesitan los datos DEF ni modificar ventas anteriores.

El comparador usa SYSDBA para leer `V$SQL` y los planes ejecutados, con el esquema
actual establecido en `FUEL_APP`. Se abre una sesión dedicada. Solo se cambian
opciones de esa sesión; no se conceden privilegios al backend ni se instala ningún
objeto. Los datos del reporte se leen en una transacción de solo lectura.

## Ejecutar en la VM y guardar la evidencia

Si los archivos todavía no están en la VM, desde la computadora local y la raíz
del repositorio:

```bash
scp -i ~/Descargas/key-tbd-g5.pem -r sql/rendimiento \
  sthaicy@IP_PUBLICA_AZURE:~/Proyecto_TBD_G5/sql/
```

En la terminal SSH de la VM, copiar este bloque completo:

```bash
(
  set -euo pipefail
  cd "$HOME/Proyecto_TBD_G5"
  umask 077
  mkdir -p evidencias
  TBD_EVIDENCIA="evidencias/rendimiento_$(date +%Y%m%d_%H%M%S).log"

  sudo docker compose exec -T oracle sqlplus -L -s / as sysdba \
    < sql/rendimiento/comparar_ventas.sql | tee "$TBD_EVIDENCIA"

  grep -F 'OPTIMIZACION_SQL: COMPARACION COMPLETADA' "$TBD_EVIDENCIA"
  printf '\nEvidencia completa: %s\n' "$TBD_EVIDENCIA"
)
```

No solicita contraseñas ni detiene Oracle. El log de la VM queda en `evidencias/`,
excluido de Git. SQL*Plus conserva además una copia en `/tmp/` del contenedor y
muestra su nombre al terminar. Conservar el log completo para el informe de
monitoreo y optimización.

También puede ejecutarse desde SQL*Plus en una sesión administrativa nueva:

```sql
@/workspace/sql/rendimiento/comparar_ventas.sql
```

El script selecciona `FREEPDB1`, ejecuta la comparación y cierra SQL*Plus.

## Qué debe aparecer

1. PDB, esquema, fecha y columnas del índice.
2. Total de transacciones disponibles y parámetros utilizados.
3. Texto de ambas consultas.
4. `RESULTADOS_IGUALES: SI`, con operaciones, litros e importe idénticos.
5. Mediana, mínimo y máximo en milisegundos para cada variante.
6. Ejecuciones medidas, buffers, lecturas físicas, CPU y tiempo acumulado de Oracle.
7. Planes reales antes/después, con SQL_ID, filas y predicados.
8. `OPTIMIZACION_SQL: COMPARACION COMPLETADA`.

Cada variante se ejecuta dos veces antes de medir. Después se alterna el orden
durante veinte pares de ejecuciones. La mediana reduce el efecto de observaciones
atípicas. Los contadores de Oracle se comparan por diferencias después del
calentamiento; los planes muestran la última ejecución, no la suma de las veinte.
El total de operaciones usa `COUNT(DISTINCT ...)` porque una venta puede tener dos
tramos tarifarios.

El tiempo de cada consulta se mide dentro de Oracle: no incluye la transferencia
del log ni la latencia SSH. No se vacía la caché. Puede haber cero lecturas físicas
con datos en memoria y aun así cambiar el trabajo de CPU o las lecturas lógicas.
El costo estimado de un plan no es un tiempo medido.

## Validación local del comparador

Se validó en Oracle local con un esquema temporal sin autenticación, cinco tablas
del reporte, 50.000 operaciones sintéticas de seis meses y ventas con dos detalles.
Las tablas e índices temporales se eliminaron al terminar. No se utilizó ni
modificó el esquema compartido de Azure.

En esa ejecución local:

| Medida | Inicial | Optimizada |
|---|---:|---:|
| Operaciones / litros / importe | 6 / 30 L / 177,60 Bs | 6 / 30 L / 177,60 Bs |
| Mediana de 20 ejecuciones | 0,479 ms | 0,092 ms |
| Buffers acumulados de las 20 ejecuciones | 1200 | 1060 |
| Lecturas físicas acumuladas | 0 | 0 |

El plan inicial usó la fecha como filtro y el optimizado como predicado de acceso.
Son mediciones de validación del comparador en un conjunto aislado, no resultados
de Azure. En el informe final usar los valores obtenidos al ejecutar el script
sobre `FUEL_APP`. La baja latencia local no representa un problema de lentitud
absoluta: el caso demuestra reducción de trabajo y costo relativo.

Para repetir la validación automática desde un equipo con Oracle en Docker local:

```bash
RENDIMIENTO_TEST_ORACLE=1 PYTHONDONTWRITEBYTECODE=1 \
  python -m pytest web/backend/tests/test_rendimiento_oracle.py -q -p no:cacheprovider
```

Esta prueba crea y elimina un propietario temporal local, valida los planes y
resultados, y comprueba que una selección vacía no se declare exitosa. No ejecutarla
mediante un daemon Docker remoto. La prueba habitual omite este caso si la variable
no está habilitada.

## Errores

- **ORA-20960:** se abrió SQL*Plus sin SYSDBA; usar la sesión administrativa indicada.
- **ORA-20961:** los resultados no coinciden; no presentar la optimización como válida.
- **ORA-20962:** no se pudo recuperar el plan ejecutado; conservar el error y repetir.
- **ORA-20963:** no hay ventas en los parámetros elegidos; seleccionar un día con historial.
- **ORA-00942:** comprobar el esquema y que estén instaladas las tablas del proyecto.

Referencia: [DBMS_XPLAN de Oracle](https://docs.oracle.com/en/database/oracle/oracle-database/19/arpls/DBMS_XPLAN.html),
`DISPLAY_CURSOR` con `GATHER_PLAN_STATISTICS` y `ALLSTATS LAST`.
