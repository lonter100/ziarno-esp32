# ═══ nibblekod: drugi tryb kompilacji PĘD-u  —  n: nazwa ... ; ═════
#  Kod słowa to strumień półbajtów w DRAM (obszar danych), a w IRAM zostaje
#  tylko zastępnik 12 B: mov a3,a0 ; nop.n ; call0 nb_run ; .word bajtkod.
#  Półbajty: 0 nop  1 dup  2 drop  3 swap  4 over  5 +  6 -  7 @  8 !
#            9 c@  10 =  11 <  12 i  13 liczba 0..15 (następny półbajt)
#            14 c!  15 rozszerzenie: reszta bajtu pominięta, dalej cały bajt:
#    00..7F wywołanie słowa użytkownika nr n     80..A7 operacja z inltab
#    B0..DF słowo wbudowane (wordtab)             E0 lok@ off  E1 lok! off
#    E2 +s8  E3 and u8  E4 << u8  E5 >> u8  E6 *s8  E7 =s8  E8 <s8   (liczba sklejona z op.)
#    E9 adres  EA @  EB !  EC +!  (zmienna: 16 b przesunięcia od DATA_AREA)
#    F0 liczba 8 b  F1 16 b  F2 32 b  F3 skok rel16  F4 skok gdy 0 rel16
#    F5 pętla [  F6 koniec ]  F7 ." tekst\0  F8 loc{ n  F9 wyjście (zdejmij n*4 B)
#    skoki gdy fałsz (porównanie sklejone z { until while): FA a>=b  FB a<>b  FC a=b
#    FD x<>0  FE a<=b  FF s8 rel16: x<>s8
#  Skoki względne liczone od końca argumentu; cele zawsze na granicy bajtu.

        .text
        .equ NBTMP,     0x3FFD5400      # bufor kompilacji bajtkodu (4 KB)
        .equ NBTMPE,    0x3FFD6400
        .equ NBV,       0x3FFD5300      # [0] pozycja [4] połówka zajęta [8] suma bajtów
        # optymalizator: [12] liczb czekających [16] starsza [20] nowsza
        #   [24] rodzaj ostatniej op. [28] jej pozycja [32] połówka [36] liczba (=s8)
        .equ NB_NP, 12
        .equ NB_V1, 16
        .equ NB_V2, 20
        .equ NB_K, 24
        .equ NB_LP, 28
        .equ NB_LH, 32
        .equ NB_LV, 36
        .equ NBPRIM,    0x3FFD5200      # adresy wywoływalnych kopii wzorców (40)
        .equ PRIMS_SZ,  1024            # kopie wzorców + ret (IRAM, w obrazie jądra)

# ─── przygotowanie przy starcie: wzorce inltab jako procedury ──────
nb_init:
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 8
        l32i    a2, a12, V_EMIT
        s32i    a2, a1, 12
        movi    a2, nb_prims
        s32i    a2, a12, V_EMIT
        movi    a2, nb_prims+PRIMS_SZ
        s32i    a2, a12, V_ELIM
        movi    a8, inltab
        movi    a11, NBPRIM
1:      l8ui    a2, a8, 0
        beqz    a2, 2f
        l32i    a2, a12, V_EMIT
        s32i    a2, a11, 0
        l32i    a2, a8, 8
        l32i    a3, a8, 12
        call0   emit_tpl
        movi    a2, I_RET
        call0   emit3
        addi    a8, a8, 16
        addi    a11, a11, 4
        j       1b
2:      l32i    a2, a1, 12
        s32i    a2, a12, V_EMIT
        movi    a2, 0
        s32i    a2, a12, V_ELIM
        movi    a2, NBV+8
        movi    a3, 0
        s32i    a3, a2, 0
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 8
        addi    a1, a1, 16
        ret

# ─── interpreter ───────────────────────────────────────────────────
#  a8 = wskaźnik bajtkodu, a11 = 0 albo 16 + oczekujący dolny półbajt
        .macro NIB                      # następny półbajt -> a2
        bnez    a11, .Lb\@
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        extui   a11, a2, 0, 4
        addi    a11, a11, 16
        srli    a2, a2, 4
        j       .Le\@
.Lb\@:  addi    a2, a11, -16
        movi    a11, 0
.Le\@:
        .endm
        .macro NEXT                     # wątek: rozkaz następnego półbajtu bez skoku do nb_next
        NIB
        movi    a3, nb_tab
        addx4   a3, a2, a3
        l32i    a3, a3, 0
        jx      a3
        .endm
        .macro NPUSH r
        s32i    \r, a10, 0
        addi    a10, a10, 4
        .endm
        .macro NPOP r
        addi    a10, a10, -4
        l32i    \r, a10, 0
        .endm

        .align 4
nb_run:                                 # zastępnik: mov a3,a0 ; call0 nb_run ; .word bajtkod
        addi    a1, a1, -16             # a3 = powrót, a0 -> .word
        s32i    a3, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 8
        l32i    a8, a0, 0
        movi    a11, 0
        call0   pd_chk                  # stosy w normie?
nb_next:
        NIB
        movi    a3, nb_tab
        addx4   a3, a2, a3
        l32i    a3, a3, 0
        jx      a3

nb_dup: addi    a3, a10, -4
        l32i    a2, a3, 0
        NPUSH   a2
        NEXT
nb_drop:
        addi    a10, a10, -4
        NEXT
nb_swap:
        addi    a3, a10, -8
        l32i    a2, a3, 0
        l32i    a4, a3, 4
        s32i    a4, a3, 0
        s32i    a2, a3, 4
        NEXT
nb_over:
        addi    a3, a10, -8
        l32i    a2, a3, 0
        NPUSH   a2
        NEXT
nb_add: NPOP    a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        add     a2, a2, a3
        s32i    a2, a4, 0
        NEXT
nb_sub: NPOP    a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        sub     a2, a2, a3
        s32i    a2, a4, 0
        NEXT
nb_at:  addi    a4, a10, -4
        l32i    a2, a4, 0
        l32i    a2, a2, 0
        s32i    a2, a4, 0
        NEXT
nb_st:  addi    a10, a10, -8            # ( v adres -- )
        l32i    a2, a10, 0
        l32i    a3, a10, 4
        s32i    a2, a3, 0
        NEXT
nb_cat: addi    a4, a10, -4
        l32i    a2, a4, 0
        movi    a3, 0x40000000          # IRAM: tylko słowami — wzorzec c@
        bgeu    a2, a3, 1f
        l8ui    a2, a2, 0
        s32i    a2, a4, 0
        NEXT
1:      movi    a2, 29                  # indeks "c@" w inltab
        j       nb_prim
nb_cst: addi    a10, a10, -8            # ( v adres -- )
        l32i    a2, a10, 0
        l32i    a3, a10, 4
        s8i     a2, a3, 0
        NEXT
nb_eq:  NPOP    a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        sub     a5, a2, a3
        movi    a2, 1
        movi    a6, 0
        movnez  a2, a6, a5
        s32i    a2, a4, 0
        NEXT
nb_lt:  NPOP    a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        movi    a5, 1
        blt     a2, a3, 1f
        movi    a5, 0
1:      s32i    a5, a4, 0
        NEXT
nb_i:   l32i    a2, a1, 4
        NPUSH   a2
        NEXT
nb_lit4:
        NIB
        NPUSH   a2
        NEXT

nb_esc: movi    a11, 0                  # reszta bajtu pominięta
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        movi    a3, nb_etab             # bajt -> obsługa (jedna tablica 256 wpisów)
        addx4   a3, a2, a3
        l32i    a3, a3, 0
        jx      a3
nb_euw: slli    a2, a2, 4               # 00..7F słowo użytkownika (kod z wpisu słownika)
        movi    a3, DICT+8
        add     a2, a2, a3
        l32i    a2, a2, 0
        callx0  a2
        NEXT
nb_epr: addi    a2, a2, -0x80           # 80..AF operacja z inltab (kopia wzorca)
nb_prim:                                # a2 = indeks w inltab
        movi    a3, NBPRIM
        addx4   a3, a2, a3
        l32i    a3, a3, 0
        callx0  a3
        NEXT
nb_ebi: addi    a2, a2, -0xB0           # B0..DF słowo wbudowane: wordtab + k*12 + 8
        movi    a3, 12
        mull    a2, a2, a3
        movi    a3, wordtab+8
        add     a2, a2, a3
        l32i    a2, a2, 0
        callx0  a2
        NEXT

# najczęstsze operacje inltab wprost (bez wywołania kopii wzorca)
        .macro NBOPB lab, op            # ( a b -- a op b )
\lab:  addi    a10, a10, -4
        addi    a4, a10, -4
        l32i    a3, a10, 0
        l32i    a2, a4, 0
        \op     a2, a2, a3
        s32i    a2, a4, 0
        NEXT
        .endm
        .macro NBOPU lab, op, k         # ( a -- a op k )
\lab:  addi    a4, a10, -4
        l32i    a2, a4, 0
        \op     a2, a2, \k
        s32i    a2, a4, 0
        NEXT
        .endm
        NBOPB   nb_pand, and
        NBOPB   nb_por, or
        NBOPB   nb_pxor, xor
        NBOPB   nb_pmul, mull
        NBOPB   nb_padd, add
        NBOPB   nb_psub, sub
        NBOPU   nb_pinc, addi, 1
        NBOPU   nb_pdec, addi, -1
        NBOPU   nb_pm2, slli, 1
        NBOPU   nb_pd2, srai, 1
nb_pne: addi    a10, a10, -4
        addi    a6, a10, -4
        l32i    a3, a10, 0
        l32i    a2, a6, 0
        sub     a4, a2, a3
        movi    a2, 0
        movi    a5, 1
        movnez  a2, a5, a4
        s32i    a2, a6, 0
        NEXT
nb_pgt: addi    a10, a10, -4
        addi    a6, a10, -4
        l32i    a3, a10, 0
        l32i    a2, a6, 0
        movi    a4, 1
        blt     a3, a2, 1f
        movi    a4, 0
1:      s32i    a4, a6, 0
        NEXT
nb_pnot: addi   a6, a10, -4
        l32i    a2, a6, 0
        movi    a4, 0
        movi    a5, 1
        moveqz  a4, a5, a2
        s32i    a4, a6, 0
        NEXT

nb_ucall:                               # ED n16: słowo użytkownika nr n (128+)
        l8ui    a2, a8, 0
        l8ui    a3, a8, 1
        addi    a8, a8, 2
        slli    a3, a3, 8
        or      a2, a2, a3
        slli    a2, a2, 4
        movi    a3, DICT+8
        add     a2, a2, a3
        l32i    a2, a2, 0
        callx0  a2
        NEXT

nb_lget:                                # E0 off: lokalna z a1 + off*4
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        addx4   a2, a2, a1
        l32i    a2, a2, 0
        NPUSH   a2
        NEXT
nb_lset:
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        addx4   a3, a2, a1
        NPOP    a2
        s32i    a2, a3, 0
        NEXT
nb_lit8:
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        slli    a2, a2, 24
        srai    a2, a2, 24
        NPUSH   a2
        NEXT
nb_lit16:
        l8ui    a2, a8, 0
        l8ui    a3, a8, 1
        addi    a8, a8, 2
        slli    a3, a3, 24
        srai    a3, a3, 16
        or      a2, a2, a3
        NPUSH   a2
        NEXT
nb_lit32:
        l8ui    a2, a8, 0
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
        NPUSH   a2
        NEXT
nb_jmp: call0   nb_rel                  # F3 rel16
        add     a8, a8, a2
        NEXT
nb_jz:  call0   nb_rel                  # F4 rel16: skok gdy wierzchołek = 0
        NPOP    a3
        bnez    a3, 1f
        add     a8, a8, a2
1:      j       nb_next
nb_rel: l8ui    a2, a8, 0               # -> a2 = rel16 ze znakiem, a8 za argumentem
        l8ui    a3, a8, 1
        addi    a8, a8, 2
        slli    a3, a3, 24
        srai    a3, a3, 16
        or      a2, a2, a3
        ret
nb_loop:                                # F5: ( n -- ) ramka {n, i, początek ciała}
        NPOP    a2
        addi    a1, a1, -16
        s32i    a2, a1, 0
        movi    a3, 0
        s32i    a3, a1, 4
        s32i    a8, a1, 8
        s32i    a3, a1, 12
        NEXT
nb_endl:                                # F6: i+1; dalej gdy i < n albo n = 0 (bez końca)
        l32i    a2, a1, 4
        addi    a2, a2, 1
        s32i    a2, a1, 4
        l32i    a3, a1, 0
        beqz    a3, 1f
        bgeu    a2, a3, 2f
1:      l32i    a8, a1, 8
        extui   a2, a2, 0, 8
        bnez    a2, nb_next
        call0   pd_brk                  # Ctrl+C / kill1 / stos (co 256 obrotów)
        NEXT
2:      addi    a1, a1, 16
        NEXT
nb_str: mov     a2, a8                  # F7 tekst\0
        call0   puts
1:      l8ui    a2, a8, 0
        addi    a8, a8, 1
        bnez    a2, 1b
        NEXT
nb_loc: l8ui    a4, a8, 0               # F8 n: lokalne ze stosu (ostatnia z wierzchu)
        addi    a8, a8, 1
        slli    a2, a4, 2
        addi    a2, a2, 15
        movi    a3, -16
        and     a2, a2, a3
        sub     a1, a1, a2
1:      beqz    a4, nb_next
        addi    a4, a4, -1
        NPOP    a2
        addx4   a3, a4, a1
        s32i    a2, a3, 0
        j       1b
nb_exit:                                # F9 n: zdejmij n*4 B (pętle, lokalne) i wróć
        l8ui    a2, a8, 0
        addx4   a1, a2, a1
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 8
        addi    a1, a1, 16
        ret
        .macro NS8 r                    # bajt ze znakiem z bajtkodu
        l8ui    \r, a8, 0
        addi    a8, a8, 1
        slli    \r, \r, 24
        srai    \r, \r, 24
        .endm
        .macro NDA r                    # 16 b przesunięcia -> adres w danych (niszczy a4)
        l8ui    \r, a8, 0
        l8ui    a4, a8, 1
        addi    a8, a8, 2
        slli    a4, a4, 8
        or      \r, \r, a4
        movi    a4, DATA_AREA
        add     \r, \r, a4
        .endm
nb_addi:
        NS8     a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        add     a2, a2, a3
        s32i    a2, a4, 0
        NEXT
nb_andi:
        l8ui    a3, a8, 0
        addi    a8, a8, 1
        addi    a4, a10, -4
        l32i    a2, a4, 0
        and     a2, a2, a3
        s32i    a2, a4, 0
        NEXT
nb_shli:
        l8ui    a3, a8, 0
        addi    a8, a8, 1
        addi    a4, a10, -4
        l32i    a2, a4, 0
        ssl     a3
        sll     a2, a2
        s32i    a2, a4, 0
        NEXT
nb_shri:
        l8ui    a3, a8, 0
        addi    a8, a8, 1
        addi    a4, a10, -4
        l32i    a2, a4, 0
        ssr     a3
        sra     a2, a2
        s32i    a2, a4, 0
        NEXT
nb_muli:
        NS8     a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        mull    a2, a2, a3
        s32i    a2, a4, 0
        NEXT
nb_eqi: NS8     a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        sub     a5, a2, a3
        movi    a2, 1
        movi    a6, 0
        movnez  a2, a6, a5
        s32i    a2, a4, 0
        NEXT
nb_lti: NS8     a3
        addi    a4, a10, -4
        l32i    a2, a4, 0
        movi    a5, 1
        blt     a2, a3, 1f
        movi    a5, 0
1:      s32i    a5, a4, 0
        NEXT
nb_dadr:
        NDA     a3
        NPUSH   a3
        NEXT
nb_dat: NDA     a3
        l32i    a2, a3, 0
        NPUSH   a2
        NEXT
nb_dst: NDA     a3
        NPOP    a2
        s32i    a2, a3, 0
        NEXT
nb_dpst:
        NDA     a3
        NPOP    a2
        l32i    a4, a3, 0
        add     a2, a2, a4
        s32i    a2, a3, 0
        NEXT
        .macro NB2                      # rel16 -> a2, a3 = a, a4 = b (zdjęte)
        call0   nb_rel
        addi    a10, a10, -8
        l32i    a3, a10, 0
        l32i    a4, a10, 4
        .endm
nb_jge: NB2                             # skok gdy a >= b
        blt     a3, a4, 1f
        add     a8, a8, a2
1:      j       nb_next
nb_jne: NB2
        beq     a3, a4, 1f
        add     a8, a8, a2
1:      j       nb_next
nb_jeq: NB2
        bne     a3, a4, 1f
        add     a8, a8, a2
1:      j       nb_next
nb_jle: NB2                             # skok gdy a <= b
        blt     a4, a3, 1f
        add     a8, a8, a2
1:      j       nb_next
nb_jnz: call0   nb_rel
        NPOP    a3
        beqz    a3, 1f
        add     a8, a8, a2
1:      j       nb_next
nb_jnei:
        NS8     a5
        call0   nb_rel
        NPOP    a3
        beq     a3, a5, 1f
        add     a8, a8, a2
1:      j       nb_next
nb_bad: movi    a2, s_nbbad
        call0   puts
        j       pd_abort

# ─── kompilator: wywoływany z pd_compile po napotkaniu n: ──────────
#  ramka pd_compile: [4] koniec bieżącego słowa, [8] roboczy; a8 = tekst, a11 = koniec
nbe_nib:                                # a2 = półbajt
        movi    a3, NBV
        l32i    a4, a3, 0
        movi    a5, NBTMPE-8
        bgeu    a4, a5, nb_err_code
        l32i    a5, a3, 4
        bnez    a5, 1f
        slli    a2, a2, 4
        s8i     a2, a4, 0
        movi    a5, 1
        s32i    a5, a3, 4
        ret
1:      l8ui    a5, a4, 0
        movi    a6, 0xF0                # (po cofnięciu może tu leżeć stara op.)
        and     a5, a5, a6
        or      a5, a5, a2
        s8i     a5, a4, 0
        addi    a4, a4, 1
        s32i    a4, a3, 0
        movi    a5, 0
        s32i    a5, a3, 4
        ret
nbe_align:                              # dokończ bajt (dolny półbajt = nop) -> a2 = pozycja
        movi    a3, NBV
        l32i    a2, a3, 0
        l32i    a4, a3, 4
        beqz    a4, 1f
        addi    a2, a2, 1
        s32i    a2, a3, 0
        movi    a4, 0
        s32i    a4, a3, 4
1:      ret
nbe_raw:                                # a2 = bajt (pozycja wyrównana)
        movi    a3, NBV
        l32i    a4, a3, 0
        movi    a5, NBTMPE-8
        bgeu    a4, a5, nb_err_code
        s8i     a2, a4, 0
        addi    a4, a4, 1
        s32i    a4, a3, 0
        ret
nbe_ext:                                # a2 = bajt rozszerzenia
        ENT
        s32i    a2, a1, 4
        movi    a2, 15
        call0   nbe_nib
        call0   nbe_align
        l32i    a2, a1, 4
        call0   nbe_raw
        LEAVE
nbe_ext1:                               # a2 = rozszerzenie, a3 = bajt argumentu
        ENT
        s32i    a3, a1, 8
        call0   nbe_ext
        l32i    a2, a1, 8
        call0   nbe_raw
        LEAVE
nbe_lit:                                # a2 = liczba
        ENT
        s32i    a2, a1, 4
        bltui   a2, 16, 5f
        addi    a3, a2, 128             # -128..127
        movi    a4, 256
        bgeu    a3, a4, 1f
        movi    a2, 0xF0
        l32i    a3, a1, 4
        call0   nbe_ext1
        LEAVE
1:      movi    a4, 32768
        add     a3, a2, a4
        movi    a4, 65536
        bgeu    a3, a4, 2f
        movi    a2, 0xF1
        call0   nbe_ext
        movi    a3, 2
        j       3f
2:      movi    a2, 0xF2
        call0   nbe_ext
        movi    a3, 4
3:      s32i    a3, a1, 8
4:      l32i    a2, a1, 4
        call0   nbe_raw
        l32i    a2, a1, 4
        srai    a2, a2, 8
        s32i    a2, a1, 4
        l32i    a3, a1, 8
        addi    a3, a3, -1
        s32i    a3, a1, 8
        bnez    a3, 4b
        LEAVE
5:      movi    a2, 13                  # 0..15: dwa półbajty
        call0   nbe_nib
        l32i    a2, a1, 4
        call0   nbe_nib
        LEAVE
nbe_br:                                 # a2 = F3/F4 -> a2 = miejsce argumentu (do łatania)
        ENT
        call0   nbe_ext
        call0   nbe_align
        s32i    a2, a1, 4
        movi    a2, 0
        call0   nbe_raw
        movi    a2, 0
        call0   nbe_raw
        l32i    a2, a1, 4
        LEAVE
nbe_patch:                              # a2 = miejsce argumentu, a3 = cel
        addi    a4, a2, 2
        sub     a3, a3, a4
        s8i     a3, a2, 0
        srai    a3, a3, 8
        s8i     a3, a2, 1
        ret
nbe_back:                               # a2 = F3/F4, a3 = cel wstecz
        ENT
        s32i    a3, a1, 8
        call0   nbe_br
        l32i    a3, a1, 8
        call0   nbe_patch
        LEAVE

# ─── optymalizator: liczby czekają, aż wiadomo, co z nimi zrobić ──
nbe_ext2:                               # a2 = rozszerzenie, a3 = 16 b
        ENT
        s32i    a3, a1, 8
        call0   nbe_ext
        l32i    a2, a1, 8
        call0   nbe_raw
        l32i    a2, a1, 8
        srli    a2, a2, 8
        call0   nbe_raw
        LEAVE
nb_isdat:                               # a2 = liczba -> a3 = przesunięcie w danych / -1
        movi    a4, DATA_AREA
        sub     a3, a2, a4
        movi    a4, DATA_END-DATA_AREA
        bltu    a3, a4, 1f
        movi    a3, -1
1:      ret
nbe_elit:                               # liczba do bajtkodu (adres zmiennej krócej)
        ENT
        s32i    a2, a1, 4
        call0   nb_isdat
        bltz    a3, 1f
        movi    a2, 0xE9
        call0   nbe_ext2
        LEAVE
1:      l32i    a2, a1, 4
        call0   nbe_lit
        LEAVE
nbe_pop1:                               # wypisz najstarszą czekającą liczbę
        ENT
        movi    a3, NBV
        l32i    a2, a3, NB_V1
        call0   nbe_elit
        movi    a3, NBV
        l32i    a2, a3, NB_V2
        s32i    a2, a3, NB_V1
        l32i    a2, a3, NB_NP
        addi    a2, a2, -1
        s32i    a2, a3, NB_NP
        LEAVE
nbe_flush:                              # wszystkie czekające liczby -> bajtkod; koniec sklejeń
        ENT
1:      movi    a3, NBV
        l32i    a2, a3, NB_NP
        beqz    a2, 2f
        call0   nbe_pop1
        j       1b
2:      movi    a2, 0
        s32i    a2, a3, NB_K
        LEAVE
nbe_plit:                               # a2 = liczba: odłóż (najwyżej 2 czekają)
        ENT
        s32i    a2, a1, 4
        movi    a3, NBV
        l32i    a4, a3, NB_NP
        bltui   a4, 2, 1f
        call0   nbe_pop1
1:      movi    a3, NBV
        l32i    a4, a3, NB_NP
        addx4   a5, a4, a3
        l32i    a2, a1, 4
        s32i    a2, a5, NB_V1
        addi    a4, a4, 1
        s32i    a4, a3, NB_NP
        movi    a2, 0                   # ostatnia op. już nie sąsiaduje z kolejną
        s32i    a2, a3, NB_K
        LEAVE
nbe_mark:                               # zapamiętaj początek następnej op. (do cofnięcia)
        movi    a3, NBV
        l32i    a2, a3, 0
        s32i    a2, a3, NB_LP
        l32i    a2, a3, 4
        s32i    a2, a3, NB_LH
        movi    a2, 0
        s32i    a2, a3, NB_K
        ret
nbe_undo:                               # cofnij ostatnią op.
        movi    a3, NBV
        l32i    a2, a3, NB_LP
        s32i    a2, a3, 0
        l32i    a2, a3, NB_LH
        s32i    a2, a3, 4
        movi    a2, 0
        s32i    a2, a3, NB_K
        ret
nbe_cond:                               # skok "gdy fałsz" dla { until while -> a2 = miejsce rel16
        ENT
        movi    a3, NBV
        l32i    a2, a3, NB_NP
        beqz    a2, 1f
        call0   nbe_flush
1:      movi    a3, NBV
        l32i    a2, a3, NB_K
        l32i    a4, a3, NB_LV
        s32i    a4, a1, 8
        movi    a4, nb_cjt              # rodzaj -> kod skoku
        add     a4, a4, a2
        l8ui    a4, a4, 0
        s32i    a4, a1, 4
2:      movi    a5, 0xF4
        beq     a4, a5, 3f
        call0   nbe_undo
        l32i    a2, a1, 4
        movi    a5, 0xFF
        bne     a2, a5, 3f
        l32i    a3, a1, 8               # FF s8 rel16
        call0   nbe_ext1
        j       4f
3:      l32i    a2, a1, 4
        call0   nbe_ext
4:      call0   nbe_align
        s32i    a2, a1, 4
        movi    a2, 0
        call0   nbe_raw
        movi    a2, 0
        call0   nbe_raw
        movi    a3, NBV
        movi    a2, 0
        s32i    a2, a3, NB_K
        l32i    a2, a1, 4
        LEAVE

nc_op:                                  # a2 = indeks w inltab
        s32i    a2, a1, 8
        movi    a3, NBV
        l32i    a4, a3, NB_NP
        bltui   a4, 2, 20f
        call0   nb_fold2                # dwie liczby: policz od razu?
        bnez    a2, nc_adv
        call0   nbe_pop1
20:     movi    a3, NBV
        l32i    a4, a3, NB_NP
        beqz    a4, 30f
        l32i    a2, a1, 8
        call0   nb_fuse                 # liczba + op.: jedno rozszerzenie?
        bnez    a2, nc_adv
        call0   nbe_flush
30:     movi    a3, NBV                 # dup drop / swap swap: znikają
        l32i    a4, a3, NB_K
        l32i    a2, a1, 8
        movi    a5, 39
        bne     a2, a5, 31f
        bnei    a4, 6, 32f
        call0   nbe_undo
        j       nc_adv
31:     movi    a5, 34
        bne     a2, a5, 32f
        bnei    a4, 7, 32f
        call0   nbe_undo
        j       nc_adv
32:     call0   nbe_mark
        l32i    a2, a1, 8
        movi    a3, nb_inlmap
        add     a3, a3, a2
        l8ui    a3, a3, 0
        beqz    a3, 33f
        mov     a2, a3
        call0   nbe_nib
        j       34f
33:     addi    a2, a2, 0x80
        call0   nbe_ext
34:     l32i    a2, a1, 8               # rodzaj (dla sklejenia ze skokiem)
        movi    a3, nb_kind
        add     a3, a3, a2
        l8ui    a3, a3, 0
        movi    a4, NBV
        s32i    a3, a4, NB_K
        j       nc_adv

nb_fold2:                               # a2 nieważne; [8] = op. -> a2 = 1 policzone
        movi    a3, NBV
        l32i    a5, a3, NB_V1
        l32i    a6, a3, NB_V2
        l32i    a4, a1, 8
        beqz    a4, 1f
        beqi    a4, 1, 2f
        beqi    a4, 2, 3f
        beqi    a4, 5, 4f
        beqi    a4, 6, 5f
        beqi    a4, 7, 6f
        beqi    a4, 10, 7f
        movi    a7, 11
        beq     a4, a7, 8f
        movi    a2, 0
        ret
1:      add     a5, a5, a6
        j       9f
2:      sub     a5, a5, a6
        j       9f
3:      mull    a5, a5, a6
        j       9f
4:      and     a5, a5, a6
        j       9f
5:      or      a5, a5, a6
        j       9f
6:      xor     a5, a5, a6
        j       9f
7:      ssl     a6
        sll     a5, a5
        j       9f
8:      ssr     a6
        sra     a5, a5
9:      s32i    a5, a3, NB_V1
        movi    a2, 1
        s32i    a2, a3, NB_NP
        ret

nb_fuse:                                # a2 = op., jedna liczba czeka -> a2 = 1 sklejone
        ENT
        s32i    a2, a1, 4
        movi    a3, NBV
        l32i    a5, a3, NB_V1
        s32i    a5, a1, 8
        movi    a6, 20                  # jednoargumentowe: policz
        beq     a2, a6, 50f
        movi    a6, 21
        beq     a2, a6, 51f
        movi    a6, 22
        beq     a2, a6, 52f
        movi    a6, 24
        beq     a2, a6, 53f
        movi    a6, 28                  # @ ! +! po adresie zmiennej
        beq     a2, a6, 60f
        movi    a6, 17
        beq     a2, a6, 61f
        movi    a6, 19
        beq     a2, a6, 62f
        beqz    a2, 10f                 # +
        beqi    a2, 1, 11f              # -
        beqi    a2, 2, 12f              # *
        beqi    a2, 5, 13f              # and
        beqi    a2, 10, 14f             # <<
        movi    a6, 11
        beq     a2, a6, 15f             # >>
        beqi    a2, 12, 16f             # =
        movi    a6, 14
        beq     a2, a6, 17f             # <
        j       90f
50:     addi    a5, a5, 1
        j       58f
51:     addi    a5, a5, -1
        j       58f
52:     slli    a5, a5, 1
        j       58f
53:     neg     a5, a5
58:     s32i    a5, a3, NB_V1
        j       91f
60:     movi    a7, 0xEA
        j       63f
61:     movi    a7, 0xEB
        j       63f
62:     movi    a7, 0xEC
63:     s32i    a7, a1, 12
        mov     a2, a5
        call0   nb_isdat
        bltz    a3, 90f
        s32i    a3, a1, 8
        call0   nb_drop1
        l32i    a2, a1, 12
        l32i    a3, a1, 8
        call0   nbe_ext2
        j       91f
11:     neg     a5, a5                  # x k - = x (-k) +
        s32i    a5, a1, 8
10:     beqz    a5, 80f
        movi    a7, 0xE2
        j       70f
12:     beqi    a5, 1, 80f
        movi    a7, 0xE6
        j       70f
13:     movi    a7, 0xE3
        j       72f
14:     movi    a7, 0xE4
        j       71f
15:     movi    a7, 0xE5
71:     beqz    a5, 80f
        movi    a6, 32
        bgeu    a5, a6, 90f
        j       73f
16:     bnez    a5, 18f                 # 0 = -> not (sklejane potem ze skokiem)
        call0   nb_drop1
        call0   nbe_mark
        movi    a2, 0x80+26
        call0   nbe_ext
        movi    a3, NBV
        movi    a2, 5
        s32i    a2, a3, NB_K
        j       91f
18:     movi    a7, 0xE7
        j       70f
17:     movi    a7, 0xE8
70:     addi    a6, a5, 128             # -128..127
        movi    a4, 256
        bgeu    a6, a4, 90f
        j       73f
72:     movi    a6, 256                 # 0..255
        bgeu    a5, a6, 90f
73:     s32i    a7, a1, 12
        call0   nb_drop1
        call0   nbe_mark
        l32i    a2, a1, 12
        l32i    a3, a1, 8
        call0   nbe_ext1
        l32i    a2, a1, 12              # =s8: zapamiętaj dla skoku FF
        movi    a3, 0xE7
        bne     a2, a3, 91f
        movi    a3, NBV
        movi    a2, 8
        s32i    a2, a3, NB_K
        l32i    a2, a1, 8
        s32i    a2, a3, NB_LV
        j       91f
80:     call0   nb_drop1                # 0 + , 1 * , 0 << : nic
91:     movi    a2, 1
        LEAVE
90:     movi    a2, 0
        LEAVE
nb_drop1:                               # zapomnij czekającą liczbę
        movi    a3, NBV
        movi    a2, 0
        s32i    a2, a3, NB_NP
        ret

pc_ndef:                                # n: nazwa ... ;
        l32i    a2, a12, V_INDEF
        bnez    a2, nb_err_nest
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        call0   word_begin              # wpis w słowniku (prolog odrzucony niżej)
        l32i    a2, a12, V_NDEF
        addi    a2, a2, -1
        slli    a2, a2, 4
        movi    a3, DICT+8
        add     a2, a2, a3
        l32i    a2, a2, 0
        s32i    a2, a12, V_EMIT
        movi    a2, 0x203000            # or a3,a0,a0 (mov a3,a0)
        call0   emit3
        movi    a2, 1
        s32i    a2, a12, V_INDEF
        movi    a2, 0
        s32i    a2, a12, V_LOCN
        s32i    a2, a12, V_LOCSZ
        movi    a3, NBV
        movi    a2, NBTMP
        s32i    a2, a3, 0
        movi    a2, 0
        s32i    a2, a3, 4
        s32i    a2, a3, NB_NP
        s32i    a2, a3, NB_K
        movi    a2, ':'
        movi    a3, 0
        call0   ctl_push
nc_adv: l32i    a8, a1, 4
nc_next:
        bgeu    a8, a11, nb_err_nest       # tekst skończył się przed ;
        l8ui    a2, a8, 0
        movi    a3, 33
        bgeu    a2, a3, 1f
        addi    a8, a8, 1
        j       nc_next
1:      s32i    a8, a12, V_TOK
        mov     a2, a8
        mov     a3, a11
        call0   tok_end
        s32i    a2, a1, 4
        mov     a3, a2
        mov     a2, a8
        call0   parse_num
        bnez    a3, 11f
        mov     a2, a8
        l32i    a3, a1, 4
        call0   parse_fix
        beqz    a3, 2f
11:     call0   nbe_plit
        j       nc_adv
2:      l8ui    a2, a8, 0               # ." / s"
        l8ui    a4, a8, 1
        movi    a5, '"'
        bne     a4, a5, 3f
        movi    a4, '.'
        beq     a2, a4, nc_str
        movi    a4, 's'
        beq     a2, a4, nc_sstr
3:      l32i    a3, a1, 4               # jednoznakowe
        sub     a3, a3, a8
        bnei    a3, 1, 4f
        movi    a4, ';'
        beq     a2, a4, nc_end
        movi    a4, '['
        beq     a2, a4, nc_loop
        movi    a4, ']'
        beq     a2, a4, nc_endl
        movi    a4, '{'
        beq     a2, a4, nc_if
        movi    a4, '|'
        beq     a2, a4, nc_else
        movi    a4, '}'
        beq     a2, a4, nc_endif
        movi    a4, '('
        beq     a2, a4, nc_cmt
4:      mov     a2, a8                  # lokalna
        l32i    a3, a1, 4
        call0   loc_find
        bltz    a2, 5f
        s32i    a2, a1, 8
        call0   nbe_flush
        l32i    a3, a1, 8
        srli    a3, a3, 2
        movi    a2, 0xE0
        call0   nbe_ext1
        j       nc_adv
5:      mov     a2, a8                  # konstrukcje
        l32i    a3, a1, 4
        movi    a4, nkwtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, 6f
        l32i    a2, a2, 8
        jx      a2
6:      mov     a2, a8                  # słowo użytkownika: stała albo wywołanie
        l32i    a3, a1, 4
        call0   dict_find
        beqz    a2, 7f
        l8ui    a3, a2, 7
        beqz    a3, 61f
        l32i    a2, a2, 8
        j       11b
61:     movi    a3, DICT
        sub     a2, a2, a3
        srli    a2, a2, 4
        s32i    a2, a1, 8
        call0   nbe_flush
        l32i    a2, a1, 8
        bgeui   a2, 128, 62f
        call0   nbe_ext
        j       nc_adv
62:     mov     a3, a2                  # słowo nr 128+: ED + 16 b
        movi    a2, 0xED
        call0   nbe_ext2
        j       nc_adv
7:      mov     a2, a8                  # operacje (inltab): półbajt albo rozszerzenie
        l32i    a3, a1, 4
        movi    a4, inltab
        movi    a5, 16
        call0   tab_find
        beqz    a2, 8f
        movi    a3, inltab
        sub     a2, a2, a3
        srli    a2, a2, 4               # indeks
        j       nc_op
8:      mov     a2, a8                  # wbudowane (wordtab)
        l32i    a3, a1, 4
        movi    a4, wordtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, nb_pc_unk
        movi    a3, wordtab
        sub     a2, a2, a3
        movi    a3, 12
        quou    a2, a2, a3
        movi    a3, 0x30
        bgeu    a2, a3, nb_pc_unk          # ponad 48 wbudowanych: brak kodu
        addi    a2, a2, 0xB0
        s32i    a2, a1, 8
        call0   nbe_flush
        l32i    a2, a1, 8
        call0   nbe_ext
        j       nc_adv

nc_cmt: l32i    a8, a1, 4               # ( ... )
1:      bgeu    a8, a11, nc_next
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        movi    a3, ')'
        bne     a2, a3, 1b
        s32i    a8, a1, 4
        j       nc_next
nc_str: call0   nbe_flush
        movi    a2, 0xF7                # ." tekst"
        call0   nbe_ext
        addi    a8, a8, 2
        l8ui    a2, a8, 0
        movi    a3, ' '
        bne     a2, a3, 1f
        addi    a8, a8, 1
1:      bgeu    a8, a11, 2f
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        movi    a3, '"'
        beq     a2, a3, 2f
        call0   nbe_raw
        j       1b
2:      movi    a2, 0
        call0   nbe_raw
        s32i    a8, a1, 4
        j       nc_adv
nc_sstr:                                # s" tekst" -> adres napisu w danych
        addi    a8, a8, 2
        l8ui    a2, a8, 0
        movi    a3, ' '
        bne     a2, a3, 1f
        addi    a8, a8, 1
1:      l32i    a4, a12, V_DPTR
        s32i    a4, a1, 8
        movi    a5, DATA_END-8
2:      bgeu    a4, a5, err_code
        bgeu    a8, a11, 3f
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        movi    a3, '"'
        beq     a2, a3, 3f
        s8i     a2, a4, 0
        addi    a4, a4, 1
        j       2b
3:      movi    a2, 0
        s8i     a2, a4, 0
        addi    a4, a4, 4
        movi    a5, -4
        and     a4, a4, a5
        s32i    a4, a12, V_DPTR
        s32i    a8, a1, 4
        l32i    a2, a1, 8
        call0   nbe_plit
        j       nc_adv
nc_loop:                                # [
        call0   nbe_flush
        movi    a2, 0xF5
        call0   nbe_ext
        movi    a2, '['
        movi    a3, 0
        call0   ctl_push
        j       nc_adv
nc_endl:                                # ]
        call0   nbe_flush
        movi    a2, '['
        call0   ctl_pop
        movi    a2, 0xF6
        call0   nbe_ext
        j       nc_adv
nc_if:  call0   nbe_cond                # w {
        mov     a3, a2
        movi    a2, '{'
        call0   ctl_push
        j       nc_adv
nc_else:                                # | (else)
        call0   nbe_flush
        movi    a2, 0xF3
        call0   nbe_br
        s32i    a2, a1, 8
        movi    a2, '{'
        call0   ctl_pop
        s32i    a3, a1, 12
        call0   nbe_align
        mov     a3, a2
        l32i    a2, a1, 12
        call0   nbe_patch
        movi    a2, '{'
        l32i    a3, a1, 8
        call0   ctl_push
        j       nc_adv
nc_endif:                               # }
        call0   nbe_flush
        movi    a2, '{'
        call0   ctl_pop
        s32i    a3, a1, 8
        call0   nbe_align
        mov     a3, a2
        l32i    a2, a1, 8
        call0   nbe_patch
        j       nc_adv
nc_begin:
        call0   nbe_flush
        call0   nbe_align
        mov     a3, a2
        movi    a2, 'B'
        call0   ctl_push
        j       nc_adv
nc_until:
        movi    a2, 'B'
        call0   ctl_pop
        s32i    a3, a1, 8
        call0   nbe_cond
        l32i    a3, a1, 8
        call0   nbe_patch
        j       nc_adv
nc_while:
        call0   nbe_cond
        mov     a3, a2
        movi    a2, 'W'
        call0   ctl_push
        j       nc_adv
nc_repeat:
        call0   nbe_flush
        movi    a2, 'W'
        call0   ctl_pop
        s32i    a3, a1, 8
        movi    a2, 'B'
        call0   ctl_pop
        movi    a2, 0xF3
        call0   nbe_back
        call0   nbe_align
        mov     a3, a2
        l32i    a2, a1, 8
        call0   nbe_patch
        j       nc_adv
nc_exit:                                # zdejmij pętle i lokalne, wróć
        call0   nbe_flush
        call0   loop_depth
        slli    a3, a2, 2
        l32i    a2, a12, V_LOCSZ
        srli    a2, a2, 2
        add     a3, a3, a2
        movi    a2, 0xF9
        call0   nbe_ext1
        j       nc_adv
nc_to:  call0   nbe_flush               # to x
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        call0   loc_find
        bltz    a2, nb_pc_unk
        srli    a3, a2, 2
        movi    a2, 0xE1
        call0   nbe_ext1
        j       nc_adv
nc_loc: l32i    a2, a12, V_LOCN         # loc{ a b } — tylko na początku słowa
        bnez    a2, nb_err_nest
        addi    a3, a10, -8
        l32i    a2, a3, 0
        movi    a4, ':'
        bne     a2, a4, nb_err_nest
1:      l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        beq     a2, a3, nb_err_nest
        sub     a4, a3, a2
        bnei    a4, 1, 2f
        l8ui    a5, a2, 0
        movi    a6, '}'
        beq     a5, a6, 4f
2:      l32i    a5, a12, V_LOCN
        bgeui   a5, 8, nb_err_nest
        slli    a6, a5, 3
        movi    a7, LOCNAMES
        add     a6, a6, a7
        movi    a7, 0
        s32i    a7, a6, 0
        s32i    a7, a6, 4
        movi    a7, 7
3:      bgeu    a2, a3, 31f
        beqz    a7, 31f
        l8ui    a4, a2, 0
        s8i     a4, a6, 0
        addi    a2, a2, 1
        addi    a6, a6, 1
        addi    a7, a7, -1
        j       3b
31:     addi    a5, a5, 1
        s32i    a5, a12, V_LOCN
        j       1b
4:      call0   nbe_flush               # liczby przed loc{ (np. 0 loc{ a b }) do bajtkodu
        l32i    a3, a12, V_LOCN
        beqz    a3, nc_adv
        slli    a2, a3, 2
        addi    a2, a2, 15
        movi    a4, -16
        and     a2, a2, a4
        s32i    a2, a12, V_LOCSZ
        movi    a2, 0xF8
        call0   nbe_ext1
        j       nc_adv
nc_end:                                 # ; — koniec, bajtkod do danych, zastępnik w IRAM
        call0   nbe_flush
        movi    a2, ':'
        call0   ctl_pop
        l32i    a3, a12, V_LOCSZ
        srli    a3, a3, 2
        movi    a2, 0xF9
        call0   nbe_ext1
        call0   nbe_align
        movi    a3, NBTMP
        sub     a4, a2, a3              # długość
        movi    a5, NBV+8               # statystyka: suma bajtkodu
        l32i    a6, a5, 0
        add     a6, a6, a4
        s32i    a6, a5, 0
        l32i    a5, a12, V_DPTR
        add     a6, a5, a4
        addi    a6, a6, 3
        movi    a7, -4
        and     a6, a6, a7
        movi    a7, DATA_END
        bltu    a7, a6, nb_err_code
        s32i    a6, a12, V_DPTR
        s32i    a5, a1, 8
1:      beqz    a4, 2f                  # kopia
        l8ui    a6, a3, 0
        s8i     a6, a5, 0
        addi    a3, a3, 1
        addi    a5, a5, 1
        addi    a4, a4, -1
        j       1b
2:      movi    a2, nb_run
        l32i    a3, a1, 8
        call0   emit_cw
        movi    a2, 0
        s32i    a2, a12, V_LOCN
        s32i    a2, a12, V_LOCSZ
        call0   word_fin
        movi    a2, 0
        s32i    a2, a12, V_INDEF
        j       pc_adv

        .section .ibss, "ax", @nobits   # IRAM bez miejsca w obrazie (wypełniane przy starcie)
        .align 4
nb_prims:
        .space  PRIMS_SZ
        .text

nb_pc_unk: j pc_unk
nb_err_nest: j err_nest
nb_err_code: j err_code

# ─── dane ──────────────────────────────────────────────────────────
        .section .rodata
        .align 4
nb_tab: .word   nb_next, nb_dup, nb_drop, nb_swap, nb_over, nb_add, nb_sub, nb_at
        .word   nb_st, nb_cat, nb_eq, nb_lt, nb_i, nb_lit4, nb_cst, nb_esc
        .text                           # tablica w IRAM (DRAM pełny; l32i z IRAM działa)
        .align 4
nb_etab:                                # bajt rozszerzenia -> obsługa
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw, nb_euw
        .word   nb_padd, nb_psub, nb_pmul, nb_epr, nb_epr, nb_pand, nb_por, nb_pxor
        .word   nb_epr, nb_epr, nb_epr, nb_epr, nb_epr, nb_pne, nb_epr, nb_pgt
        .word   nb_epr, nb_epr, nb_epr, nb_epr, nb_pinc, nb_pdec, nb_pm2, nb_pd2
        .word   nb_epr, nb_epr, nb_pnot, nb_epr, nb_epr, nb_epr, nb_epr, nb_epr
        .word   nb_epr, nb_epr, nb_epr, nb_epr, nb_epr, nb_epr, nb_epr, nb_epr
        .word   nb_epr, nb_epr, nb_epr, nb_epr, nb_epr, nb_epr, nb_epr, nb_epr
        .word   nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi
        .word   nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi
        .word   nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi
        .word   nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi
        .word   nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi
        .word   nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi, nb_ebi
        .word   nb_lget, nb_lset, nb_addi, nb_andi, nb_shli, nb_shri, nb_muli, nb_eqi
        .word   nb_lti, nb_dadr, nb_dat, nb_dst, nb_dpst, nb_ucall, nb_bad, nb_bad
        .word   nb_lit8, nb_lit16, nb_lit32, nb_jmp, nb_jz, nb_loop, nb_endl, nb_str
        .word   nb_loc, nb_exit, nb_jge, nb_jne, nb_jeq, nb_jnz, nb_jle, nb_jnei
        .section .rodata
nb_xtab:                                # E0..FF
        .word   nb_lget, nb_lset, nb_addi, nb_andi, nb_shli, nb_shri, nb_muli, nb_eqi
        .word   nb_lti, nb_dadr, nb_dat, nb_dst, nb_dpst, nb_ucall, nb_bad, nb_bad
        .word   nb_lit8, nb_lit16, nb_lit32, nb_jmp, nb_jz, nb_loop, nb_endl, nb_str
        .word   nb_loc, nb_exit, nb_jge, nb_jne, nb_jeq, nb_jnz, nb_jle, nb_jnei
nkwtab: CMD begin,  nc_begin
        CMD until,  nc_until
        CMD while,  nc_while
        CMD repeat, nc_repeat
        CMD exit,   nc_exit
        CMD else,   nc_else
        CMDS "loc{", nc_loc
        CMD to,     nc_to
        .word   0
nb_inlmap:                              # inltab -> półbajt (0 = przez rozszerzenie)
        .byte   5, 6, 0, 0, 0, 0, 0, 0, 0, 0    # + - * / mod and or xor min max
        .byte   0, 0, 10, 0, 11, 0, 0, 8, 14, 0 # << >> = <> < > f* ! c! +!
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 7, 9    # 1+ 1- 2* 2/ negate abs not 0< @ c@
        .byte   0, 0, 1, 4, 3, 0, 0, 12, 0, 2   # >f f> dup over swap nip rot i j drop
nb_kind:                                # inltab -> rodzaj (1 = 2 < 3 <> 4 > 5 not 6 dup 7 swap)
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   0, 0, 1, 3, 2, 4, 0, 0, 0, 0
        .byte   0, 0, 0, 0, 0, 0, 5, 0, 0, 0
        .byte   0, 0, 6, 0, 7, 0, 0, 0, 0, 0
nb_cjt:                                 # rodzaj -> skok gdy fałsz
        .byte   0xF4, 0xFB, 0xFA, 0xFC, 0xFE, 0xFD, 0xF4, 0xF4, 0xFF
s_nbbad:  .asciz "\n!bajtkod?\n"
        .text
