#!/usr/bin/env python3
"""KZ — kompresor plików ZIARNA (wzorzec bit w bit zgodny z src/kz.S).
Model: konteksty rzędu 1, 2, 3 + bieżące słowo (tablice 4 x 8192 x 16 b),
model dopasowań (historia = słownik + plik, min. 4 bajty), mikser
logistyczny (wagi wg bitów bajtu), koder arytmetyczny 32 b.
Model jest najpierw "uczony" słownikiem (src/slownik.txt — NIE ZMIENIAĆ: stare pliki).
Użycie: kz.py c|d wejście wyjście   (strumień jak w pliku na flashu)"""
import sys, os
M32 = 0xFFFFFFFF
SQ = [1,2,3,6,10,16,27,45,73,120,194,310,488,747,1101,1546,2047,2549,2994,3348,3607,
      3785,3901,3975,4024,4050,4068,4079,4085,4089,4092,4093,4094]
def squash(d):
    if d > 2047: d = 2047
    if d < -2047: d = -2047
    w = d & 127; i = (d >> 7) + 16
    return (SQ[i] * (128 - w) + SQ[i + 1] * w + 64) >> 7
STR = [0] * 4096
_pi = 0
for _x in range(-2047, 2048):
    _v = squash(_x)
    for _j in range(_pi, _v + 1): STR[_j] = _x
    _pi = _v + 1
for _j in range(_pi, 4096): STR[_j] = 2047
RT = [131072 // (2 * n + 3) for n in range(16)]
TB = 13; NI = 5; ML = 4; MB = 11; WLIM = 1 << 19
WCH = set(b'@!+-*/<>=:;.?{}[]|"\'')
def isw(b): return 48 <= b <= 57 or 65 <= b <= 90 or 97 <= b <= 122 or b >= 128 or b in WCH

class Model:
    def __init__(s, dic):
        s.T = [[2048 << 4] * (1 << TB) for _ in range(4)]
        s.W = [[1 << 14] * NI for _ in range(256)]
        s.MS = [2048] * 32
        s.MT = [0] * (1 << MB)
        s.D = dic; s.X = bytearray(); s.L = 0
        s.b1 = s.b2 = s.b3 = 0; s.wh = 0
        s.mptr = 0; s.mlen = 0; s.c0 = 1; s.bp = 0
        s.hashes()
    def H(s, i): return s.D[i] if i < len(s.D) else s.X[i - len(s.D)]
    def hashes(s):
        h1 = ((0x3C6EF372 + s.b1 + 1) * 0x2F0B3A49) & M32
        h2 = ((((2 * 0x3C6EF372 + s.b1 + 1) * 0x2F0B3A49 & M32) + s.b2 + 1) * 0x2F0B3A49) & M32
        h3 = ((3 * 0x3C6EF372) & M32)
        for b in (s.b1, s.b2, s.b3): h3 = ((h3 + b + 1) * 0x2F0B3A49) & M32
        hw = (s.wh * 0x6F4F2A35 + 0x1234567) & M32
        s.hs = (h1, h2, h3, hw)
    def p(s):
        cm = (s.c0 * 0x9E3779B1) & M32
        s.idx = [((h + cm) & M32) >> (32 - TB) for h in s.hs]
        st = [STR[s.T[k][s.idx[k]] >> 4] for k in range(4)]
        s.mexp = -1
        if s.mlen:
            hb = s.H(s.mptr)
            if ((hb + 256) >> (8 - s.bp)) != s.c0: s.mlen = 0
            else:
                s.mexp = (hb >> (7 - s.bp)) & 1
                s.mi = (min(s.mlen, 15) << 1) | s.mexp
        st.append(STR[s.MS[s.mi]] if s.mexp >= 0 else 0)
        s.st = st
        w = s.W[s.c0]
        dot = 0
        for k in range(NI): dot += (w[k] * st[k]) >> 8   # iloczyn < 2^30 (wagi ograniczone)
        s.pr = squash(dot >> 8)
        return s.pr
    def upd(s, y):
        err = (y << 12) - s.pr
        w = s.W[s.c0]
        for k in range(NI): w[k] = min(max(w[k] + ((s.st[k] * err) >> 10), -WLIM), WLIM - 1)
        if s.mexp >= 0:
            v = s.MS[s.mi]; v += ((y << 12) - v) >> 6
            s.MS[s.mi] = min(max(v, 1), 4095)
        for k in range(4):
            t = s.T[k]; i = s.idx[k]; v = t[i]; pp = v >> 4; n = v & 15
            pp += (((y << 12) - pp) * RT[n]) >> 16
            pp = min(max(pp, 1), 4095)
            if n < 15: n += 1
            t[i] = (pp << 4) | n
        s.c0 = s.c0 * 2 + y; s.bp += 1
        if s.bp == 8: s.byte(s.c0 & 255)
    def byte(s, c):
        s.c0 = 1; s.bp = 0
        if s.L >= len(s.D): s.X.append(c)
        s.L += 1; L = s.L
        s.b3 = s.b2; s.b2 = s.b1; s.b1 = c
        if isw(c): s.wh = ((s.wh + c + 1) * 0x3B9AC9F) & M32
        else: s.wh = 0
        if s.mlen: s.mlen += 1; s.mptr += 1
        if L >= ML:
            h = 0
            for i in range(L - ML, L): h = ((h + s.H(i) + 1) * 0x2F0B3A49) & M32
            h >>= 32 - MB
            if s.mlen == 0:
                q = s.MT[h]
                if q:
                    n = 0
                    while n < 32 and q - 1 - n >= 0 and s.H(q - 1 - n) == s.H(L - 1 - n): n += 1
                    if n >= ML: s.mlen = n; s.mptr = q
            s.MT[h] = L
        s.hashes()
    def prime(s):
        for c in s.D:
            for i in range(7, -1, -1):
                s.p(); s.upd((c >> i) & 1)

def dsum(dic): return sum(dic) & 0xFFFF
def compress(data, dic):
    m = Model(dic); m.prime()
    x1, x2 = 0, M32; out = bytearray([len(data) & 255, len(data) >> 8, dsum(dic) & 255, dsum(dic) >> 8])
    for c in data:
        for i in range(7, -1, -1):
            y = (c >> i) & 1; p = m.p()
            xm = x1 + ((x2 - x1) >> 12) * p
            if y: x2 = xm
            else: x1 = xm + 1
            m.upd(y)
            while not ((x1 ^ x2) & 0xFF000000):
                out.append(x2 >> 24); x1 = (x1 << 8) & M32; x2 = ((x2 << 8) & M32) | 255
    out.append((x1 >> 24) + 1)
    return bytes(out)
def decompress(comp, dic):
    n = comp[0] | comp[1] << 8
    if (comp[2] | comp[3] << 8) != dsum(dic): raise ValueError("inny słownik")
    m = Model(dic); m.prime()
    x1, x2 = 0, M32; pos = 4
    def nb():
        nonlocal pos
        v = comp[pos] if pos < len(comp) else 0; pos += 1; return v
    x = 0
    for _ in range(4): x = (x << 8) | nb()
    out = bytearray()
    for _ in range(n):
        c = 0
        for i in range(8):
            p = m.p(); xm = x1 + ((x2 - x1) >> 12) * p
            y = 1 if x <= xm else 0
            if y: x2 = xm
            else: x1 = xm + 1
            m.upd(y); c = c * 2 + y
            while not ((x1 ^ x2) & 0xFF000000):
                x1 = (x1 << 8) & M32; x2 = ((x2 << 8) & M32) | 255; x = ((x << 8) & M32) | nb()
        out.append(c)
    return bytes(out)
if __name__ == '__main__':
    dic = open(os.path.join(os.path.dirname(__file__), '..', 'src', 'slownik.txt'), 'rb').read()
    a = open(sys.argv[2], 'rb').read()
    r = compress(a, dic) if sys.argv[1] == 'c' else decompress(a, dic)
    open(sys.argv[3], 'wb').write(r)
    print(len(a), '->', len(r))
