#!/usr/bin/env bash
# Starts Firefox with WhatsApp Web.
#   MODE=novnc    own display inside the container, reachable on port 6080
#   MODE=desktop  window directly on the host's Wayland/X11 display
set -euo pipefail

MODE=${MODE:-novnc}
DATA_DIR=${DATA_DIR:-/data}
CONFIG_DIR=${CONFIG_DIR:-/etc/whatsapp}
NOVNC_DIR=${NOVNC_DIR:-/usr/share/novnc}
READY_FILE=${READY_FILE:-/tmp/ready}

URL=https://web.whatsapp.com
PROFILE=$DATA_DIR/profile
PASSWORD_FILE=$DATA_DIR/vnc-password
WEB_PORT=6080
VNC_PORT=5901
VNC_DISPLAY=1

log() { printf '[whatsapp] %s\n' "$*"; }
die() { printf '[whatsapp] ERROR: %s\n' "$*" >&2; exit 1; }

prepare_profile() {
    [[ -w $DATA_DIR ]] || die "$DATA_DIR is not writable (UID $(id -u))."

    # Two Firefox instances would corrupt a shared profile. The lock is held for
    # as long as the container runs.
    exec 9>"$DATA_DIR/.container-lock"
    flock -n 9 || die "Another container is already using this profile."

    mkdir -p "$PROFILE/chrome"
    # Leftovers of a crashed container. Safe because we hold the lock.
    rm -f "$PROFILE/lock" "$PROFILE/.parentlock"
    cp "$CONFIG_DIR/user.js" "$PROFILE/user.js"
    cp "$CONFIG_DIR/userChrome.css" "$PROFILE/chrome/userChrome.css"
}

# Stores the effective password in PASSWORD_FILE: VNC_PASSWORD, else the saved
# one, else a new random one.
prepare_password() {
    local password=${VNC_PASSWORD:-}
    unset VNC_PASSWORD

    if [[ -z $password && -s $PASSWORD_FILE ]]; then
        password=$(<"$PASSWORD_FILE")
    fi
    if [[ -z $password ]]; then
        password=$(head -c 512 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-8)
    fi
    # VNC only uses 8 characters. Longer ones would be cut off silently.
    [[ $password =~ ^[A-Za-z0-9]{6,8}$ ]] \
        || die "The VNC password must consist of 6 to 8 letters/digits."

    (umask 077 && printf '%s\n' "$password" >"$PASSWORD_FILE")
    (umask 077 && printf '%s\n' "$password" | vncpasswd -f >"$XDG_RUNTIME_DIR/vnc.passwd")
    [[ -s $XDG_RUNTIME_DIR/vnc.passwd ]] || die "vncpasswd did not create a password."
}

# wait_until <description> <command...>: waits up to 15 seconds
wait_until() {
    local what=$1
    shift
    for _ in {1..75}; do
        "$@" && return 0
        sleep 0.2
    done
    die "$what did not start."
}

web_port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$WEB_PORT") 2>/dev/null; }

firefox_args=(--no-remote --profile "$PROFILE" --name whatsapp-web --class whatsapp-web "$URL")

run_desktop() {
    if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        export MOZ_ENABLE_WAYLAND=1
        log "Desktop mode on Wayland"
    elif [[ -n ${DISPLAY:-} ]]; then
        export MOZ_ENABLE_WAYLAND=0
        log "Desktop mode on X11 ($DISPLAY)"
    else
        die "Neither WAYLAND_DISPLAY nor DISPLAY is set."
    fi
    exec firefox-esr "${firefox_args[@]}"
}

firefox_pid=
stopping=0
shutdown() {
    stopping=1
    if [[ -n $firefox_pid ]]; then
        kill -TERM "$firefox_pid" 2>/dev/null || true
    fi
}

run_novnc() {
    local xvnc_pid openbox_pid web_pid finished

    rm -f "$READY_FILE" "/tmp/.X$VNC_DISPLAY-lock" "/tmp/.X11-unix/X$VNC_DISPLAY"
    prepare_password
    unset WAYLAND_DISPLAY
    export DISPLAY=:$VNC_DISPLAY MOZ_ENABLE_WAYLAND=0
    trap shutdown TERM INT

    Xtigervnc "$DISPLAY" -geometry 1280x800 -depth 24 \
        -rfbport "$VNC_PORT" -localhost=1 -AlwaysShared=1 \
        -SecurityTypes VncAuth -PasswordFile "$XDG_RUNTIME_DIR/vnc.passwd" &
    xvnc_pid=$!
    wait_until "Xvnc" test -S "/tmp/.X11-unix/X$VNC_DISPLAY"

    openbox --config-file "$CONFIG_DIR/openbox.xml" &
    openbox_pid=$!

    websockify --web "$NOVNC_DIR" "$WEB_PORT" "127.0.0.1:$VNC_PORT" &
    web_pid=$!
    wait_until "noVNC" web_port_open

    touch "$READY_FILE"
    log "noVNC is running on port $WEB_PORT, the password is in $PASSWORD_FILE"

    while ((!stopping)); do
        firefox-esr "${firefox_args[@]}" &
        firefox_pid=$!

        finished=
        wait -n -p finished "$firefox_pid" "$xvnc_pid" "$openbox_pid" "$web_pid" || true
        ((stopping)) && break
        [[ ${finished:-} == "$firefox_pid" ]] || die "A helper process exited unexpectedly."

        log "Firefox was closed, restarting in 2 seconds"
        firefox_pid=
        sleep 2
    done

    log "Stopping Firefox"
    if [[ -n $firefox_pid ]]; then
        wait "$firefox_pid" || true
    fi
    kill "$web_pid" "$openbox_pid" "$xvnc_pid" 2>/dev/null || true
}

case $MODE in
    novnc | desktop) ;;
    *) die "Unknown MODE '$MODE' (allowed: novnc, desktop)." ;;
esac

prepare_profile
"run_$MODE"
