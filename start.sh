#!/bin/sh
set -euo pipefail  # Más estricto: -e (exit on error), -u (unset vars), -o pipefail (falla en pipes)

escape_sed_replacement() {
    printf '%s' "$1" | sed 's/[\\/&|]/\\&/g'
}

replace_placeholder() {
    placeholder="$1"
    value="$2"
    escaped_value="$(escape_sed_replacement "$value")"
    sed -i "s|${placeholder}|${escaped_value}|g" /config/smb.conf
}

# Configuración básica del sistema
echo "Estableciendo zona horaria => ${TZ}"
ln -snf "/usr/share/zoneinfo/${TZ}" /etc/localtime
echo "${TZ}" > /etc/timezone

# Validación de variables críticas
if [ -z "${SAMBA_USER:-}" ] || [ -z "${SAMBA_PASS:-}" ]; then
    echo "ERROR: Las variables SAMBA_USER y SAMBA_PASS deben estar definidas." >&2
    exit 1
fi

if [ -z "${SMB_SHARE_NAME:-}" ]; then
    echo "ERROR: La variable SMB_SHARE_NAME no puede estar vacía." >&2
    exit 1
fi

if ! printf '%s' "${SMB_SHARE_NAME}" | grep -Eq '^[A-Za-z0-9._ -]+$'; then
    echo "ERROR: SMB_SHARE_NAME solo permite letras, números, espacio, punto, guion y guion bajo." >&2
    exit 1
fi

replace_placeholder "SMB_WORKGROUP" "${SMB_WORKGROUP}"
replace_placeholder "SMB_SERVER_STRING" "${SMB_SERVER_STRING}"
replace_placeholder "SMB_NETBIOS_NAME" "${SMB_NETBIOS_NAME}"
replace_placeholder "SMB_MIN_PROTOCOL" "${SMB_MIN_PROTOCOL}"
replace_placeholder "SMB_MAX_PROTOCOL" "${SMB_MAX_PROTOCOL}"
replace_placeholder "SMB_NAME_RESOLVE_ORDER" "${SMB_NAME_RESOLVE_ORDER}"
replace_placeholder "SMB_ENCRYPT" "${SMB_ENCRYPT}"
replace_placeholder "SMB2_MAX_CREDITS" "${SMB2_MAX_CREDITS}"
replace_placeholder "SMB_SHARE_NAME" "${SMB_SHARE_NAME}"
replace_placeholder "SMB_SHARE_COMMENT" "${SMB_SHARE_COMMENT}"

# Creación de usuario/grupo con permisos seguros
if ! getent group "$SAMBA_USER" >/dev/null; then
    addgroup -g 1000 "$SAMBA_USER" || { echo "Error al crear el grupo"; exit 1; }
fi

if ! id "$SAMBA_USER" >/dev/null 2>&1; then
    adduser -D -H -G "$SAMBA_USER" -s /bin/false -u 1000 "$SAMBA_USER" || { echo "Error al crear el usuario"; exit 1; }
fi

# Configuración de contraseña Samba
echo "Configurando Samba para ${SAMBA_USER}..."
if ! (echo "${SAMBA_PASS}"; echo "${SAMBA_PASS}") | smbpasswd -a -s "${SAMBA_USER}"; then
    echo "ERROR: Fallo al configurar Samba. Verifica:" >&2
    echo "1. El usuario existe (id ${SAMBA_USER})" >&2
    echo "2. El archivo /etc/samba/smb.conf es válido" >&2
    smbpasswd -L -d 3  # Modo debug
    exit 1
fi

# Permisos seguros para archivos críticos
chmod 640 /config/smb.conf
chown root:root /config/smb.conf

# Inicio de Supervisor (sin permisos de root)
exec supervisord -c /config/supervisord.conf
