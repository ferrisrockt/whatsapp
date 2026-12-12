# WhatsApp Web in a container

Firefox with the official WhatsApp Web as a Podman/Docker image for Linux. There are two modes:

- **noVNC:** Use it in your browser, even on a server without a display. No sound.
- **Desktop:** A window of its own without browser bars on the Linux desktop (Wayland or X11), with sound.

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

The Firefox in the image does not update itself. Run this regularly and restart WhatsApp afterwards:

```bash
./whatsapp.sh update
```

Old images keep using disk space. `podman image prune` removes untagged images that are no longer in use.

## Settings

Permanently in `~/.config/whatsapp-web.conf`, one setting per line and without quotes:

```ini
WA_FILES=~/Documents/WhatsApp
WA_PORT=7000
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

GitHub builds all packages on every push. To share packages, use the ones from GitHub. Running `makepkg` directly writes your local folder path into the package.

## Releasing a new version

On GitHub, open Actions → Release → Run workflow and choose which part of the version to raise:

- **patch** (1.0.0 → 1.0.1): fixes
- **minor** (1.0.0 → 1.1.0): new features
- **major** (1.0.0 → 2.0.0): changes that require users to do something

The same from a terminal: `gh workflow run release.yml -f bump=patch`

GitHub then builds and tests all packages, raises `pkgver`, creates the tag and publishes the release. If a build fails, nothing is changed or published.

## License

[MIT](LICENSE). This covers the files in this repository, not the software installed in the image.

This is an unofficial project and is not affiliated with WhatsApp or Meta.
