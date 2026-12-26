# Verificación del flujo de alertas antes del video

Usar perfiles de navegador distintos para administrador, operador y supervisor.
Dos ventanas de incógnito del mismo navegador pueden compartir sesión.

## Preparación

1. Revisar desde Administración → Reglas los tipos, umbrales, alcance, período y vigencia reales. No crear una regla específica que se solape con una global activa.
2. Para demostrar una venta superior a la capacidad, configurar CAPACIDAD_TANQUE al 100 %, acción GENERAR_ALERTA, alcance del vehículo y combustible de prueba. Si ya existe una aplicable, reutilizarla. No requiere cambiar el procedimiento PL/SQL instalado: el bloqueo corregido estaba en la cotización del backend.
3. Revisar capacidad, titularidad, combustible, stock, precios y compras anteriores del vehículo. La preparación de datos no elimina ensayos anteriores.
4. Abrir Alertas con todos los niveles y sin filtros incompatibles. Una infracción pequeña puede tener nivel BAJA. La condición es estricta: igualar el umbral no genera alerta.

## Casos que se pueden presentar

| Caso | Operaciones y comprobación |
|---|---|
| Capacidad individual | Con capacidad de 60 L y regla 100 %, cotizar y registrar 65 L. Debe conservar la venta y aparecer su alerta. El stock debe cubrir los 65 L. |
| Volumen | Con umbral de 25 L y ventana de 24 horas, vehículo sin compras previas: 15 + 12 L. Evidencia: 27 > 25, nivel BAJA. |
| Capacidad acumulada | Con capacidad de 45 L y regla 200 % en 24 horas, 45 + 45 + 1 L. Evidencia: 91 > 90. Usar esta misma secuencia para mostrar el cambio de tarifa; no repetirla como si fuera un vehículo sin historial. |
| Consumo esperado | Revisar referencia vigente. Si es 19,53 L/día y margen 50 %, 20 + 10 L supera 29,295 L. Si cambia el período, el motor escala la referencia. |
| Frecuencia | Con máximo 3 en la ventana, cuatro ventas de 5 L. La cuarta debe evaluar 4 > 3. |
| Concentración por propietario | Dos vehículos del mismo titular: 65 + 50 + 40 L, cuando las capacidades y el stock lo permitan, con umbral 150. Evidencia: 155 L y dos vehículos. |
| Geolocalización | Mismo vehículo en dos estaciones distintas con cuentas asignadas a cada una, en un intervalo inferior al tiempo mínimo de un trayecto vigente. Sin referencia se registra NO_EVALUABLE; en la misma estación no demuestra el caso. |
| Varias estaciones | Dos estaciones distintas dentro de la ventana con umbral 1; comprobar la regla aplicable. |
| Cupo subvencionado | Es tarifación: COBRAR_EXCEDENTE, período de siete días y huella válida. Al superar el saldo, el resto pasa a internacional. No confundirlo con una alerta. |

Los ejemplos numéricos presuponen los umbrales indicados y ausencia de compras previas en la ventana. Consultar los valores instalados antes de grabar; no alterar el historial para forzar resultados.

## Revisión

Tras guardar, anotar el ID de venta. El supervisor debe localizar su alerta en el próximo refresco de cinco segundos con la pestaña visible. Abrir observado, umbral, operaciones e historial; asignar responsable y registrar la decisión con motivo.

Una nueva versión de una regla no cambia la evidencia de alertas anteriores. Las ventas previas dentro de su ventana sí participan en nuevas evaluaciones: cambiar el umbral de 25 a 30 después de acumular 27 L y vender otros 4 produce 31 > 30.

## Qué sigue bloqueándose

Stock insuficiente, sesión o estación incorrectas, vehículo/titularidad no válidos, precios inexistentes, cotización vencida o no confirmada y errores transaccionales siguen impidiendo una venta parcial. El exceso de capacidad por sí solo permite la fiscalización; sin regla aplicable no se promete una alerta inexistente.
