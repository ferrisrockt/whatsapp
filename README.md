# Isolated WhatsApp Web for Linux

Run the official WhatsApp Web in its own Firefox container instead of mixing it with your everyday browser. The dedicated browser profile keeps your WhatsApp session, cookies, and browsing environment separate from your regular Firefox or other browser.

The container can run with **Podman** or **Docker** on Linux. Choose the mode that fits your setup:

- **noVNC:** Open WhatsApp in a browser tab, including on a headless server. No sound.
- **Desktop:** Use WhatsApp in its own application window without browser bars, with sound, on a Linux desktop (Wayland or X11).

This is a practical way to keep WhatsApp Web separate from your normal browsing environment, while still using the official web app. Containerization is not a complete security boundary: desktop mode needs access to parts of your graphical session, and the level of isolation depends on your host and configuration. See [Security](#security) for the important details.

## Install as a package

Download the package for your distribution from the [releases](../../releases), then install it:

```bash
sudo pacman -U whatsapp-web-container-*.pkg.tar.zst       # Arch
sudo apt install ./whatsapp-web-container_*_all.deb       # Debian, Ubuntu
sudo dnf install ./whatsapp-web-container-*.noarch.rpm    # Fedora
```

"WhatsApp" then appears in the application menu, and the command is `whatsapp-web` instead of `./whatsapp.sh` everywhere below. The image is built on first start, which takes a few minutes. It is best to run `whatsapp-web desktop` in a terminal the first time so that you can see the progress.

Uninstall `whatsapp-web-container` with your package manager. This keeps the image and your login, see [Security](#security).

## Run without installing

```bash
./whatsapp.sh novnc      # prints the address including the password
./whatsapp.sh desktop    # opens a window
./whatsapp.sh stop
```

The image is built on first start and rebuilt automatically when its files change. Then scan the QR code with your phone: WhatsApp → Linked devices → Link a device.

Both modes share the same login but cannot run at the same time. Starting one mode stops the other.

## Links

Links from chats open as a second tab in the WhatsApp window, that is, in the container's Firefox. The tab and address bars are visible while it is open. To use your regular browser, right-click the link and copy it.

## Sharing files

The folder `~/WhatsApp` appears in the container as `Downloads`. Downloads end up there. Put files you want to send into it.

## Updating

Firefox is part of the image and is kept up to date automatically:

1. WhatsApp starts right away with the image you have.
2. If the Firefox in it is older than 14 days, a new image is built in the background. This takes a few minutes.
3. A notification tells you when the update is ready. It is used the next time you start WhatsApp, and the old image is then removed.

You stay logged in. If the update fails, for example without an internet connection, WhatsApp keeps working and the next start tries again. The details are in `~/.local/state/whatsapp-web/update.log`.

To change the number of days, set `WA_UPDATE_DAYS` (see [Settings](#settings)). `0` turns automatic updates off.

To update right now, run this and restart WhatsApp afterwards:

```bash
./whatsapp.sh update
```

The age is only checked on start. If WhatsApp runs for weeks without a restart, for example on a server, update it by hand.

## Settings

Permanently in `~/.config/whatsapp-web.conf`, one setting per line and without quotes:

```ini
WA_FILES=~/Documents/WhatsApp
WA_PORT=7000
WA_UPDATE_DAYS=7
```

For a single start as an environment variable, which takes precedence:

```bash
WA_FILES=/srv/whatsapp ./whatsapp.sh novnc
```

`./whatsapp.sh help` lists all commands and settings.

Firefox and WhatsApp Web are set to German. To change that, edit the two `intl.` lines in `files/user.js`. English and German are installed.

## On a server

noVNC is only reachable from the machine itself (`127.0.0.1`). The best way in from outside is an SSH tunnel:

```bash
ssh -L 6080:localhost:6080 user@server
```

Then open the address from `./whatsapp.sh url` on your own machine. `WA_BIND=0.0.0.0` opens the port directly, but the connection is then unencrypted.

The container does not start automatically after a reboot.

## Without the script

```bash
podman build --build-arg APP_UID=$(id -u) --build-arg APP_GID=$(id -g) -t whatsapp-web -f Containerfile .

podman run -d --name whatsapp-web --userns=keep-id --shm-size=1g --cap-add=SYS_CHROOT \
    -e TZ=Europe/Berlin -v whatsapp-web-data:/data \
    -p 127.0.0.1:6080:6080 whatsapp-web

podman exec whatsapp-web cat /data/vnc-password
```

With Docker, use the same commands with `docker` but without `--userns=keep-id`.

## Security

- The volume `whatsapp-web-data` contains your logged-in session and the noVNC password. Anyone who can read it can read your chats.
- In desktop mode the container can access your display and sound, including the microphone. On X11 this would let it read other windows; Wayland prevents that.
- To log out and delete everything: remove the device on your phone, then run `./whatsapp.sh stop` and `podman volume rm whatsapp-web-data`.

## Troubleshooting

- **No desktop window on X11:** Run `xhost +SI:localuser:$(id -un)` and start again.
- **"Another container is already using this profile":** A second container is running with the same volume. `podman ps` shows it.
- **Anything else:** `./whatsapp.sh logs`

## Building the packages

`./packaging/build.sh arch|deb|rpm` builds into `dist/`. On Arch it can build all three formats if `dpkg` and `rpm-tools` are installed.

GitHub builds all packages for every pull request. To share packages, use the ones from GitHub. Running `makepkg` directly writes your local folder path into the package.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) explains how a change becomes a new release.

## License

[MIT](LICENSE). This covers the files in this repository, not the software installed in the image.

This is an unofficial project and is not affiliated with WhatsApp or Meta.
