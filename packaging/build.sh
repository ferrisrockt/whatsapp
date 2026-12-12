#!/usr/bin/env bash
# Builds packages into dist/. Usage: ./build.sh arch|deb|rpm ...
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
project=$(dirname -- "$here")
dist=$project/dist

# shellcheck source-path=SCRIPTDIR source=PKGBUILD
source "$here/PKGBUILD"

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# need <command> <Arch package> <Debian package> <Fedora package>
need() {
    command -v "$1" >/dev/null \
        || die "$1 not found. Package name: $2 (Arch), $3 (Debian/Ubuntu), $4 (Fedora)."
}

build_arch() {
    command -v makepkg >/dev/null || die "makepkg not found. This package can only be built on Arch."
    # makepkg records the folder it runs in and the packager. Building a copy under
    # /tmp keeps the user name and home directory out of the package.
    local copy=$work/project
    mkdir "$copy"
    cp -r "$project"/{Containerfile,LICENSE,README.md,whatsapp.sh,files,packaging} "$copy"
    # Podman is only needed at runtime, hence --nodeps.
    (cd "$copy/packaging" && PACKAGER="Unknown Packager" PKGDEST=$dist BUILDDIR=$work/build \
        makepkg --force --nodeps)
}

build_deb() {
    need dpkg-deb dpkg dpkg dpkg
    local root=$work/deb
    bash "$here/install.sh" "$root"
    # Debian expects the license under this name.
    install -Dm644 "$project/LICENSE" "$root/usr/share/doc/$pkgname/copyright"
    install -d -m 755 "$root/DEBIAN"
    cat >"$root/DEBIAN/control" <<CONTROL
Package: $pkgname
Version: $pkgver-$pkgrel
Architecture: all
Maintainer: The whatsapp-web-container authors <root@localhost>
Installed-Size: $(du -sk "$root/usr" | cut -f1)
Section: net
Priority: optional
Depends: bash, podman | docker.io | docker-ce
Recommends: libnotify-bin, xauth
Description: $pkgdesc
 Runs the official WhatsApp Web in an isolated Firefox, either as a window of
 its own on the desktop or in the browser through noVNC. The container image is
 built on first start.
CONTROL
    # xz can be read by older Debian and Ubuntu releases as well.
    dpkg-deb --root-owner-group -Zxz --build "$root" "$dist/${pkgname}_$pkgver-${pkgrel}_all.deb"
}

build_rpm() {
    need rpmbuild rpm-tools rpm rpm-build
    rpmbuild -bb \
        --define "_topdir $work/rpm" --define "_rpmdir $dist" --define "_buildhost localhost" \
        --define "_build_name_fmt %%{NAME}-%%{VERSION}-%%{RELEASE}.%%{ARCH}.rpm" \
        --define "project $project" --define "pkgver $pkgver" \
        --define "pkgrel $pkgrel" --define "pkgdesc $pkgdesc" \
        "$here/whatsapp-web-container.spec"
}

(($# > 0)) || die "usage: ./build.sh arch|deb|rpm ..."
for format in "$@"; do
    [[ $format =~ ^(arch|deb|rpm)$ ]] || die "Unknown package format '$format' (allowed: arch, deb, rpm)."
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$dist"
for format in "$@"; do
    "build_$format"
done
ls -l "$dist"
