#!/usr/bin/env bash
# Tests the real container: first start, automatic update and clean-up.
# Usage: ENGINE=podman|docker .github/scripts/test-container.sh
#
# Replaces the image, container and login of whatsapp-web, so do not run this on a
# machine where you use it.
set -euo pipefail

: "${ENGINE:?set ENGINE to podman or docker}"
export ENGINE
image=localhost/whatsapp-web
name=whatsapp-web
log=${XDG_STATE_HOME:-$HOME/.local/state}/whatsapp-web/update.log

step() { printf '\n== %s\n' "$*"; }
fail() {
    echo "::error::$*"
    "$ENGINE" logs "$name" 2>&1 | tail -n 50 || true
    tail -n 50 "$log" 2>/dev/null || true
    exit 1
}
used_image() { "$ENGINE" container inspect -f '{{.Image}}' "$name"; }
start() { ./whatsapp.sh novnc >/dev/null || fail "WhatsApp did not start."; }

step "The first start builds the image and opens Firefox"
start
curl -fsS http://localhost:6080/vnc.html >/dev/null || fail "noVNC is not reachable."
sleep 10
"$ENGINE" exec "$name" sh -c 'grep -qs firefox /proc/[0-9]*/comm' \
    || fail "Firefox is not running."
[[ ! -e $log ]] || fail "A fresh image must not be updated."

step "An outdated image starts right away and is updated in the background"
"$ENGINE" build -t "$image" - <<'CONTAINERFILE'
FROM localhost/whatsapp-web
USER root
RUN echo 0 > /etc/whatsapp/installed
USER app
CONTAINERFILE
start
outdated=$(used_image)
for _ in {1..180}; do
    if grep -qs 'Update ready' "$log"; then break; fi
    if grep -qs 'update failed' "$log"; then fail "The update failed."; fi
    sleep 5
done
grep -qs 'Update ready' "$log" || fail "The update did not finish in time."
[[ $(used_image) == "$outdated" ]] || fail "The update must not touch the running container."

step "The next start uses the new image and removes the outdated one"
start
[[ $(used_image) != "$outdated" ]] || fail "The new image is not used."
if "$ENGINE" image inspect "$outdated" >/dev/null 2>&1; then fail "The outdated image is still there."; fi
(($(date +%s) - $("$ENGINE" exec "$name" cat /etc/whatsapp/installed) < 3600)) || fail "Firefox was not reinstalled."

step "Stopping removes the container but keeps the login"
./whatsapp.sh stop
if "$ENGINE" container inspect "$name" >/dev/null 2>&1; then fail "The container is still there."; fi
"$ENGINE" volume inspect whatsapp-web-data >/dev/null || fail "The login is gone."

step "All good"
