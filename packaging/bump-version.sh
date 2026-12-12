#!/usr/bin/env bash
# Sets a new package version in PKGBUILD and prints it.
# Usage: ./bump-version.sh patch|minor|major|<x.y.z>
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source-path=SCRIPTDIR source=PKGBUILD
source "$here/PKGBUILD"
IFS=. read -r major minor patch <<<"$pkgver"

case ${1:-} in
    major) new=$((major + 1)).0.0 ;;
    minor) new=$major.$((minor + 1)).0 ;;
    patch) new=$major.$minor.$((patch + 1)) ;;
    *)
        if [[ ! ${1:-} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            echo "usage: ./bump-version.sh patch|minor|major|<x.y.z>" >&2
            exit 2
        fi
        new=$1
        ;;
esac

sed -i -e "s/^pkgver=.*/pkgver=$new/" -e "s/^pkgrel=.*/pkgrel=1/" "$here/PKGBUILD"
echo "$new"
