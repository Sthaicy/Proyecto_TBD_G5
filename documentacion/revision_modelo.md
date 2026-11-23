# Revision y evolucion del modelo

Actualizacion del 23 de noviembre de 2026. El modelo tiene 40 tablas de negocio y
una de versionado: 41 en total. Esta entrega aplica las ampliaciones estructurales
del apartado 3.1 sin declarar terminado el sistema completo.

## Cambios

| Necesidad | Implementacion |
|---|---|
| Referencia cuantitativa de abastecimiento esperado | `referencia_consumo`: categoria, uso, combustible, rango de cilindrada, cantidad, periodo en minutos, vigencias y metodologia. Se impiden referencias ambiguas por rangos y fechas. |
| Seguimiento de alertas | `historial_alerta`, generado al crear/revisar alertas; usuario funcional cuando se conoce, usuario tecnico, estados, fecha y observacion. |
| Habilitar reglas y conservar versiones | `regla.estado`, `version_num`, `id_regla_anterior`; se impide cambiar el significado de reglas usadas por alertas. |
| Reconstruir una evaluacion | Valores observado/umbral, unidad, ventana, referencia, origen y clave de deteccion en `alerta`. La evidencia original no se sobrescribe al revisar. |
| Inventario fisico | `transaccion.estado_despacho` independiente de `estado`; las vistas descuentan DESPACHADA. |
| Capacidad historica | Fotografia de capacidad en `carga_vehicular`; CAPTURADA para nuevas cargas, RECONSTRUIDA para valores antiguos y NO_APLICA fuera del alcance de litros. |
| Propiedad historica | Trigger compuesto contra intervalos superpuestos, incluso en inserciones multiples; intervalos [inicio,fin). |
| Versionado del esquema | `version_esquema` registra la migracion 001 tras verificar estructura y conteos conservados. |
| Instalacion anterior incompleta | Se completa la definicion de triggers/vistas que podia faltar por ORA-01408. Se elimina el intento de crear el indice duplicado de mediciones. |

## Migracion y compatibilidad

La migracion conserva filas y columnas anteriores. No renombra ni elimina objetos
referenciados por las consultas existentes. Requiere el esquema anterior de 38
tablas; una version de 35 tablas necesita otro diagnostico/migracion.

Los despachos ambiguos permanecen POR_CONFIRMAR. Las alertas antiguas reciben un
evento IMPORTACION sin inventar revisiones, umbrales o valores observados. No se
rellenan referencias sinteticas automaticamente en una base ya poblada.

La capacidad antigua se reconstruye a partir del dato actual y se etiqueta como
tal, porque antes no se almacenaba una fotografia historica. Una regla nueva debe
cerrar/inactivar la version anterior cuando corresponda; no debe alterar su significado.

Ver [procedimiento de actualizacion](actualizar_base_existente.md).

## Alcance del escenario simulado

Datos ficticios y combustibles liquidos para los controles de capacidad y referencia.
La referencia de 40 L/24 h del ejemplo no es una norma ni consumo medido del motor.
La cantidad adquirida puede analizarse contra un patron inventado y documentado.
Las unidades del catalogo no se convierten implicitamente: m3 no equivale a litros.

Las revisiones requieren usuario, fecha y observacion y respetan transiciones de
estado. El trigger que impide UPDATE/DELETE sobre el historial es una proteccion
logica; el propietario del esquema sigue siendo una cuenta administrativa capaz
de cambiar objetos. Alba debe separar cuentas y aplicar permisos y auditoria nativa.

## Validacion y pendientes

Se verificaron instalacion nueva y migracion/reentrada en Oracle oficial, consultas,
43 comprobaciones de integridad y 31 de evolucion. El respaldo se comprobo usando
un volumen desechable, no el volumen real de la usuaria. La base real no se migro.

Siguen pendientes motor de reglas, procedimientos de registro completo, generacion
automatica de alertas, poblacion masiva, dashboard, permisos operativos, auditoria
nativa, Cloud, diagramas y diccionario actualizados. La 3FN requiere revisar las
redundancias protegidas por FK que se conservan del esquema anterior por compatibilidad.
