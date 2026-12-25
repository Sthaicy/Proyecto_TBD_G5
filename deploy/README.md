# Publicación web en Azure

La VM existente puede alojar Oracle, FastAPI y Caddy. El backend accede a la base
por la red Docker y Caddy publica la interfaz con HTTPS. Los datos y cuentas son
los mismos que utiliza la aplicación local.

Requisitos: Oracle con el modelo de 43 tablas, cuenta `FUEL_WEB` habilitada,
Docker Compose con soporte para `--wait`, DNS público de la VM y puertos TCP
80/443 permitidos. La [instalación de Oracle](../sql/README.md) se realiza por
separado y no se repite al publicar la web.

## 1. Red y DNS

En la IP pública de Azure, configurar una etiqueta DNS y copiar el FQDN completo.
En el grupo de seguridad de red, permitir TCP 80 y 443 hacia la VM. Si hay un
firewall adicional en Debian, debe permitir los mismos puertos. Mantener SSH
restringido a las conexiones autorizadas; Oracle 1521/1522 y el backend 8000
permanecen sin publicación directa a Internet.

Comprobar que el DNS resuelva a la IP pública y que los puertos estén disponibles:

```bash
getent ahostsv4 TU_FQDN
sudo ss -ltnp '( sport = :80 or sport = :443 or sport = :8000 )'
```

## 2. Transferir el código

Desde la raíz del proyecto en la computadora local:

```bash
python3 scripts/empaquetar_entrega.py \
  --perfil despliegue --salida /tmp/tbd-web-azure.tar.gz
scp -i ~/Descargas/key-tbd-g5.pem \
  /tmp/tbd-web-azure.tar.gz /tmp/tbd-web-azure.tar.gz.sha256 \
  sthaicy@IP_PUBLICA_AZURE:~/
```

Si el archivo de salida ya existe, elegir otro nombre y utilizarlo también en
los comandos de transferencia y extracción.

En la VM:

```bash
cd ~
sha256sum -c tbd-web-azure.tar.gz.sha256
cd ~/Proyecto_TBD_G5
tar -xzf ~/tbd-web-azure.tar.gz
sudo docker compose start oracle
sudo docker compose ps
```

El comprobante debe indicar `OK`. Oracle debe alcanzar el estado `healthy`.
Este perfil del paquete no incluye `docker-compose.yml`, los `.env` privados ni
los datos del volumen. Conserva la configuración administrativa existente de la VM.

## 3. Configurar las variables privadas

En la VM, agregar al `.env` de la raíz, conservando las demás variables:

```dotenv
WEB_DOMAIN=TU_FQDN
```

Usar solo el nombre DNS, sin protocolo ni rutas. En `web/.env` configurar:

```dotenv
DB_USER=FUEL_WEB
DB_PASSWORD="CONTRASENA_ORACLE_DE_FUEL_WEB"
DB_SCHEMA=FUEL_APP
DB_DSN=oracle:1521/FREEPDB1
COOKIE_SECURE=true
```

Si ese archivo no existe:

```bash
if [ ! -f web/.env ]; then
  cp web/.env.example web/.env
fi
chmod 600 .env web/.env
nano web/.env
```

`compose.azure.yml` establece el DSN interno y las cookies seguras. No requiere
túnel SSH. Las contraseñas web son distintas de la contraseña Oracle.

## 4. Publicar

Desde la raíz del proyecto en la VM:

```bash
sudo bash scripts/publicar_web.sh
```

El script valida la configuración, construye el backend, espera su healthcheck,
inicia Caddy y comprueba HTTPS. No inicia ni recrea Oracle. Al terminar debe
mostrar la URL publicada. Verificar el estado y los mensajes:

```bash
sudo docker compose -f docker-compose.yml -f compose.azure.yml ps
sudo docker compose -f docker-compose.yml -f compose.azure.yml logs --tail 60 backend proxy
curl --fail --show-error http://127.0.0.1:8000/api/health
```

Una base que ya funciona con esta versión no requiere recompilar PL/SQL para
publicar la web. Si el diagnóstico identifica objetos incompatibles, resolver
la versión del esquema antes de continuar. `sql/reinstalar_logica.sql` recompila
objetos del modelo completo existente; no migra columnas ni reemplaza los datos.
Su ejecución requiere mantenimiento planificado y respaldo.

Caddy obtiene el certificado cuando el DNS y la conectividad están disponibles.
Si falla, revisar sus logs y los puertos 80/443. No desactivar la validación TLS.

## 5. Comprobar el acceso externo

Abrir `https://TU_FQDN` desde otra red, por ejemplo con datos móviles. Comprobar
el inicio de sesión, los indicadores y una operación del
[flujo de ventas y alertas](../documentacion/operacion.md). Las ventas se guardan
en la base compartida y modifican inventario y cupo.

La web publicada no necesita la computadora local encendida. La VM debe permanecer
operativa; ajustar su apagado automático al horario de uso. El primer `/api/me`
con respuesta 401 antes del inicio de sesión es normal.

## 6. Detener, reanudar y actualizar

Para detener únicamente la web:

```bash
sudo docker compose -f docker-compose.yml -f compose.azure.yml stop proxy backend
```

Con Oracle saludable, reanudar:

```bash
sudo docker compose -f docker-compose.yml -f compose.azure.yml start backend proxy
```

Para actualizar el código, transferir un paquete nuevo y repetir
`scripts/publicar_web.sh`. Una reconstrucción del backend cierra las sesiones
web que estaban abiertas. No elimina usuarios ni ventas.

Para apagar toda la VM, detener Oracle de forma ordenada y detener/desasignar
la instancia desde Azure. No eliminar los volúmenes. Los recursos siguen sujetos
a la facturación de la suscripción mientras permanezcan asignados.

## Diagnóstico

| Síntoma | Comprobación |
|---|---|
| Backend sin salud | Credenciales, cuenta Oracle, esquema y permisos de `FUEL_WEB`. |
| Backend saludable, HTTPS no disponible | DNS, reglas de red, firewall y logs de Caddy. |
| Puerto ocupado | Servicio que escucha en 80, 443 u 8000 antes del despliegue. |
| Acceso desde la VM, pero no desde otra red | Reglas efectivas de Azure y firewall de Debian. |

Los servicios administrativos y sus ejemplos están en `deploy/systemd/`.
Los scripts de operación y monitoreo disponen de ayuda mediante `--help`.
