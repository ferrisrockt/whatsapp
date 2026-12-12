#!/usr/bin/env bash
# Installs the files into <destdir>. Shared by the Arch, Debian and RPM packages.
set -euo pipefail
umask 022

dest=${1:?usage: install.sh <destdir>}
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
project=$here/..
share=$dest/usr/share

install -Dm755 "$project/whatsapp.sh" -t "$share/whatsapp-web"
install -Dm644 "$project/Containerfile" -t "$share/whatsapp-web"
install -Dm644 "$project"/files/* -t "$share/whatsapp-web/files"
install -Dm644 "$project/README.md" -t "$share/doc/whatsapp-web-container"
install -Dm644 "$project/LICENSE" -t "$share/licenses/whatsapp-web-container"
install -Dm644 "$here/whatsapp-web.desktop" -t "$share/applications"
install -Dm644 "$here/whatsapp-web.svg" -t "$share/icons/hicolor/scalable/apps"

install -d "$dest/usr/bin"
ln -s ../share/whatsapp-web/whatsapp.sh "$dest/usr/bin/whatsapp-web"
