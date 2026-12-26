# Casos aislados de prueba

Estos scripts son opcionales. Añaden datos con prefijos DEF para comprobar
condiciones específicas del motor en una base de laboratorio. No forman parte
de la instalación ni son necesarios para registrar ventas o generar alertas.
El flujo con las estaciones y vehículos del lote está en
[Operación del sistema](../../documentacion/operacion.md).

Ejecutar como FUEL_APP en FREEPDB1; las cuatro cuentas y el historial ya deben existir.
Las reglas se revisan desde la interfaz del administrador. Antes de crear una, comprobar
si ya existe una global del mismo tipo: una regla específica no puede solaparse con ella.
Reutilizar la regla global y ajustar las cantidades al umbral real, sin pausarla ni borrar historial.

```sql
@/workspace/sql/demo/preparar_datos.sql
@/workspace/sql/demo/verificar.sql
```

El primer archivo añade combustible DEMO_GASOLINA, tanque/surtidor DEFENSA-01 en la
estación asignada al operador, vehículos por caso, precios y referencias sintéticas.
No cambia la estación de la cuenta, contraseñas o registros anteriores. Su repetición
no repone stock, reinicia cargas ni cambia fechas de antecedentes.

Para los casos aislados de geolocalización y múltiples estaciones, justo antes de probarlos:

```sql
@/workspace/sql/demo/preparar_trayectos.sql
```

Importa dos antecedentes identificados con actor administrativo, clave de idempotencia
y marcador de importación. No genera alertas por sí mismo; las dispara la siguiente
carga desde el operador. Si ya existen, conserva su fecha. No esperar una alerta GEO
si ya pasó el tiempo mínimo del trayecto; revisar los antecedentes reales del caso.

En tres perfiles de navegador, entrar como admin.prueba, operador.cbba y auditor.demo.
Las reglas específicas que sea necesario crear usan DEMO_GASOLINA, el uso DEFENSA G5 y la
categoría indicada, estado ACTIVA, vigencia actual, límite INDIVIDUAL y acción
GENERAR_ALERTA. Para las reglas con ventana, usar DEFENSA_24H.

| Tipo | Categoría | Umbral | Cargas en litros | Resultado esperado en el primer ensayo |
|---|---|---:|---|---|
| CAPACIDAD_TANQUE | DEF_CAP | 100 | DEFCAP1: 65 | Supera la capacidad de 60 L; la venta se conserva y genera alerta. |
| LIMITE_VOLUMEN | DEF_VOL | 40 | DEFVOL1: 20 y 25 | Acumulado de 45 L sobre 40. |
| LIMITE_FRECUENCIA | DEF_FRE | 3 | DEFFRE1: cuatro cargas de 10 | Cuatro cargas sobre el máximo de tres. |
| GEOLOCALIZACION | DEF_GEO | 1 | DEFGEO1: 10, después del antecedente | El intervalo debe ser menor al tiempo mínimo del trayecto. |
| CAPACIDAD_ACUMULADA | DEF_ACU | 200 | DEFACU1: 45, 45 y 45 | 135 L sobre 120 L, el doble de 60. |
| CONSUMO_ESPERADO | DEF_ESP | 50 | DEFESP1: 20 y 15 | 35 L sobre referencia de 20 más 50%: 30 L. |
| CONCENTRACION_PROPIETARIO | DEF_CON | 150 | DEFCON1: 55; DEFCON2: 50; DEFCON1: 50 | 155 L del mismo titular en dos vehículos. |
| MULTIPLES_ESTACIONES | DEF_EST | 1 | DEFEST1: 10, después del antecedente | Dos estaciones distintas dentro de la ventana. |

CAPACIDAD_TANQUE no necesita período; elegir la unidad/acción propuesta por el
formulario según el tipo. Para todos los casos seleccionar el surtidor DEFENSA-01
de la estación del operador. Cotizar antes de confirmar. El ejemplo de 60,01 L se permite si hay stock y cotización válida. Con una regla
CAPACIDAD_TANQUE activa al 100 %, genera una alerta de nivel BAJA; no buscarla
únicamente entre alertas altas o críticas. Sin regla aplicable se guarda sin esa alerta.

En el auditor, quitar filtros incompatibles, esperar como máximo el próximo refresco
de cinco segundos y buscar el ID de operación informado. Revisar observado, umbral,
operaciones vinculadas e historial; pasar de PENDIENTE a EN_REVISION, CONFIRMADA y
ATENDIDA, anotando el motivo. Una regla no evaluable muestra la referencia faltante;
no se presenta como una infracción confirmada.

CUPO_SUBVENCIONADO es tarifación y requiere COBRAR_EXCEDENTE, no GENERAR_ALERTA.
Si no hay otro cupo vigente aplicable, crear uno de 20 L para DEF_CUP y DEFCUP1,
con período de siete días y huella confirmada:
30 L deben cotizar 20×4 + 10×8 = 160 Bs. Revisar previamente las reglas existentes
para evitar solapamientos. Los precios y referencias son de laboratorio.

Estos resultados presuponen casos sin otras ventas dentro de la ventana; la
preparación no borra ensayos previos ni altera sus evidencias.
