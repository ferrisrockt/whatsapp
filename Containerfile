# WhatsApp Web in Firefox, either through noVNC or as a window on the desktop.
# Build: ./whatsapp.sh build
FROM docker.io/library/debian:trixie-slim

# Must match the UID/GID on the host so that the shared folder and the
# Wayland/X11 sockets are accessible. whatsapp.sh sets both automatically.
ARG APP_UID=1000
ARG APP_GID=1000

# libavcodec61: videos (H.264/AAC), libpulse0: sound, tzdata: correct times,
# x11-xkb-utils and xkb-data: keyboard layout, Xtigervnc does not start without it
# /etc/whatsapp/installed: when Firefox was installed, for the automatic update. It
# has to be written in the same step, so that a cached step keeps its real date.
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        firefox-esr \
        firefox-esr-l10n-de \
        fonts-dejavu-core \
        fonts-noto-color-emoji \
        fonts-noto-core \
        libavcodec61 \
        libpulse0 \
        novnc \
        openbox \
        tigervnc-standalone-server \
        tigervnc-tools \
        tini \
        tzdata \
        websockify \
        x11-xkb-utils \
        xkb-data \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir /etc/whatsapp \
    && date +%s > /etc/whatsapp/installed

# Fails the build right away if a package puts something in an unexpected place.
RUN for bin in firefox-esr openbox Xtigervnc xkbcomp vncpasswd websockify tini flock; do \
        command -v "$bin" >/dev/null || { echo "MISSING in image: $bin" >&2; exit 1; }; \
    done \
    && { test -f /usr/share/novnc/vnc.html \
         || { echo "MISSING in image: /usr/share/novnc/vnc.html" >&2; exit 1; }; } \
    && rm -f /usr/share/novnc/index.html

RUN groupadd --non-unique --gid "$APP_GID" app \
    && useradd --non-unique --uid "$APP_UID" --gid "$APP_GID" \
        --create-home --shell /bin/bash app \
    && mkdir -p /data /home/app/Downloads /tmp/runtime /tmp/.X11-unix /etc/pulse/client.conf.d \
    && chown "$APP_UID:$APP_GID" /data /home/app/Downloads /tmp/runtime \
    && chmod 0700 /data /tmp/runtime \
    && chmod 1777 /tmp/.X11-unix \
    && echo "enable-shm = no" > /etc/pulse/client.conf.d/container.conf

COPY files/index.html /usr/share/novnc/index.html
COPY files/openbox.xml files/user.js files/userChrome.css /etc/whatsapp/
COPY files/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 0755 /usr/local/bin/entrypoint.sh \
    && chmod 0644 /usr/share/novnc/index.html /etc/whatsapp/*

ENV HOME=/home/app \
    LANG=C.UTF-8 \
    XDG_RUNTIME_DIR=/tmp/runtime \
    MODE=novnc

USER app
WORKDIR /home/app
EXPOSE 6080

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
