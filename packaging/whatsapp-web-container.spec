# Build with ./build.sh rpm, which passes in project, pkgver, pkgrel and pkgdesc.
Name:       whatsapp-web-container
Version:    %{pkgver}
Release:    %{pkgrel}
Summary:    %{pkgdesc}
License:    MIT
URL:        https://github.com/ferrisrockt/whatsapp
BuildArch:  noarch

Requires:   bash
Requires:   (podman or moby-engine or docker-ce)
Recommends: /usr/bin/notify-send
Recommends: /usr/bin/xauth

%description
Runs the official WhatsApp Web in an isolated Firefox, either as a window of its
own on the desktop or in the browser through noVNC. The container image is built
on first start.

%install
bash "%{project}/packaging/install.sh" "%{buildroot}"

%files
/usr/bin/whatsapp-web
/usr/share/whatsapp-web
/usr/share/applications/whatsapp-web.desktop
/usr/share/icons/hicolor/scalable/apps/whatsapp-web.svg
%doc /usr/share/doc/whatsapp-web-container
%license /usr/share/licenses/whatsapp-web-container
