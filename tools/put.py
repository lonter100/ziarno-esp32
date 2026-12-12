#!/usr/bin/env python3
"""Wgrywa plik do systemu plików ZIARNA (polecenie rx: surowe bajty, do 16256 B).
Użycie: put.py plik [plik2 ...] [--name nazwa] [--port /dev/ttyUSB0]"""
import sys, time, serial, os
argv = sys.argv[1:]
def opt(n, d=None):
    if n in argv:
        i = argv.index(n); v = argv[i + 1]; del argv[i:i + 2]; return v
    return d
port = opt("--port", "/dev/ttyUSB0"); name = opt("--name")
s = serial.Serial(); s.port, s.baudrate, s.timeout = port, 115200, 0.05
s.dtr = s.rts = True; s.open()
for src in argv:
    data = open(src, "rb").read().replace(b"\r\n", b"\n")
    assert len(data) <= 16256, f"{src}: {len(data)} B > 16256"
    b = os.path.basename(src); n = name or (b[:-4] if b.endswith(".ped") else b)
    s.write(b"\x03\r"); time.sleep(0.3)          # przerwij program / wyczyść linię
    s.reset_input_buffer()
    s.write(f"rx {n} {len(data)}\r".encode()); time.sleep(0.15)
    for i in range(0, len(data), 64):                 # porcjami: FIFO UART ma 128 B
        s.write(data[i:i + 64]); s.flush(); time.sleep(0.006)
    out, end = b"", time.time() + 3 + len(data) / 4064 * 0.3
    while time.time() < end and b" B\r\n" not in out and b"?" not in out[-40:]:
        out += s.read(256)
    lines = out.decode("utf-8", "replace").replace("\r", "").splitlines()
    ok = [l for l in lines if l.endswith(" B")]
    print(f"{n}: {ok[-1] if ok else (lines[-1] if lines else '(brak odpowiedzi)')}")
