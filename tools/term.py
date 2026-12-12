#!/usr/bin/env python3
"""Terminal ZIARNA: opcjonalnie ładuje obraz do RAM (esptool load-ram, bez
zapisu flasha), potem wysyła polecenia (-c) albo działa interaktywnie."""
import argparse, subprocess, sys, time, select, termios, tty
import serial

ap = argparse.ArgumentParser()
ap.add_argument("--port", default="/dev/ttyUSB0")
ap.add_argument("--load", help="obraz .bin do uruchomienia z RAM")
ap.add_argument("-c", "--cmd", action="append", default=[], help="polecenie (można wiele razy)")
ap.add_argument("--wait", type=float, default=1.0, help="czas na odpowiedź [s]")
a = ap.parse_args()

if a.load:
    r = subprocess.run(["esptool", "--chip", "esp32", "--port", a.port, "--no-stub",
                        "--after", "no-reset", "load-ram", a.load],
                       capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stdout + r.stderr)
    print("[załadowano do RAM]")

s = serial.Serial()
s.port, s.baudrate, s.timeout = a.port, 115200, 0.05
s.dtr = s.rts = True                      # obie linie razem = brak resetu (układ auto-reset)
s.open()

def drain(t):
    end, out = time.time() + t, b""
    while time.time() < end:
        out += s.read(4096)
    return out.decode("utf-8", "replace").replace("\r", "")

if a.cmd or not sys.stdin.isatty():
    print(drain(a.wait), end="")
    for c in a.cmd:
        s.write(c.encode() + b"\r")
        print(drain(a.wait), end="")
    print()
    sys.exit(0)

print("[interaktywnie — Ctrl+] kończy]")
old = termios.tcgetattr(0)
try:
    tty.setraw(0)
    while True:
        r, _, _ = select.select([0, s], [], [])
        if s in r:
            sys.stdout.write(s.read(4096).decode("utf-8", "replace")); sys.stdout.flush()
        if 0 in r:
            k = sys.stdin.buffer.read1(64)
            if b"\x1d" in k:
                break
            s.write(k)
finally:
    termios.tcsetattr(0, termios.TCSADRAIN, old)
