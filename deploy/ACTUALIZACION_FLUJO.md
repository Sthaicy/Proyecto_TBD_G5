# Actualizar el flujo sin reemplazar la base compartida

## Opción de una sola ejecución

Después de copiar la carpeta `sql/` completa y cumplir el respaldo y la detención
de clientes indicados abajo, entrar como FUEL_APP en FREEPDB1 y ejecutar:

```sql
@/workspace/sql/25_instalar_y_preparar_defensa.sql
```

Esta entrada ejecuta, en orden, los archivos 21, 22, 23 y 24: actualización,
datos de demostración, antecedentes de trayectos y verificación. No hace falta
ejecutarlos nuevamente por separado si se usa esta opción. Las secciones siguientes
permiten realizar cada etapa por separado, por ejemplo para preparar los trayectos
justo antes de la defensa. Revisar el resultado de las consultas de verificación.
Las reglas se crean en la interfaz y las alertas se disparan al confirmar nuevas
cargas. El antecedente geográfico pierde utilidad cuando transcurre el tiempo mínimo
del trayecto; repetir la preparación no cambia su fecha ni reinicia ensayos anteriores.

Esta entrega conserva datos, cuentas, contraseñas, volumen y estación del operador.
La aplicación continúa en el equipo local. No ejecutar `actualizar_base.sql`,
`reemplazar_datos.sql`, `01_schema.sql` ni los instaladores de usuarios existentes.

## 1. Antes de instalar

Detener los backends locales para evitar escrituras durante la actualización.
Disponer de un respaldo reciente y verificado con el mecanismo de operación ya
configurado. Oracle confirma DDL: un error de instalación no se resuelve únicamente
con ROLLBACK. Si falla un script, detenerse, conservar el mensaje y revisar; no vaciar
tablas ni recrear el volumen.

En el equipo local, desde la raíz de esta rama, copiar únicamente los SQL:

```bash
scp -i ~/Descargas/key-tbd-g5.pem -r sql sthaicy@IP_PUBLICA_AZURE:~/Proyecto_TBD_G5/
ssh -i ~/Descargas/key-tbd-g5.pem sthaicy@IP_PUBLICA_AZURE
```

Sustituir IP_PUBLICA_AZURE por la dirección vigente. En la VM:

```bash
cd ~/Proyecto_TBD_G5
sudo docker compose ps
sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Introducir la contraseña **Oracle de FUEL_APP** cuando se solicite, sin incluirla
en el comando. En SQL*Plus:

```sql
SHOW USER
SHOW CON_NAME
@/workspace/sql/21_actualizar_flujo_alertas.sql
```

Debe indicar `Flujo de alertas actualizado. No se reemplazaron datos ni cuentas.`
El instalador integra motor, seguimiento, accesos, idempotencia, indicadores y
conciliación. Respeta los roles técnicos si sus permisos ya estaban instalados;
no crea perfiles, no cambia claves ni aplica políticas SYSDBA. El paso 08 recalcula
las severidades de las alertas CALCULADAS existentes; no cambia sus estados ni las
operaciones originales.

## 2. Datos adicionales para demostrar las reglas

En una nueva sesión SQL*Plus si el instalador anterior salió por error, corregir
primero ese error. Si terminó correctamente:

```sql
@/workspace/sql/22_preparar_defensa.sql
@/workspace/sql/24_verificar_defensa.sql
EXIT
```

Se añaden `DEMO_GASOLINA`, un tanque y surtidor `DEFENSA-01` en la estación que ya
tiene el operador, una estación sintética de origen y vehículos por escenario.
Se identifican como sintéticos; no representan precios, referencias ni autorizaciones
oficiales. No se cambian las cuatro cuentas ni sus roles. El script es repetible:
no repone stock, no borra cargas y no cambia fechas de un ensayo anterior.
Las cantidades exactas de los ejemplos presuponen la primera ejecución de cada caso.
Las reglas se crean en la interfaz, no mediante este script.

## 3. Iniciar la aplicación local

En una terminal del equipo local:

```bash
ssh -i ~/Descargas/key-tbd-g5.pem -N -o ExitOnForwardFailure=yes -L 127.0.0.1:1523:127.0.0.1:1522 sthaicy@IP_PUBLICA_AZURE
```

En otra terminal del equipo local, desde el repositorio:

```bash
source .venv/bin/activate
python -m web.run check
python -m web.run
```

Usar el `web/.env` privado existente: FUEL_WEB, esquema FUEL_APP y DSN
127.0.0.1:1523/FREEPDB1. No cambiar la contraseña ni usar SYS en el backend.
Abrir http://127.0.0.1:8000 y recargar para recibir los scripts nuevos.

Usar tres sesiones de navegador independientes (perfiles distintos, o navegador
normal, ventana privada y otro navegador) para admin.prueba, operador.cbba y
auditor.demo. Dos ventanas normales del mismo perfil comparten la sesión.

## 4. Casos geográficos

Justo antes de demostrar geolocalización y múltiples estaciones, importar la
operación sintética previa con una sesión FUEL_APP:

```sql
@/workspace/sql/23_preparar_trayectos_defensa.sql
```

No genera alertas: el disparador de la demostración será la nueva carga desde la
interfaz. La importación deja auditoría y utiliza admin.prueba como actor técnico
de preparación; no atribuye al mismo operador dos estaciones. Debe explicarse como
antecedente de laboratorio. Repetir el archivo no actualiza ese antecedente: si ya
pasó el tiempo mínimo del trayecto, no corresponde esperar una alerta geográfica.

## Comportamiento de esta versión

- La capacidad física se controla en cotización y confirmación. Una carga nueva
  mayor a la capacidad registrada se rechaza antes de insertar o evaluar alertas.
- CAPACIDAD_TANQUE con umbral preventivo 80 genera alerta por encima del 80%;
  con 100 no se generará por una carga web nueva porque antes actúa el bloqueo.
  El motor conserva el análisis de operaciones históricas/importadas.
- Cada venta confirmada se evalúa y guarda atómicamente junto a sus alertas.
  La respuesta informa los tipos detectados y las reglas no evaluables.
- Alertas y casos no evaluables se refrescan cada cinco segundos mientras la
  pantalla está visible. Dashboard se refresca aproximadamente cada minuto.
- Pausar una regla conserva sus alertas. Para reactivarla con otro significado,
  crear una nueva versión, con vigencia futura y sin solapar otra regla activa.
- La concentración usa titularidad vigente en la fecha de cada carga, igual que
  el indicador por propietario. MAX_VEHICULOS cuenta titularidades, no frecuencia.

La verificación contra Oracle real debe ejecutarse después de instalar: las pruebas
locales con conexión simulada no certifican el estado de Azure. El despliegue HTTPS,
las políticas de seguridad y las evidencias del resto de componentes mantienen su
propio procedimiento; este instalador no los declara completados.
