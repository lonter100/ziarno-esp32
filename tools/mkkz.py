#!/usr/bin/env python3
"""Dane spakowane do obrazu (wywołuje Makefile):
  build/slownik.kz  — słownik KZ spakowany pustym modelem; rozpakowanie go na płytce
                      uczy model dokładnie tak, jak przepuszczenie słownika (bit w bit)
  build/pomoc.kz    — opisy dla `help`, spakowane z użyciem słownika
  build/kz.inc      — długość i suma kontrolna słownika"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kz
src, b = sys.argv[1], sys.argv[2]
d = open(os.path.join(src, "slownik.txt"), "rb").read()
p = open(os.path.join(src, "pomoc.txt"), "rb").read()
dz = kz.compress(d, b"")
assert kz.decompress(dz, b"") == d
pz = kz.compress(p, d)
assert kz.decompress(pz, d) == p
open(os.path.join(b, "slownik.kz"), "wb").write(dz)
open(os.path.join(b, "pomoc.kz"), "wb").write(pz)
open(os.path.join(b, "kz.inc"), "w").write(
    f"        .equ KZ_DLEN, {len(d)}\n        .equ KZ_DSUM, {kz.dsum(d)}\n        .equ KZ_HLEN, {len(p)}\n")
print(f"  slownik {len(d)} -> {len(dz)} B, pomoc {len(p)} -> {len(pz)} B")
