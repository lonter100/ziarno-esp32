# ═══ system plików v3: rekordy upakowane w 64 sektorach po 4 KB od 0x3C0000 ═══
#  rekord: [0] "PIA3" [4] długość części (16 b) | nr części (8 b) | części (8 b)
#          [8] generacja [12] stan (FFFFFFFF żywy, FFFFFF7F żywy skompresowany KZ,
#          0 skasowany) [16..31] nazwa
#          dane od [32], wyrównane do 4; część ma do 4064 B -> plik do 16256 B.
#  Zapis: części od ostatniej; każda: dane, potem nagłówek; część 0 na końcu =
#  plik zatwierdzony. Stara wersja kasowana (stan = 0) dopiero potem.
#  Pełny dysk: odśmiecanie — żywe rekordy sektora z największą ilością
#  śmieci do zapasowego pustego sektora, stary sektor kasowany.
#  Stary system (v1/v2, 0x360000) tylko czytany: pliki kopiowane raz, gdy
#  nowy obszar nie ma jeszcze żadnego rekordu. v0.8 z flasha działa dalej.
        .equ FS3_MAGIC, 0x33414950      # "PIA3"
        .equ FS3_BASE,  0x3C0000
        .equ FS3_SEC0,  0x3C0
        .equ FS_NS,     64              # sektorów
        .equ FS_NF,     128             # plików
        .equ FS_USED,   0x3FFD4000      # 64 x 16 b: zajęte do (4096 = pełny/obcy)
        .equ FS_LIVE,   0x3FFD4080      # 64 x 16 b: bajty żywych rekordów
        .equ FS_SNAP,   0x3FFD4100      # kopia FS_USED (wycofanie przydziału)
        .equ FS_FLAG,   0x3FFD4180      # 64 B: 1 = obcy sektor (nie ruszać)
        .equ FS_HB,     0x3FFD41C0      # nagłówek roboczy (32 B)
        .equ FS_ZERO,   0x3FFD41E0      # słowo 0 (kasowanie rekordu)
        .equ FS_ALLOC,  0x3FFD41F0      # adresy części zapisywanego pliku (4 x 4)
        .equ FS_NREC,   0x3FFD4200      # rekordów PIA3 znalezionych (dowolny stan)
        .equ FLOCT,     0x3FFD7800      # części plików: 128 x 4 x adres rekordu
        .equ FS_SBUF,   0x3FFCE000      # bufor 4 KB (sektor / rekord)
#  wpis indeksu (FSIDX, 32 B): [0] FS_MAGIC [4] długość [8..23] nazwa
#     [24] części [25] znalezione (przy starcie) [26] bajty na flashu (16 b;
#     mniej niż [4] = skompresowany) [28] generacja
        .equ FS_TMP4,   0x3FFD41E4      # 4 B: nagłówek strumienia KZ przy starcie
        .equ FS_LOCK,   0x3FFD41E8      # zajęty (jedno zadanie naraz: KZ, bufory)
#  Dziennik FS (sektor 0x3BF000, poza obszarem plików): [0] "ZMET" [4] wersja
#  formatu FS [8] kasowań samego dziennika [12] -1; od [16] wpisy 32 b:
#  nr sektora << 24 | liczba jego kasowań. Ostatni wpis sektora wygrywa;
#  pełny dziennik: kasowany i zapisywany od nowa (nagłówek + niezerowe liczniki).
#  Wersja nowsza niż FS_VER: system plików tylko do odczytu.
        .equ FS_META,   0x3BF000
        .equ FS_VER,    3
        .equ META_MAG,  0x54454D5A      # "ZMET"
        .equ FS_ERC,    0x3FFD4300      # 64 x 32 b: kasowań sektora
        .equ FS_MNEXT,  0x3FFD4400      # wolny wpis w dzienniku (0 = bez nagłówka, -1 = obcy)
        .equ FS_MCNT,   0x3FFD4404      # kasowań dziennika
        .equ FS_RO,     0x3FFD4408      # 1 = format nowszy niż znany: tylko odczyt
        .equ FS_MW,     0x3FFD4410      # 16 B: słowa do zapisu

fs_ent:                                 # a2 = nr -> a2 = wpis indeksu; niszczy a3
        slli    a2, a2, 5
        movi    a3, FSIDX
        add     a2, a2, a3
        ret
fs_loc:                                 # a2 = nr, a3 = część -> a2 = adres komórki w FLOCT
        slli    a2, a2, 4
        addx4   a2, a3, a2
        movi    a3, FLOCT
        add     a2, a2, a3
        ret
fs_nsec:                                # a2 = wpis -> a2 = liczba części (1..4)
        l8ui    a2, a2, 24
        bnez    a2, 1f
        movi    a2, 1
1:      ret
fs_kind:                                # a2 = nr -> a2 = 1 plik, 0 wolne
        slli    a2, a2, 5
        movi    a3, FSIDX
        add     a2, a2, a3
        l32i    a3, a2, 0
        movi    a4, FS_MAGIC
        movi    a2, 1
        beq     a3, a4, 1f
        movi    a2, 0
1:      ret
fs_rsz:                                 # a2 = wpis, a3 = część -> a2 = rozmiar rekordu
        l16ui   a2, a2, 26
        mov     a7, a0
        call0   fs_chunk
        mov     a0, a7
        addi    a2, a2, 32
        ret
fs_secof:                               # a2 = adres we flashu -> a2 = nr sektora
        movi    a3, FS3_BASE
        sub     a2, a2, a3
        srli    a2, a2, 12
        ret
fs_live_add:                            # a2 = adres rekordu, a3 = +/- bajty
        movi    a4, FS3_BASE
        sub     a2, a2, a4
        srli    a2, a2, 12
        movi    a4, FS_LIVE
        addx2   a2, a2, a4
        l16ui   a4, a2, 0
        add     a4, a4, a3
        s16i    a4, a2, 0
        ret

        .align 4                        # cel call0 z innej sekcji
fs_unlk:
        l32i    a3, a12, V_UNLK
        bnez    a3, 1f
        ENT
        movi    a2, R_SPIUNLK
        call0   romcall
        movi    a3, 1
        s32i    a3, a12, V_UNLK
        LEAVE
1:      ret

        .align 4                        # cel call0 z innej sekcji
fs_fread:                               # a3 = adres flash, a4 = cel, a5 = bajty
        movi    a2, R_SPIREAD
        j       romcall
        .align 4                        # cel call0 z innej sekcji
fs_fwrite:                              # a3 = adres flash, a4 = źródło, a5 = bajty (x4)
        movi    a2, R_SPIWRITE
        j       romcall
fs_kill:                                # a2 = adres rekordu: stan = 0 (skasowany)
        ENT
        s32i    a2, a1, 4
        movi    a3, FS_RO               # nowszy format: nie ruszaj
        l32i    a3, a3, 0
        bnez    a3, 9f
        call0   fs_unlk
        movi    a4, FS_ZERO
        movi    a3, 0
        s32i    a3, a4, 0
        l32i    a3, a1, 4
        addi    a3, a3, 12
        movi    a5, 4
        call0   fs_fwrite
9:      LEAVE
fs_esec:                                # a2 = sektor: kasuj, pusty
        ENT
        s32i    a2, a1, 4
        call0   fs_unlk
        l32i    a3, a1, 4
        movi    a4, FS3_SEC0
        add     a3, a3, a4
        movi    a2, R_SPIERASE
        call0   romcall
        l32i    a2, a1, 4
        movi    a3, FS_USED
        addx2   a3, a2, a3
        movi    a4, 0
        s16i    a4, a3, 0
        movi    a3, FS_LIVE
        addx2   a3, a2, a3
        s16i    a4, a3, 0
        l32i    a2, a1, 4
        call0   fs_meta_add
        LEAVE

# ═══ dziennik: liczniki kasowań i wersja formatu ═══════════════════
fs_meta_load:                           # przy starcie (przed skanowaniem; używa FS_SBUF)
        ENT
        movi    a2, FS_ERC
        movi    a3, 64+4
        movi    a4, 0
1:      s32i    a4, a2, 0               # FS_ERC, FS_MNEXT, FS_MCNT, FS_RO, FS_MW
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 1b
        movi    a3, FS_META
        movi    a4, FS_SBUF
        movi    a5, 4096
        call0   fs_fread
        movi    a2, FS_SBUF
        l32i    a3, a2, 0
        movi    a4, META_MAG
        beq     a3, a4, 3f
        movi    a4, -1                  # bez nagłówka: cały sektor musi być pusty
        movi    a5, 1024
2:      l32i    a3, a2, 0
        bne     a3, a4, 8f
        addi    a2, a2, 4
        addi    a5, a5, -1
        bnez    a5, 2b
        LEAVE                           # pusty: nagłówek przy pierwszym kasowaniu
3:      l32i    a3, a2, 4               # wersja
        movi    a4, FS_VER
        bgeu    a4, a3, 4f
        movi    a4, FS_RO
        movi    a5, 1
        s32i    a5, a4, 0
4:      l32i    a3, a2, 8
        movi    a4, FS_MCNT
        s32i    a3, a4, 0
        movi    a5, 16                  # a5 = przesunięcie wpisu
5:      movi    a4, 4096
        bgeu    a5, a4, 7f
        add     a3, a2, a5
        l32i    a3, a3, 0
        movi    a4, -1
        beq     a3, a4, 7f
        extui   a4, a3, 24, 8           # nr sektora
        bgeui   a4, FS_NS, 6f
        movi    a6, FS_ERC
        addx4   a6, a4, a6
        slli    a3, a3, 8               # licznik: 24 b
        srli    a3, a3, 8
        s32i    a3, a6, 0
6:      addi    a5, a5, 4
        j       5b
7:      movi    a4, FS_MNEXT
        s32i    a5, a4, 0
        LEAVE
8:      movi    a4, FS_MNEXT            # obcy sektor: liczniki tylko w RAM
        movi    a5, -1
        s32i    a5, a4, 0
        LEAVE

fs_meta_add:                            # a2 = sektor FS po skasowaniu: licznik +1, wpis do dziennika
        ENT
        s32i    a8, a1, 4
        mov     a8, a2
        movi    a3, FS_ERC
        addx4   a3, a2, a3
        l32i    a4, a3, 0
        addi    a4, a4, 1
        s32i    a4, a3, 0
        movi    a3, FS_RO
        l32i    a3, a3, 0
        bnez    a3, 9f
        movi    a3, FS_MNEXT
        l32i    a3, a3, 0
        bltz    a3, 9f                  # obcy sektor dziennika
        beqz    a3, 1f                  # bez nagłówka
        movi    a4, 4096
        bltu    a3, a4, 2f
1:      call0   fs_meta_new             # nowy dziennik (zawiera już ten licznik)
        j       9f
2:      movi    a2, FS_ERC
        addx4   a2, a8, a2
        l32i    a2, a2, 0
        slli    a4, a8, 24
        or      a2, a2, a4
        call0   fs_meta_w
9:      l32i    a8, a1, 4
        LEAVE

fs_meta_w:                              # a2 = słowo -> na koniec dziennika
        ENT
        movi    a4, FS_MW
        s32i    a2, a4, 0
        movi    a5, FS_MNEXT
        l32i    a3, a5, 0
        addi    a6, a3, 4
        s32i    a6, a5, 0
        movi    a5, FS_META
        add     a3, a3, a5
        movi    a5, 4
        call0   fs_fwrite
        LEAVE

fs_meta_new:                            # skasuj dziennik (jeśli był), nagłówek + niezerowe liczniki
        ENT
        s32i    a8, a1, 4
        movi    a2, FS_MNEXT
        l32i    a2, a2, 0
        beqz    a2, 1f                  # sektor jeszcze pusty
        movi    a3, FS_META>>12
        movi    a2, R_SPIERASE
        call0   romcall
        movi    a2, FS_MCNT
        l32i    a3, a2, 0
        addi    a3, a3, 1
        s32i    a3, a2, 0
1:      movi    a4, FS_MW
        movi    a2, META_MAG
        s32i    a2, a4, 0
        movi    a2, FS_VER
        s32i    a2, a4, 4
        movi    a2, FS_MCNT
        l32i    a2, a2, 0
        s32i    a2, a4, 8
        movi    a2, -1
        s32i    a2, a4, 12
        movi    a3, FS_META
        movi    a5, 16
        call0   fs_fwrite
        movi    a2, FS_MNEXT
        movi    a3, 16
        s32i    a3, a2, 0
        movi    a8, 0
2:      movi    a2, FS_ERC
        addx4   a2, a8, a2
        l32i    a2, a2, 0
        beqz    a2, 3f
        slli    a4, a8, 24
        or      a2, a2, a4
        call0   fs_meta_w
3:      addi    a8, a8, 1
        bltui   a8, FS_NS, 2b
        l32i    a8, a1, 4
        LEAVE

fs_erc:                                 # a2 = sektor -> a2 = liczba kasowań; niszczy a3
        movi    a3, FS_ERC
        addx4   a2, a2, a3
        l32i    a2, a2, 0
        ret

fs_byname:                              # a2 = nazwa z zerem (16 B) -> a2 = nr / -1
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        mov     a10, a2
        movi    a8, 0
1:      mov     a2, a8
        call0   fs_kind
        beqz    a2, 2f
        mov     a2, a8
        call0   fs_ent
        addi    a4, a2, 8
        mov     a2, a10
        addi    a3, a2, 16
        call0   tok_eqz
        bnez    a2, 3f
2:      addi    a8, a8, 1
        movi    a2, FS_NF
        bltu    a8, a2, 1b
        movi    a8, -1
3:      mov     a2, a8
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE
fs_free_ent:                            # -> a2 = wolny nr / -1
        movi    a2, 0
        movi    a3, FSIDX
        movi    a5, FS_MAGIC
1:      l32i    a4, a3, 0
        bne     a4, a5, 2f
        addi    a2, a2, 1
        addi    a3, a3, 32
        movi    a4, FS_NF
        bltu    a2, a4, 1b
        movi    a2, -1
2:      ret
fs_setent:                              # a2 = nr, a3 = nagłówek rekordu (FS_HB), a4 = adres
        ENT                             #   nowy wpis z części 0
        s32i    a3, a1, 8
        s32i    a4, a1, 12
        s32i    a2, a1, 4
        call0   fs_ent
        l32i    a3, a1, 8
        movi    a4, FS_MAGIC
        s32i    a4, a2, 0
        l16ui   a4, a3, 4               # długość (na razie: części 0)
        s32i    a4, a2, 4
        s16i    a4, a2, 26
        movi    a5, 4                   # nazwa
1:      l32i    a4, a3, 16
        s32i    a4, a2, 8
        addi    a3, a3, 4
        addi    a2, a2, 4
        addi    a5, a5, -1
        bnez    a5, 1b
        addi    a2, a2, -16
        l32i    a3, a1, 8
        l8ui    a4, a3, 7               # części
        s8i     a4, a2, 24              # [24] części, [25] znalezione = 1
        movi    a4, 1
        s8i     a4, a2, 25
        l32i    a4, a3, 8
        s32i    a4, a2, 28
        l32i    a2, a1, 4               # położenia: część 0, reszta 0
        movi    a3, 0
        call0   fs_loc
        l32i    a4, a1, 12
        s32i    a4, a2, 0
        movi    a4, 0
        s32i    a4, a2, 4
        s32i    a4, a2, 8
        s32i    a4, a2, 12
        LEAVE

# ─── start: indeks z flasha ────────────────────────────────────────
fs_scan:                                # a2 = sektor, a3 = przebieg (0: części 0, 1: dalsze)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        s32i    a2, a1, 16
        s32i    a3, a1, 20
        slli    a8, a2, 12
        movi    a4, FS3_BASE
        add     a8, a8, a4              # a8 = adres sektora
        movi    a10, 0                  # a10 = przesunięcie
1:      movi    a4, 4096-32
        bltu    a4, a10, 8f             # (koniec sektora)
        add     a3, a8, a10
        movi    a4, FS_HB
        movi    a5, 32
        call0   fs_fread
        movi    a4, FS_HB
        l32i    a2, a4, 0
        movi    a3, -1
        bne     a2, a3, 2f
        l32i    a3, a1, 20              # puste: reszta sektora czysta?
        bnez    a3, 9f
        add     a3, a8, a10
        movi    a4, FS_SBUF
        movi    a5, 4096
        sub     a5, a5, a10
        s32i    a5, a1, 24
        call0   fs_fread
        movi    a3, FS_SBUF
        l32i    a5, a1, 24
        add     a5, a3, a5
        movi    a6, -1
11:     bgeu    a3, a5, 8f
        l32i    a4, a3, 0
        bne     a4, a6, 7f              # śmieci po przerwanym zapisie
        addi    a3, a3, 4
        j       11b
2:      movi    a3, FS3_MAGIC
        beq     a2, a3, 3f
        bnez    a10, 7f                 # zły nagłówek dalej w sektorze: reszta martwa
        l32i    a3, a1, 20              # na początku: obcy sektor
        bnez    a3, 9f
        l32i    a2, a1, 16
        movi    a3, FS_FLAG
        add     a3, a3, a2
        movi    a4, 1
        s8i     a4, a3, 0
        j       7f
3:      l16ui   a11, a4, 4              # długość części
        movi    a3, 4064
        bltu    a3, a11, 7f
        addi    a11, a11, 3
        movi    a3, -4
        and     a11, a11, a3
        addi    a11, a11, 32            # a11 = rozmiar rekordu
        add     a3, a10, a11
        movi    a5, 4096
        bltu    a5, a3, 7f
        l32i    a3, a1, 20
        bnez    a3, 4f
        movi    a3, FS_NREC             # przebieg 0: licz rekordy
        l32i    a2, a3, 0
        addi    a2, a2, 1
        s32i    a2, a3, 0
4:      l32i    a2, a4, 12              # skasowany?
        beqz    a2, 6f
        l8ui    a2, a4, 6               # nr części
        l32i    a3, a1, 20
        beqz    a3, 5f
        beqz    a2, 6f                  # przebieg 1: tylko dalsze
        add     a2, a8, a10
        call0   fs_addp
        j       6f
5:      bnez    a2, 6f                  # przebieg 0: tylko części 0
        add     a2, a8, a10
        call0   fs_addf
6:      add     a10, a10, a11
        j       1b
7:      movi    a10, 4096               # reszta sektora nie do użytku
8:      l32i    a3, a1, 20              # przebieg 0: zajęte do
        bnez    a3, 9f
        l32i    a2, a1, 16
        movi    a3, FS_USED
        addx2   a3, a2, a3
        s16i    a10, a3, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

fs_addf:                                # a2 = adres rekordu (nagłówek w FS_HB): część 0
        ENT
        s32i    a8, a1, 4
        mov     a8, a2
        movi    a2, FS_HB+16
        call0   fs_byname
        bltz    a2, 3f
        s32i    a2, a1, 8
        call0   fs_ent
        l32i    a3, a2, 28              # generacja w indeksie
        movi    a4, FS_HB
        l32i    a4, a4, 8
        bltu    a3, a4, 1f
        mov     a2, a8                  # ten rekord starszy (lub kopia): skasuj
        call0   fs_kill
        j       9f
1:      l32i    a2, a1, 8               # w indeksie starszy: skasuj tamten
        movi    a3, 0
        call0   fs_loc
        l32i    a2, a2, 0
        call0   fs_kill
        l32i    a2, a1, 8
        j       4f
3:      call0   fs_free_ent
        bltz    a2, 9f
4:      s32i    a2, a1, 8
        movi    a3, FS_HB
        mov     a4, a8
        call0   fs_setent
        movi    a2, FS_HB               # skompresowany: długość oryginału z nagłówka KZ
        l8ui    a2, a2, 12
        bbsi    a2, 7, 9f
        addi    a3, a8, 32
        movi    a4, FS_TMP4
        movi    a5, 4
        call0   fs_fread
        l32i    a2, a1, 8
        call0   fs_ent
        movi    a3, FS_TMP4
        l16ui   a3, a3, 0
        s32i    a3, a2, 4
9:      l32i    a8, a1, 4
        LEAVE

fs_addp:                                # a2 = adres rekordu: część dalsza
        ENT
        s32i    a8, a1, 4
        mov     a8, a2
        movi    a2, FS_HB+16
        call0   fs_byname
        bltz    a2, 8f
        s32i    a2, a1, 8
        call0   fs_ent
        s32i    a2, a1, 12
        movi    a4, FS_HB
        l32i    a3, a2, 28
        l32i    a5, a4, 8
        bne     a3, a5, 8f              # inna generacja: sierota
        l8ui    a5, a4, 6               # część k < części?
        l8ui    a3, a2, 24
        bgeu    a5, a3, 8f
        l32i    a2, a1, 8
        mov     a3, a5
        call0   fs_loc
        l32i    a3, a2, 0
        bnez    a3, 8f                  # już jest (kopia po odśmiecaniu)
        s32i    a8, a2, 0
        l32i    a2, a1, 12
        l8ui    a3, a2, 25
        addi    a3, a3, 1
        s8i     a3, a2, 25
        movi    a4, FS_HB               # ostatnia część: pełna długość
        l8ui    a5, a4, 6
        l8ui    a3, a2, 24
        addi    a3, a3, -1
        bne     a5, a3, 9f
        movi    a3, 4064
        mull    a3, a3, a5
        l16ui   a5, a4, 4
        add     a3, a3, a5
        l32i    a4, a2, 4               # nieskompresowany ([4] = [26]): też długość
        l16ui   a5, a2, 26
        s16i    a3, a2, 26
        bne     a4, a5, 9f
        s32i    a3, a2, 4
        j       9f
8:      mov     a2, a8
        call0   fs_kill
9:      l32i    a8, a1, 4
        LEAVE

fs_mount:
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a2, FSIDX               # czysty indeks
        movi    a3, FS_NF
        movi    a4, -1
1:      s32i    a4, a2, 0
        addi    a2, a2, 32
        addi    a3, a3, -1
        bnez    a3, 1b
        movi    a2, FS_USED             # tabele sektorów + FLOCT
        movi    a3, 0x210/4
        movi    a4, 0
2:      s32i    a4, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 2b
        movi    a2, FLOCT
        movi    a3, FS_NF*4
3:      s32i    a4, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 3b
        call0   fs_meta_load
        movi    a8, 0                   # przebieg 0: części 0, zajętość
4:      mov     a2, a8
        movi    a3, 0
        call0   fs_scan
        addi    a8, a8, 1
        bltui   a8, FS_NS, 4b
        movi    a8, 0                   # przebieg 1: części dalsze
5:      mov     a2, a8
        movi    a3, 1
        call0   fs_scan
        addi    a8, a8, 1
        bltui   a8, FS_NS, 5b
        movi    a2, FS_RO               # format nowszy: wszystkie sektory nietykalne
        l32i    a2, a2, 0
        beqz    a2, 51f
        movi    a2, FS_FLAG
        movi    a3, FS_NS/4
        movi    a4, 0x01010101
50:     s32i    a4, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 50b
        j       9f                      # (bez sprzątania i importu)
51:     movi    a8, 0                   # niekompletne pliki: usuń; żywe bajty
6:      mov     a2, a8
        call0   fs_kind
        beqz    a2, 8f
        mov     a2, a8
        call0   fs_ent
        mov     a10, a2
        l8ui    a3, a2, 24
        l8ui    a4, a2, 25
        beq     a3, a4, 7f
        mov     a2, a8
        movi    a3, 1
        call0   fs_live
        mov     a2, a8
        call0   fs_del
        j       8f
7:      mov     a2, a8
        movi    a3, 1
        call0   fs_live
8:      addi    a8, a8, 1
        movi    a2, FS_NF
        bltu    a8, a2, 6b
        movi    a2, FS_NREC             # nowy obszar bez rekordów: przenieś stare pliki
        l32i    a2, a2, 0
        bnez    a2, 9f
        call0   fs_import
9:      l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

fs_live:                                # a2 = nr, a3 = +1/-1: żywe bajty części pliku
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        mov     a8, a2
        mov     a11, a3
        movi    a10, 0
1:      mov     a2, a8
        call0   fs_ent
        call0   fs_nsec
        bgeu    a10, a2, 9f
        mov     a2, a8
        call0   fs_ent
        mov     a3, a10
        call0   fs_rsz
        mull    a5, a2, a11
        mov     a2, a8
        mov     a3, a10
        call0   fs_loc
        l32i    a2, a2, 0
        beqz    a2, 2f
        mov     a3, a5
        call0   fs_live_add
2:      addi    a10, a10, 1
        j       1b
9:      l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

fs_del:                                 # a2 = nr pliku: część 0 najpierw (plik znika), potem reszta
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        mov     a8, a2
        call0   fs_unlk
        mov     a2, a8
        movi    a3, -1
        call0   fs_live
        movi    a10, 0
1:      mov     a2, a8
        call0   fs_ent
        call0   fs_nsec
        bgeu    a10, a2, 2f
        mov     a2, a8
        mov     a3, a10
        call0   fs_loc
        l32i    a3, a2, 0
        movi    a4, 0
        s32i    a4, a2, 0
        beqz    a3, 11f
        mov     a2, a3
        call0   fs_kill
11:     addi    a10, a10, 1
        j       1b
2:      mov     a2, a8
        call0   fs_ent
        movi    a3, -1
        s32i    a3, a2, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

# ─── przydział miejsca i odśmiecanie ───────────────────────────────
fs_nempty:                              # -> a2 = pustych sektorów (do użytku)
        movi    a2, 0
        movi    a3, 0
1:      movi    a4, FS_FLAG
        add     a4, a4, a3
        l8ui    a4, a4, 0
        bnez    a4, 2f
        movi    a4, FS_USED
        addx2   a4, a3, a4
        l16ui   a4, a4, 0
        bnez    a4, 2f
        addi    a2, a2, 1
2:      addi    a3, a3, 1
        bltui   a3, FS_NS, 1b
        ret

fs_alloc:                               # a2 = rozmiar rekordu -> a2 = adres / -1 (najlepsze dopasowanie,
        ENT                             #   jeden pusty sektor zostaje na odśmiecanie)
        s32i    a2, a1, 4
        call0   fs_nempty
        s32i    a2, a1, 8
        movi    a6, -1                  # a6 = najlepszy sektor
        movi    a7, 8192                # a7 = jego wolne
        movi    a3, 0
1:      movi    a4, FS_FLAG
        add     a4, a4, a3
        l8ui    a4, a4, 0
        bnez    a4, 3f
        movi    a4, FS_USED
        addx2   a4, a3, a4
        l16ui   a4, a4, 0
        movi    a5, 4096
        sub     a5, a5, a4              # wolne
        l32i    a2, a1, 4
        bltu    a5, a2, 3f
        bnez    a4, 2f
        l32i    a2, a1, 8               # pusty: tylko gdy zostanie drugi
        bltui   a2, 2, 3f
2:      bltu    a5, a7, 21f
        bne     a5, a7, 3f
        movi    a4, FS_ERC              # tyle samo miejsca: mniej kasowany
        addx4   a2, a3, a4
        l32i    a2, a2, 0
        addx4   a4, a6, a4
        l32i    a4, a4, 0
        bgeu    a2, a4, 3f
21:     mov     a6, a3
        mov     a7, a5
3:      addi    a3, a3, 1
        bltui   a3, FS_NS, 1b
        bltz    a6, 9f
        movi    a4, FS_USED
        addx2   a4, a6, a4
        l16ui   a5, a4, 0
        l32i    a2, a1, 4
        add     a2, a5, a2
        s16i    a2, a4, 0
        slli    a2, a6, 12
        add     a2, a2, a5
        movi    a3, FS3_BASE
        add     a2, a2, a3
        LEAVE
9:      movi    a2, -1
        LEAVE

fs_gc:                                  # -> a2 = 1 odzyskano miejsce / 0
        addi    a1, a1, -48             # [16] k [20] komórka [24] rozmiar [28] nowy adres
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        movi    a8, -1                  # a8 = pusty (cel), a10 = ofiara
        movi    a10, -1
        movi    a11, 0                  # a11 = najwięcej śmieci
        movi    a3, 0
1:      movi    a4, FS_FLAG
        add     a4, a4, a3
        l8ui    a4, a4, 0
        bnez    a4, 3f
        movi    a4, FS_USED
        addx2   a4, a3, a4
        l16ui   a5, a4, 0
        bnez    a5, 2f
        bltz    a8, 11f                 # pusty: cel z najmniejszą liczbą kasowań
        movi    a4, FS_ERC
        addx4   a6, a3, a4
        l32i    a6, a6, 0
        addx4   a7, a8, a4
        l32i    a7, a7, 0
        bgeu    a6, a7, 3f
11:     mov     a8, a3
        j       3f
2:      movi    a4, FS_LIVE
        addx2   a4, a3, a4
        l16ui   a4, a4, 0
        sub     a5, a5, a4
        bgeu    a11, a5, 3f
        mov     a11, a5
        mov     a10, a3
3:      addi    a3, a3, 1
        bltui   a3, FS_NS, 1b
        movi    a2, 0
        bltz    a8, 9f
        bltz    a10, 9f
        call0   fs_unlk
        movi    a11, 0                  # przenieś żywe rekordy ofiary: a11 = nr pliku
4:      mov     a2, a11
        call0   fs_kind
        beqz    a2, 7f
        movi    a3, 0
5:      s32i    a3, a1, 16              # k (fs_ent niszczy a3!)
        mov     a2, a11
        call0   fs_ent
        call0   fs_nsec
        l32i    a3, a1, 16
        bgeu    a3, a2, 7f
        mov     a2, a11
        call0   fs_loc
        s32i    a2, a1, 20       # komórka położenia
        l32i    a2, a2, 0
        beqz    a2, 6f
        call0   fs_secof
        bne     a2, a10, 6f
        mov     a2, a11                 # rozmiar rekordu
        call0   fs_ent
        l32i    a3, a1, 16
        call0   fs_rsz
        s32i    a2, a1, 24
        l32i    a3, a1, 20       # odczyt całego rekordu
        l32i    a3, a3, 0
        movi    a4, FS_SBUF
        mov     a5, a2
        call0   fs_fread
        movi    a4, FS_USED             # miejsce w celu
        addx2   a4, a8, a4
        l16ui   a5, a4, 0
        slli    a3, a8, 12
        add     a3, a3, a5
        movi    a6, FS3_BASE
        add     a3, a3, a6
        s32i    a3, a1, 28
        l32i    a6, a1, 24
        add     a5, a5, a6
        s16i    a5, a4, 0
        movi    a4, FS_LIVE
        addx2   a4, a8, a4
        l16ui   a5, a4, 0
        add     a5, a5, a6
        s16i    a5, a4, 0
        addi    a5, a6, -32             # dane, potem nagłówek
        beqz    a5, 51f
        addi    a3, a3, 32
        movi    a4, FS_SBUF+32
        call0   fs_fwrite
51:     l32i    a3, a1, 28
        movi    a4, FS_SBUF
        movi    a5, 32
        call0   fs_fwrite
        l32i    a2, a1, 20
        l32i    a3, a1, 28
        s32i    a3, a2, 0
6:      l32i    a3, a1, 16
        addi    a3, a3, 1
        j       5b
7:      addi    a11, a11, 1
        movi    a2, FS_NF
        bltu    a11, a2, 4b
        mov     a2, a10
        call0   fs_esec
        movi    a2, 1
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 48
        ret

        .align 4                        # cel call0 z innej sekcji
fs_find:                                # a2..a3 nazwa -> a2 = nr albo -1
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        mov     a10, a2
        mov     a11, a3
        movi    a8, 0
1:      mov     a2, a8
        call0   fs_kind
        beqz    a2, 2f
        mov     a2, a8
        call0   fs_ent
        addi    a4, a2, 8
        mov     a2, a10
        mov     a3, a11
        call0   tok_eq
        bnez    a2, 3f
2:      addi    a8, a8, 1
        movi    a2, FS_NF
        bltu    a8, a2, 1b
        movi    a8, -1
3:      mov     a2, a8
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

tok_eqz:                                # a2..a3 nazwa z zerem (lub do a3), a4 nazwa z zerem
        mov     a7, a2
1:      bgeu    a7, a3, 2f
        l8ui    a5, a7, 0
        beqz    a5, 2f
        addi    a7, a7, 1
        j       1b
2:      mov     a3, a7
        j       tok_eq

fs_chunk:                               # a2 = długość, a3 = część k -> a2 = bajty części (zaokr. do 4)
        movi    a4, FS_DATA
        mull    a5, a3, a4
        sub     a2, a2, a5
        bgez    a2, 1f
        movi    a2, 0
1:      bge     a4, a2, 2f
        mov     a2, a4
2:      addi    a2, a2, 3
        movi    a4, -4
        and     a2, a2, a4
        ret

        .align 4                        # cel call0 z innej sekcji
fs_read:                                # a2 = nr, a3 = bufor: nagłówek + cały plik
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        s32i    a2, a1, 16
        mov     a11, a3
        call0   fs_ent
        mov     a8, a2                  # a8 = wpis indeksu
        mov     a3, a11
        movi    a4, 8                   # nagłówek z indeksu
1:      l32i    a5, a2, 0
        s32i    a5, a3, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        call0   fs_take
        l32i    a2, a8, 4               # skompresowany: części do KZ_BUF, potem rozpakuj
        l16ui   a3, a8, 26
        s32i    a11, a1, 28
        beq     a2, a3, 11f
        movi    a11, KZ_BUF-32
11:     movi    a10, 0                  # część k
2:      mov     a2, a8
        call0   fs_nsec
        bgeu    a10, a2, 9f
        l16ui   a2, a8, 26
        mov     a3, a10
        call0   fs_chunk
        beqz    a2, 4f
        mov     a5, a2
        movi    a4, FS_DATA
        mull    a4, a4, a10
        add     a4, a4, a11
        addi    a4, a4, 32
        s32i    a4, a1, 20
        s32i    a5, a1, 24
        l32i    a2, a1, 16
        mov     a3, a10
        call0   fs_loc
        l32i    a3, a2, 0
        addi    a3, a3, 32
        l32i    a4, a1, 20
        l32i    a5, a1, 24
        call0   fs_fread
4:      addi    a10, a10, 1
        j       2b
9:      l32i    a11, a1, 28
        l32i    a2, a8, 4
        l16ui   a3, a8, 26
        beq     a2, a3, 10f
        addi    a2, a11, 32             # rozpakuj do bufora
        l16ui   a3, a8, 26
        call0   wifi_kzwej              # KZ zajmie SRAM1: odbiór Wi-Fi stoi
        call0   kz_decomp
        call0   wifi_kzwyj
        beqz    a2, 10f
        movi    a2, s_kzbad             # inny słownik: plik nieczytelny
        call0   puts
        movi    a2, 0
        s32i    a2, a11, 4
10:     call0   fs_give
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

        .align 4                        # cel call0 z innej sekcji
fs_take:                                # zajmij system plików (inne zadanie: czekaj;
        ENT                             #   właściciel nie żyje: przejmij)
1:      rsil    a6, 15
        movi    a4, FS_LOCK
        l32i    a5, a4, 0
        beqz    a5, 3f
        addi    a5, a5, -1              # właściciel = nr zadania * 16
        addmi   a3, a12, V_TCB
        add     a3, a3, a5
        l32i    a3, a3, 0
        beqz    a3, 3f
        wsr     a6, PS
        rsync
        call0   relax
        j       1b
3:      l32i    a5, a12, V_CUR
        addi    a5, a5, 1
        s32i    a5, a4, 0
        wsr     a6, PS
        rsync
        LEAVE
        .align 4                        # cel call0 z innej sekcji
fs_give:
        movi    a4, FS_LOCK
        movi    a5, 0
        s32i    a5, a4, 0
        ret

        .align 4                        # cel call0 z innej sekcji
fs_store:                               # a2 = bufor z nagłówkiem -> a2 = 0 / -1 (brak miejsca)
        addi    a1, a1, -48             # [16] bufor [20] części [28] stary nr [32] generacja [36] k
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        s32i    a2, a1, 16
        mov     a8, a2
        call0   fs_take
        call0   fs_unlk
        l32i    a2, a8, 4
        movi    a3, FS_MAX
        bltu    a3, a2, 90f
        addi    a3, a8, 32              # najpierw spróbuj skompresować
        s32i    a3, a1, 40
        s32i    a2, a1, 44
        movi    a3, 16
        bltu    a2, a3, 12f
        mov     a3, a2
        addi    a2, a8, 32
        call0   wifi_kzwej              # KZ zajmie SRAM1: odbiór Wi-Fi stoi
        call0   kz_comp
        call0   wifi_kzwyj
        bltz    a2, 12f
        s32i    a2, a1, 44
        movi    a2, KZ_BUF
        s32i    a2, a1, 40
12:     l32i    a2, a1, 44              # liczba części (z bajtów na flashu)
        movi    a3, FS_DATA-1
        add     a2, a2, a3
        movi    a3, FS_DATA
        quou    a2, a2, a3
        bnez    a2, 1f
        movi    a2, 1
1:      s32i    a2, a1, 20
        addi    a2, a8, 8               # stara wersja?
        addi    a3, a8, 24
        call0   tok_end0
        call0   fs_find
        s32i    a2, a1, 28
        movi    a3, 1
        bltz    a2, 2f
        call0   fs_ent
        l32i    a3, a2, 28
        addi    a3, a3, 1
        j       21f
2:      call0   fs_free_ent             # nowy plik: jest wolny wpis?
        bltz    a2, 90f
        movi    a3, 1
21:     s32i    a3, a1, 32
3:      movi    a2, FS_USED             # przydział wszystkich części (z wycofaniem)
        movi    a3, FS_SNAP
        movi    a4, 32
31:     l32i    a5, a2, 0
        s32i    a5, a3, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 31b
        movi    a10, 0
32:     l32i    a2, a1, 20
        bgeu    a10, a2, 4f
        l32i    a2, a1, 44
        mov     a3, a10
        call0   fs_chunk
        addi    a2, a2, 32
        call0   fs_alloc
        bltz    a2, 33f
        movi    a3, FS_ALLOC
        addx4   a3, a10, a3
        s32i    a2, a3, 0
        addi    a10, a10, 1
        j       32b
33:     movi    a2, FS_SNAP             # brak miejsca: wycofaj, odśmieć, jeszcze raz
        movi    a3, FS_USED
        movi    a4, 32
34:     l32i    a5, a2, 0
        s32i    a5, a3, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 34b
        call0   fs_gc
        bnez    a2, 3b
        j       90f
4:      l32i    a11, a1, 20             # części od końca: k = n-1 .. 0
5:      addi    a11, a11, -1
        bltz    a11, 7f
        l32i    a2, a1, 44              # dane
        mov     a3, a11
        call0   fs_chunk
        s32i    a2, a1, 36
        beqz    a2, 6f
        mov     a5, a2
        movi    a4, FS_DATA
        mull    a4, a4, a11
        l32i    a3, a1, 40
        add     a4, a4, a3
        movi    a3, FS_ALLOC
        addx4   a3, a11, a3
        l32i    a3, a3, 0
        addi    a3, a3, 32
        call0   fs_fwrite
6:      movi    a4, FS_HB               # nagłówek rekordu
        movi    a2, FS3_MAGIC
        s32i    a2, a4, 0
        l32i    a2, a1, 44              # długość części (dokładna)
        movi    a3, FS_DATA
        mull    a3, a3, a11
        sub     a2, a2, a3
        movi    a3, FS_DATA
        bge     a3, a2, 61f
        mov     a2, a3
61:     extui   a2, a2, 0, 16
        slli    a3, a11, 16
        or      a2, a2, a3
        l32i    a3, a1, 20
        slli    a3, a3, 24
        or      a2, a2, a3
        s32i    a2, a4, 4
        l32i    a2, a1, 32
        s32i    a2, a4, 8
        movi    a2, -1
        l32i    a3, a1, 40              # skompresowany: bit 7 stanu = 0
        movi    a5, KZ_BUF
        bne     a3, a5, 63f
        movi    a2, 0xFFFFFF7F
63:     s32i    a2, a4, 12
        movi    a5, 4
62:     l32i    a2, a8, 8
        s32i    a2, a4, 16
        addi    a8, a8, 4
        addi    a4, a4, 4
        addi    a5, a5, -1
        bnez    a5, 62b
        l32i    a8, a1, 16
        movi    a3, FS_ALLOC
        addx4   a3, a11, a3
        l32i    a3, a3, 0
        movi    a4, FS_HB
        movi    a5, 32
        call0   fs_fwrite
        movi    a3, FS_ALLOC            # żywe bajty
        addx4   a3, a11, a3
        l32i    a2, a3, 0
        l32i    a3, a1, 36
        addi    a3, a3, 32
        call0   fs_live_add
        j       5b
7:      l32i    a2, a1, 28              # nowa wersja zatwierdzona: usuń starą
        bltz    a2, 71f
        call0   fs_del
71:     call0   fs_free_ent             # wpis w indeksie
        s32i    a2, a1, 28
        movi    a3, FS_HB               # nagłówek części 0 jest jeszcze w FS_HB
        movi    a4, FS_ALLOC
        l32i    a4, a4, 0
        call0   fs_setent
        l32i    a2, a1, 28
        call0   fs_ent
        l32i    a3, a8, 4
        s32i    a3, a2, 4               # pełna długość
        l32i    a3, a1, 44
        s16i    a3, a2, 26              # bajty na flashu
        l32i    a3, a1, 20
        s8i     a3, a2, 25
        movi    a10, 1                  # położenia dalszych części
72:     l32i    a2, a1, 20
        bgeu    a10, a2, 8f
        l32i    a2, a1, 28
        mov     a3, a10
        call0   fs_loc
        movi    a3, FS_ALLOC
        addx4   a3, a10, a3
        l32i    a3, a3, 0
        s32i    a3, a2, 0
        addi    a10, a10, 1
        j       72b
8:      movi    a2, 0
        j       91f
90:     movi    a2, -1
91:     s32i    a2, a1, 36
        call0   fs_give
        l32i    a2, a1, 36
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 48
        ret

# ─── jednorazowe przeniesienie plików ze starego systemu (v1/v2) ───
fs_import:
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a8, 0
1:      slli    a3, a8, 12              # nagłówek starego sektora -> EDITBUF
        movi    a4, FS_BASE
        add     a3, a3, a4
        movi    a4, EDITBUF
        movi    a5, 32
        call0   fs_fread
        movi    a2, EDITBUF
        l32i    a3, a2, 0
        movi    a4, FS_MAGIC
        bne     a3, a4, 8f              # tylko sektory główne
        l32i    a3, a2, 4
        movi    a4, FS_MAX
        bltu    a4, a3, 8f
        movi    a10, 0                  # część k
2:      movi    a2, EDITBUF
        l32i    a2, a2, 4
        mov     a3, a10
        call0   fs_chunk
        beqz    a2, 7f
        s32i    a2, a1, 12
        mov     a3, a8                  # sektor części k: 0 = główny, dalej z listy [25..27]
        beqz    a10, 3f
        movi    a3, EDITBUF+24          # lista dalszych sektorów [25..27]
        add     a3, a3, a10
        l8ui    a3, a3, 0
3:      slli    a3, a3, 12
        movi    a4, FS_BASE+32
        add     a3, a3, a4
        movi    a4, FS_DATA
        mull    a4, a4, a10
        movi    a5, EDITBUF+32
        add     a4, a4, a5
        l32i    a5, a1, 12
        call0   fs_fread
        addi    a10, a10, 1
        bltui   a10, 4, 2b
7:      movi    a2, EDITBUF             # gotowe: nagłówek jak w buforze zapisu
        movi    a3, FS_MAGIC
        s32i    a3, a2, 0
        movi    a3, 0
        s32i    a3, a2, 24
        s32i    a3, a2, 28
        call0   fs_store
8:      addi    a8, a8, 1
        bltui   a8, FS_N, 1b
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

        .align 4                        # cel call0 z innej sekcji
tok_end0:                               # a2..a3 -> a3 = pierwsze zero (albo a3)
        mov     a4, a2
1:      bgeu    a4, a3, 2f
        l8ui    a5, a4, 0
        beqz    a5, 2f
        addi    a4, a4, 1
        j       1b
2:      mov     a3, a4
        ret

        .align 4                        # cel call0 z innej sekcji
getname:                                # -> a2..a3 nazwa z linii poleceń (a3=a2: brak)
        mov     a7, a0
        call0   skipsp
        mov     a2, a9
1:      l8ui    a4, a9, 0
        movi    a5, 33
        bltu    a4, a5, 2f
        addi    a9, a9, 1
        j       1b
2:      mov     a3, a9
        jx      a7

file_arg:                               # (w ramce ENT) -> a2 = nr pliku; brak: wychodzi z ?
        mov     a6, a0
        call0   getname
        beq     a2, a3, 1f
        s32i    a6, a1, 12
        call0   fs_find
        l32i    a6, a1, 12
        bgez    a2, 2f
1:      movi    a2, s_nofile
        call0   puts
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
2:      jx      a6

fs_count:                               # -> a2 = plików, a3 = bajty żywych rekordów
        movi    a2, 0
        movi    a3, 0
        movi    a4, FSIDX
        movi    a5, FS_NF
        movi    a7, FS_MAGIC
1:      l32i    a6, a4, 0
        bne     a6, a7, 2f
        addi    a2, a2, 1
2:      addi    a4, a4, 32
        addi    a5, a5, -1
        bnez    a5, 1b
        movi    a4, FS_LIVE
        movi    a5, FS_NS
3:      l16ui   a6, a4, 0
        add     a3, a3, a6
        addi    a4, a4, 2
        addi    a5, a5, -1
        bnez    a5, 3b
        ret
fs_freeb:                               # -> a2 = wolne bajty (bez zapasu na odśmiecanie)
        movi    a2, -4096
        movi    a3, 0
1:      movi    a4, FS_FLAG
        add     a4, a4, a3
        l8ui    a4, a4, 0
        bnez    a4, 2f
        movi    a4, FS_LIVE
        addx2   a4, a3, a4
        l16ui   a4, a4, 0
        movi    a5, 4096
        sub     a5, a5, a4
        add     a2, a2, a5
2:      addi    a3, a3, 1
        bltui   a3, FS_NS, 1b
        ret

cmd_ls:                                 # nazwa, rozmiar, [sektory]
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a8, 0
1:      mov     a2, a8
        call0   fs_kind
        bnei    a2, 1, 3f
        mov     a2, a8
        call0   fs_ent
        mov     a10, a2
        addi    a2, a2, 8
        call0   puts
        addi    a2, a10, 8              # wyrównanie do kolumny 16
        mov     a3, a2
        call0   tok_end0x
        sub     a3, a3, a2
2:      bgeui   a3, 16, 21f
        s32i    a3, a1, 12
        movi    a2, ' '
        call0   putc
        l32i    a3, a1, 12
        addi    a3, a3, 1
        j       2b
21:     l32i    a2, a10, 4
        call0   pdec
        l32i    a2, a10, 4              # skompresowany: (bajty na flashu)
        l16ui   a3, a10, 26
        beq     a2, a3, 23f
        movi    a2, s_kzls
        call0   puts
        l16ui   a2, a10, 26
        call0   pdec
        movi    a2, ')'
        call0   putc
23:     mov     a2, a10
        call0   fs_nsec
        beqi    a2, 1, 22f
        s32i    a2, a1, 12
        movi    a2, s_sek1
        call0   puts
        l32i    a2, a1, 12
        call0   pdec
        movi    a2, ']'
        call0   putc
22:     call0   crlf
3:      addi    a8, a8, 1
        movi    a2, FS_NF
        bltu    a8, a2, 1b
        call0   cmd_df
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

tok_end0x:                              # a2 -> a3 = zero kończące napis
        mov     a3, a2
1:      l8ui    a4, a3, 0
        beqz    a4, 2f
        addi    a3, a3, 1
        j       1b
2:      ret

cmd_df:                                 # plików N, zajęte B, wolne KB
        ENT
        call0   fs_count
        s32i    a3, a1, 4
        call0   pdec
        movi    a2, s_df1
        call0   puts
        l32i    a2, a1, 4
        call0   pdec
        movi    a2, s_df2
        call0   puts
        call0   fs_freeb
        srli    a2, a2, 10
        call0   pdec
        movi    a2, s_df3
        call0   puts
        movi    a2, s_df4               # kasowania: max, razem
        call0   puts
        movi    a3, 0
        movi    a4, 0                   # max
        movi    a5, 0                   # razem
1:      movi    a2, FS_ERC
        addx4   a2, a3, a2
        l32i    a2, a2, 0
        add     a5, a5, a2
        bgeu    a4, a2, 2f
        mov     a4, a2
2:      addi    a3, a3, 1
        bltui   a3, FS_NS, 1b
        s32i    a5, a1, 4
        mov     a2, a4
        call0   pdec
        movi    a2, s_df5
        call0   puts
        l32i    a2, a1, 4
        call0   pdec
        movi    a2, FS_RO
        l32i    a2, a2, 0
        beqz    a2, 3f
        movi    a2, s_dfro
        call0   puts
3:      call0   crlf
        LEAVE

cmd_cat:                                # cat plik
        ENT
        s32i    a8, a1, 4
        call0   file_arg
        movi    a3, EDITBUF
        call0   fs_read
        movi    a2, EDITBUF
        l32i    a3, a2, 4
        addi    a8, a2, 32
        add     a3, a8, a3
        s32i    a3, a1, 8
1:      l32i    a3, a1, 8
        bgeu    a8, a3, 2f
        l8ui    a2, a8, 0
        call0   putc
        addi    a8, a8, 1
        j       1b
2:      movi    a2, EDITBUF+32          # bez \n na końcu: dopisz
        beq     a8, a2, 3f
        addi    a2, a8, -1
        l8ui    a2, a2, 0
        beqi    a2, 10, 3f
        call0   crlf
3:      l32i    a8, a1, 4
        LEAVE

cmd_pakuj:                              # pakuj — skompresuj pliki zapisane bez kompresji
        ENT
        s32i    a8, a1, 4
        movi    a8, 0
1:      mov     a2, a8
        call0   fs_kind
        beqz    a2, 3f
        mov     a2, a8
        call0   fs_ent
        l32i    a3, a2, 4
        l16ui   a4, a2, 26
        bne     a3, a4, 3f              # już skompresowany
        bltui   a3, 16, 3f
        addi    a2, a2, 8
        call0   puts
        movi    a2, ' '
        call0   putc
        mov     a2, a8
        movi    a3, EDITBUF
        call0   fs_read
        movi    a2, EDITBUF
        call0   fs_store
        movi    a2, EDITBUF+8           # nowy rozmiar na flashu
        movi    a3, EDITBUF+24
        call0   tok_end0
        call0   fs_find
        bltz    a2, 2f
        call0   fs_ent
        l16ui   a2, a2, 26
        call0   pdec
2:      call0   crlf
3:      addi    a8, a8, 1
        movi    a2, FS_NF
        bltu    a8, a2, 1b
        call0   cmd_df
        l32i    a8, a1, 4
        LEAVE

cmd_rm:                                 # rm plik
        ENT
        call0   file_arg
        call0   fs_del
        LEAVE

cmd_cp:                                 # cp źródło cel
        ENT
        s32i    a8, a1, 4
        call0   cp_do
        l32i    a8, a1, 4
        LEAVE

cmd_mv:                                 # mv stara nowa (= cp + rm)
        ENT
        s32i    a8, a1, 4
        call0   cp_do
        beqz    a2, 1f
        l32i    a2, a1, 8               # nazwa źródła wciąż w linii poleceń
        l32i    a3, a1, 12
        call0   fs_find
        bltz    a2, 1f
        call0   fs_del
1:      l32i    a8, a1, 4
        LEAVE

cp_do:                                  # (wołane z cmd_cp/mv, ich ramka: [8],[12] = nazwa źródła)
        mov     a8, a0                  # -> a2 = 1 skopiowano / 0
        call0   getname
        beq     a2, a3, 9f
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        call0   fs_find
        bltz    a2, 8f
        movi    a3, EDITBUF
        call0   fs_read
        call0   getname                 # nazwa celu
        beq     a2, a3, 9f
        l32i    a4, a1, 8               # ta sama: nic nie rób
        l32i    a5, a1, 12
        sub     a6, a3, a2
        sub     a7, a5, a4
        bne     a6, a7, 1f
        mov     a5, a2
2:      beqz    a6, 9f
        l8ui    a7, a5, 0
        l8ui    a0, a4, 0
        bne     a7, a0, 1f
        addi    a5, a5, 1
        addi    a4, a4, 1
        addi    a6, a6, -1
        j       2b
1:      movi    a4, EDITBUF
        call0   setname
        movi    a2, EDITBUF
        call0   fs_store
        bnez    a2, 7f
        movi    a2, EDITBUF
        l32i    a2, a2, 4
        call0   pdec
        movi    a2, s_bytes
        call0   puts
        movi    a2, 1
        jx      a8
7:      movi    a2, s_nocode
        j       10f
8:      movi    a2, s_nofile
        j       10f
9:      movi    a2, s_what
10:     call0   puts
        movi    a2, 0
        jx      a8

setname:                                # a2..a3 nazwa, a4 bufor: wpisz nazwę (max 15 zn.)
        addi    a5, a4, 8
        movi    a6, 0
        s32i    a6, a5, 0
        s32i    a6, a5, 4
        s32i    a6, a5, 8
        s32i    a6, a5, 12
        movi    a6, FS_NAME
1:      bgeu    a2, a3, 2f
        beqz    a6, 2f
        l8ui    a7, a2, 0
        s8i     a7, a5, 0
        addi    a2, a2, 1
        addi    a5, a5, 1
        addi    a6, a6, -1
        j       1b
2:      ret

        .align 4                        # cel call0 z innej sekcji
mkhdr:                                  # a2..a3 nazwa -> nagłówek EDITBUF (długość 0)
        movi    a4, EDITBUF
mkhdr_b:                                # a2..a3 nazwa, a4 bufor
        movi    a5, FS_MAGIC
        s32i    a5, a4, 0
        movi    a5, 0
        s32i    a5, a4, 4
        s32i    a5, a4, 24
        s32i    a5, a4, 28
        j       setname

cmd_save:                               # save plik — linie do samotnej kropki
        ENT
        s32i    a8, a1, 4
        call0   getname
        beq     a2, a3, 91f
        call0   mkhdr
        movi    a2, s_saveh
        call0   puts
        movi    a8, EDITBUF+32
        call0   collect
        call0   save_editbuf
        l32i    a8, a1, 4
        LEAVE
91:     movi    a2, s_what
        call0   puts
        l32i    a8, a1, 4
        LEAVE

collect:                                # linie do samotnej kropki -> EDITBUF+32.., a8 = koniec
        ENT
        s32i    a8, a1, 4
4:      call0   getline                 # a9 = linia
        l8ui    a2, a9, 0
        movi    a3, '.'
        bne     a2, a3, 5f
        l8ui    a2, a9, 1
        beqz    a2, 7f
5:      l8ui    a2, a9, 0               # dopisz linię + \n
        beqz    a2, 6f
        movi    a3, EDITBUF+32+FS_MAX-1
        bgeu    a8, a3, 6f
        s8i     a2, a8, 0
        addi    a8, a8, 1
        addi    a9, a9, 1
        j       5b
6:      movi    a3, EDITBUF+32+FS_MAX
        bgeu    a8, a3, 4b
        movi    a2, 10
        s8i     a2, a8, 0
        addi    a8, a8, 1
        j       4b
7:      movi    a2, EDITBUF
        addi    a3, a2, 32
        sub     a3, a8, a3
        s32i    a3, a2, 4
        l32i    a8, a1, 4
        LEAVE

save_editbuf:                           # zapisz EDITBUF (nagłówek gotowy), wypisz rozmiar -> a2 = 0 / -1
        ENT
        movi    a2, EDITBUF
        call0   fs_store
        s32i    a2, a1, 4
        bnez    a2, 9f
        movi    a2, EDITBUF
        l32i    a2, a2, 4
        call0   pdec
        movi    a2, s_bytes
        call0   puts
        l32i    a2, a1, 4
        LEAVE
9:      movi    a2, s_nocode
        call0   puts
        l32i    a2, a1, 4
        LEAVE

cmd_rx:                                 # rx plik długość — surowe bajty z UART (tools/put.py)
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        call0   getname
        beq     a2, a3, 9f
        call0   mkhdr
        call0   getnum
        beqz    a3, 9f
        movi    a3, FS_MAX
        bltu    a3, a2, 9f
        movi    a3, EDITBUF
        s32i    a2, a3, 4
        addi    a8, a3, 32
        add     a10, a8, a2
1:      bgeu    a8, a10, 2f
        call0   getc
        s8i     a2, a8, 0
        addi    a8, a8, 1
        j       1b
2:      call0   save_editbuf
        j       10f
9:      movi    a2, s_what
        call0   puts
10:     l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

cmd_tx:                                 # tx plik — "TX n" i n surowych bajtów pliku (tools/get.py)
        ENT
        s32i    a8, a1, 4
        call0   file_arg
        movi    a3, EDITBUF
        call0   fs_read
        movi    a2, s_txh
        call0   puts
        movi    a2, EDITBUF
        l32i    a2, a2, 4
        call0   pdec
        call0   crlf
        movi    a2, EDITBUF
        l32i    a3, a2, 4
        addi    a8, a2, 32
        add     a3, a8, a3
        s32i    a3, a1, 8
1:      l32i    a3, a1, 8
        bgeu    a8, a3, 2f
        l8ui    a2, a8, 0
        call0   uputc
        addi    a8, a8, 1
        j       1b
2:      l32i    a8, a1, 4
        LEAVE

# ─── uruchamianie plików ───────────────────────────────────────────
cmd_run:                                # run plik — program PĘD jako zadanie w tle
        ENT
        call0   file_arg
        call0   run_idx
        j       print_id

run_idx:                                # a2 = nr pliku -> a2 = nr zadania / -1
        ENT                             # kompilacja w shellu (obszar kodu wybranego slotu),
        s32i    a8, a1, 4               # zadanie tylko wykonuje gotowy kod
        s32i    a2, a1, 8
        call0   free_slot
        bltz    a5, 9f
        srli    a8, a5, 4               # a8 = slot
        l32i    a2, a1, 8               # nazwa zadania = nazwa pliku
        call0   fs_ent
        addi    a2, a2, 8
        movi    a3, TNAMES
        addx8   a3, a8, a3
        addx8   a3, a8, a3              # +16*slot
        s32i    a3, a1, 12
        movi    a4, 4
1:      l32i    a5, a2, 0
        s32i    a5, a3, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        l32i    a2, a1, 8               # ponowne uruchomienie: usuń poprzednią wersję
        call0   fs_ent
        addi    a2, a2, 8
        call0   fmark
        l32i    a2, a1, 8
        movi    a3, EDITBUF
        call0   fs_read
        movi    a2, EDITBUF
        l32i    a3, a2, 4
        addi    a2, a2, 32
        add     a3, a2, a3
        movi    a4, TMP_SIZE
        mull    a4, a4, a8
        movi    a5, CODE_TMP
        add     a4, a4, a5
        call0   pd_build
        beqz    a2, 9f
        mov     a4, a2                  # slot wybrany wyżej (kod już w jego obszarze)
        movi    a2, t_go
        l32i    a3, a1, 12
        slli    a5, a8, 4
        rsil    a6, 15
        s32i    a6, a1, 8
        call0   task_init
        l32i    a6, a1, 8
        wsr     a6, PS
        rsync
        mov     a2, a8
        j       10f
9:      movi    a2, -1
10:     l32i    a8, a1, 4
        LEAVE

t_go:                                   # a2 = skompilowany program
        call0   pd_exec
        j       task_exit

cmd_load:                               # load plik — wykonaj program w shellu
        ENT
        call0   file_arg
        call0   load_file
        LEAVE

load_file:                              # a2 = nr pliku: kompiluj i wykonaj w shellu
        ENT
        s32i    a2, a1, 4               # ponowne wczytanie: usuń poprzednią wersję
        call0   fs_ent
        addi    a2, a2, 8
        call0   fmark
        l32i    a2, a1, 4
        movi    a3, EDITBUF
        call0   fs_read
        movi    a2, EDITBUF
        l32i    a3, a2, 4
        addi    a2, a2, 32
        add     a3, a2, a3
        call0   tmp_area
        call0   pd_run
        LEAVE

chain_chk:                              # po poleceniu: program poprosił o następny (chain)?
        ENT                             # (pętla: następny może znów poprosić)
0:      movi    a4, CHAINB
        l8ui    a2, a4, 0
        beqz    a2, 9f
        mov     a2, a4
        addi    a3, a4, 16
        call0   tok_end0
        call0   fs_find
        movi    a4, CHAINB
        movi    a3, 0
        s8i     a3, a4, 0
        bltz    a2, 8f
        s32i    a2, a1, 4
        call0   cmd_new                 # nowy program: czysty słownik
        l32i    a2, a1, 4
        call0   load_file
        j       0b
8:      movi    a2, s_nofile
        call0   puts
9:      LEAVE

cmd_run1:                               # run1 plik — program PĘD na rdzeniu 1
        ENT
        l32i    a2, a12, V_C1JOB
        beqz    a2, 1f
        movi    a2, s_busy
        call0   puts
        LEAVE
1:      call0   file_arg
        movi    a3, EDITBUF
        call0   fs_read
        movi    a2, EDITBUF
        l32i    a3, a2, 4
        addi    a2, a2, 32
        add     a3, a2, a3
        movi    a4, CODE_TMP+7*TMP_SIZE # obszar rdzenia 1
        call0   pd_build
        beqz    a2, 2f
        movi    a3, 0
        s32i    a3, a12, V_C1STOP
        memw
        s32i    a2, a12, V_C1JOB
        memw
2:      LEAVE

cmd_kill1:
        movi    a2, 1
        s32i    a2, a12, V_C1STOP
        memw
        ret

cmd_fmem:                               # fmem adres — 32 bajty z flasha
        ENT
        s32i    a8, a1, 4
        call0   getnum
        mov     a8, a2
        mov     a3, a2
        movi    a4, HDR
        movi    a5, 32
        movi    a2, R_SPIREAD
        call0   romcall
        movi    a2, HDR
        s32i    a2, a1, 8
1:      l32i    a2, a1, 8
        l8ui    a2, a2, 0
        call0   phex2
        l32i    a2, a1, 8
        addi    a2, a2, 1
        s32i    a2, a1, 8
        movi    a3, HDR+16
        bne     a2, a3, 2f
        call0   crlf
2:      movi    a3, HDR+32
        bne     a2, a3, 1b
        call0   crlf
        l32i    a8, a1, 4
        LEAVE

# ─── słowa PĘD-u: pliki z programu ─────────────────────────────────
        .align 4
w_fread:                                # ( bufor napis -- n | -1 ) dane pliku do bufora
        ENT
        s32i    a8, a1, 4
        call0   pd_pop2                 # a2 = bufor, a3 = napis
        s32i    a2, a1, 8
        mov     a2, a3
        call0   tok_end0x
        call0   fs_find
        bltz    a2, 9f
        movi    a3, LIBBUF
        call0   fs_read
        movi    a3, LIBBUF
        l32i    a8, a3, 4
        addi    a3, a3, 32
        l32i    a4, a1, 8
        mov     a5, a8
1:      beqz    a5, 2f
        l8ui    a6, a3, 0
        s8i     a6, a4, 0
        addi    a3, a3, 1
        addi    a4, a4, 1
        addi    a5, a5, -1
        j       1b
2:      mov     a2, a8
9:      l32i    a8, a1, 4
        j       wpush

        .align 4
w_fwrite:                               # ( bufor n napis -- ) zapis pliku
        ENT
        s32i    a8, a1, 4
        call0   pd_pop
        mov     a8, a2                  # napis
        call0   pd_pop2                 # a2 = bufor, a3 = n
        movi    a4, FS_MAX
        bgeu    a3, a4, 9f
        movi    a4, LIBBUF+32
        movi    a5, LIBBUF
        s32i    a3, a1, 8
1:      beqz    a3, 2f
        l8ui    a6, a2, 0
        s8i     a6, a4, 0
        addi    a2, a2, 1
        addi    a4, a4, 1
        addi    a3, a3, -1
        j       1b
2:      mov     a2, a8
        call0   tok_end0x
        movi    a4, LIBBUF
        call0   mkhdr_b
        movi    a2, LIBBUF
        l32i    a3, a1, 8
        s32i    a3, a2, 4
        call0   fs_store
9:      l32i    a8, a1, 4
        LEAVE

        .align 4
w_chain:                                # ( napis -- ) po zakończeniu programu wczytaj plik
        ENT
        call0   pd_pop
        movi    a3, CHAINB
        movi    a4, 15
1:      l8ui    a5, a2, 0
        s8i     a5, a3, 0
        beqz    a5, 2f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a5, 0
        s8i     a5, a3, 0
2:      l32i    a2, a12, V_CUR          # z zadania w tle: obudź shell (Enter do bufora klawiszy)
        beqz    a2, 3f
        movi    a3, KEYBUF
        l32i    a4, a3, 0
        extui   a5, a4, 0, 4
        add     a5, a5, a3
        movi    a6, 13
        s8i     a6, a5, 8
        addi    a4, a4, 1
        s32i    a4, a3, 0
3:      LEAVE

        .align 4
w_fsize:                                # ( napis -- n | -1 ) rozmiar pliku
        ENT
        call0   pd_pop
        call0   tok_end0x
        call0   fs_find
        bltz    a2, 1f
        call0   fs_ent
        l32i    a2, a2, 4
1:      j       wpush

        .align 4
w_sys:  ENT                             # ( -- adres ) 8 komórek przetrwających new/chain
        movi    a2, SYSV
        j       wpush

        .align 4
w_fname:                                # ( n -- napis | 0 ) nazwa n-tego pliku (0..)
        ENT
        call0   pd_pop
        mov     a7, a2
        movi    a2, 0
        movi    a4, FSIDX
        movi    a5, FS_NF
1:      l32i    a6, a4, 0
        movi    a3, FS_MAGIC
        bne     a6, a3, 2f
        beqz    a7, 3f
        addi    a7, a7, -1
2:      addi    a4, a4, 32
        addi    a5, a5, -1
        bnez    a5, 1b
        j       wpush
3:      addi    a2, a4, 8
        j       wpush

        .align 4
w_hold: ENT                             # klatka: czekaj aż OLED pokaże poprzednią, wstrzymaj rdzeń 1
        l32i    a2, a12, V_C1
        beqz    a2, 9f
1:      l32i    a2, a12, V_DIRTY
        l32i    a3, a12, V_DIRTY+4
        or      a2, a2, a3
        beqz    a2, 2f
        call0   relax
        call0   pd_brk
        j       1b
2:      movi    a2, HOLDF
        movi    a3, 1
        s32i    a3, a2, 0
        call0   i2c_grab
9:      LEAVE

        .align 4
w_show: movi    a2, HOLDF               # klatka gotowa: rdzeń 1 może ją wysłać
        movi    a3, 0
        s32i    a3, a2, 0
        j       i2c_free
