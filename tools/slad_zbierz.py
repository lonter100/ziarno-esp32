#!/usr/bin/env python3
"""Zbiera binarny ślad sondy (sonda/src/slad.S) z UART 921600: reset, zapis do '#SONDA koniec'.
Użycie: slad_zbierz.py slad.bin [--port /dev/ttyUSB0] [--czas 1200]"""
import sys, time, serial
a = sys.argv
port = a[a.index("--port") + 1] if "--port" in a else "/dev/ttyUSB0"
czas = float(a[a.index("--czas") + 1]) if "--czas" in a else 1200
s = serial.Serial(); s.port, s.baudrate, s.timeout = port, 921600, 0.2
s.dtr = s.rts = True; s.open()
s.dtr = False; time.sleep(0.1); s.dtr = True
out, t0, tl = bytearray(), time.time(), 0
while time.time() - t0 < czas and b"#SONDA koniec" not in out[-200:]:
    out += s.read(1 << 16)
    if time.time() - tl > 10:
        tl = time.time(); print(f"  {time.time()-t0:5.0f} s  {len(out)} B", flush=True)
open(a[1], "wb").write(out)
print(len(out), "B", "OK" if b"#SONDA koniec" in out[-200:] else "NIEPELNE")
