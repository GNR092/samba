#!/bin/sh
set -euo pipefail

shares_count=0

escape_sed_replacement() {
    printf '%s' "$1" | sed 's/[\\/&|]/\\&/g'
}

trim_value() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

is_ignored_line() {
    line="$(trim_value "$1")"
    [ -z "${line}" ] && return 0
    case "${line}" in
        \#*) return 0 ;;
        *) return 1 ;;
    esac
}

replace_placeholder() {
    placeholder="$1"
    value="$2"
    escaped_value="$(escape_sed_replacement "$value")"
    sed -i "s|${placeholder}|${escaped_value}|g" /config/smb.conf
}

require_non_empty() {
    key="$1"
    value="$2"
    if [ -z "${value}" ]; then
        echo "ERROR: La variable ${key} no puede estar vacia." >&2
        exit 1
    fi
}

validate_share_name() {
    share_name="$1"
    if ! printf '%s' "${share_name}" | grep -Eq '^[A-Za-z0-9._ -]+$'; then
        echo "ERROR: Nombre de recurso invalido '${share_name}'." >&2
        echo "Permitidos: letras, numeros, espacio, punto, guion y guion bajo." >&2
        exit 1
    fi
}

validate_share_path() {
    share_path="$1"
    case "${share_path}" in
        /*) ;;
        *)
            echo "ERROR: La ruta del recurso debe ser absoluta: ${share_path}" >&2
            exit 1
            ;;
    esac
}

create_samba_user() {
    username="$1"
    password="$2"
    uid_opt="${3:-}"

    require_non_empty "usuario" "${username}"
    require_non_empty "password" "${password}"

    if ! getent group "${username}" >/dev/null; then
        if [ -n "${uid_opt}" ]; then
            addgroup -g "${uid_opt}" "${username}" || { echo "ERROR: No se pudo crear grupo ${username}" >&2; exit 1; }
        else
            addgroup "${username}" || { echo "ERROR: No se pudo crear grupo ${username}" >&2; exit 1; }
        fi
    fi

    if ! id "${username}" >/dev/null 2>&1; then
        if [ -n "${uid_opt}" ]; then
            adduser -D -H -G "${username}" -s /bin/false -u "${uid_opt}" "${username}" || { echo "ERROR: No se pudo crear usuario ${username}" >&2; exit 1; }
        else
            adduser -D -H -G "${username}" -s /bin/false "${username}" || { echo "ERROR: No se pudo crear usuario ${username}" >&2; exit 1; }
        fi
    fi

    if ! (echo "${password}"; echo "${password}") | smbpasswd -a -s "${username}" >/dev/null; then
        echo "ERROR: Fallo al configurar password Samba para ${username}." >&2
        exit 1
    fi
}

append_share() {
    share_name="$1"
    share_path="$2"
    share_comment="$3"
    browseable="$4"
    writable="$5"
    guest_ok="$6"
    valid_users="$7"
    read_list="$8"
    write_list="$9"
    create_mask="${10}"
    directory_mask="${11}"

    validate_share_name "${share_name}"
    validate_share_path "${share_path}"

    mkdir -p "${share_path}"

    {
        printf '\n[%s]\n' "${share_name}"
        printf '  comment = %s\n' "${share_comment}"
        printf '  path = %s\n' "${share_path}"
        printf '  browseable = %s\n' "${browseable}"
        printf '  guest ok = %s\n' "${guest_ok}"
        printf '  writable = %s\n' "${writable}"
        printf '  create mask = %s\n' "${create_mask}"
        printf '  directory mask = %s\n' "${directory_mask}"
        printf '  inherit permissions = yes\n'

        [ -n "${valid_users}" ] && printf '  valid users = %s\n' "${valid_users}"
        [ -n "${read_list}" ] && printf '  read list = %s\n' "${read_list}"
        [ -n "${write_list}" ] && printf '  write list = %s\n' "${write_list}"
    } >> /config/smb.conf

    shares_count=$((shares_count + 1))
}

render_global_config() {
    cp /config/smb.conf.template /config/smb.conf

    replace_placeholder "SMB_WORKGROUP" "${SMB_WORKGROUP}"
    replace_placeholder "SMB_SERVER_STRING" "${SMB_SERVER_STRING}"
    replace_placeholder "SMB_NETBIOS_NAME" "${SMB_NETBIOS_NAME}"
    replace_placeholder "SMB_INTERFACES" "${SMB_INTERFACES}"
    replace_placeholder "SMB_BIND_INTERFACES_ONLY" "${SMB_BIND_INTERFACES_ONLY}"
    replace_placeholder "SMB_MIN_PROTOCOL" "${SMB_MIN_PROTOCOL}"
    replace_placeholder "SMB_MAX_PROTOCOL" "${SMB_MAX_PROTOCOL}"
    replace_placeholder "SMB_NAME_RESOLVE_ORDER" "${SMB_NAME_RESOLVE_ORDER}"
    replace_placeholder "SMB_ENCRYPT" "${SMB_ENCRYPT}"
    replace_placeholder "SMB2_MAX_CREDITS" "${SMB2_MAX_CREDITS}"
}

load_single_mode() {
    require_non_empty "SAMBA_USER" "${SAMBA_USER:-}"
    require_non_empty "SAMBA_PASS" "${SAMBA_PASS:-}"
    require_non_empty "SMB_SHARE_NAME" "${SMB_SHARE_NAME:-}"
    require_non_empty "SMB_SHARE_PATH" "${SMB_SHARE_PATH:-}"

    create_samba_user "${SAMBA_USER}" "${SAMBA_PASS}" "${PUID:-}"

    append_share \
        "${SMB_SHARE_NAME}" \
        "${SMB_SHARE_PATH}" \
        "${SMB_SHARE_COMMENT:-${SMB_SHARE_NAME}}" \
        "${SMB_SHARE_BROWSEABLE:-yes}" \
        "${SMB_SHARE_WRITABLE:-yes}" \
        "${SMB_SHARE_GUEST_OK:-no}" \
        "${SAMBA_USER}" \
        "" \
        "${SAMBA_USER}" \
        "${SMB_SHARE_CREATE_MASK:-0770}" \
        "${SMB_SHARE_DIRECTORY_MASK:-0770}"
}

load_users_file() {
    users_file="${SMB_USERS_FILE}"
    if [ ! -f "${users_file}" ]; then
        echo "ERROR: No existe archivo de usuarios: ${users_file}" >&2
        exit 1
    fi

    while IFS= read -r line || [ -n "${line}" ]; do
        if is_ignored_line "${line}"; then
            continue
        fi

        IFS=',' read -r raw_user raw_pass raw_uid _extra <<EOF
${line}
EOF

        user="$(trim_value "${raw_user:-}")"
        pass="$(trim_value "${raw_pass:-}")"
        uid="$(trim_value "${raw_uid:-}")"

        require_non_empty "usuario(users.conf)" "${user}"
        require_non_empty "password(users.conf)" "${pass}"

        if [ -n "${uid}" ] && ! printf '%s' "${uid}" | grep -Eq '^[0-9]+$'; then
            echo "ERROR: UID invalido '${uid}' para usuario ${user}." >&2
            exit 1
        fi

        create_samba_user "${user}" "${pass}" "${uid}"
    done < "${users_file}"
}

load_shares_file() {
    shares_file="${SMB_SHARES_FILE}"
    if [ ! -f "${shares_file}" ]; then
        echo "ERROR: No existe archivo de recursos: ${shares_file}" >&2
        exit 1
    fi

    while IFS= read -r line || [ -n "${line}" ]; do
        if is_ignored_line "${line}"; then
            continue
        fi

        IFS=',' read -r f1 f2 f3 f4 f5 f6 f7 f8 f9 f10 f11 _extra <<EOF
${line}
EOF

        share_name="$(trim_value "${f1:-}")"
        share_path="$(trim_value "${f2:-}")"
        share_comment="$(trim_value "${f3:-}")"
        browseable="$(trim_value "${f4:-yes}")"
        writable="$(trim_value "${f5:-yes}")"
        guest_ok="$(trim_value "${f6:-no}")"
        valid_users="$(trim_value "${f7:-}")"
        read_list="$(trim_value "${f8:-}")"
        write_list="$(trim_value "${f9:-}")"
        create_mask="$(trim_value "${f10:-0770}")"
        directory_mask="$(trim_value "${f11:-0770}")"

        require_non_empty "share_name(shares.conf)" "${share_name}"
        require_non_empty "share_path(shares.conf)" "${share_path}"
        [ -z "${share_comment}" ] && share_comment="${share_name}"

        append_share \
            "${share_name}" \
            "${share_path}" \
            "${share_comment}" \
            "${browseable}" \
            "${writable}" \
            "${guest_ok}" \
            "${valid_users}" \
            "${read_list}" \
            "${write_list}" \
            "${create_mask}" \
            "${directory_mask}"
    done < "${shares_file}"
}

echo "Estableciendo zona horaria => ${TZ}"
ln -snf "/usr/share/zoneinfo/${TZ}" /etc/localtime
echo "${TZ}" > /etc/timezone

render_global_config

config_mode="${SMB_CONFIG_MODE:-single}"
case "${config_mode}" in
    single)
        echo "Modo de configuracion Samba: single"
        load_single_mode
        ;;
    multi)
        echo "Modo de configuracion Samba: multi"
        load_users_file
        load_shares_file
        ;;
    *)
        echo "ERROR: SMB_CONFIG_MODE invalido: ${config_mode}. Usa 'single' o 'multi'." >&2
        exit 1
        ;;
esac

if [ "${shares_count}" -lt 1 ]; then
    echo "ERROR: Debe existir al menos un recurso compartido." >&2
    exit 1
fi

if ! testparm -s /config/smb.conf >/dev/null 2>&1; then
    echo "ERROR: Configuracion Samba invalida en /config/smb.conf." >&2
    testparm -s /config/smb.conf || true
    exit 1
fi

chmod 640 /config/smb.conf
chown root:root /config/smb.conf

exec supervisord -c /config/supervisord.conf
