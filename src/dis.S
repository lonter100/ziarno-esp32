# ═══ deasembler dla see: rozkazy Xtensa (tabela asemblera) i nibblekod ═══
        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)

# ─── pomocnicze wypisywanie ────────────────────────────────────────
ds_reg:                                 # a2 = nr rejestru: "aN"
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        movi    a2, 'a'
        call0   putc
        l32i    a2, a1, 4
        call0   pdec
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
ds_com:                                 # ", "
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a2, ','
        call0   putc
        movi    a2, ' '
        call0   putc
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
ds_regc:                                # "aN, "
        addi    a1, a1, -16
        s32i    a0, a1, 0
        call0   ds_reg
        call0   ds_com
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
ds_adr:                                 # a2 = adres: 4 cyfry hex (jak w listingu see)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        extui   a2, a2, 0, 16
        movi    a3, 4
        call0   phexn
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
ds_num:                                 # liczba ze znakiem (bez spacji na końcu)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        bgez    a2, 1f
        s32i    a2, a1, 4
        movi    a2, '-'
        call0   putc
        l32i    a2, a1, 4
        neg     a2, a2
1:      call0   pdec
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

# ─── rozkaz 3 B: a2 = kod, a3 = adres -> a2 = 1 wypisany / 0 nieznany ─
        .align 4
dis3:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8               # [8] kod  [12] adres  [16] format  [20] wpis
        s32i    a3, a1, 12
        extui   a4, a2, 0, 4            # l32r at, stała: pokaż wartość (zmienna: nazwa)
        bnei    a4, 1, 5f
        mov     a8, a2
        movi    a2, s_dl32r
        call0   puts
        extui   a2, a8, 4, 4
        call0   ds_regc
        srai    a2, a8, 8               # adres = ((pc + 3) & ~3) + (imm16 ze znakiem jedynkowym) * 4
        movi    a3, -65536
        or      a2, a2, a3
        slli    a2, a2, 2
        l32i    a3, a1, 12
        addi    a3, a3, 3
        movi    a4, -4
        and     a3, a3, a4
        add     a2, a2, a3
        l32i    a2, a2, 0
        call0   name_of
        j       89f
5:      movi    a8, astab
1:      l32i    a4, a8, 8
        beqz    a4, 90f                 # koniec tabeli
        extui   a5, a4, 24, 8           # format
        movi    a6, ds_mask
        addx4   a6, a5, a6
        l32i    a6, a6, 0
        beqz    a6, 2f                  # pseudorozkazy: pomiń
        movi    a7, 0xFFFFFF
        and     a4, a4, a7
        and     a7, a2, a6
        beq     a7, a4, 3f
2:      addi    a8, a8, 12
        j       1b
3:      s32i    a5, a1, 16
        s32i    a8, a1, 20
        bnei    a5, 1, 4f               # or a,b,b = mov a,b
        movi    a6, 0x200000
        bne     a4, a6, 4f
        extui   a6, a2, 8, 4
        extui   a7, a2, 4, 4
        bne     a6, a7, 4f
        movi    a2, s_dmov
        call0   puts
        l32i    a2, a1, 8
        extui   a2, a2, 12, 4
        call0   ds_regc
        l32i    a2, a1, 8
        extui   a2, a2, 8, 4
        call0   ds_reg
        j       89f
4:      mov     a2, a8                  # mnemonik
        call0   puts
        movi    a2, ' '
        call0   putc
        l32i    a5, a1, 16
        movi    a6, ds_jt
        addx4   a6, a5, a6
        l32i    a6, a6, 0
        l32i    a8, a1, 8               # a8 = kod
        jx      a6

df_r3:  extui   a2, a8, 12, 4           # ar, as, at
        call0   ds_regc
df_st:  extui   a2, a8, 8, 4
        call0   ds_regc
        extui   a2, a8, 4, 4
        call0   ds_reg
        j       89f
df_r2t: extui   a2, a8, 12, 4           # ar, at
        call0   ds_regc
        extui   a2, a8, 4, 4
        call0   ds_reg
        j       89f
df_r2s: extui   a2, a8, 12, 4           # ar, as
        call0   ds_regc
df_s:   extui   a2, a8, 8, 4            # as
        call0   ds_reg
        j       89f
df_0:   j       89f
df_ri8: call0   df_ts                   # at, as, s8
        extui   a2, a8, 16, 8
        slli    a2, a2, 24
        srai    a2, a2, 24
        j       88f
df_ri8m: call0  df_ts
        extui   a2, a8, 16, 8
        slli    a2, a2, 24
        srai    a2, a2, 16
        j       88f
df_ls1: call0   df_ts
        extui   a2, a8, 16, 8
        j       88f
df_ls2: call0   df_ts
        extui   a2, a8, 16, 8
        slli    a2, a2, 1
        j       88f
df_ls4: call0   df_ts
        extui   a2, a8, 16, 8
        slli    a2, a2, 2
        j       88f
df_movi: extui  a2, a8, 4, 4            # at, s12
        call0   ds_regc
        extui   a2, a8, 8, 4
        slli    a2, a2, 8
        extui   a3, a8, 16, 8
        or      a2, a2, a3
        slli    a2, a2, 20
        srai    a2, a2, 20
        j       88f
df_slli: call0  df_rs                   # ar, as, 32 - sa
        extui   a2, a8, 20, 1
        slli    a2, a2, 4
        extui   a3, a8, 4, 4
        or      a2, a2, a3
        movi    a3, 32
        sub     a2, a3, a2
        j       88f
df_srli: call0  df_rt                   # ar, at, s
        extui   a2, a8, 8, 4
        j       88f
df_srai: call0  df_rt
        extui   a2, a8, 20, 1
        slli    a2, a2, 4
        extui   a3, a8, 8, 4
        or      a2, a2, a3
        j       88f
df_extui: call0 df_rt                   # ar, at, przes, bity
        extui   a2, a8, 16, 1
        slli    a2, a2, 4
        extui   a3, a8, 8, 4
        or      a2, a2, a3
        call0   ds_num
        call0   ds_com
        extui   a2, a8, 20, 4
        addi    a2, a2, 1
        j       88f
df_br:  extui   a2, a8, 8, 4            # as, at, cel (s8)
        call0   ds_regc
        extui   a2, a8, 4, 4
        call0   ds_regc
        j       df_t8
df_bz:  extui   a2, a8, 8, 4            # as, cel (s12)
        call0   ds_regc
        extui   a2, a8, 12, 12
        slli    a2, a2, 20
        srai    a2, a2, 20
        j       df_tgt
df_bi:  movi    a3, b4const
        j       1f
df_biu: movi    a3, b4constu
1:      s32i    a3, a1, 24
        extui   a2, a8, 8, 4            # as, stała, cel
        call0   ds_regc
        extui   a2, a8, 12, 4
        l32i    a3, a1, 24
        addx4   a2, a2, a3
        l32i    a2, a2, 0
        call0   ds_num
        call0   ds_com
        j       df_t8
df_bb:  extui   a2, a8, 8, 4            # as, bit, cel
        call0   ds_regc
        extui   a2, a8, 12, 1
        slli    a2, a2, 4
        extui   a3, a8, 4, 4
        or      a2, a2, a3
        call0   ds_num
        call0   ds_com
df_t8:  extui   a2, a8, 16, 8
        slli    a2, a2, 24
        srai    a2, a2, 24
df_tgt: l32i    a3, a1, 12              # cel = adres + 4 + przesunięcie
        add     a2, a2, a3
        addi    a2, a2, 4
        call0   ds_adr
        j       89f
df_j:   srai    a2, a8, 6
        slli    a2, a2, 14
        srai    a2, a2, 14
        j       df_tgt
df_call: srai   a2, a8, 6               # cel = (adres & ~3) + 4 + 4*przesunięcie
        slli    a2, a2, 14
        srai    a2, a2, 12
        l32i    a3, a1, 12
        movi    a4, -4
        and     a3, a3, a4
        add     a2, a2, a3
        addi    a2, a2, 4
        call0   name_of
        j       89f
df_sr:  extui   a2, a8, 4, 4            # at, rejestr specjalny
        call0   ds_regc
        extui   a2, a8, 8, 8
        movi    a3, srtab
2:      l32i    a4, a3, 8
        beqz    a4, 3f
        beq     a4, a2, 4f
        addi    a3, a3, 12
        j       2b
4:      mov     a2, a3
        call0   puts
        j       89f
3:      j       88f

df_ts:  addi    a1, a1, -16             # "at, as, "
        s32i    a0, a1, 0
        extui   a2, a8, 4, 4
        call0   ds_regc
        extui   a2, a8, 8, 4
        call0   ds_regc
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
df_rs:  addi    a1, a1, -16             # "ar, as, "
        s32i    a0, a1, 0
        extui   a2, a8, 12, 4
        call0   ds_regc
        extui   a2, a8, 8, 4
        call0   ds_regc
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
df_rt:  addi    a1, a1, -16             # "ar, at, "
        s32i    a0, a1, 0
        extui   a2, a8, 12, 4
        call0   ds_regc
        extui   a2, a8, 4, 4
        call0   ds_regc
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

88:     call0   ds_num                  # liczba na końcu
89:     movi    a2, 1
        j       91f
90:     movi    a2, 0
91:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 32
        ret

# ─── rozkaz 2 B (.n): a2 = kod 16 b, a3 = adres -> a2 = 1 / 0 ─────
        .align 4
dis2:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a3, a1, 12
        mov     a8, a2
        extui   a3, a2, 0, 4
        addi    a3, a3, -8
        bltz    a3, 90b
        bgeui   a3, 6, 90b
        movi    a4, dn_jt
        addx4   a4, a3, a4
        l32i    a4, a4, 0
        jx      a4
dn_l32: movi    a2, s_dl32n             # l32i.n at, as, 4*r
        j       1f
dn_s32: movi    a2, s_ds32n
1:      call0   puts
        call0   df_ts
        extui   a2, a8, 12, 4
        slli    a2, a2, 2
        j       88b
dn_add: movi    a2, s_daddn             # add.n ar, as, at
        call0   puts
        j       df_r3
dn_addi: movi   a2, s_daddin            # addi.n ar, as, (t ? t : -1)
        call0   puts
        call0   df_rs
        extui   a2, a8, 4, 4
        bnez    a2, 88b
        movi    a2, -1
        j       88b
dn_c:   bbsi    a8, 7, 2f               # movi.n / beqz.n / bnez.n
        movi    a2, s_dmovin            # movi.n as, imm7 (-32..95)
        call0   puts
        extui   a2, a8, 8, 4
        call0   ds_regc
        extui   a2, a8, 4, 3
        slli    a2, a2, 4
        extui   a3, a8, 12, 4
        or      a2, a2, a3
        movi    a3, 96
        blt     a2, a3, 88b
        addi    a2, a2, -128
        j       88b
2:      movi    a2, s_dbeqzn
        bbci    a8, 6, 3f
        movi    a2, s_dbnezn
3:      call0   puts
        extui   a2, a8, 8, 4
        call0   ds_regc
        extui   a2, a8, 4, 2            # cel = adres + 4 + imm6 (bez znaku)
        slli    a2, a2, 4
        extui   a3, a8, 12, 4
        or      a2, a2, a3
        j       df_tgt
dn_d:   extui   a3, a8, 12, 4
        bnez    a3, 4f
        movi    a2, s_dmovn             # mov.n at, as
        call0   puts
        extui   a2, a8, 4, 4
        call0   ds_regc
        extui   a2, a8, 8, 4
        call0   ds_reg
        j       89b
4:      movi    a4, 15
        bne     a3, a4, 90b
        extui   a3, a8, 4, 4
        movi    a2, s_dretn
        beqz    a3, 5f
        movi    a2, s_dnopn
        bnei    a3, 3, 90b
5:      call0   puts
        j       89b

# ─── listing nibblekodu: a2 = bajtkod ──────────────────────────────
#  rejestry: a8 = pozycja, a11 = 0 / 16 + czekający półbajt (jak interpreter),
#  [8] początek, [12] najdalszy cel skoku
        .align 4
nib_list:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 16
        s32i    a10, a1, 20
        mov     a8, a2
        s32i    a2, a1, 8
        movi    a2, 0
        s32i    a2, a1, 12
        movi    a11, 0
        movi    a10, 0                  # licznik op. w linii
1:      l32i    a3, a1, 8               # zabezpieczenie: najwyżej 4 KB
        sub     a3, a8, a3
        movi    a4, 4096
        bgeu    a3, a4, nx_end
        bnez    a11, 2f                 # granica bajtu: nowa linia z przesunięciem
        beqz    a10, 11f
        call0   crlf
11:     movi    a10, 0
        l32i    a3, a1, 8
        sub     a2, a8, a3
        movi    a3, 4
        call0   phexn
        movi    a2, ' '
        call0   putc
2:      call0   nl_nib
        addi    a10, a10, 1
        movi    a3, 15
        beq     a2, a3, 20f
        movi    a3, 13
        bne     a2, a3, 3f
        call0   nl_nib                  # 13: liczba 0..15
        call0   pdec
        j       9f
3:      movi    a3, nl_names
        addx4   a2, a2, a3
        l32i    a2, a2, 0
        call0   puts
9:      movi    a2, ' '
        call0   putc
        j       1b

20:     movi    a11, 0                  # rozszerzenie: cały następny bajt
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        s32i    a2, a1, 24              # [24] bajt rozszerzenia
        bgeui   a2, 128, 21f
        slli    a2, a2, 4               # słowo użytkownika
        movi    a3, DICT
        add     a2, a2, a3
        call0   puts
        j       9b
21:     movi    a3, 0xB0
        bgeu    a2, a3, 22f
        addi    a2, a2, -0x80           # inltab
        slli    a2, a2, 4
        movi    a3, inltab
        add     a2, a2, a3
        call0   puts
        j       9b
22:     movi    a3, 0xE0
        bgeu    a2, a3, 23f
        addi    a2, a2, -0xB0           # wordtab
        movi    a3, 12
        mull    a2, a2, a3
        movi    a3, wordtab
        add     a2, a2, a3
        call0   puts
        j       9b
23:     addi    a2, a2, -0xE0
        movi    a3, nl_xt
        addx4   a3, a2, a3
        l32i    a3, a3, 0
        jx      a3

nx_lok: movi    a2, s_nlok              # E0/E1 n
        l32i    a3, a1, 24
        bbci    a3, 0, 1f
        movi    a2, s_nlokst
1:      call0   puts
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        call0   pdec
        j       9b
nx_s8op:                                # E2..E8: liczba sklejona z op.
        l32i    a3, a1, 24
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        addi    a4, a3, -0xE3           # and / << / >>: bez znaku
        bltui   a4, 3, 1f
        slli    a2, a2, 24
        srai    a2, a2, 24
1:      call0   ds_num
        movi    a2, ' '
        call0   putc
        l32i    a2, a1, 24
        addi    a2, a2, -0xE2
        movi    a3, nl_s8n
        addx4   a2, a2, a3
        l32i    a2, a2, 0
        call0   puts
        j       9b
nx_dat:                                 # E9..EC: zmienna (+ @ ! +!)
        l8ui    a2, a8, 0
        l8ui    a3, a8, 1
        addi    a8, a8, 2
        slli    a3, a3, 8
        or      a2, a2, a3
        movi    a3, DATA_AREA
        add     a2, a2, a3
        call0   name_of
        l32i    a2, a1, 24
        movi    a3, 0xE9
        beq     a2, a3, 9b
        addi    a2, a2, -0xEA
        movi    a3, nl_dn
        addx4   a2, a2, a3
        l32i    a2, a2, 0
        call0   puts
        j       9b
nx_uc:  l8ui    a2, a8, 0               # ED: słowo nr 128+
        l8ui    a3, a8, 1
        addi    a8, a8, 2
        slli    a3, a3, 8
        or      a2, a2, a3
        slli    a2, a2, 4
        movi    a3, DICT
        add     a2, a2, a3
        call0   puts
        j       9b
nx_bad: movi    a2, s_qq
        call0   puts
        j       9b
nx_l8:  l8ui    a2, a8, 0
        addi    a8, a8, 1
        slli    a2, a2, 24
        srai    a2, a2, 24
        j       31f
nx_l16: l8ui    a2, a8, 0
        l8ui    a3, a8, 1
        addi    a8, a8, 2
        slli    a3, a3, 24
        srai    a3, a3, 16
        or      a2, a2, a3
        j       31f
nx_l32: l8ui    a2, a8, 0
        l8ui    a3, a8, 1
        slli    a3, a3, 8
        or      a2, a2, a3
        l8ui    a3, a8, 2
        slli    a3, a3, 16
        or      a2, a2, a3
        l8ui    a3, a8, 3
        slli    a3, a3, 24
        or      a2, a2, a3
        addi    a8, a8, 4
31:     call0   ds_num
        j       9b
nx_jmp: movi    a2, s_njmp              # F3/F4 skok
        l32i    a3, a1, 24
        movi    a4, 0xF4
        bne     a3, a4, 1f
        movi    a2, s_njz
1:      call0   puts
        j       nl_rel
nx_loop: movi   a2, '['
        call0   putc
        j       9b
nx_endl: movi   a2, ']'
        call0   putc
        j       9b
nx_str: movi    a2, '.'                 # F7 ." tekst"
        call0   putc
        movi    a2, '"'
        call0   putc
        movi    a2, ' '
        call0   putc
        mov     a2, a8
        call0   puts
1:      l8ui    a2, a8, 0
        addi    a8, a8, 1
        bnez    a2, 1b
        movi    a2, '"'
        call0   putc
        j       9b
nx_loc: movi    a2, s_nloc              # F8 n
        call0   puts
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        call0   pdec
        movi    a2, '}'
        call0   putc
        j       9b
nx_exit: movi   a2, s_nexit             # F9 n: koniec słowa, jeśli dalej nie ma celów skoków
        call0   puts
        addi    a8, a8, 1
        l32i    a3, a1, 12
        bltu    a8, a3, 9b
nx_end: call0   crlf
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 16
        l32i    a10, a1, 20
        addi    a1, a1, 32
        ret
nx_jc:  l32i    a2, a1, 24              # FA..FE: skok gdy warunek fałszywy
        addi    a2, a2, -0xFA
        movi    a3, nl_jcn
        addx4   a2, a2, a3
        l32i    a2, a2, 0
        call0   puts
        j       nl_rel
nx_jnei: l8ui   a2, a8, 0               # FF s8 rel16
        addi    a8, a8, 1
        slli    a2, a2, 24
        srai    a2, a2, 24
        call0   ds_num
        movi    a2, s_njnei
        call0   puts
nl_rel: l8ui    a2, a8, 0               # cel = za argumentem + rel16 (względem początku)
        l8ui    a3, a8, 1
        addi    a8, a8, 2
        slli    a3, a3, 24
        srai    a3, a3, 16
        or      a2, a2, a3
        add     a2, a2, a8
        l32i    a3, a1, 12
        maxu    a3, a3, a2
        s32i    a3, a1, 12
        l32i    a3, a1, 8
        sub     a2, a2, a3
        movi    a3, 4
        call0   phexn
        j       9b

nl_nib:                                 # następny półbajt -> a2 (jak NIB)
        bnez    a11, 1f
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        extui   a11, a2, 0, 4
        addi    a11, a11, 16
        srli    a2, a2, 4
        ret
1:      addi    a2, a11, -16
        movi    a11, 0
        ret

        .section .rodata
        .align 4
ds_mask:                                # maska rozpoznania wg formatu asemblera (0 = pomiń)
        .word   0, 0xFF000F, 0xFF0F0F, 0xFF00FF, 0xFFF0FF, 0xFFFFFF, 0x00F00F, 0x00F00F
        .word   0x00F00F, 0x00F00F, 0x00F00F, 0x00F00F, 0xEF000F, 0xFF000F, 0xEF000F, 0x0E000F
        .word   0x00F00F, 0xFF, 0xFF, 0xFF, 0x00E00F, 0x3F, 0x3F, 0xFF000F
        .word   0, 0, 0, 0, 0
ds_jt:  .word   df_0, df_r3, df_r2t, df_r2s, df_s, df_0, df_ri8, df_ri8m
        .word   df_ls1, df_ls2, df_ls4, df_movi, df_slli, df_srli, df_srai, df_extui
        .word   df_br, df_bz, df_bi, df_biu, df_bb, df_j, df_call, df_sr
dn_jt:  .word   dn_l32, dn_s32, dn_add, dn_addi, dn_c, dn_d
nl_names: .word s_n0, s_n1, s_n2, s_n3, s_n4, s_n5, s_n6, s_n7
        .word   s_n8, s_n9, s_n10, s_n11, s_n12, s_n0, s_n14, s_n0
nl_xt:  .word   nx_lok, nx_lok, nx_s8op, nx_s8op, nx_s8op, nx_s8op, nx_s8op, nx_s8op
        .word   nx_s8op, nx_dat, nx_dat, nx_dat, nx_dat, nx_uc, nx_bad, nx_bad
        .word   nx_l8, nx_l16, nx_l32, nx_jmp, nx_jmp, nx_loop, nx_endl, nx_str
        .word   nx_loc, nx_exit, nx_jc, nx_jc, nx_jc, nx_jc, nx_jc, nx_jnei
nl_s8n: .word   s_n5, s_dand, s_dshl, s_dshr, s_dmul, s_n10, s_n11
nl_dn:  .word   s_dat, s_dst, s_dpst
nl_jcn: .word   s_jc0, s_jc1, s_jc2, s_jc3, s_jc4
s_dmov:   .asciz "mov "
s_dl32r:  .asciz "l32r "
s_dl32n:  .asciz "l32i.n "
s_ds32n:  .asciz "s32i.n "
s_daddn:  .asciz "add.n "
s_daddin: .asciz "addi.n "
s_dmovin: .asciz "movi.n "
s_dbeqzn: .asciz "beqz.n "
s_dbnezn: .asciz "bnez.n "
s_dmovn:  .asciz "mov.n "
s_dretn:  .asciz "ret.n"
s_dnopn:  .asciz "nop.n"
s_n0:     .asciz "nop"
s_n1:     .asciz "dup"
s_n2:     .asciz "drop"
s_n3:     .asciz "swap"
s_n4:     .asciz "over"
s_n5:     .asciz "+"
s_n6:     .asciz "-"
s_n7:     .asciz "@"
s_n8:     .asciz "!"
s_n9:     .asciz "c@"
s_n10:    .asciz "="
s_n11:    .asciz "<"
s_n12:    .asciz "i"
s_n14:    .asciz "c!"
s_dand:   .asciz "and"
s_dshl:   .asciz "<<"
s_dshr:   .asciz ">>"
s_dmul:   .asciz "*"
s_dat:    .asciz " @"
s_dst:    .asciz " !"
s_dpst:   .asciz " +!"
s_nlok:   .asciz "lok@ "
s_nlokst: .asciz "lok! "
s_njmp:   .asciz "skok "
s_njz:    .asciz "gdy0 "
s_nloc:   .asciz "loc{ "
s_nexit:  .asciz "exit"
s_jc0:    .asciz "<? nie-> "
s_jc1:    .asciz "=? nie-> "
s_jc2:    .asciz "<>? nie-> "
s_jc3:    .asciz "0=? nie-> "
s_jc4:    .asciz ">? nie-> "
s_njnei:  .asciz " =? nie-> "
s_nbhdr:  .asciz "nibblekod, dane $"
        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)
