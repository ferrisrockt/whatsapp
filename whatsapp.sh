#!/usr/bin/env bash
# Builds and runs the WhatsApp Web container with Podman or Docker.
set -euo pipefail

IMAGE=localhost/whatsapp-web
NAME=whatsapp-web
VOLUME=whatsapp-web-data
CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}/whatsapp-web.conf
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/whatsapp-web

# Installed as an Arch package the command is whatsapp-web, otherwise ./whatsapp.sh
self=${0#/usr/bin/}
here=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)

usage() {
    cat <<EOF
Usage: $self <command>

  novnc     Run in the browser (http://localhost:6080)
  desktop   Run as a window on the Linux desktop
  stop      Stop (keeps you logged in)
  url       Show the noVNC address including the password
  logs      Show the container output
  build     Build the image (happens automatically on first start)
  update    Rebuild the image with the latest Firefox now

Settings, as an environment variable or as a NAME=value line in
$CONFIG:
  ENGINE          podman or docker (default: whichever is installed)
  WA_FILES        Shared folder (default: ~/WhatsApp)
  WA_PORT         noVNC port (default: 6080)
  WA_BIND         noVNC address (default: 127.0.0.1, this machine only)
  WA_UPDATE_DAYS  Update on start if Firefox is older than this many days
                  (default: 14, 0 turns it off)

Environment variable only (remembered afterwards):
  VNC_PASSWORD    Your own noVNC password, 6 to 8 letters/digits
EOF
}

# There is no terminal when started from the application menu, so also show a
# desktop notification then.
info() {
    printf '%s\n' "$*" >&2
    if [[ ! -t 2 ]] && command -v notify-send >/dev/null; then
        notify-send --app-name=WhatsApp --icon=whatsapp-web WhatsApp "$*" 2>/dev/null || true
    fi
}
die() { info "Error: $*"; exit 1; }

# Environment variables take precedence over the config file.
load_config() {
    local key value
    if [[ -f $CONFIG ]]; then
        while IFS='=' read -r key value || [[ -n $key ]]; do
            case $key in
                '' | '#'*) ;;
                ENGINE | WA_FILES | WA_PORT | WA_BIND | WA_UPDATE_DAYS)
                    [[ -n ${!key:-} ]] || printf -v "$key" '%s' "${value/#\~\//$HOME/}"
                    ;;
                *) die "Unknown setting '$key' in $CONFIG." ;;
            esac
        done <"$CONFIG"
    fi
    WA_PORT=${WA_PORT:-6080}
    WA_BIND=${WA_BIND:-127.0.0.1}
    WA_FILES=${WA_FILES:-$HOME/WhatsApp}
    WA_UPDATE_DAYS=${WA_UPDATE_DAYS:-14}
    [[ $WA_UPDATE_DAYS =~ ^(0|[1-9][0-9]{0,4})$ ]] || die "WA_UPDATE_DAYS must be a number of days."
}

# When run by root (e.g. on a server) the app still runs as UID 1000.
app_uid=$(id -u)
app_gid=$(id -g)
if ((app_uid == 0)); then
    app_uid=1000
    app_gid=1000
fi

find_engine() {
    if [[ -z ${ENGINE:-} ]]; then
        if command -v podman >/dev/null; then
            ENGINE=podman
        elif command -v docker >/dev/null; then
            ENGINE=docker
        else
            die "Neither podman nor docker found."
        fi
    fi
    command -v "$ENGINE" >/dev/null || die "$ENGINE not found."
}

# Changes whenever one of the files the image is built from changes.
# LC_ALL=C keeps the file order the same on every system.
recipe() {
    (
        LC_ALL=C
        cat "$here/Containerfile" "$here"/files/* | sha256sum | cut -c1-16
    )
}

image_id() {
    "$ENGINE" image inspect -f '{{.Id}}' "$IMAGE" 2>/dev/null || true
}

# Removes an image that has been replaced by a newer one. Fails harmlessly while a
# container still uses it, remove_container takes care of it then.
remove_old_image() {
    local current
    current=$(image_id)
    if [[ -n $1 && -n $current && $1 != "$current" ]]; then
        "$ENGINE" image rm "$1" >/dev/null 2>&1 || true
    fi
}

build() {
    local previous
    previous=$(image_id)
    "$ENGINE" build "$@" \
        --label "whatsapp-web.recipe=$(recipe)" \
        --build-arg "APP_UID=$app_uid" --build-arg "APP_GID=$app_gid" \
        -t "$IMAGE" -f "$here/Containerfile" "$here" || return 1
    remove_old_image "$previous"
}

update() {
    build --pull --no-cache
}

# Runs detached from start_update_if_old.
update_in_background() {
    exec >"$STATE_DIR/update.log" 2>&1
    if update; then
        info "Update ready. It will be used the next time you start WhatsApp."
    else
        info "The update failed and will be tried again on the next start. Details: $STATE_DIR/update.log"
        return 1
    fi
}

# Rebuilds the image in the background if its Firefox is too old. The running
# container keeps its image, the next start uses the new one.
start_update_if_old() {
    ((WA_UPDATE_DAYS > 0)) || return 0

    local installed
    installed=$("$ENGINE" exec "$NAME" cat /etc/whatsapp/installed 2>/dev/null || true)
    [[ $installed =~ ^[0-9]+$ ]] || return 0
    (($(date +%s) - installed > WA_UPDATE_DAYS * 86400)) || return 0

    echo "Firefox is older than $WA_UPDATE_DAYS days, updating in the background." >&2
    mkdir -p "$STATE_DIR"
    # flock: only one update at a time. --close keeps the lock from being inherited
    # by processes that Podman leaves running.
    setsid --fork flock --nonblock --close "$STATE_DIR/update.lock" \
        "${BASH_SOURCE[0]}" update-in-background \
        </dev/null >/dev/null 2>&1
}

is_running() {
    [[ $("$ENGINE" container inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null) == true ]]
}

remove_container() {
    local image
    if image=$("$ENGINE" container inspect -f '{{.Image}}' "$NAME" 2>/dev/null); then
        "$ENGINE" stop "$NAME" >/dev/null
        "$ENGINE" rm "$NAME" >/dev/null
        remove_old_image "$image"
    fi
}

timezone() {
    if [[ -n ${TZ:-} ]]; then
        printf '%s' "$TZ"
        return
    fi
    local zone
    zone=$(readlink -f /etc/localtime 2>/dev/null || true)
    if [[ $zone == */zoneinfo/* ]]; then
        printf '%s' "${zone##*/zoneinfo/}"
    else
        printf 'Europe/Berlin'
    fi
}

# Options needed by both modes
common_options() {
    [[ $WA_FILES == /* ]] || die "WA_FILES must be an absolute path."
    mkdir -p "$WA_FILES"
    WA_FILES=$(readlink -f -- "$WA_FILES")
    # The folder gets relabelled for SELinux, which must never hit the home directory.
    [[ $WA_FILES != / && $WA_FILES != "$(readlink -f -- "$HOME")" ]] \
        || die "WA_FILES must be a dedicated folder, not $WA_FILES."
    if (($(id -u) == 0)); then
        chown "$app_uid:$app_gid" "$WA_FILES"
    fi

    # SYS_CHROOT: Firefox confines its tabs with chroot. If that is forbidden,
    # every tab crashes.
    options=(
        --detach --name "$NAME"
        --shm-size=1g
        --cap-drop=all --cap-add=SYS_CHROOT --security-opt=no-new-privileges
        --env "TZ=$(timezone)"
        --volume "$VOLUME:/data"
    )
    if [[ ${ENGINE##*/} == podman ]] && (($(id -u) != 0)); then
        options+=(--userns=keep-id)
    fi
}

# Builds the image if it is missing or no longer matches the files.
image_or_build() {
    local built_from
    built_from=$("$ENGINE" image inspect -f '{{index .Config.Labels "whatsapp-web.recipe"}}' \
        "$IMAGE" 2>/dev/null || true)
    if [[ $built_from != "$(recipe)" ]]; then
        info "Setting up WhatsApp. The first time takes a few minutes."
        build || die "The image could not be built."
    fi
}

show_logs_and_die() {
    "$ENGINE" logs "$NAME" >&2 || true
    die "$1"
}

print_url() {
    local password
    # /tmp/ready only appears once noVNC accepts connections.
    password=$("$ENGINE" exec "$NAME" sh -c 'test -e /tmp/ready && cat /data/vnc-password' 2>/dev/null) \
        || return 1

    local address port
    address=$("$ENGINE" port "$NAME" 6080/tcp | head -n 1)
    port=${address##*:}
    printf 'Open in your browser:  http://localhost:%s/#password=%s\n' "$port" "$password"
}

start_novnc() {
    local options
    common_options
    options+=(
        --restart=on-failure:5
        --env MODE=novnc
        --publish "$WA_BIND:$WA_PORT:6080"
        --volume "$WA_FILES:/home/app/Downloads:Z"
    )
    if [[ -n ${VNC_PASSWORD:-} ]]; then
        export VNC_PASSWORD
        options+=(--env VNC_PASSWORD)
    fi

    image_or_build
    remove_container
    "$ENGINE" run "${options[@]}" "$IMAGE" >/dev/null

    for _ in {1..40}; do
        if print_url; then
            start_update_if_old
            return
        fi
        sleep 0.5
    done
    show_logs_and_die "noVNC did not start, see the output above."
}

wayland_options() {
    local socket=$WAYLAND_DISPLAY
    [[ $socket == /* ]] || socket=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/$socket
    [[ -S $socket ]] || return 1
    options+=(
        --env WAYLAND_DISPLAY=wayland-0
        --volume "$socket:/tmp/runtime/wayland-0"
    )
}

x11_options() {
    [[ $DISPLAY =~ ^(unix)?:([0-9]+)(\.[0-9]+)?$ ]] \
        || die "DISPLAY=$DISPLAY is not a local display. Use noVNC mode here."
    local number=${BASH_REMATCH[2]}
    local socket=/tmp/.X11-unix/X$number
    [[ -S $socket ]] || die "X11 socket $socket not found."
    options+=(
        --env "DISPLAY=:$number"
        --volume "$socket:$socket"
    )

    # The cookie is only valid for the host's hostname. "ffff" turns it into a
    # copy that also works with the container's hostname.
    local cookies=
    if command -v xauth >/dev/null; then
        cookies=$(xauth nlist "$DISPLAY" 2>/dev/null | sed 's/^..../ffff/' || true)
    fi
    if [[ -n $cookies ]]; then
        local file=${XDG_RUNTIME_DIR:-$HOME/.cache}/whatsapp-web.xauth
        mkdir -p "$(dirname -- "$file")"
        rm -f "$file"
        (umask 077 && : >"$file" && xauth -q -f "$file" nmerge - <<<"$cookies")
        options+=(
            --env XAUTHORITY=/tmp/runtime/xauthority
            --volume "$file:/tmp/runtime/xauthority:ro"
        )
    else
        echo "Note: no X11 cookie found. If no window appears:" >&2
        echo "  xhost +SI:localuser:$(id -un)" >&2
    fi
}

start_desktop() {
    (($(id -u) != 0)) || die "Please run desktop mode as a regular user."

    local options
    common_options
    options+=(
        --env MODE=desktop
        --security-opt=label=disable
        --volume "$WA_FILES:/home/app/Downloads"
    )
    if [[ -n ${WAYLAND_DISPLAY:-} ]] && wayland_options; then
        :
    elif [[ -n ${DISPLAY:-} ]]; then
        x11_options
    else
        die "No desktop found. Use noVNC mode here."
    fi

    local pulse=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/pulse/native
    if [[ -S $pulse ]]; then
        options+=(
            --env PULSE_SERVER=unix:/tmp/runtime/pulse-native
            --volume "$pulse:/tmp/runtime/pulse-native"
        )
    else
        echo "Note: no PulseAudio/PipeWire found, WhatsApp runs without sound." >&2
    fi

    image_or_build
    # A second click in the menu must not close the open window.
    if is_running && [[ $("$ENGINE" container inspect -f '{{.Config.Env}}' "$NAME") == *MODE=desktop* ]]; then
        info "WhatsApp is already running."
        return
    fi
    remove_container
    "$ENGINE" run "${options[@]}" "$IMAGE" >/dev/null || die "The container could not be started."

    sleep 3
    is_running || show_logs_and_die "The window could not be opened, see the output above."
    echo "WhatsApp is running. Close the window or run '$self stop' to quit."
    start_update_if_old
}

command=${1:-help}
case $command in
    help | -h | --help)
        usage
        exit 0
        ;;
    novnc | desktop | stop | url | logs | build | update | update-in-background)
        load_config
        find_engine
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

case $command in
    novnc) start_novnc ;;
    desktop) start_desktop ;;
    stop) remove_container ;;
    url) print_url || die "noVNC mode is not running." ;;
    logs) "$ENGINE" logs "$NAME" ;;
    build) build ;;
    update)
        update
        echo "Done. Quit and restart WhatsApp to use the new version."
        ;;
    update-in-background) update_in_background ;;
esac
