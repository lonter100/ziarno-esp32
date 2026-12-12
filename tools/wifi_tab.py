#!/usr/bin/env python3
"""Tabele radia dla src/wifi.S z wyniku sondy (sonda/, tools/sonda_zbierz.py).

Użycie: wifi_tab.py sonda/zrzut3.txt src/wifi_tab.inc

Wynik zawiera tylko wartości rejestrów TEGO egzemplarza układu (kalibracja RF);
bez nazw sieci ze skanu sondy. Inna płytka = nowy pomiar sondą.
  wifi_dig:  bloki {adres, n, n wartości}; adres|1 = n zer; 0 = koniec
             (zasilanie, zegary, czujniki, FE/BB/AGC, MAC); WIFI_NPOCZ = bloków zasilania/zegarów
  wifi_ana:  słowa blok | host<<8 | rejestr<<16 | wartość<<24, 0 = koniec
  wifi_kan:  13 x 4 słowa: [62/1 r1 | 63/0 r3<<8 | r4<<16 | r5<<24], [64/0 r4 | r7<<8 | 6b/2 r2<<16], FE 0x3ff46004, FE 0x3ff46008
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import sonda_analiza as sa


def wczytaj_kanaly(p):
    ch, cur = {}, None
    for l in open(p, encoding="latin1"):
        c = l.split()
        if not c:
            continue
        if c[0] == "K":
            cur = int(c[1]); ch[cur] = {"reg": {}, "ana": {}}; continue
        if cur is None:
            continue
        if c[0] == "R" and len(c) == 67:
            ch[cur]["ana"][(int(c[1], 16), int(c[2], 16))] = [int(x, 16) for x in c[3:]]
        elif len(c) == 9 and len(c[0]) == 8:
            try:
                a = int(c[0], 16)
            except ValueError:
                continue
            for i in range(8):
                ch[cur]["reg"][a + 4 * i] = int(c[1 + i], 16)
    return ch


def main(we, wy):
    z, zak, dz, ana = sa.wczytaj(we)
    A, B, C = z["A"], z["B"], z["C"]
    # wifi_dig: bloki {adres, n, n wartości}; adres z bitem 0 = n zer; 0 = koniec
    bloki = []
    def blok(lo, hi, zrodlo, pomin=()):
        a = lo
        while a < hi:
            if a in pomin:
                a += 4; continue
            v = zrodlo.get(a, 0)
            b = a; vals = []
            while b < hi and b not in pomin and (zrodlo.get(b, 0) == 0) == (v == 0):
                vals.append(zrodlo.get(b, 0)); b += 4
            bloki.append((a, vals, v == 0)); a = b
    def jeden(a, v):
        bloki.append((a, [v], False))
    # 1. zasilanie RF/Wi-Fi (RTC: OPTIONS0 bez zegara CPU, ANA_CONF, BIAS_CONF, PWC, DIG_PWC, DIG_ISO, ...)
    for a in (0x3FF48000, 0x3FF48030, 0x3FF48078, 0x3FF48080, 0x3FF48084, 0x3FF48088, 0x3FF480C0, 0x3FF480C4):
        jeden(a, B.get(a, 0))
    # 2. zegary/resety Wi-Fi (DPORT) i APB
    for a in (0x3FF000CC, 0x3FF000D0, 0x3FF000E0, 0x3FF000E4, 0x3FF000E8, 0x3FF000EC, 0x3FF000F0,
              0x3FF000F4, 0x3FF000F8, 0x3FF000FC, 0x3FF66000):
        jeden(a, B.get(a, 0))
    npocz = len(bloki)
    # 3. SENS (pierwsza kopia z lustrzanych co 0x100)
    for a in range(0x3FF48800, 0x3FF48900, 4):
        if A.get(a, 0) != B.get(a, 0):
            jeden(a, B.get(a, 0))
    # 4. FE2, FE, AGC/NRX/BB: pełny stan (pierwsza kopia z lustrzanych)
    blok(0x3FF45000, 0x3FF45200, B)
    blok(0x3FF46000, 0x3FF46100, B)
    blok(0x3FF5C000, 0x3FF5E000, B)
    # 4b. nieopisane bloki radia (czytane tylko po): 0x3FF4A000 i 0x3FF4E000 (wyniki kalibracji?)
    blok(0x3FF4A000, 0x3FF4B000, C)
    blok(0x3FF4E000, 0x3FF4F000, C)
    # 5. MAC: pełny stan bez wskaźników DMA, liczników czasu, stanów przerwań i slotów nadawania
    pomin = set(range(0x3FF73088, 0x3FF7309C, 4)) | {0x3FF73084} \
        | set(range(0x3FF73C00, 0x3FF73C1C, 4)) | {0x3FF73C48, 0x3FF73C4C} \
        | set(range(0x3FF73CBC, 0x3FF73CD0, 4)) | set(range(0x3FF73D00, 0x3FF73D24, 4)) \
        | set(range(0x3FF73DA0, 0x3FF73DB0, 4)) | set(range(0x3FF73DD0, 0x3FF73DE0, 4))
    blok(0x3FF72000, 0x3FF75400, C, pomin)
    mac = [1]
    dig = [w for b in bloki for w in ([b[0] | 1, len(b[1])] if b[2] else [b[0], len(b[1])] + b[1])]
    # analogowe: bloki z dziennika (bez BBPLL 0x66 — zegar CPU ustawia ZIARNO), rejestry 0..31
    anal = []
    for (blk, host), v in sorted(ana.items()):
        if blk == 0x66:
            continue
        for r in range(32):
            anal.append(blk | host << 8 | r << 16 | v[r] << 24)

    ch = wczytaj_kanaly(we)
    kan = []
    for n in range(1, 14):
        a = ch[n]["ana"]; r = ch[n]["reg"]
        kan.append((a[(0x62, 1)][1] | a[(0x63, 0)][3] << 8 | a[(0x63, 0)][4] << 16 | a[(0x63, 0)][5] << 24,
                    a[(0x64, 0)][4] | a[(0x64, 0)][7] << 8 | a[(0x6B, 2)][2] << 16,
                    r[0x3FF46004], r[0x3FF46008]))

    with open(wy, "w") as f:
        f.write(f"# Wygenerowane: tools/wifi_tab.py {os.path.basename(we)} — nie edytować.\n")
        f.write(f"# Bloków cyfrowych {len(bloki)} ({len(dig)} słów), analogowych {len(anal)}.\n")
        if "--dig" in sys.argv:          # stan cyfrowy: zastąpiony sekwencją ze śladu (wifi_sek.py)
            f.write("        .align 4\nwifi_dig:\n")
            f.write(f"        .equ WIFI_NPOCZ, {npocz}\n")
            for i in range(0, len(dig), 6):
                f.write("        .word " + ", ".join(f"0x{x:08X}" for x in dig[i:i + 6]) + "\n")
            f.write("        .word 0\n")
        f.write("        .align 4\nwifi_ana:\n")
        for w in anal:
            f.write(f"        .word 0x{w:08X}\n")
        f.write("        .word 0\n        .align 4\nwifi_kan:\n")
        for k in kan:
            f.write("        .word " + ", ".join(f"0x{x:08X}" for x in k) + "\n")
    print(f"{wy}: blokow {len(bloki)}, slow tabeli {len(dig)}, analogowych {len(anal)}, kanałów {len(kan)}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
