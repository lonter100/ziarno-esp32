# ═══ KZ: bezstratna kompresja plików (wzorzec: tools/kz.py, bit w bit) ═══
#  Konteksty rzędu 1, 2, 3 i bieżącego słowa (4 tablice x 8192 x 16 b: p 12 b +
#  licznik 4 b), model dopasowań (historia = słownik + plik, od 4 bajtów),
#  mikser logistyczny (wagi wg znanych bitów bajtu), koder arytmetyczny 32 b.
#  Przed każdą operacją model uczy się słownika src/slownik.txt (~10 KB).
#  Strumień: [0..1] długość oryginału [2..3] suma kontrolna słownika, dalej bity.
#  Pamięć: SRAM1 0x3FFE4400.. (sprawdzona: ROM jej nie używa po starcie).
        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)
        .include "kz.inc"
        .equ KZ_T,      0x3FFE4400      # 4 x 16 KB
        .equ KZ_MT,     0x3FFF4400      # dopasowania: 2048 x pozycja
        .equ KZ_W,      0x3FFF6400      # wagi: 256 x 5 x 4 B
        .equ KZ_S,      0x3FFF7800      # stan
        .equ KZ_MS,     0x3FFF7900      # model dopasowań: 32 x p
        .equ KZ_STR,    0x3FFF7A00      # stretch: 4096 x 16 b
        .equ KZ_BUF,    0x3FFF9A00      # dane skompresowane (16 KB + zapas)
        .equ KZ_BUFSZ,  0x4100
        .equ S_C0, 0
        .equ S_BP, 4
        .equ S_B1, 8
        .equ S_B2, 12
        .equ S_B3, 16
        .equ S_WH, 20
        .equ S_MPTR, 24
        .equ S_MLEN, 28
        .equ S_L, 32
        .equ S_LD, 36
        .equ S_D, 40
        .equ S_X, 44
        .equ S_PR, 48
        .equ S_MEXP, 52
        .equ S_MI, 56
        .equ S_H, 60                    # 4 skróty kontekstów
        .equ S_IX, 76                   # 4 adresy komórek bieżącego bitu
        .equ S_ST, 92                   # 5 wejść miksera
        .equ S_X1, 112
        .equ S_X2, 116
        .equ S_XV, 120
        .equ S_IN, 124
        .equ S_OUT, 128
        .equ S_LIM, 132
        .equ KZ_K,      0x2F0B3A49

kz_hget:                                # a2 = i -> a2 = H(i) (słownik, potem plik); niszczy a3
        l32i    a3, a8, S_LD
        bgeu    a2, a3, 1f
        l32i    a3, a8, S_D
        add     a2, a2, a3
        l8ui    a2, a2, 0
        ret
1:      sub     a2, a2, a3
        l32i    a3, a8, S_X
        add     a2, a2, a3
        l8ui    a2, a2, 0
        ret

kz_squash:                              # a2 = d -> a2 = p (12 b); niszczy a3..a7
        movi    a3, 2047
        min     a2, a2, a3
        movi    a3, -2047
        max     a2, a2, a3
        extui   a3, a2, 0, 7
        srai    a4, a2, 7
        addi    a4, a4, 16
        movi    a5, kz_sq
        addx2   a5, a4, a5
        l16ui   a6, a5, 0
        l16ui   a7, a5, 2
        movi    a5, 128
        sub     a5, a5, a3
        mull    a6, a6, a5
        mull    a7, a7, a3
        add     a2, a6, a7
        addi    a2, a2, 64
        srai    a2, a2, 7
        ret

kz_hashes:                              # skróty kontekstów rzędu 1..3 i słowa
        l32i    a2, a8, S_B1
        l32i    a3, a8, S_B2
        l32i    a4, a8, S_B3
        movi    a5, KZ_K
        movi    a6, 0x3C6EF373
        add     a6, a6, a2
        mull    a6, a6, a5
        s32i    a6, a8, S_H
        movi    a6, 0x78DDE6E5
        add     a6, a6, a2
        mull    a6, a6, a5
        add     a6, a6, a3
        addi    a6, a6, 1
        mull    a6, a6, a5
        s32i    a6, a8, S_H+4
        movi    a6, 0xB54CDA57
        add     a6, a6, a2
        mull    a6, a6, a5
        add     a6, a6, a3
        addi    a6, a6, 1
        mull    a6, a6, a5
        add     a6, a6, a4
        addi    a6, a6, 1
        mull    a6, a6, a5
        s32i    a6, a8, S_H+8
        l32i    a6, a8, S_WH
        movi    a7, 0x6F4F2A35
        mull    a6, a6, a7
        movi    a7, 0x1234567
        add     a6, a6, a7
        s32i    a6, a8, S_H+12
        ret

kz_p:                                   # -> a2 = p(bit = 1), 12 b
        addi    a1, a1, -16
        s32i    a0, a1, 0
        l32i    a2, a8, S_C0
        movi    a3, 0x9E3779B1
        mull    a3, a2, a3
        movi    a11, KZ_T
        movi    a7, KZ_STR
        .irp    k, 0, 1, 2, 3           # 4 konteksty: komórka, stretch(p)
        l32i    a5, a8, S_H+4*\k
        add     a5, a5, a3
        extui   a5, a5, 19, 13
        addx2   a5, a5, a11
        s32i    a5, a8, S_IX+4*\k
        l16ui   a4, a5, 0
        srli    a4, a4, 4
        addx2   a4, a4, a7
        l16si   a4, a4, 0
        s32i    a4, a8, S_ST+4*\k
        addmi   a11, a11, 0x4000
        .endr
        movi    a2, -1                  # dopasowanie
        s32i    a2, a8, S_MEXP
        movi    a10, 0
        l32i    a2, a8, S_MLEN
        beqz    a2, 3f
        l32i    a2, a8, S_MPTR
        call0   kz_hget
        l32i    a4, a8, S_BP
        addi    a3, a2, 256
        movi    a5, 8
        sub     a5, a5, a4
        ssr     a5
        srl     a3, a3
        l32i    a5, a8, S_C0
        beq     a3, a5, 2f
        movi    a3, 0                   # rozjechało się: koniec dopasowania
        s32i    a3, a8, S_MLEN
        j       3f
2:      movi    a5, 7
        sub     a5, a5, a4
        ssr     a5
        srl     a3, a2
        extui   a3, a3, 0, 1
        s32i    a3, a8, S_MEXP
        l32i    a5, a8, S_MLEN
        movi    a6, 15
        minu    a5, a5, a6
        slli    a5, a5, 1
        or      a5, a5, a3
        s32i    a5, a8, S_MI
        movi    a6, KZ_MS
        addx4   a6, a5, a6
        l32i    a6, a6, 0
        movi    a5, KZ_STR
        addx2   a6, a6, a5
        l16si   a10, a6, 0
3:      s32i    a10, a8, S_ST+16
        l32i    a2, a8, S_C0            # mikser: wagi wg znanych bitów
        movi    a3, 20
        mull    a2, a2, a3
        movi    a3, KZ_W
        add     a2, a2, a3
        l32i    a5, a2, 16
        l32i    a6, a8, S_ST+16
        mull    a10, a5, a6
        srai    a10, a10, 8
        .irp    k, 0, 1, 2, 3
        l32i    a5, a2, 4*\k
        l32i    a6, a8, S_ST+4*\k
        mull    a5, a5, a6
        srai    a5, a5, 8
        add     a10, a10, a5
        .endr
        srai    a2, a10, 8
        call0   kz_squash
        s32i    a2, a8, S_PR
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_upd:                                 # a2 = bit
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        slli    a3, a2, 12              # błąd
        l32i    a4, a8, S_PR
        sub     a3, a3, a4
        l32i    a2, a8, S_C0
        movi    a4, 20
        mull    a2, a2, a4
        movi    a4, KZ_W
        add     a2, a2, a4
        movi    a10, (1<<19)-1
        movi    a11, -(1<<19)
        .irp    k, 0, 1, 2, 3, 4        # wagi
        l32i    a5, a8, S_ST+4*\k
        mull    a5, a5, a3
        srai    a5, a5, 10
        l32i    a7, a2, 4*\k
        add     a7, a7, a5
        min     a7, a7, a10
        max     a7, a7, a11
        s32i    a7, a2, 4*\k
        .endr
        l32i    a4, a8, S_MEXP          # model dopasowań
        bltz    a4, 2f
        l32i    a4, a8, S_MI
        movi    a5, KZ_MS
        addx4   a4, a4, a5
        l32i    a5, a4, 0
        l32i    a6, a1, 4
        slli    a6, a6, 12
        sub     a6, a6, a5
        srai    a6, a6, 6
        add     a5, a5, a6
        movi    a6, 1
        max     a5, a5, a6
        movi    a6, 4095
        min     a5, a5, a6
        s32i    a5, a4, 0
2:      l32i    a3, a1, 4               # tablice kontekstów
        slli    a3, a3, 12
        movi    a2, kz_rt
        movi    a10, 4095
        movi    a11, 1
        .irp    k, 0, 1, 2, 3
        l32i    a4, a8, S_IX+4*\k
        l16ui   a5, a4, 0
        srli    a6, a5, 4
        extui   a5, a5, 0, 4
        sub     a7, a3, a6
        addx4   a0, a5, a2
        l32i    a0, a0, 0
        mull    a7, a7, a0
        srai    a7, a7, 16
        add     a6, a6, a7
        max     a6, a6, a11
        min     a6, a6, a10
        addi    a7, a5, -15             # licznik do 15
        movi    a0, 1
        movnez  a7, a0, a7              # a7 = 1 gdy n < 15, inaczej 0
        add     a5, a5, a7
        slli    a6, a6, 4
        or      a6, a6, a5
        s16i    a6, a4, 0
        .endr
        l32i    a2, a8, S_C0
        l32i    a3, a1, 4
        slli    a2, a2, 1
        or      a2, a2, a3
        s32i    a2, a8, S_C0
        l32i    a3, a8, S_BP
        addi    a3, a3, 1
        s32i    a3, a8, S_BP
        bnei    a3, 8, 9f
        extui   a2, a2, 0, 8
        call0   kz_byte
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_byte:                                # a2 = pełny bajt: historia, konteksty, dopasowanie
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a3, 1
        s32i    a3, a8, S_C0
        movi    a3, 0
        s32i    a3, a8, S_BP
        l32i    a3, a8, S_L
        l32i    a4, a8, S_LD
        bltu    a3, a4, 1f
        sub     a5, a3, a4
        l32i    a6, a8, S_X
        add     a5, a5, a6
        s8i     a2, a5, 0
1:      addi    a3, a3, 1
        s32i    a3, a8, S_L
        l32i    a4, a8, S_B2
        s32i    a4, a8, S_B3
        l32i    a4, a8, S_B1
        s32i    a4, a8, S_B2
        s32i    a2, a8, S_B1
        srli    a4, a2, 3               # znak słowa?
        movi    a5, kz_wbm
        add     a4, a4, a5
        l8ui    a4, a4, 0
        extui   a5, a2, 0, 3
        movi    a6, 0
        bbc     a4, a5, 2f
        l32i    a6, a8, S_WH
        add     a6, a6, a2
        addi    a6, a6, 1
        movi    a7, 0x3B9AC9F
        mull    a6, a6, a7
2:      s32i    a6, a8, S_WH
        l32i    a4, a8, S_MLEN
        beqz    a4, 3f
        addi    a4, a4, 1
        s32i    a4, a8, S_MLEN
        l32i    a4, a8, S_MPTR
        addi    a4, a4, 1
        s32i    a4, a8, S_MPTR
3:      l32i    a3, a8, S_L
        bltui   a3, 4, 8f
        movi    a10, 0                  # skrót ostatnich 4 bajtów
        addi    a11, a3, -4
4:      mov     a2, a11
        call0   kz_hget
        add     a10, a10, a2
        addi    a10, a10, 1
        movi    a3, KZ_K
        mull    a10, a10, a3
        addi    a11, a11, 1
        l32i    a3, a8, S_L
        bltu    a11, a3, 4b
        extui   a10, a10, 21, 11
        movi    a3, KZ_MT
        addx4   a10, a10, a3
        l32i    a3, a8, S_MLEN
        bnez    a3, 7f
        l32i    a11, a10, 0             # q
        beqz    a11, 7f
        s32i    a10, a1, 8
        movi    a3, 0
        s32i    a3, a1, 12
5:      l32i    a3, a1, 12              # długość zgodności wstecz
        bgeui   a3, 32, 6f
        sub     a2, a11, a3
        addi    a2, a2, -1
        bltz    a2, 6f
        call0   kz_hget
        s32i    a2, a1, 4
        l32i    a3, a1, 12
        l32i    a2, a8, S_L
        sub     a2, a2, a3
        addi    a2, a2, -1
        call0   kz_hget
        l32i    a3, a1, 4
        bne     a2, a3, 6f
        l32i    a3, a1, 12
        addi    a3, a3, 1
        s32i    a3, a1, 12
        j       5b
6:      l32i    a3, a1, 12
        bltui   a3, 4, 61f
        s32i    a3, a8, S_MLEN
        s32i    a11, a8, S_MPTR
61:     l32i    a10, a1, 8
7:      l32i    a3, a8, S_L
        s32i    a3, a10, 0
8:      call0   kz_hashes
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_mkstr:                               # tablica stretch = odwrotność squash
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a10, -2047
        movi    a11, 0
1:      mov     a2, a10
        call0   kz_squash
2:      blt     a2, a11, 3f
        movi    a3, KZ_STR
        addx2   a3, a11, a3
        s16i    a10, a3, 0
        addi    a11, a11, 1
        j       2b
3:      addi    a10, a10, 1
        movi    a3, 2048
        blt     a10, a3, 1b
        movi    a4, 2047
4:      movi    a3, 4096
        bge     a11, a3, 5f
        movi    a3, KZ_STR
        addx2   a3, a11, a3
        s16i    a4, a3, 0
        addi    a11, a11, 1
        j       4b
5:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_fill:                                # a2 = adres, a3 = słowo, a4 = liczba słów
        s32i    a3, a2, 0
        addi    a2, a2, 4
        addi    a4, a4, -1
        bnez    a4, kz_fill
        ret

kz_dsum:                                # -> a2 = suma bajtów słownika (16 b; z build/kz.inc)
        movi    a2, KZ_DSUM
        ret

kz_init:                                # a2 = bufor pliku (X); a8 = KZ_S; model nauczony słownikiem
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        call0   kz_mload                # gotowy model z flasha (~2 ms zamiast ~185 ms nauki)
        bnez    a2, 8f
        movi    a8, KZ_S
        call0   kz_mkstr
        movi    a2, KZ_T
        movi    a3, 0x80008000          # p = 2048, licznik 0
        movi    a4, 4*8192/2
        call0   kz_fill
        movi    a2, KZ_MT
        movi    a3, 0
        movi    a4, 2048
        call0   kz_fill
        movi    a2, KZ_W
        movi    a3, 1<<14
        movi    a4, 256*5
        call0   kz_fill
        movi    a2, KZ_MS
        movi    a3, 2048
        movi    a4, 32
        call0   kz_fill
        movi    a2, KZ_S
        movi    a3, 0
        movi    a4, 64
        call0   kz_fill
        movi    a2, 1
        s32i    a2, a8, S_C0
        l32i    a2, a1, 4
        s32i    a2, a8, S_X
        movi    a2, KZ_DTXT             # słownik: rozpakowanie pustym modelem = nauka modelu
        s32i    a2, a8, S_D             #   (S_LD = 0: bajty idą jak dane pliku do KZ_DTXT)
        s32i    a2, a8, S_X
        call0   kz_hashes
        movi    a2, kz_dictz+4
        movi    a3, kz_dictz_end
        movi    a4, KZ_DLEN
        call0   kz_dec
        movi    a2, KZ_DLEN             # odtąd słownik = pierwsze KZ_DLEN bajtów historii
        s32i    a2, a8, S_LD
        call0   kz_msave                # zapamiętaj nauczony model we flashu (raz)
8:      movi    a8, KZ_S
        l32i    a2, a1, 4
        s32i    a2, a8, S_X
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

# ─── gotowy model we flashu ───
# Nauka słownika daje zawsze ten sam stan: tablice SRAM1 0x3FFE4400..KZ_BUF (85.5 KB)
# i rozpakowany słownik KZ_DTXT. Po pierwszej nauce zapisujemy je do flasha
# (KZM_FL, 24 sektory), potem kz_init tylko je czyta. Nagłówek 32 B (zapisywany na końcu):
# 'KZM1', KZ_DSUM | KZM_VER << 16, długość, suma, adres KZ_DTXT, adres kz_init (stan
# zawiera wskaźniki do .bss — inny obraz = nauka od nowa). Zły nagłówek lub suma
# (przerwany zapis, inny słownik, nowa wersja modelu) = nauka od nowa i ponowny zapis.
# KZM_VER zwiększyć przy każdej zmianie modelu KZ (tablic, kz_init, kz_dec, kz_upd...).
        .equ KZM_VER,   1
        .equ KZM_FL,    0x330000
        .equ KZM_SEC0,  KZM_FL >> 12
        .equ KZM_A,     KZ_T
        .equ KZM_ALEN,  KZ_BUF - KZ_T
        .equ KZM_DLEN4, (KZ_DLEN + 3) & ~3
        .equ KZM_LEN,   KZM_ALEN + KZM_DLEN4
        .equ KZM_NSEC,  (32 + KZM_LEN + 4095) >> 12
        .equ KZM_MAG,   0x314D5A4B      # 'KZM1'
        .equ KZM_HDR,   0x3FFE3C80      # nagłówek (32 B; wolna DRAM jak słownik PĘD-u)

kz_msum:                                # -> a2 = suma kontrolna (tablice + słownik); niszczy a3..a6
        movi    a2, 0x5A5A5A5A
        movi    a3, KZM_A
        movi    a4, KZM_ALEN / 4
        ssai    31
1:      l32i    a5, a3, 0
        src     a2, a2, a2              # obrót o 1 w lewo
        add     a2, a2, a5
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a3, KZ_DTXT
        movi    a4, KZM_DLEN4 / 4
2:      l32i    a5, a3, 0
        src     a2, a2, a2
        add     a2, a2, a5
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 2b
        ret

kz_mrd:                                 # a3 = flash, a4 = cel, a5 = bajty: porcjami po 16 KB
        addi    a1, a1, -16             #   (romcall maskuje przerwania na czas porcji)
        s32i    a0, a1, 0
1:      beqz    a5, 9f
        movi    a6, 16384
        minu    a6, a5, a6
        s32i    a3, a1, 4
        s32i    a4, a1, 8
        sub     a5, a5, a6
        s32i    a5, a1, 12
        mov     a5, a6
        add     a6, a3, a6
        s32i    a6, a1, 4
        call0   fs_fread
        l32i    a3, a1, 4
        l32i    a4, a1, 8
        l32i    a5, a1, 12
        movi    a6, 16384
        add     a4, a4, a6
        j       1b
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_mload:                               # -> a2 = 1 gdy model wczytany z flasha (sprawdzony)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a3, KZM_FL
        movi    a4, KZM_HDR
        movi    a5, 32
        call0   fs_fread
        movi    a3, KZM_HDR
        l32i    a4, a3, 0
        movi    a5, KZM_MAG
        bne     a4, a5, 8f
        l32i    a4, a3, 4
        movi    a5, KZ_DSUM | (KZM_VER << 16)
        bne     a4, a5, 8f
        l32i    a4, a3, 8
        movi    a5, KZM_LEN
        bne     a4, a5, 8f
        l32i    a4, a3, 16
        movi    a5, KZ_DTXT
        bne     a4, a5, 8f
        l32i    a4, a3, 20
        movi    a5, kz_init
        bne     a4, a5, 8f
        movi    a3, KZM_FL + 32
        movi    a4, KZM_A
        movi    a5, KZM_ALEN
        call0   kz_mrd
        movi    a3, KZM_FL + 32 + KZM_ALEN
        movi    a4, KZ_DTXT
        movi    a5, KZM_DLEN4
        call0   kz_mrd
        call0   kz_msum
        movi    a3, KZM_HDR
        l32i    a4, a3, 12
        bne     a2, a4, 8f
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_mwr:                                 # a3 = flash, a4 = źródło, a5 = bajty: porcjami po 4 KB
        addi    a1, a1, -16
        s32i    a0, a1, 0
1:      beqz    a5, 9f
        movi    a6, 4096
        minu    a6, a5, a6
        s32i    a3, a1, 4
        s32i    a4, a1, 8
        sub     a5, a5, a6
        s32i    a5, a1, 12
        mov     a5, a6
        call0   fs_fwrite
        l32i    a3, a1, 4
        l32i    a4, a1, 8
        l32i    a5, a1, 12
        movi    a6, 4096
        add     a3, a3, a6
        add     a4, a4, a6
        j       1b
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_msave:                               # zapisz nauczony model (tablice + słownik) do flasha
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        call0   kz_msum
        movi    a3, KZM_HDR
        s32i    a2, a3, 12
        movi    a2, KZM_MAG
        s32i    a2, a3, 0
        movi    a2, KZ_DSUM | (KZM_VER << 16)
        s32i    a2, a3, 4
        movi    a2, KZM_LEN
        s32i    a2, a3, 8
        movi    a2, KZ_DTXT
        s32i    a2, a3, 16
        movi    a2, kz_init
        s32i    a2, a3, 20
        movi    a2, 0
        s32i    a2, a3, 24
        s32i    a2, a3, 28
        call0   fs_unlk
        movi    a8, 0
1:      movi    a3, KZM_SEC0
        add     a3, a3, a8
        movi    a2, R_SPIERASE
        call0   kz_romj
        addi    a8, a8, 1
        movi    a3, KZM_NSEC
        blt     a8, a3, 1b
        movi    a3, KZM_FL + 32
        movi    a4, KZM_A
        movi    a5, KZM_ALEN
        call0   kz_mwr
        movi    a3, KZM_FL + 32 + KZM_ALEN
        movi    a4, KZ_DTXT
        movi    a5, KZM_DLEN4
        call0   kz_mwr
        movi    a3, KZM_FL              # nagłówek na końcu = model zatwierdzony
        movi    a4, KZM_HDR
        movi    a5, 32
        call0   fs_fwrite
        l32i    a8, a1, 4
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_romj:                                # romcall z .t2 (cel call0 w tej samej sekcji)
        j       romcall

kz_outb:                                # a2 = bajt do KZ_BUF; przepełnienie -> a2 = -1
        l32i    a3, a8, S_OUT
        l32i    a4, a8, S_LIM
        bgeu    a3, a4, 1f
        s8i     a2, a3, 0
        addi    a3, a3, 1
        s32i    a3, a8, S_OUT
        movi    a2, 0
        ret
1:      movi    a2, -1
        ret

        .align 4                        # cel call0 z innej sekcji
kz_comp:                                # a2 = dane, a3 = długość -> a2 = bajty w KZ_BUF / -1 (nie warto)
        addi    a1, a1, -48             # [16] dane [20] n [24] i [28] znak [32] bit
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        s32i    a2, a1, 16
        s32i    a3, a1, 20
        call0   kz_init
        movi    a4, KZ_BUF              # nagłówek
        l32i    a3, a1, 20
        s8i     a3, a4, 0
        srli    a3, a3, 8
        s8i     a3, a4, 1
        call0   kz_dsum
        movi    a4, KZ_BUF
        s8i     a2, a4, 2
        srli    a2, a2, 8
        s8i     a2, a4, 3
        addi    a4, a4, 4
        s32i    a4, a8, S_OUT
        movi    a4, KZ_BUF-1            # mniej niż oryginał, inaczej nie warto
        l32i    a3, a1, 20
        add     a4, a4, a3
        movi    a3, KZ_BUF+KZ_BUFSZ
        minu    a4, a4, a3
        s32i    a4, a8, S_LIM
        movi    a2, 0
        s32i    a2, a8, S_X1
        movi    a2, -1
        s32i    a2, a8, S_X2
        movi    a2, 0
        s32i    a2, a1, 24
1:      l32i    a2, a1, 24
        l32i    a3, a1, 20
        bgeu    a2, a3, 8f
        l32i    a3, a1, 16
        add     a3, a3, a2
        l8ui    a3, a3, 0
        s32i    a3, a1, 28
        movi    a3, 7
        s32i    a3, a1, 32
2:      call0   kz_p
        l32i    a3, a8, S_X1
        l32i    a4, a8, S_X2
        sub     a5, a4, a3
        srli    a5, a5, 12
        mull    a5, a5, a2
        add     a5, a5, a3              # xm
        l32i    a6, a1, 32
        l32i    a2, a1, 28
        ssr     a6
        srl     a2, a2
        extui   a2, a2, 0, 1
        beqz    a2, 21f
        s32i    a5, a8, S_X2
        j       22f
21:     addi    a5, a5, 1
        s32i    a5, a8, S_X1
22:     call0   kz_upd
3:      l32i    a3, a8, S_X1            # wypisz ustalone bajty
        l32i    a4, a8, S_X2
        xor     a5, a3, a4
        extui   a5, a5, 24, 8
        bnez    a5, 4f
        extui   a2, a4, 24, 8
        call0   kz_outb
        bnez    a2, 90f
        l32i    a3, a8, S_X1
        slli    a3, a3, 8
        s32i    a3, a8, S_X1
        l32i    a4, a8, S_X2
        slli    a4, a4, 8
        addi    a4, a4, 255
        s32i    a4, a8, S_X2
        j       3b
4:      l32i    a3, a1, 32
        addi    a3, a3, -1
        s32i    a3, a1, 32
        bgez    a3, 2b
        l32i    a2, a1, 24
        addi    a2, a2, 1
        s32i    a2, a1, 24
        j       1b
8:      l32i    a2, a8, S_X1            # koniec: bajt między x1 a x2
        extui   a2, a2, 24, 8
        addi    a2, a2, 1
        call0   kz_outb
        bnez    a2, 90f
        l32i    a2, a8, S_OUT
        movi    a3, KZ_BUF
        sub     a2, a2, a3
        j       91f
90:     movi    a2, -1
91:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 48
        ret

kz_inb:                                 # -> a2 = następny bajt wejścia (za końcem 0)
        l32i    a3, a8, S_IN
        l32i    a4, a8, S_LIM
        movi    a2, 0
        bgeu    a3, a4, 1f
        l8ui    a2, a3, 0
1:      addi    a3, a3, 1
        s32i    a3, a8, S_IN
        ret

        .align 4                        # cel call0 z innej sekcji
kz_decomp:                              # a2 = cel, a3 = bajty w KZ_BUF -> a2 = 0 / -1 (inny słownik)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a4, KZ_BUF
        l8ui    a3, a4, 2
        l8ui    a5, a4, 3
        slli    a5, a5, 8
        or      a3, a3, a5
        movi    a2, KZ_DSUM
        bne     a2, a3, 90f
        l32i    a2, a1, 4
        call0   kz_init
        movi    a2, KZ_BUF
        l32i    a3, a1, 8
        add     a3, a3, a2
        l8ui    a4, a2, 0
        l8ui    a5, a2, 1
        slli    a5, a5, 8
        or      a4, a4, a5
        addi    a2, a2, 4
        call0   kz_dec
        movi    a2, 0
        j       91f
90:     movi    a2, -1
91:     l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_help:                                # a2 = bufor: rozpakuj opisy help (tekst z zerem na końcu)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        call0   kz_init
        movi    a2, kz_helpz+4
        movi    a3, kz_helpz_end
        movi    a4, KZ_HLEN
        call0   kz_dec
        l32i    a2, a1, 4
        movi    a3, KZ_HLEN
        add     a2, a2, a3
        movi    a3, 0
        s8i     a3, a2, 0
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

kz_dec:                                 # a2..a3 strumień (bez nagłówka), a4 = bajtów do odtworzenia;
        addi    a1, a1, -48             #   bajty trafiają do historii (S_X) przez kz_byte
        s32i    a0, a1, 0               # [20] n [24] i [32] bit
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        movi    a8, KZ_S
        s32i    a2, a8, S_IN
        s32i    a3, a8, S_LIM
        s32i    a4, a1, 20
        movi    a2, 0
        s32i    a2, a8, S_X1
        movi    a2, -1
        s32i    a2, a8, S_X2
        movi    a10, 4
        movi    a11, 0
11:     call0   kz_inb
        slli    a11, a11, 8
        or      a11, a11, a2
        addi    a10, a10, -1
        bnez    a10, 11b
        s32i    a11, a8, S_XV
        movi    a2, 0
        s32i    a2, a1, 24
1:      l32i    a2, a1, 24
        l32i    a3, a1, 20
        bgeu    a2, a3, 8f
        movi    a3, 8
        s32i    a3, a1, 32
2:      call0   kz_p
        l32i    a3, a8, S_X1
        l32i    a4, a8, S_X2
        sub     a5, a4, a3
        srli    a5, a5, 12
        mull    a5, a5, a2
        add     a5, a5, a3              # xm
        l32i    a6, a8, S_XV
        movi    a2, 1
        bgeu    a5, a6, 21f             # x <= xm -> 1
        movi    a2, 0
        addi    a5, a5, 1
        s32i    a5, a8, S_X1
        j       22f
21:     s32i    a5, a8, S_X2
22:     call0   kz_upd                  # (kz_byte zapisze gotowy bajt do historii)
3:      l32i    a3, a8, S_X1
        l32i    a4, a8, S_X2
        xor     a5, a3, a4
        extui   a5, a5, 24, 8
        bnez    a5, 4f
        slli    a3, a3, 8
        s32i    a3, a8, S_X1
        slli    a4, a4, 8
        addi    a4, a4, 255
        s32i    a4, a8, S_X2
        call0   kz_inb
        l32i    a3, a8, S_XV
        slli    a3, a3, 8
        or      a3, a3, a2
        s32i    a3, a8, S_XV
        j       3b
4:      l32i    a3, a1, 32
        addi    a3, a3, -1
        s32i    a3, a1, 32
        bnez    a3, 2b
        l32i    a2, a1, 24
        addi    a2, a2, 1
        s32i    a2, a1, 24
        j       1b
8:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 48
        ret

# ─── dane ──────────────────────────────────────────────────────────
        .section .rodata
        .align 4
kz_rt:  .word   43690, 26214, 18724, 14563, 11915, 10082, 8738, 7710
        .word   6898, 6241, 5698, 5242, 4854, 4519, 4228, 3971
kz_sq:  .short  1,2,3,6,10,16,27,45,73,120,194,310,488,747,1101,1546,2047
        .short  2549,2994,3348,3607,3785,3901,3975,4024,4050,4068,4079,4085,4089,4092,4093,4094
kz_wbm: .byte   0, 0, 0, 0, 134, 236, 255, 255, 255, 255, 255, 47, 254, 255, 255, 63
        .byte   255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255
kz_dictz:                               # słownik spakowany (z src/slownik.txt — NIE ZMIENIAĆ go:
        .incbin "slownik.kz"            #   od niego zależą zapisane pliki)
kz_dictz_end:
kz_helpz:                               # opisy help (z src/pomoc.txt)
        .incbin "pomoc.kz"
kz_helpz_end:
        .section .bss
        .align 4
KZ_DTXT: .space  (KZ_DLEN + 3) & ~3     # słownik rozpakowany (przy każdej operacji KZ)
        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)
