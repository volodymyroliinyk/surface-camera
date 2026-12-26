#!/usr/bin/env python3
"""On-demand bridge: libcamera (OV9734 on IPU3) -> v4l2loopback "Surface Camera".

The virtual device stays visible to apps all the time. The real sensor (and its
privacy LED) is powered only while some application is reading from it.
"""
import ctypes, fcntl, os, select, signal, struct, subprocess, sys, time

DEV = os.environ.get("SURFACE_CAMERA_DEV", "/dev/video20")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H, FPS = 1280, 720, 30
SIZE = W * H * 3 // 2
BLACK = bytes([16]) * (W * H) + bytes([128]) * (W * H // 2)
STOP_DELAY = 3.0      # keep the sensor on briefly, apps often reopen the device
STALL = 10.0          # restart capture when no frame arrives for this long

VIDIOC_S_FMT, VIDIOC_S_PARM = 0xC0D05605, 0xC0CC5616
VIDIOC_SUBSCRIBE_EVENT, VIDIOC_DQEVENT = 0x4020565A, 0x80885659
EVENT_CLIENT_USAGE = 0x08000000 + 0x08E00000 + 1
OUTPUT = 2

GAMMA = os.environ.get("SURFACE_CAMERA_GAMMA", "1.8")
SATURATION = os.environ.get("SURFACE_CAMERA_SATURATION", "1.2")
# The ImgU outputs full-range BT.601, but libcamerasrc does not say so. Tag it,
# then convert to the limited range that browsers expect.
PIPELINE = (
    "libcamerasrc ! video/x-raw,format=NV12,width=1280,height=704 "
    "! queue max-size-buffers=2 leaky=downstream "
    "! capssetter caps=video/x-raw,colorimetry=(string)1:4:7:1 "
    "! videocrop left=14 right=14 ! videoscale method=lanczos n-threads=2 "
    "! videoconvert n-threads=2 "
    f"! video/x-raw,format=I420,width={W},height={H},colorimetry=bt709 "
    f"! videobalance saturation={SATURATION} ! fdsink fd=1 sync=false"
).split()


def log(msg):
    print(msg, flush=True)


def open_device():
    # At login the service can start before logind grants access to the device.
    deadline = time.monotonic() + 30
    while not os.access(DEV, os.R_OK | os.W_OK) and time.monotonic() < deadline:
        time.sleep(0.5)
    fd = os.open(DEV, os.O_RDWR | os.O_NONBLOCK)
    fmt = bytearray(208)
    struct.pack_into("=I", fmt, 0, OUTPUT)
    # width height pixelformat field bytesperline sizeimage colorspace(rec709)
    # priv(magic: extended fields valid) flags ycbcr_enc(709) quantization(limited)
    struct.pack_into("=IIIIIIIIIII", fmt, 8, W, H, 0x32315559, 1, W, SIZE, 3,
                     0xFEEDCAFE, 0, 2, 2)
    fcntl.ioctl(fd, VIDIOC_S_FMT, fmt)
    got = struct.unpack_from("=III", fmt, 8)
    if got != (W, H, 0x32315559):
        raise OSError(f"device refused the format: {got}")
    parm = bytearray(204)
    struct.pack_into("=IIIII", parm, 0, OUTPUT, 0, 0, 1, FPS)
    try:
        fcntl.ioctl(fd, VIDIOC_S_PARM, parm)
    except OSError:
        pass
    os.write(fd, BLACK)      # becomes a CAPTURE device from here on
    sub = struct.pack("=III", EVENT_CLIENT_USAGE, 0, 1) + bytes(20)
    fcntl.ioctl(fd, VIDIOC_SUBSCRIBE_EVENT, sub)
    return fd


def start_capture():
    env = dict(os.environ,
               LD_LIBRARY_PATH=f"{ROOT}/opt/lib",
               GST_PLUGIN_PATH=f"{ROOT}/opt/lib/gstreamer-1.0",
               GST_REGISTRY=f"{ROOT}/build/gst-registry.bin",
               LIBCAMERA_LOG_LEVELS="*:FATAL",
               SURFACE_CAMERA_GAMMA=GAMMA)
    # die with the bridge, so the sensor is never left on
    pdeath = lambda: ctypes.CDLL(None).prctl(1, signal.SIGTERM)
    p = subprocess.Popen(["gst-launch-1.0", "-q", *PIPELINE], env=env,
                         stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                         bufsize=0, preexec_fn=pdeath)
    try:
        fcntl.fcntl(p.stdout, fcntl.F_SETPIPE_SZ, 1 << 20)
    except OSError:
        pass
    os.set_blocking(p.stdout.fileno(), False)
    log("camera on")
    return p


def stop_capture(p):
    p.stdout.close()
    p.terminate()
    try:
        p.wait(3)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait()
    log("camera off")


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    fd = open_device()
    log(f"{DEV} ready, camera off")
    poller = select.poll()
    poller.register(fd, select.POLLPRI)
    proc, pfd, used, idle_since = None, -1, False, 0.0
    frame, last_frame, last_black, retry_at = bytearray(), 0.0, 0.0, 0.0
    try:
        while True:
            now = time.monotonic()
            if used and proc is None and now >= retry_at:
                proc = start_capture()
                pfd = proc.stdout.fileno()
                poller.register(pfd, select.POLLIN)
                frame.clear()
                last_frame = now
            stalled = proc and now - last_frame > STALL
            if proc and (stalled or (not used and now - idle_since > STOP_DELAY)):
                if stalled:
                    log("no frames, restarting capture")
                    retry_at = now + 2
                poller.unregister(pfd)
                stop_capture(proc)
                proc = None
                os.write(fd, BLACK)
            # keep readers fed while the sensor starts up
            if used and now - last_frame > 0.5 and now - last_black > 0.1:
                os.write(fd, BLACK)
                last_black = now

            for f, ev in poller.poll(100 if (used or proc) else None):
                if f == fd and ev & select.POLLPRI:
                    buf = bytearray(136)
                    fcntl.ioctl(fd, VIDIOC_DQEVENT, buf)
                    if struct.unpack_from("=I", buf)[0] == EVENT_CLIENT_USAGE:
                        was, used = used, struct.unpack_from("=I", buf, 8)[0] > 0
                        if was and not used:
                            idle_since = time.monotonic()
                elif f == fd:
                    raise OSError("virtual camera went away")
                elif f == pfd and proc:
                    try:
                        data = os.read(pfd, SIZE - len(frame))
                    except BlockingIOError:
                        continue
                    if not data:
                        log("capture process ended")
                        poller.unregister(pfd)
                        stop_capture(proc)
                        proc, retry_at = None, time.monotonic() + 2
                        break
                    frame += data
                    if len(frame) == SIZE:
                        os.write(fd, frame)
                        frame.clear()
                        last_frame = time.monotonic()
    finally:
        if proc:
            stop_capture(proc)


if __name__ == "__main__":
    main()
