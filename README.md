![Docker Pulls](https://img.shields.io/docker/pulls/gnr092/samba)
![Docker Stars](https://img.shields.io/docker/stars/gnr092/samba)
![Docker Image Size](https://img.shields.io/docker/image-size/gnr092/samba)
![Docker Image Version](https://img.shields.io/docker/v/gnr092/samba)

# Servidor Samba en Docker 🐳

Este proyecto te permite desplegar un servidor Samba robusto y configurable usando Docker, ideal para compartir archivos en tu red local.

---

## 🚀 Primeros Pasos

### 1. Preparar la Carpeta Compartida

Antes de crear el contenedor, habilita los permisos de lectura/escritura en la carpeta que deseas compartir. Por ejemplo, si usas `~/docker/samba/cpublic`:

```bash
mkdir -p "$HOME/docker/samba/cpublic" && \
chmod 2770 "$HOME/docker/samba/cpublic"
```
Nota: El chmod 2770 establece permisos de grupo y el bit setgid para que los nuevos archivos dentro de la carpeta hereden el grupo.

### 2. Crear el Archivo de Configuración .env 📄
Para una configuración sencilla y segura, usa un archivo .env. Crea un archivo llamado .env en el mismo directorio donde tendrás tu docker-compose.yml o desde donde ejecutarás el comando docker run.

[Archivo .env](https://raw.githubusercontent.com/GNR092/samba/refs/heads/master/sample.env)

### 🚀 Modos de Ejecución
Puedes levantar tu servidor Samba usando Docker Compose (recomendado para gestionar servicios) o Docker CLI.

🐳 Opción 1: Docker Compose (Recomendado)
Utiliza docker-compose para una gestión sencilla del servicio. Crea un archivo docker-compose.yml en el mismo directorio que tu archivo .env.

```yaml
# docker-compose.yml
services:
  samba:
    container_name: samba
    image: gnr092/samba:${SMB_VERSION:-release}
    environment:
      - SAMBA_USER=${SMB_USER}
      - SAMBA_PASS=${SMB_PASSWORD}
    ports:
      - "137-138:137-138/udp"  # NetBIOS (nmbd)
      - "139:139/tcp"          # Samba (smbd)
      - "445:445/tcp"          # Samba (smbd)
    volumes:
      - ${SMB_DIRECTORY}:/cpublic
    env_file:
      - .env
    restart: unless-stopped
```
Para levantar el contenedor, ejecuta:

```bash
docker compose up -d
```

Para cambios de usuarios/carpetas en modo `multi`, no necesitas rebuild de imagen:

```bash
docker compose restart samba
```

Solo haz rebuild cuando cambie el codigo de la imagen (`dockerfile`, `start.sh`, etc.).

💻 Opción 2: Docker CLI
Si prefieres usar el comando docker run directamente, puedes cargar el archivo .env con la bandera --env-file.

```bash
docker run -d \
  --name samba \
  --env-file ./.env \
  -v "$HOME/docker/samba/cpublic:/cpublic" \
  -p 137:137/udp \
  -p 138:138/udp \
  -p 139:139/tcp \
  -p 445:445/tcp \
  --restart=unless-stopped \
  gnr092/samba:latest
```

### ⚙️ Parámetros de Configuración
Las siguientes variables de entorno se pueden definir en tu archivo .env para personalizar el comportamiento del servidor Samba.

|Variable de Entorno | Función | Valor por Defecto | Notas |
|-|-|-|-|
|TZ |Zona horaria del contenedor.|Etc/UTC|Importante para logs y sincronización horaria.|
|SMB_WORKGROUP|Grupo de trabajo o dominio de Samba.|WORKGROUP|Debe coincidir con el grupo de tu red.|
|SMB_NETBIOS_NAME|Nombre NetBIOS del servidor Samba.|samba|Nombre con el que el servidor será visible en la red.|
|SMB_INTERFACES|Interfaces donde Samba escuchará.|lo eth0|Separadas por espacio, por ejemplo `lo eth0`.|
|SMB_BIND_INTERFACES_ONLY|Restringe escucha solo a las interfaces definidas.|yes|Valores típicos: yes/no.|
|SMB_MIN_PROTOCOL|Protocolo SMB mínimo permitido (ej. SMB2, SMB3).|SMB2|Asegura compatibilidad con clientes modernos.|
|SMB_MAX_PROTOCOL|Protocolo SMB máximo permitido (ej. SMB3).|SMB3|Permite el uso de las últimas características SMB.|
|SMB_ENCRYPT|Requisito de cifrado para conexiones SMB (if_required, mandatory, no).|if_required|mandatory exige cifrado, if_required lo usa si el cliente lo soporta.|
|SMB_SHARE_NAME|Nombre del recurso compartido publicado por Samba.|Compartido|Caracteres permitidos: letras, números, espacio, punto, guion y guion bajo.|
|SMB_SHARE_COMMENT|Comentario descriptivo del recurso compartido.|Compartido|Se muestra al listar recursos del servidor.|
|SMB_SHARE_PATH|Ruta absoluta dentro del contenedor para el recurso compartido.|/cpublic|Debe existir o ser creable por el contenedor.|
|SMB_SHARE_BROWSEABLE|Visibilidad del recurso al listar shares.|yes|Valores típicos: yes/no.|
|SMB_SHARE_WRITABLE|Permite escritura en el recurso.|yes|Valores típicos: yes/no.|
|SMB_SHARE_GUEST_OK|Permite acceso anónimo al recurso.|no|Valores típicos: yes/no.|
|SMB_SHARE_CREATE_MASK|Permiso por defecto para archivos nuevos.|0770|Aplicado por Samba en el share.|
|SMB_SHARE_DIRECTORY_MASK|Permiso por defecto para carpetas nuevas.|0770|Aplicado por Samba en el share.|
|SMB_CONFIG_MODE|Modo de configuración del servidor.|single|single usa variables; multi usa archivos de usuarios y recursos.|
|SMB_USERS_FILE|Ruta del archivo de usuarios en modo multi.|/config/users.conf|Formato: usuario,password,uid(opcional).|
|SMB_SHARES_FILE|Ruta del archivo de recursos en modo multi.|/config/shares.conf|Formato CSV con permisos por share.|
|SMB_USERS_FILE_HOST|Ruta host del archivo de usuarios para Compose.|./users.conf|Se monta como `/config/users.conf` en el contenedor.|
|SMB_SHARES_FILE_HOST|Ruta host del archivo de recursos para Compose.|./shares.conf|Se monta como `/config/shares.conf` en el contenedor.|
|SMB_FINANZAS_DIRECTORY|Ruta host para montar la carpeta de finanzas.|./finanzas|Se monta como `/cfinanzas` en el contenedor.|
|SMB_REPORTES_DIRECTORY|Ruta host para montar la carpeta de reportes.|./reportes|Se monta como `/creportes` en el contenedor.|
|SAMBA_USER|Nombre de usuario para autenticación en Samba.|testuser|¡IMPRESCINDIBLE CAMBIAR EN PRODUCCIÓN!|
|SAMBA_PASS|Contraseña para el SAMBA_USER.|testpass|¡IMPRESCINDIBLE CAMBIAR EN PRODUCCIÓN!|

### 👥 Modo Multiusuario y Multicarpeta (tipo NAS)
Si deseas gestionar múltiples usuarios y recursos compartidos, usa el modo `multi`.

1) Define estas variables en `.env`:
```env
SMB_CONFIG_MODE=multi
SMB_USERS_FILE=/config/users.conf
SMB_SHARES_FILE=/config/shares.conf
```

2) Monta tus archivos de definición:
```yaml
services:
  samba:
    volumes:
      - ./users.conf:/config/users.conf:ro
      - ./shares.conf:/config/shares.conf:ro
      - ./public:/cpublic
      - ./finanzas:/cfinanzas
```

3) Ejemplo de `users.conf`:
```ini
# usuario,password,uid(opcional)
alice,Secret123,1001
bob,Secret456,1002
```

4) Ejemplo de `shares.conf`:
```ini
# share_name,path,comment,browseable,writable,guest_ok,valid_users,read_list,write_list,create_mask,directory_mask
Publico,/cpublic,Carpeta publica,yes,yes,no,alice bob,,alice bob,0770,0770
Finanzas,/cfinanzas,Documentos de finanzas,yes,yes,no,alice,alice,alice,0770,0770
```

5) Crea las carpetas en el host (WSL/Linux) antes de levantar Compose:
```bash
mkdir -p ./public ./finanzas ./reportes
```

6) Asigna cada carpeta host a su ruta de contenedor en `docker-compose.yml`:
```yaml
services:
  samba:
    volumes:
      - ./users.conf:/config/users.conf:ro
      - ./shares.conf:/config/shares.conf:ro
      - ./public:/cpublic
      - ./finanzas:/cfinanzas
      - ./reportes:/creportes
```

7) Ejemplo de asignacion de usuarios a carpetas:
```ini
# share_name,path,comment,browseable,writable,guest_ok,valid_users,read_list,write_list,create_mask,directory_mask
Publico,/cpublic,Carpeta publica,yes,yes,no,alice bob carla,,alice bob carla,0770,0770
Finanzas,/cfinanzas,Solo finanzas,yes,yes,no,alice carla,alice carla,alice,0770,0770
Reportes,/creportes,Solo lectura,yes,no,no,bob,bob,,0750,0750
```

Notas de permisos por share:
- `valid_users`: usuarios autorizados a entrar al recurso.
- `read_list`: usuarios con lectura explicita.
- `write_list`: usuarios con escritura explicita.
- `writable=no` fuerza recurso de solo lectura aunque exista `valid_users`.

Aplicar cambios sin rebuild:
```bash
docker compose restart samba
```
