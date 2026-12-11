# Reemplazo de datos en Azure y demostración

Esta versión sustituye las cargas anteriores por una carga única de seis meses.
**Los comandos de reemplazo eliminan las operaciones, alertas, vehículos,
estaciones y demás datos anteriores.** Conservan las cuatro cuentas actuales,
sus personas, roles, estados activos y contraseñas. No borran usuarios Oracle,
estructura, procedimientos ni volumen. La fecha de alta de las cuentas se ajusta
como máximo al 25 de mayo para que puedan figurar en el historial simulado.

## 1. Llevar el repositorio actualizado a la VM

Desde la raíz del repositorio, EN TU COMPUTADORA:

```bash
tar --exclude='.env' --exclude='__pycache__' --exclude='*.pyc' --exclude='*.log' -czf /tmp/tbd-unificado.tar.gz sql Datos_Oficiales web scripts documentacion deploy docker-compose.yml compose.web.yml compose.azure.yml .dockerignore README.md
scp -i ~/Descargas/key-tbd-g5.pem /tmp/tbd-unificado.tar.gz sthaicy@IP_PUBLICA_AZURE:~/
ssh -i ~/Descargas/key-tbd-g5.pem sthaicy@IP_PUBLICA_AZURE
```

No se empaquetan credenciales ni respaldos. También puedes actualizar mediante
Git cuando estos cambios estén publicados, conservando los cambios locales de la VM.

En LA VM, ajusta la ruta a la carpeta real del proyecto:

```bash
cd ~/Proyecto_TBD_G5
tar -xzf ~/tbd-unificado.tar.gz
bash scripts/retirar_archivos_antiguos.sh
```

## 2. Detener escrituras y obtener respaldo

Cierra también los backends locales de tus compañeras y sus sesiones de prueba.
Si la web está desplegada en la VM:

```bash
sudo docker compose -f docker-compose.yml -f compose.azure.yml stop backend proxy
```

Si esos servicios no están instalados, omite ese comando. Detén Oracle y ejecuta
el respaldo frío del volumen existente:

```bash
sudo docker compose stop oracle
sudo bash scripts/respaldar_volumen_oracle.sh
```

El script exige que Oracle esté detenido, comprueba que el archivo se puede leer
y genera su SHA-256 en `backups/`. Si falla, no continúes con el reemplazo.
Conserva el respaldo y la imagen exacta de Oracle; verificar el archivo no
sustituye una restauración de prueba en un volumen separado.

## 3. Arrancar Oracle con ambas carpetas montadas

El compose ahora monta `sql` y `Datos_Oficiales`. El comando siguiente actualiza
los montajes del contenedor conservando el volumen de datos existente:

```bash
sudo docker compose up -d --no-deps oracle
sudo docker compose ps
sudo docker compose logs --tail 40 oracle
```

Espera a que esté `healthy`. No uses `down -v` ni borres el volumen.
Antes de una carga grande, comprueba espacio libre con `df -h`.
Para asegurar cuota suficiente, abre la consola administrativa:

```bash
sudo docker compose exec oracle sqlplus -L / as sysdba
```

Dentro de `SQL>`:

```sql
ALTER SESSION SET CONTAINER=FREEPDB1;
ALTER USER FUEL_APP QUOTA 512M ON USERS;
EXIT
```

Esto amplía la cuota del esquema; no reserva 512 MB inmediatamente ni cambia su contraseña.

## 4. Ejecutar un único archivo como FUEL_APP

En la terminal de LA VM:

```bash
sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1
```

Escribe la contraseña Oracle de FUEL_APP. Dentro de SQL*Plus:

```sql
SHOW USER
SHOW CON_NAME
@/workspace/sql/actualizar_base.sql
```

El proceso:

1. Instala la lógica PL/SQL y los permisos de FUEL_WEB.
2. Comprueba que existen las cuatro cuentas ACTIVAS y los roles esperados.
3. Elimina los datos anteriores conservando las cuentas y contraseñas.
4. Carga catálogos, 20 estaciones y sus tanques/surtidores.
5. Crea 1.000 titulares sin cuenta web y 1.500 vehículos.
6. Genera 50.000 operaciones entre junio y noviembre de 2026, recepciones,
   mediciones y ajustes. Evalúa las ventas despachadas con PL/SQL y guarda sus evidencias.
7. Añade precios, referencias y beneficios vigentes desde diciembre, asigna al
   operario su estación actual y genera revisiones históricas.
8. Actualiza estadísticas para las consultas y comprueba cantidades, evidencias, objetos y restricciones.

La generación puede tardar varios minutos. No cierres la sesión mientras trabaja.
Se espera `Carga definitiva finalizada` y los resúmenes de meses y alertas.
Para consultar el avance sin interrumpir la carga, abre otra consola como SYSDBA
(el mismo acceso administrativo del paso 3) y ejecuta:

```sql
SELECT username, module, action, status
FROM v$session
WHERE module='TBD_CARGA_H26';
```

`ACTION` muestra el avance cada 1.000 operaciones, por ejemplo `20000/50000`.
Esto es monitoreo administrativo; no se conceden permisos SYSDBA al usuario web.
Al terminar:

```sql
EXIT
```

La limpieza desactiva temporalmente **solo** el trigger que impide borrar el
historial y lo restaura también si ocurre un error durante esa limpieza. Los
controles de integridad permanecen activos; las claves diferidas se validan
antes de confirmar. La web debe permanecer detenida durante todo el proceso.

Hay confirmaciones por etapas y DDL con COMMIT implícito: **el reemplazo completo
no es una única transacción reversible**. Si falla, guarda el error y no arranques
la web ni ejecutes archivos sueltos al azar. Una vez corregido el problema,
`actualizar_base.sql` vuelve a limpiar y reconstruir el lote; si necesitas los
datos anteriores, utiliza el respaldo. Nunca repitas `01_schema.sql` sobre esta base.

## 5. Comprobar y arrancar la web

Las cuentas siguen siendo `admin.prueba`, `analista.prueba`, `auditor.demo` y
`operador.cbba`, con las mismas contraseñas. No hay usuarios nuevos del lote.
El operario queda asignado a ANH-FICT-001, Los Alamos. En el historial recorre
las estaciones en períodos sucesivos; cada cambio de asignación está registrado
en auditoría. No se presupone que su estación actual fuera la de todas las
ventas pasadas. Es una simulación, no evidencia de actividad real de esas cuentas.

Para usar el backend local, mantén el túnel y las variables de `web/.env` indicados
en el README. Desde tu computadora:

```bash
source .venv/bin/activate
python -m web.run check
python -m web.run
```

Para la web desplegada en Azure, sigue `deploy/README.md`: reconstruye backend
con el código actualizado antes de arrancarlo. Las sesiones anteriores pueden
requerir iniciar sesión de nuevo. Usa navegadores o perfiles separados para
administrador, operador y auditor; las pestañas de un mismo perfil comparten cuenta.

## 6. Demostrar una alerta nueva

1. Administrador → Reglas → Crear regla: LIMITE_VOLUMEN, GASOLINA, categoría
   AUTOMOVIL, período DIARIO_ACTUAL, umbral 100, INDIVIDUAL, GENERAR_ALERTA,
   ACTIVA. Inicio: unos minutos antes de la prueba; fin vacío.
2. Auditor → Alertas: sin filtros o estado PENDIENTE. Mantén visible la pestaña.
3. Operador → busca uno de los automóviles de gasolina con capacidad de al menos 45 L
   que muestra la verificación final. Usa el surtidor de gasolina de su estación.
4. Cotiza y confirma tres ventas del MISMO vehículo de 40 L cada una. La tercera
   completa 120 L en 24 h y genera la alerta. El acumulado histórico termina en
   noviembre y no interviene en esa ventana de diciembre.
5. El auditor ve la alerta en el siguiente refresco de cinco segundos, abre las
   tres operaciones de respaldo y registra su revisión.

Los datos históricos llenan las pantallas de seis meses. Algunas vistas arrancan
con un período reciente: amplía sus filtros a junio–noviembre de 2026 para verlos.
Las reglas históricas terminan el 1 de diciembre. Las reglas actuales de alerta
se crean desde Administración para demostrar el flujo; el cupo de subvención
sí queda instalado. Si repites la venta en la misma ventana, el total se acumula.

Con una sola cuenta operaria, el caso entre estaciones se demuestra cambiando su
asignación desde Administración entre ventas, con nuevas sesiones/cotizaciones.
No hace falta crear otras cuentas. Cada venta queda vinculada al surtidor y
estación donde fue registrada.

Las anomalías históricas de exceso de capacidad son intentos NO_DESPACHADOS;
su alerta se calcula explícitamente en la carga y no descuenta stock. Los patrones
de volumen, frecuencia, concentración y referencia esperada sí pasan por
`evaluar_alertas_venta`. La interfaz continúa rechazando despachos físicamente
mayores que el tanque. Una alerta indica un caso para revisar, no prueba fraude.
