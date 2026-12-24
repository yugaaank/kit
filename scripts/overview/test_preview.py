"""Exercise the actual preview executable over an isolated Wayland socket pair."""
import base64
import io
import os
from pathlib import Path
import socket
import struct
import subprocess
from PIL import Image


def words(*args):
    return struct.pack(f"={len(args)}I", *args)


def string(value):
    raw = value.encode() + b"\0"
    return words(len(raw)) + raw + bytes(-len(raw) % 4)


def test_preview(native=False, alpha=False):
    server, client = socket.socketpair()
    server.settimeout(3)
    fd = client.fileno()
    command = [Path(__file__).with_name("es-preview").resolve()]
    if native:
        command = ["/usr/lib/qt6/bin/qml", Path(__file__).with_name("TestNative.qml").resolve()]
    proc = subprocess.Popen(command,
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            env=dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", WAYLAND_SOCKET=str(fd)), pass_fds=(fd,))
    client.close()
    proc.stdin.write(b"missing 128\nsecond 128\nsecond 128\nsecond -128\n")
    proc.stdin.close()

    def send(obj, opcode, data=b""):
        os.write(server.fileno(), words(obj, ((len(data) + 8) << 16) | opcode) + data)

    globals_ = ["wl_shm", "ext_foreign_toplevel_list_v1",
                "ext_foreign_toplevel_image_capture_source_manager_v1",
                "ext_image_copy_capture_manager_v1"]
    objs = {1: "display"}
    fds = []
    pending = b""
    try:
        while True:
            data, aux, _, _ = server.recvmsg(65536, socket.CMSG_SPACE(16))
            if not data:
                break
            for _, _, raw in aux:
                fds.extend(struct.unpack(f"={len(raw)//4}i", raw))
            pending += data
            while len(pending) >= 8:
                obj, op, size = struct.unpack_from("=IHH", pending)
                if len(pending) < size:
                    break
                args = struct.unpack(f"={size//4-2}I", pending[8:size])
                pending = pending[size:]
                kind = objs.get(obj)
                if kind == "display" and op == 1:
                    objs[args[0]] = "registry"
                    for i, name in enumerate(globals_):
                        send(args[0], 0, words(i+1) + string(name) + words(1))
                elif kind == "display":
                    send(args[0], 0, words(1))
                    send(1, 1, words(args[0]))
                elif kind == "registry":
                    objs[args[-1]] = globals_[args[0]-1]
                    if args[0] == 2:
                        for index, key in enumerate(("first", "second")):
                            handle = 0xff000000 + index
                            send(args[-1], 0, words(handle))
                            send(handle, 2, string("Same title"))
                            send(handle, 4, string(key))
                            send(handle, 1)
                elif kind == "wl_shm" and op == 0:
                    objs[args[0]] = "pool"
                elif kind == "pool" and op == 0:
                    assert args[-1] == (0 if alpha else 1)
                elif kind == globals_[2] and op == 0:
                    assert args[1] == 0xff000001
                elif kind == globals_[3] and op == 0:
                    objs[args[0]] = "session"
                    send(args[0], 0, words(256, 128))
                    if alpha:
                        send(args[0], 1, words(0))
                    send(args[0], 1, words(1))
                    send(args[0], 4)
                elif kind == "session" and op == 0:
                    objs[args[0]] = "frame"
                elif kind == "frame" and op == 3:
                    assert fds
                    # Premultiplied red at full, half and zero opacity.
                    row = bytes([0, 0, 255, 255]) * 64 + bytes([0, 0, 128, 128]) * 96 + bytes(96*4)
                    os.pwrite(fds[-1], row * 128, 0)
                    send(obj, 3)
    finally:
        server.close()
        for fd in fds:
            os.close(fd)
        proc.wait(timeout=3)
    assert proc.returncode == 0
    if native:
        return
    missing, jpeg, unchanged, forced = proc.stdout.read().splitlines()
    assert unchanged == b"="
    assert forced == jpeg
    assert missing == b"-"
    image = Image.open(io.BytesIO(base64.b64decode(jpeg)))
    assert image.size == (128, 64)
    assert image.getpixel((0, 0))[0] > 250
    for x, rgb in [(48, (140, 12, 15) if alpha else (128, 0, 0)),
                   (110, (24, 25, 30) if alpha else (0, 0, 0))]:
        assert max(abs(a-b) for a,b in zip(image.getpixel((x, 20)), rgb)) <= 3


if __name__ == "__main__":
    test_preview()
    test_preview(True)
    test_preview(alpha=True)
    test_preview(native=True, alpha=True)
    print("ARGB/XRGB compositing, duplicate title selection, scaling, duplicate suppression, forced refresh and missing-window checks passed")
