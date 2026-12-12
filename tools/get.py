#!/usr/bin/env python3
"""Pobiera pliki z systemu plików ZIARNA (polecenie tx: "TX n" i n surowych bajtów).
Użycie: get.py plik [plik2 ...] [--do katalog] [--port /dev/ttyUSB0]"""
import sys, time, serial, os, re
argv = sys.argv[1:]
def opt(n, d=None):
    if n in argv:
        i = argv.index(n); v = argv[i + 1]; del argv[i:i + 2]; return v
    return d
port = opt("--port", "/dev/ttyUSB0"); cel = opt("--do", ".")
s = serial.Serial(); s.port, s.baudrate, s.timeout = port, 115200, 0.05
s.dtr = s.rts = True; s.open()
blad = 0
for n in argv:
    s.write(b"\x03\r"); time.sleep(0.3)          # przerwij program / wyczyść linię
    s.reset_input_buffer()
    s.write(f"tx {n}\r".encode())
    buf, end, dl = b"", time.time() + 3, None
    while time.time() < end:
        buf += s.read(4096)
        m = re.search(rb"TX (\d+)\r\n", buf)
        if m and dl is None:
            dl, buf = int(m.group(1)), buf[m.end():]
            end = time.time() + 2 + dl / 11520 * 1.5
        if dl is not None and len(buf) >= dl:
            break
        if dl is None and b"brak pliku" in buf:
            break
    if dl is None or len(buf) < dl:
        print(f"{n}: blad ({'brak pliku' if b'brak pliku' in buf else 'brak odpowiedzi'})"); blad = 1; continue
    open(os.path.join(cel, n), "wb").write(buf[:dl])
    print(f"{n}: {dl} B -> {os.path.join(cel, n)}")
sys.exit(blad)
