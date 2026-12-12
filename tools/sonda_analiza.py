#!/usr/bin/env python3
"""Analiza wyniku sondy: różnice rejestrów przed (A) / po (B), niezerowe w C, statystyka dziennika I2C."""
import sys, collections
def wczytaj(p):
    z = {"A": {}, "B": {}, "C": {}}; zak = {"A": [], "B": [], "C": []}; dz = []; ana = {}; cur = None
    for l in open(p, encoding="latin1"):
        c = l.split()
        if not c: continue
        if c[0] in ("ZA", "ZB", "ZC"):
            cur = c[0][1]; zak[cur].append((int(c[1], 16), int(c[2], 16))); continue
        if c[0] == "I" and len(c) == 8 and len(c[1]) == 1: dz.append((c[1], int(c[2], 16), int(c[3], 16), int(c[4], 16), int(c[5]), int(c[6]), int(c[7], 16))); continue
        if c[0] == "R" and len(c) == 67: ana[(int(c[1], 16), int(c[2], 16))] = [int(x, 16) for x in c[3:]]; continue
        if cur and len(c) == 9 and len(c[0]) == 8:
            try: a = int(c[0], 16)
            except ValueError: continue
            for i in range(8): z[cur][a + 4 * i] = int(c[1 + i], 16)
    return z, zak, dz, ana
if __name__ == "__main__":
    z, zak, dz, ana = wczytaj(sys.argv[1])
    def w(s, a): return s.get(a, 0)
    zm = collections.Counter()
    for od, dl in zak["A"]:
        for a in range(od, od + dl, 4):
            if w(z["A"], a) != w(z["B"], a): zm[a & ~0xFFF] += 1
    print("zmienione slowa przed->po (blok 4K: liczba):")
    for b, n in sorted(zm.items()): print(f"  {b:08x}: {n}")
    nz = collections.Counter(a & ~0xFFF for a, v in z["C"].items() if v)
    print("niezerowe w blokach czytanych tylko po:", {f"{b:08x}": n for b, n in sorted(nz.items())})
    print("dziennik I2C wg typu:", collections.Counter(d[0] for d in dz))
    print("bloki/hosty:", collections.Counter((hex(d[1]), d[2]) for d in dz))
