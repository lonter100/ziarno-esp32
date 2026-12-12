#!/usr/bin/env python3
"""Konwertuje font 8x8 zarodnika (wierszowy, MSB=lewy piksel) na kolumnowy
format OLED (bajt = kolumna, bit0 = górny piksel) dla znaków 0x20..0x7F."""
import re, sys
src = open(sys.argv[1]).read()
rows = re.findall(r"/\* 0x([0-9A-Fa-f]{2}) \*/ \{([^}]*)\}", src)
font = {int(c, 16): [int(b, 16) for b in body.split(",")] for c, body in rows}
out = ["# wygenerowane przez tools/mkfont.py z fontu zarodnika (0x20..0x7F)",
       "\t.section .rodata", "\t.align 8", "\t.global font", "font:"]
for ch in range(0x20, 0x80):
    g = font[ch]
    cols = [sum(((g[r] >> (7 - c)) & 1) << r for r in range(8)) for c in range(8)]
    out.append("\t.byte " + ",".join("0x%02x" % b for b in cols) + "\t# %r" % chr(ch))
open(sys.argv[2], "w").write("\n".join(out) + "\n")
# podgląd 'A' do kontroli
for r in range(8):
    print("".join("#" if (font[0x41][r] >> (7 - c)) & 1 else "." for c in range(8)))
