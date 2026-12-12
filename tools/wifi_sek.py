#!/usr/bin/env python3
"""Ślad sondy (sonda/slad.bin) -> sekwencja startu radia dla ZIARNA (src/wifi_sek.bin).

Odtwarzane są wszystkie zapisy do rejestrów radia w kolejności z biblioteki Espressif,
z oczekiwaniem na bity zajętości (5 rodzajów odpytywania w śladzie) i przerwami
proporcjonalnymi do liczby instrukcji między zapisami. Bez kodu bibliotek: same wartości.

Format (little-endian):
  u32 nadr, u32 adr[nadr], u32 npoll, {u32 adres, maska, oczekiwane}[npoll], operacje:
    i < 0xF0, f, f bajtów x : r[i] ^= x; *adr[i] = r[i]   (f = 0,1,2,4; r = ostatni zapis)
    0xF0 lo hi              : przerwa (lo | hi<<8) µs
    0xF1 k                  : czekaj aż (*adres & maska) == oczekiwane (tabela k)
    0xFF                    : koniec
Użycie: wifi_sek.py [slad.bin] [wyjście.bin]"""
import sys, struct, os
sys.path.insert(0, os.path.dirname(__file__))
from slad_czytaj import czytaj

we = sys.argv[1] if len(sys.argv) > 1 else "sonda/slad.bin"
wy = sys.argv[2] if len(sys.argv) > 2 else "src/wifi_sek.bin"
w, _ = czytaj(open(we, "rb").read())
zn = {x[2]: i for i, x in enumerate(w) if x[0] == "M"}
w = w[zn[1]:zn[7] + 1]                       # od esp_wifi_init do końca nasłuchu na kanale 6

def pomin(a):                                # nie odtwarzać: pamięć podręczna, przerwania, wskaźniki DMA
    return (a in (0x3FF00040, 0x3FF00044) or 0x3FF00104 <= a < 0x3FF00200
            or 0x3FF73084 <= a <= 0x3FF73098)
POLL = [(0x3FF4E050, 0x7E000000, 0), (0x3FF4607C, 0x80000000, 0x80000000),
        (0x3FF4E0C4, 0x80000000, 0x80000000), (0x3FF73D24, 1, 1)]

adr, idx, r = [], {}, {}
op, luka, nz, np_, nd = bytearray(), 0, 0, 0, 0
def przerwa():
    global luka, nd
    if luka >= 200:
        us = min(luka // 2, 65535); op.extend((0xF0, us & 255, us >> 8)); nd += 1
    luka = 0
for t, _, a, v, n in w:
    luka += n
    if t == "O":
        for k, (pa, m, o) in enumerate(POLL):
            if a == pa and v & m == o:
                przerwa(); op.extend((0xF1, k)); np_ += 1
        continue
    if t != "Z" or pomin(a): continue
    przerwa()
    if a not in idx: idx[a] = len(adr); adr.append(a)
    i = idx[a]; assert i < 0xF0
    x = r.get(a, 0) ^ v; r[a] = v
    f = 0 if x == 0 else 1 if x < 0x100 else 2 if x < 0x10000 else 4
    op.extend((i, f)); op.extend(x.to_bytes(4, "little")[:f]); nz += 1
op.append(0xFF)
b = struct.pack(f"<I{len(adr)}I", len(adr), *adr) + struct.pack("<I", len(POLL))
for p in POLL: b += struct.pack("<III", *p)
b += op
while len(b) % 4: b += b"\xff"
open(wy, "wb").write(b)
print(f"{wy}: {len(b)} B, adresów {len(adr)}, zapisów {nz}, odpytań {np_}, przerw {nd}")
