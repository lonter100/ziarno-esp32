#!/usr/bin/env python3
"""Zbiera wynik sondy Wi-Fi (sonda/) z UART: reset płytki, zapis do pliku do '#SONDA koniec'.
Użycie: sonda_zbierz.py wynik.txt [--port /dev/ttyUSB0]"""
import sys, time, serial
port = sys.argv[sys.argv.index("--port") + 1] if "--port" in sys.argv else "/dev/ttyUSB0"
s = serial.Serial(); s.port, s.baudrate, s.timeout = port, 921600, 0.1   # jak CONFIG_ESP_CONSOLE_UART_BAUDRATE
s.dtr = s.rts = True; s.open()
s.dtr = False; time.sleep(0.1); s.dtr = True              # reset przez EN
out, t0 = b"", time.time()
while time.time() - t0 < 180 and b"#SONDA koniec" not in out:
    out += s.read(65536)
open(sys.argv[1], "wb").write(out)
print(len(out), "B", "OK" if b"#SONDA koniec" in out else "NIEPELNE")
