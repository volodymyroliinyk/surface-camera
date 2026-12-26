# Surface Laptop 1 (1769) front camera on Ubuntu 24.04

Makes the front camera (OV9734 on Intel IPU3) work as an ordinary V4L2 webcam for browsers.

ov9734 sensor → libcamera → bridge → `/dev/video20` "Surface Camera".
The sensor and its indicator light are on only while an application is reading video.

**Tested on one configuration only:** Surface Laptop 1 (i7-7660U), Ubuntu 24.04.5,
linux-surface kernel `6.19.8-surface-3`, Secure Boot disabled, Firefox and Chromium (snap).
For test results and limitations, see [REPORT.md](REPORT.md).

## Requirements

- Kernel `6.19.8-surface-3` exactly, with its headers. The install scripts check the version and stop on any other.
- `git curl patch build-essential gstreamer1.0-tools gstreamer1.0-plugins-base gstreamer1.0-plugins-good`
- The modules are unsigned, so they will not load with Secure Boot enabled.
- The repository must be in `~/surface-camera`, because the service uses that path.
  Do not move or delete the directory after installation.

## Installation

This builds and installs out-of-tree kernel modules. Read the scripts before running them.

```bash
git clone https://github.com/volodymyroliinyk/surface-camera.git ~/surface-camera
cd ~/surface-camera
scripts/00-fetch-and-build.sh modules
sudo bash scripts/01-install-modules.sh          # also installs build packages
scripts/00-fetch-and-build.sh libcamera
sudo bash scripts/02-install-virtual-camera.sh
install -D -m 644 bridge/surface-camera.service ~/.config/systemd/user/surface-camera.service
systemctl --user daemon-reload
systemctl --user enable surface-camera
sudo reboot
```

Log: `journalctl --user -u surface-camera -b`

## Rollback

```bash
sudo bash ~/surface-camera/scripts/rollback.sh   # then reboot
```

With `--packages` it also removes the packages added by the first install script.
The rollback has not been run in practice yet.

## Contents

| Path | What it is |
|---|---|
| `bridge/` | libcamera → v4l2loopback bridge and its systemd service |
| `patches/` | this project's changes to ov9734 and libcamera |
| `scripts/` | build, install, rollback, fps measurement |

Third-party code is not included. `00-fetch-and-build.sh` downloads pinned versions of:

- [surface-laptop-ipu3-camera](https://github.com/amirhusseinzia/surface-laptop-ipu3-camera): OV9734 support for the kernel and libcamera, the basis of this project
- [v4l2loopback](https://github.com/v4l2loopback/v4l2loopback) 0.15.4
- [libcamera](https://libcamera.org) 0.7.0

## License

Everything except `patches/` is under the [MIT license](LICENSE). The patches keep the licenses of the code they modify:

- `patches/0001` (kernel driver): GPL-2.0
- `patches/0002` and `patches/0003` (libcamera): LGPL-2.1-or-later

Created with the help of an AI assistant (Claude).
