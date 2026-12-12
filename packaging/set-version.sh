#!/usr/bin/env bash
# Writes a version into PKGBUILD. Usage: ./set-version.sh <x.y.z>
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ ! ${1:-} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "usage: ./set-version.sh <x.y.z>" >&2
    exit 2
fi
sed -i -e "s/^pkgver=.*/pkgver=$1/" -e "s/^pkgrel=.*/pkgrel=1/" "$here/PKGBUILD"
