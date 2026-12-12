#!/usr/bin/env python3
"""Dekoduje ślad: ramki 12 B (0xA1-3 zapis, 0xB1-3 odczyt, 0xAF znacznik) wymieszane z tekstem.
Zwraca listę (typ, rozmiar, adres, wartość, instrukcji). Użycie: slad_czytaj.py slad.bin [od-znacznika]"""
import sys, struct
def czytaj(b):
    w, i, smieci = [], 0, 0
    while i + 12 <= len(b):
        t = b[i]
        if t in (0xA1, 0xA2, 0xA3, 0xB1, 0xB2, 0xB3, 0xAF):
            x = 0
            for k in range(11): x ^= b[i + k]
            if x == b[i + 11]:
                adr, war, n = struct.unpack_from("<IIH", b, i + 1)
                w.append(("Z" if t >> 4 == 0xA and t != 0xAF else "M" if t == 0xAF else "O", t & 3, adr, war, n))
                i += 12; continue
        smieci += 1; i += 1
    return w, smieci
if __name__ == "__main__":
    b = open(sys.argv[1], "rb").read()
    w, sm = czytaj(b)
    from collections import Counter
    print(f"ramek {len(w)}, bajtów poza ramkami {sm}")
    print("zapisów", sum(1 for x in w if x[0] == "Z"), "odczytów", sum(1 for x in w if x[0] == "O"))
    print("znaczniki:", [(k, hex(x[2])) for k, x in enumerate(w) if x[0] == "M"])
    c = Counter((x[2] & ~0xFFF) for x in w if x[0] == "Z"); print("zapisy wg 4K:", {hex(k): v for k, v in sorted(c.items())})
    for x in w[:40]: print(x[0], x[1], f"{x[2]:08x} {x[3]:08x} +{x[4]}")
