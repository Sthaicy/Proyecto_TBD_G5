# Prueba de despliegue web en la VM Azure existente

La misma VM aloja Oracle, backend/frontend y Caddy (HTTPS). No requiere una VM
adicional. Usa la base compartida existente: los cambios de la demo son reales.
Para sustituir datos utiliza primero documentacion/flujo_alertas.md; estos pasos actualizan solo la web.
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
tar --exclude='.env' --exclude='__pycache__' --exclude='*.pyc' --exclude='.pytest_cache' -czf /tmp/tbd-web-azure.tar.gz web deploy compose.azure.yml .dockerignore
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
- Si probarás activar/desactivar cuentas, verifica que sql/08_seguimiento_alertas.sql
  esté instalado antes de sql/02_logica_negocio.sql y que los procedimientos estén
  VALID. Reactiva la cuenta al terminar.
- Instala `sql/08_seguimiento_alertas.sql` antes de `sql/02_logica_negocio.sql`
  y prueba las alertas calculadas con el
  [flujo administrador → operador → auditor](../documentacion/flujo_alertas.md).
  Alertas y dashboard consultan los cambios cada cinco segundos.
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
