#!/usr/bin/env python3
"""Szuka w programach PĘD nazw, które przykrywają słowa wbudowane albo są zdefiniowane dwa razy
(np. `var ms` psuje każde `30 ms` dalej w programie). Użycie: kolizje.py [plik.ped ...] (domyślnie games/*.ped)."""
import re, glob, sys, os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
wb = set()
for f in glob.glob("src/*.S"):
    s = open(f, encoding="utf-8").read()
    wb |= set(re.findall(r'INL\w*\s+"([^"]+)"', s))
    if "\nwordtab:" in s:                   # słowa PĘD (polecenia powłoki są w innej tablicy)
        w = s.split("\nwordtab:", 1)[1].split(".word   0", 1)[0]
        wb |= set(re.findall(r'CMD\s+([^,\s]+),', w)) | set(re.findall(r'CMDS\s+"([^"]+)"', w))
# celowe: program definiuje własne słowo przed użyciem i nie potrzebuje wbudowanego
ZNANE = {("tetris", "sh"), ("wazlib", "dot")}
zle = 0
grupy = {}
for f in sys.argv[1:] or sorted(glob.glob("games/*.ped")):
    t = re.sub(r'\([^)]*\)', '', open(f, encoding="utf-8").read())
    uses = re.findall(r'(?:^|\s)uses\s+(\S+)', t)
    seen = set()
    for u in uses:
        seen |= grupy.get(u, set()) or set(re.findall(r'(?:^|\s)(?::|n:|var|const|buf|arr)\s+(\S+)',
                 re.sub(r'\([^)]*\)', '', open(f"games/{u}.ped", encoding="utf-8").read())))
    for d in re.findall(r'(?:^|\s)(?::|n:|var|const|buf|arr)\s+(\S+)', t):
        if (os.path.splitext(os.path.basename(f))[0], d) in ZNANE: pass
        elif d in wb: print(f"{f}: '{d}' przykrywa slowo wbudowane"); zle += 1
        elif d in seen: print(f"{f}: '{d}' zdefiniowane drugi raz"); zle += 1
        seen.add(d)
    grupy[os.path.splitext(os.path.basename(f))[0]] = seen
print("kolizji nazw:", zle)
sys.exit(1 if zle else 0)
