#!/bin/sh
# Shared init-system, privilege-elevation, and group helpers for systemd, OpenRC, and runit.

detect_init_system() {
    # Prefer live runtime directories so a secondary init package does not shadow PID 1.
    if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
        printf '%s\n' systemd
    elif [ -d /run/openrc ] && command -v rc-service >/dev/null 2>&1; then
        printf '%s\n' openrc
    elif { [ -d /run/runit ] || [ -d /run/runit/service ]; } && command -v sv >/dev/null 2>&1; then
        printf '%s\n' runit
    elif command -v rc-service >/dev/null 2>&1 && command -v rc-update >/dev/null 2>&1; then
        printf '%s\n' openrc
    elif command -v sv >/dev/null 2>&1 && runit_service_dir >/dev/null 2>&1; then
        printf '%s\n' runit
    else
        printf '%s\n' unknown
    fi
}

runit_service_dir() {
    for dir in /var/service /etc/runit/runsvdir/default /etc/service; do
        if [ -d "$dir" ]; then
            printf '%s\n' "$dir"
            return 0
        fi
    done
    return 1
}

service_is_active() {
    svc_name=$1
    case "$(detect_init_system)" in
        systemd)
            systemctl is-active --quiet "${svc_name}.service" 2>/dev/null
            ;;
        openrc)
            rc-service "$svc_name" status >/dev/null 2>&1
            ;;
        runit)
            sv_dir=$(runit_service_dir 2>/dev/null) || return 1
            [ -e "$sv_dir/$svc_name" ] || return 1
            sv status "$sv_dir/$svc_name" 2>/dev/null | grep -q '^run:'
            ;;
        *)
            return 1
            ;;
    esac
}

wait_runit_supervise() {
    svc_link=$1
    tries=0
    while [ "$tries" -lt 8 ]; do
        if [ -e "$svc_link/supervise/ok" ]; then
            return 0
        fi
        sleep 1
        tries=$((tries + 1))
    done
    return 1
}

resolve_desktop_user() {
    candidate=${SUDO_USER:-${DOAS_USER:-}}
    if [ -z "$candidate" ] && [ -n "${PKEXEC_UID:-}" ]; then
        candidate=$(id -nu "$PKEXEC_UID" 2>/dev/null || true)
    fi
    if [ -z "$candidate" ] || [ "$candidate" = root ] || ! id "$candidate" >/dev/null 2>&1; then
        return 1
    fi
    printf '%s\n' "$candidate"
}

ensure_control_group() {
    target_user=$1
    group_name=acer-nitro-control
    if ! getent group "$group_name" >/dev/null 2>&1; then
        if command -v groupadd >/dev/null 2>&1; then
            groupadd --system "$group_name"
        elif command -v addgroup >/dev/null 2>&1; then
            addgroup -S "$group_name"
        else
            echo "Missing groupadd/addgroup; cannot create $group_name." >&2
            return 1
        fi
    fi
    if command -v usermod >/dev/null 2>&1; then
        usermod -aG "$group_name" "$target_user"
    elif command -v addgroup >/dev/null 2>&1; then
        addgroup "$target_user" "$group_name"
    else
        echo "Missing usermod/addgroup; add $target_user to $group_name manually." >&2
        return 1
    fi
}
