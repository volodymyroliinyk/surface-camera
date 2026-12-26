# Report: Surface Laptop 1769 front camera

Date: 2026-12-26. **The camera works in Firefox and Chromium, including after sleep and reboot.**
The Ubuntu and kernel versions were not changed. No desktop messenger was tested, because none is installed.

## Applications

| Application | Type | Path | Sees the camera | Live image | After reboot |
|---|---|---|---|---|---|
| Firefox 162.0.2 | snap | V4L2 | yes | yes | yes |
| Chromium 159.0.8154.112 | snap | V4L2 | yes | yes | yes |
| Desktop messenger | - | - | not tested | not tested | not tested |

The user confirmed the browser results. The V4L2 path is an inference: the camera did not appear as a source in PipeWire.

## Tests

| Test | Result |
|---|---|
| Kernel | `Found supported sensor OVTI9734`, 2 cameras |
| libcamera | real frames, checked by eye |
| 5 starts and stops | passed |
| 5 minutes of streaming | no interruptions or kernel errors; 20–30 fps, 27 on average |
| Sleep (s2idle, about 15 s, video on) | video resumed |
| Reboot | the bridge starts by itself |
| Indicator light | on while capturing, goes off about 3 s afterwards |

## System

- Surface Laptop 1, i7-7660U, BIOS 138.3732.768, Secure Boot disabled
- Ubuntu 24.04.5, kernel 6.19.8-surface-3, PipeWire 1.0.5, WirePlumber 0.4.17
- Option A, [surface-laptop-ipu3-camera](https://github.com/amirhusseinzia/surface-laptop-ipu3-camera): `bab8cdd4d04e2291d9f3c634bcb42b889d64de5b` (used)
- Option B, [surface-laptop-2-camera](https://github.com/tomgood18/surface-laptop-2-camera): `486548d6248062e3f1e74492fbf17de33c641f99` (only read)
- libcamera 0.7.0 (archive sha256 `e27e78b5…c42ff`), v4l2loopback 0.15.4 `0f9ee867`

## How it works

ov9734 + ipu-bridge -> libcamera -> bridge (`bridge/surface-camera-bridge.py`) -> /dev/video20 "Surface Camera".
The sensor is on only while an application is reading video.

## System changes

- `/lib/modules/6.19.8-surface-3/updates/surface-camera/`: ipu-bridge, ipu3-cio2, ov9734, v4l2loopback. The stock module files were not changed.
- `/etc/modprobe.d/surface-camera.conf`, `/etc/modules-load.d/surface-camera.conf`
- `~/.config/systemd/user/surface-camera.service`
- 58 Ubuntu packages needed for the build (listed locally in `backup/apt-new-packages.txt`)
- **Do not delete or move** `~/surface-camera`: it contains libcamera and the bridge.

## Rollback

    sudo bash ~/surface-camera/scripts/rollback.sh

Then reboot. With `--packages` it also removes the packages. The script has only been syntax-checked, never run.

## Control

- Turn off until the next login: `systemctl --user stop surface-camera`; turn on: use `start` instead of `stop`
- Turn off permanently: `systemctl --user disable --now surface-camera`
- Log: `journalctl --user -u surface-camera -b`
- Brightness and color: `SURFACE_CAMERA_GAMMA` (default 1.8) and `SURFACE_CAMERA_SATURATION` (1.2) via `systemctl --user edit surface-camera`

## After updates

- **Kernel.** The modules work only with 6.19.8-surface-3. On another kernel the camera will not work; the rest of the system does not depend on them. For other 6.19.x kernels: run `scripts/rebuild-modules.sh`, then change K in the install and rollback scripts. 7.x needs the patches ported. The rebuild script has not been run yet.
- **Ubuntu's libcamera.** No effect, the project uses its own copy.
- **GStreamer.** If the camera disappears after an update, check the service log first.

## Known limitations

- Only one application can read the camera at a time.
- In low light it runs at about 20 fps with visible noise. There is no color calibration for this sensor.
- While capturing, the bridge uses roughly 70-75% of one CPU core (estimate).
- If a tab using the camera is left open, capture continues after sleep **even on the lock screen**; the indicator light is on in that case.
- Once per boot, during the first stream, the kernel logs a WARNING at `fs/exec.c path_noexec`. Our modules are not in the trace, and it did not affect operation.
- The IR camera was out of scope.
- A DroidCam leftover in /etc/modules-load.d looks for a missing module; it was left alone.
- Long sleep (hours) was not tested.

## Changes made in this project

- `patches/0001` ov9734: runtime PM only, so that sleep does not conflict with ipu3-cio2 (GPL-2.0)
- `patches/0002` libcamera: exposure up to 50 ms instead of 100 ms (LGPL-2.1-or-later)
- `patches/0003` libcamera: gamma set through an environment variable (LGPL-2.1-or-later)
- The bridge and scripts were written from scratch.

## Draft for the authors of option A (NOT sent)

> Tested on a Surface Laptop 1 (i7-7660U), Ubuntu 24.04.5, kernel 6.19.8-surface-3, commit bab8cdd.
> The sensor probes at boot and streams through the IPU3 ImgU with the patched libcamera 0.7.0.
>
> - I replaced DEFINE_RUNTIME_DEV_PM_OPS with runtime-only PM ops, following the suspend race described in linux-surface issue #2401. With that change a running stream survived one short s2idle cycle. I did not test your original version across suspend.
> - Ubuntu 24.04 ships PipeWire 1.0.5 built for libcamera 0.2, and WirePlumber 0.4, which does not read the .conf rule. I used GStreamer and v4l2loopback instead; Firefox and Chromium snaps work.
> - The ImgU output is full-range BT.601, but libcamerasrc reported no colorimetry in its caps here, so the picture was too dark until I tagged it.
> - The 100 ms exposure limit gave about 10 fps in a dim room; 50 ms gives about 20 fps.
> - The fixed IPU3 gamma of 1.1 looked dark; 1.8 looked better here.
>
> This work was done with an AI coding assistant (Claude).
