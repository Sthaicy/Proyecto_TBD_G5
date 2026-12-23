# Prueba de despliegue web en la VM Azure existente

La misma VM aloja Oracle, backend/frontend y Caddy (HTTPS). No requiere una VM
adicional. Usa la base compartida existente: los cambios de la demo son reales.
Estos pasos actualizan la web y sus dependencias SQL sin reemplazar datos. La instalación desde cero se describe en [Instalación](../sql/README.md); no se ejecuta sobre esta base existente.
La aplicación local y sus túneles pueden seguir usándose como antes.

## 1. Preparar DNS y puertos en Azure

Con la VM encendida, abre su recurso de IP pública → Configuración → Etiqueta de
nombre DNS. Elige una etiqueta disponible, guarda y copia el FQDN completo que
muestra Azure. No inventes el sufijo: puede incluir un identificador adicional.
No necesitas comprar un dominio ni contratar Azure DNS para esa etiqueta.

En el NSG que controla la VM permite TCP 80 y 443 desde Internet (dos reglas,
prioridades libres). Son necesarios para acceder a HTTPS y validar el certificado.
Mantén SSH según las IP autorizadas y Oracle 1521/1522 sin acceso público. No abras
8000. Si existe un firewall adicional en Debian, también debe permitir 80/443.
Comprueba que no haya otro servicio usando esos puertos antes de arrancar Caddy.

## 2. Llevar esta versión a la VM

Desde la raíz del repositorio EN TU COMPUTADORA:

```bash
tar --exclude='.env' --exclude='__pycache__' --exclude='*.pyc' --exclude='.pytest_cache' -czf /tmp/tbd-web-azure.tar.gz web sql scripts deploy compose.azure.yml .dockerignore
scp -i ~/Descargas/key-tbd-g5.pem /tmp/tbd-web-azure.tar.gz sthaicy@IP_PUBLICA_AZURE:~/
```

El paquete no lleva credenciales ni la base de datos. Alternativamente usa Git si
esta versión ya fue publicada y puedes actualizar sin conflictos en la VM.

En la terminal SSH DE LA VM:

```bash
cd ~/Proyecto_TBD_G5
tar -xzf ~/tbd-web-azure.tar.gz
sudo docker compose start oracle
sudo docker compose ps
```

Espera a que Oracle esté healthy. El paquete presupone que docker-compose.yml y
el .env administrativo ya existen en esa carpeta. No los sustituye.

Antes de construir el backend, detener los clientes que escriben, crear un respaldo
y abrir SQL*Plus con `sudo docker compose exec oracle sqlplus -L FUEL_APP@//localhost:1521/FREEPDB1`.
Ejecutar `@/workspace/sql/reinstalar_logica.sql` y comprobar que termine sin errores.
Recompila vistas y motor y aplica permisos sobre el modelo final; conserva datos, cuentas y severidades históricas. No añade columnas a esquemas anteriores.

## 3. Variables privadas de la VM

Edita el `.env` de la raíz en LA VM y agrega (conservando ORACLE_PWD y DB_PORT):

```dotenv
WEB_DOMAIN=EL_FQDN_COMPLETO_COPIADO_DE_AZURE
```

Solo el nombre, sin https:// ni rutas. Crea web/.env en LA VM sin sobrescribir si
ya existe:

```bash
cp -n web/.env.example web/.env
chmod 600 web/.env
nano web/.env
```

Configura DB_USER=FUEL_WEB, DB_PASSWORD con su contraseña Oracle, DB_SCHEMA=FUEL_APP.
No necesitas túnel: compose.azure.yml fuerza DB_DSN=oracle:1521/FREEPDB1 y cookies
Secure para HTTPS. No uses SYS/SYSTEM. No compartas estos archivos ni los subas a Git.

## 4. Construir y arrancar solamente los servicios web

EN LA VM, desde ~/Proyecto_TBD_G5:

```bash
sudo docker compose -f docker-compose.yml -f compose.azure.yml config --quiet
sudo docker compose -f docker-compose.yml -f compose.azure.yml build backend
sudo docker compose -f docker-compose.yml -f compose.azure.yml up -d --no-deps backend proxy
sudo docker compose -f docker-compose.yml -f compose.azure.yml ps
sudo docker compose -f docker-compose.yml -f compose.azure.yml logs --tail 60 backend proxy
curl --fail http://127.0.0.1:8000/api/health
```

No se incluye Oracle en el comando up: se conserva el contenedor que ya funciona.
Caddy puede tardar en obtener el certificado; deben estar listos DNS, 80/443 y la
salida a Internet. Si no obtiene certificado, revisa sus logs y resolución DNS;
no aceptes certificados inválidos ni desactives HTTPS como solución.

Abre https://TU_FQDN en cualquier navegador. No requiere túnel SSH ni dejar el
backend local encendido. Inicia sesión con las cuentas web activas y contraseñas
que ya configuraste. El primer /api/me 401 antes del login es normal.

## 5. Prueba de presentación

- Abre desde un celular usando datos móviles para comprobar acceso externo.
- Entra con analista, operador y administrador según las funciones a mostrar.
- Registra una carga de prueba y comprueba persistencia al recargar.
- Para actualizar una base existente, instala `sql/reinstalar_logica.sql` como
  FUEL_APP sobre el modelo final. Recompila motor, indicadores y permisos;
  no añade tablas ni reemplaza los datos.
- Prueba activar/desactivar cuentas y reactiva la cuenta al terminar.
- Prueba el flujo administrador → operador → auditor con una regla vigente.
  Alertas consultan cada cinco segundos; dashboard, como máximo una vez por minuto.
- Revisa CPU/RAM/espacio durante la prueba: docker stats --no-stream, free -h, df -h.
- Ajusta el apagado automático para que no interrumpa la presentación.

## 6. Detener la web y volver a arrancarla

EN LA VM:

```bash
sudo docker compose -f docker-compose.yml -f compose.azure.yml stop proxy backend
```

Esto deja Oracle funcionando y conserva los datos y certificados. Para reanudar:

```bash
sudo docker compose -f docker-compose.yml -f compose.azure.yml start backend proxy
```

Para apagar todo al terminar, detén después Oracle con docker compose stop oracle
y detén/desasigna la VM desde Azure. No utilices down -v ni borres los volúmenes.
Puedes retirar las reglas 80/443 si ya no necesitas acceso público.

## Operación y evidencias

Antes de publicar esta versión ejecutar `sql/reinstalar_logica.sql` como
FUEL_APP, si es necesario recompilar objetos del modelo final: instala motor y
vistas/permisos de indicadores sin reemplazar datos ni migrar columnas.
Los ejecutores administrativos están en `scripts/operacion_oracle.py`,
`scripts/instalar_operacion.py` y `scripts/monitorear_infraestructura.py`;
cada uno dispone de ayuda mediante `--help`.
Comprobar `healthy` de backend antes del proxy; si se inicia con `--no-deps`, revisar
explícitamente ambos estados. No declarar HTTPS disponible antes de la prueba externa.

El ejecutor `sudo bash scripts/publicar_web.sh` reúne validación de configuración,
construcción, espera del healthcheck del backend y comprobación HTTPS. Usarlo solo
cuando DNS, NSG y la migración de indicadores estén listos. No inicia ni recrea Oracle.
El healthcheck del backend comprueba acceso a las vistas nuevas, no solo al listener.
