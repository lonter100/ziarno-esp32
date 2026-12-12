# ═══ PĘD v3: wzorce optymalizatora, debugger, napisy, liczby 16.16 ═══

# ─── wzorce wklejane w kod (niezależne od położenia; a10 = wolne miejsce stosu)
        .macro B2 lab                   # a2 = a, a3 = b, zdejmuje 2
t_\lab: addi    a10, a10, -8
        l32i    a2, a10, 0
        l32i    a3, a10, 4
        .endm
        .macro P1 lab                   # a2 -> stos
        s32i    a2, a10, 0
        addi    a10, a10, 4
e_\lab:
        .endm
        .macro BIN lab, op
        B2      \lab
        \op     a2, a2, a3
        P1      \lab
        .endm
        .macro UN lab                   # a2 = wierzchołek (a3 = jego adres)
t_\lab: addi    a3, a10, -4
        l32i    a2, a3, 0
        .endm
        .macro UE lab
        s32i    a2, a3, 0
e_\lab:
        .endm

t_push: s32i    a2, a10, 0
        addi    a10, a10, 4
e_push:
t_pop:  addi    a10, a10, -4
        l32i    a2, a10, 0
e_pop:
        BIN     add, add
        BIN     sub, sub
        BIN     mul, mull
        BIN     and, and
        BIN     or, or
        BIN     xor, xor
        BIN     min, min
        BIN     max, max
        B2      div
        movi    a4, 0
        beqz    a3, 1f
        quos    a4, a2, a3
1:      mov     a2, a4
        P1      div
        B2      mod
        movi    a4, 0
        beqz    a3, 1f
        rems    a4, a2, a3
1:      mov     a2, a4
        P1      mod
        B2      shl
        ssl     a3
        sll     a2, a2
        P1      shl
        B2      shr
        ssr     a3
        sra     a2, a2
        P1      shr
        B2      eq
        sub     a4, a2, a3
        movi    a2, 1
        movi    a5, 0
        movnez  a2, a5, a4
        P1      eq
        B2      ne
        sub     a4, a2, a3
        movi    a2, 0
        movi    a5, 1
        movnez  a2, a5, a4
        P1      ne
        B2      lt
        movi    a4, 1
        blt     a2, a3, 1f
        movi    a4, 0
1:      mov     a2, a4
        P1      lt
        B2      gt
        movi    a4, 1
        blt     a3, a2, 1f
        movi    a4, 0
1:      mov     a2, a4
        P1      gt
        B2      fmul
        mull    a4, a2, a3
        mulsh   a5, a2, a3
        srli    a4, a4, 16
        slli    a5, a5, 16
        or      a2, a4, a5
        P1      fmul
        B2      st
        s32i    a2, a3, 0
e_st:
        B2      cst
        s8i     a2, a3, 0
e_cst:
        B2      pst
        l32i    a4, a3, 0
        add     a4, a4, a2
        s32i    a4, a3, 0
e_pst:
        UN      inc
        addi    a2, a2, 1
        UE      inc
        UN      dec
        addi    a2, a2, -1
        UE      dec
        UN      mul2
        slli    a2, a2, 1
        UE      mul2
        UN      div2
        srai    a2, a2, 1
        UE      div2
        UN      neg
        neg     a2, a2
        UE      neg
        UN      abs
        abs     a2, a2
        UE      abs
        UN      not
        movi    a4, 0
        movi    a5, 1
        moveqz  a4, a5, a2
        mov     a2, a4
        UE      not
        UN      zlt
        extui   a2, a2, 31, 1
        UE      zlt
        UN      at
        l32i    a2, a2, 0
        UE      at
        UN      cat
        movi    a4, -4
        and     a4, a2, a4
        l32i    a4, a4, 0
        ssa8l   a2
        srl     a2, a4
        extui   a2, a2, 0, 8
        UE      cat
        UN      tof
        slli    a2, a2, 16
        UE      tof
        UN      fro
        srai    a2, a2, 16
        UE      fro
t_dup:  addi    a3, a10, -4
        l32i    a2, a3, 0
        P1      dup
t_over: addi    a3, a10, -8
        l32i    a2, a3, 0
        P1      over
t_swap: addi    a3, a10, -8
        l32i    a2, a3, 0
        l32i    a4, a3, 4
        s32i    a4, a3, 0
        s32i    a2, a3, 4
e_swap:
t_nip:  addi    a3, a10, -8
        l32i    a2, a3, 4
        s32i    a2, a3, 0
        addi    a10, a10, -4
e_nip:
t_rot:  addi    a3, a10, -12
        l32i    a2, a3, 0
        l32i    a4, a3, 4
        l32i    a5, a3, 8
        s32i    a4, a3, 0
        s32i    a5, a3, 4
        s32i    a2, a3, 8
e_rot:
t_i:    l32i    a2, a1, 4
        P1      i
t_j:    l32i    a2, a1, 20
        P1      j
t_drop: addi    a10, a10, -4
e_drop:
t_schk: sub     a3, a10, a9             # za nim call0 stk_chk (pomijany gdy dobrze)
        addi    a3, a3, -STK0
        movi    a4, STKTOP-STK0+1
        bltu    a3, a4, e_schk+3
e_schk:
t_wchk: sub     a3, a10, a9             # wejście do słowa: stos danych i a1 w normie?
        addi    a3, a3, -STK0
        movi    a4, STKTOP-STK0+1
        bgeu    a3, a4, e_wchk
        extui   a2, a1, 0, 11
        movi    a4, 320
        bgeu    a2, a4, e_wchk+3
e_wchk:
t_lb:   extui   a3, a2, 0, 8            # za nim call0 pd_brk (co 256)
        bnez    a3, e_lb+3
e_lb:


# ─── wzorce ze stałą w a3 (liczba sklejona z operacją) ──────────────
        .macro KUN lab                  # a2 = wierzchołek (adres w a5), a3 = stała
t_\lab: addi    a5, a10, -4
        l32i    a2, a5, 0
        .endm
        .macro KUE lab
        s32i    a2, a5, 0
e_\lab:
        .endm
        .macro KOP lab, op
        KUN     k\lab
        \op     a2, a2, a3
        KUE     k\lab
        .endm
        KOP     add, add
        KOP     sub, sub
        KOP     mul, mull
        KOP     and, and
        KOP     or, or
        KOP     xor, xor
        KOP     min, min
        KOP     max, max
        KUN      kshl
        ssl     a3
        sll     a2, a2
        KUE      kshl
        KUN      kshr
        ssr     a3
        sra     a2, a2
        KUE      kshr
        KUN      kdiv
        movi    a4, 0
        beqz    a3, 1f
        quos    a4, a2, a3
1:      mov     a2, a4
        KUE      kdiv
        KUN      kmod
        movi    a4, 0
        beqz    a3, 1f
        rems    a4, a2, a3
1:      mov     a2, a4
        KUE      kmod
        KUN      keq
        sub     a4, a2, a3
        movi    a2, 1
        movi    a6, 0
        movnez  a2, a6, a4
        KUE      keq
        KUN      kne
        sub     a4, a2, a3
        movi    a2, 0
        movi    a6, 1
        movnez  a2, a6, a4
        KUE      kne
        KUN      klt
        movi    a4, 1
        blt     a2, a3, 1f
        movi    a4, 0
1:      mov     a2, a4
        KUE      klt
        KUN      kgt
        movi    a4, 1
        blt     a3, a2, 1f
        movi    a4, 0
1:      mov     a2, a4
        KUE      kgt
t_kat:  l32i    a2, a3, 0               # adres @
        P1      kat
t_kst:  addi    a10, a10, -4            # wartość adres !
        l32i    a2, a10, 0
        s32i    a2, a3, 0
e_kst:
t_kpst: addi    a10, a10, -4            # wartość adres +!
        l32i    a2, a10, 0
        l32i    a4, a3, 0
        add     a4, a4, a2
        s32i    a4, a3, 0
e_kpst:
t_kcst: addi    a10, a10, -4            # bajt adres c!
        l32i    a2, a10, 0
        s8i     a2, a3, 0
e_kcst:
t_kcat: movi    a4, -4                  # adres c@
        and     a4, a3, a4
        l32i    a4, a4, 0
        ssa8l   a3
        srl     a2, a4
        extui   a2, a2, 0, 8
        P1      kcat

# ─── debugger ──────────────────────────────────────────────────────
        .align 4
pd_trc:                                 # call0 pd_trc; .word wpis: nazwa + stos, krok
        addi    a1, a1, -16
        l32i    a2, a0, 0
        addi    a0, a0, 4
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        mov     a8, a2
        movi    a2, '>'
        call0   putc
        mov     a2, a8
        call0   puts
        movi    a2, ' '
        call0   putc
        call0   dot_s
        call0   crlf
        l32i    a2, a12, V_DBG
        bnei    a2, 2, 9f
        call0   getc                    # krok: spacja dalej, c bez kroków, q przerwij
        movi    a3, 'q'
        bne     a2, a3, 1f
        j       pd_abort
1:      movi    a3, 'c'
        bne     a2, a3, 9f
        movi    a2, 1
        s32i    a2, a12, V_DBG
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

dot_s:                                  # wypisz stos: <głębokość> a b c
        ENT
        s32i    a8, a1, 4
        movi    a2, '<'
        call0   putc
        sub     a2, a10, a9
        addi    a2, a2, -STK0
        srai    a2, a2, 2
        call0   pdec
        movi    a2, '>'
        call0   putc
        movi    a2, ' '
        call0   putc
        addi    a8, a9, STK0
1:      bgeu    a8, a10, 2f
        l32i    a2, a8, 0
        call0   pnum
        addi    a8, a8, 4
        j       1b
2:      l32i    a8, a1, 4
        LEAVE

cmd_dbg:                                # dbg 0|1|2 — śledzenie przy kompilacji, 2 = krok
        ENT
        call0   getnum
        s32i    a2, a12, V_DBG
        LEAVE

cmd_new:                                # new — usuń definicje, zmienne, napisy
        mov     a7, a0
        call0   pd_busy
        mov     a0, a7
        beqz    a2, 1f
        movi    a2, s_busy
        j       puts
1:      movi    a2, 0
        s32i    a2, a12, V_NDEF
        movi    a2, CODE_PERM
        s32i    a2, a12, V_CPERM
        movi    a2, DATA_AREA
        s32i    a2, a12, V_DPTR
        ret

# ─── forget i ponowne wczytanie pliku ──────────────────────────────
pd_busy:                                # -> a2 != 0: kod PĘD działa w tle (rdzeń 1 albo zadanie z pliku)
        l32i    a2, a12, V_C1JOB
        bnez    a2, 9f
        movi    a3, 1
        addmi   a4, a12, V_TCB
1:      addi    a4, a4, 16
        l32i    a5, a4, 0               # stan (0 = wolne)
        beqz    a5, 2f
        l32i    a5, a4, 12              # nazwa z TNAMES = zadanie uruchomione z pliku (run)
        movi    a6, TNAMES
        addx8   a6, a3, a6
        addx8   a6, a3, a6
        bne     a5, a6, 2f
        movi    a2, 1
        ret
2:      addi    a3, a3, 1
        bltui   a3, 8, 1b
        movi    a2, 0
9:      ret

forget_to:                              # a2 = nr słowa: usuń je i nowsze, odzyskaj kod i dane
        movi    a3, DMARK
        addx8   a3, a2, a3
        s32i    a2, a12, V_NDEF
        l32i    a4, a3, 0
        s32i    a4, a12, V_CPERM
        l32i    a4, a3, 4
        s32i    a4, a12, V_DPTR
        ret

cmd_forget:                             # forget słowo — usuń słowo i wszystkie nowsze
        ENT
        call0   getname
        beq     a2, a3, 8f
        call0   dict_find
        beqz    a2, 8f
        s32i    a2, a1, 4
        call0   pd_busy
        beqz    a2, 1f
        movi    a2, s_busy
        call0   puts
        LEAVE
1:      l32i    a2, a1, 4
        movi    a3, DICT
        sub     a2, a2, a3
        srli    a2, a2, 4
        l32i    a3, a12, V_NDEF
        sub     a3, a3, a2
        s32i    a3, a1, 8
        call0   forget_to
        l32i    a2, a1, 8
        call0   pdec
        movi    a2, s_fgt
        call0   puts
        LEAVE
8:      movi    a2, s_what
        call0   puts
        LEAVE

        .align 4                        # cel call0 z innej sekcji
fmark:                                  # a2 = nazwa pliku: przed wczytaniem usuń poprzednią wersję
        addi    a1, a1, -32             #   (od znacznika pliku), postaw nowy znacznik
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        mov     a8, a2
        movi    a3, 0                   # skrót nazwy: h*31 + znak
        movi    a4, 16
        mov     a5, a2
1:      l8ui    a6, a5, 0
        beqz    a6, 2f
        slli    a7, a3, 5
        sub     a3, a7, a3
        add     a3, a3, a6
        addi    a5, a5, 1
        addi    a4, a4, -1
        bnez    a4, 1b
2:      s32i    a3, a1, 8
        movi    a4, -1                  # najstarszy znacznik pliku (nazwa od bajtu 1, [12] = skrót)
3:      addi    a4, a4, 1
        l32i    a5, a12, V_NDEF
        bgeu    a4, a5, 5f
        slli    a5, a4, 4
        movi    a6, DICT
        add     a5, a5, a6
        l8ui    a6, a5, 0
        bnei    a6, 1, 3b
        l32i    a6, a5, 12
        bne     a6, a3, 3b
        s32i    a4, a1, 12
        call0   pd_busy
        bnez    a2, 4f
        l32i    a2, a1, 12
        call0   forget_to
        j       5f
4:      movi    a2, s_fbusy
        call0   puts
5:      l32i    a2, a12, V_NDEF         # nowy znacznik (słownik pełny: bez znacznika)
        movi    a3, NDICT-1
        bgeu    a2, a3, 9f
        mov     a2, a8
        mov     a3, a8
        call0   dict_add
        movi    a3, 1
        s8i     a3, a2, 0
        movi    a3, 2
        s8i     a3, a2, 7
        l32i    a3, a1, 8
        s32i    a3, a2, 12
        addi    a4, a2, 1
        movi    a5, 6
6:      l8ui    a3, a8, 0
        beqz    a3, 9f
        s8i     a3, a4, 0
        addi    a8, a8, 1
        addi    a4, a4, 1
        addi    a5, a5, -1
        bnez    a5, 6b
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 32
        ret

        .align 4
rd3:                                    # a2 = adres -> 24-bitowa instrukcja
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        mov     a8, a2
        call0   rdbyte
        s32i    a2, a1, 8
        addi    a2, a8, 1
        call0   rdbyte
        slli    a2, a2, 8
        l32i    a3, a1, 8
        or      a2, a2, a3
        s32i    a2, a1, 8
        addi    a2, a8, 2
        call0   rdbyte
        slli    a2, a2, 16
        l32i    a3, a1, 8
        or      a2, a2, a3
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align 4
tpl_match:                              # a2 = adres, a3 = wpis wzorca -> a2 = długość / 0
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        mov     a8, a2
        l32i    a10, a3, 8
        l32i    a11, a3, 12
        sub     a2, a11, a10
        s32i    a2, a1, 16
1:      bgeu    a10, a11, 3f
        mov     a2, a8
        call0   rdbyte
        s32i    a2, a1, 20
        mov     a2, a10
        call0   rdbyte
        l32i    a3, a1, 20
        bne     a2, a3, 2f
        addi    a8, a8, 1
        addi    a10, a10, 1
        j       1b
2:      movi    a2, 0
        j       4f
3:      l32i    a2, a1, 16
4:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

tab_addr:                               # a2 tabela (12 B), a3 adres -> a2 wpis / 0
1:      l8ui    a4, a2, 0
        beqz    a4, 2f
        l32i    a4, a2, 8
        beq     a4, a3, 3f
        addi    a2, a2, 12
        j       1b
2:      movi    a2, 0
3:      ret

        .align 4
name_of:                                # a2 = adres procedury: wypisz nazwę
        ENT
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        l32i    a8, a12, V_NDEF
1:      beqz    a8, 2f
        addi    a8, a8, -1
        slli    a4, a8, 4
        movi    a5, DICT
        add     a4, a4, a5
        l32i    a5, a4, 8
        bne     a5, a2, 1b
        mov     a2, a4
        j       8f
2:      movi    a2, wordtab
        l32i    a3, a1, 8
        call0   tab_addr
        bnez    a2, 8f
        movi    a2, spectab
        l32i    a3, a1, 8
        call0   tab_addr
        bnez    a2, 8f
        movi    a2, '$'
        call0   putc
        l32i    a2, a1, 8
        call0   phex8
        j       9f
8:      call0   puts
9:      l32i    a8, a1, 4
        LEAVE

cmd_see:                                # see słowo — deasembler skompilowanego kodu
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        call0   getname
        beq     a2, a3, 90f
        call0   dict_find
        beqz    a2, 91f
        l8ui    a3, a2, 7
        beqz    a3, 92f
        s32i    a2, a1, 16
        movi    a2, s_const
        call0   puts
        l32i    a2, a1, 16
        l32i    a2, a2, 8
        call0   pnum
        call0   crlf
        j       99f
92:     l32i    a8, a2, 8
        l32i    a3, a8, 0               # nibblekod: zastępnik mov a3,a0 ; nop.n ; call0 nb_run ; .word
        movi    a4, 0xFFFFFF
        and     a3, a3, a4
        movi    a4, 0x203000
        bne     a3, a4, 93f
        movi    a2, s_nbhdr
        call0   puts
        l32i    a2, a8, 8
        call0   phex8
        call0   crlf
        l32i    a2, a8, 8
        call0   nib_list
        j       99f
93:
        movi    a3, DICT
        sub     a4, a2, a3
        srli    a4, a4, 4
        addi    a4, a4, 1
        l32i    a11, a2, 12             # koniec kodu słowa
1:      bgeu    a8, a11, 99f
        extui   a2, a8, 0, 16
        movi    a3, 4
        call0   phexn
        movi    a2, ' '
        call0   putc
        call0   see_one
        call0   crlf
        j       1b
90:     movi    a2, s_what
        call0   puts
        j       99f
91:     movi    a2, s_builtin
        call0   puts
99:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

        .section .vgap, "ax"           # luka przed wektorami wyjątków
see_one:                                # a8 = adres: wypisz jedną pozycję, przesuń a8
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a10, schktab            # 1. kontrole stosu (wzorzec + call0) jako całość
0:      mov     a2, a8
        mov     a3, a10
        call0   tpl_match
        bnez    a2, 7f
        addi    a10, a10, 16
        movi    a3, hidtab
        bltu    a10, a3, 0b
        j       1f                      # 2. wzorce optymalizatora (a10 = hidtab)
7:      addi    a8, a8, 3
        j       2f
1:      l8ui    a2, a10, 0
        beqz    a2, 3f
        mov     a2, a8
        mov     a3, a10
        call0   tpl_match
        bnez    a2, 2f
        addi    a10, a10, 16
        j       1b
2:      add     a8, a8, a2
        mov     a2, a10
        call0   puts
        j       99f
3:      mov     a2, a8                  # 2. instrukcja wąska (2 B)
        call0   rdbyte
        extui   a3, a2, 0, 4
        bltui   a3, 8, 4f
        mov     a2, a8
        call0   rd3
        extui   a2, a2, 0, 16
        mov     a3, a8
        call0   dis2
        beqz    a2, 5f
        addi    a8, a8, 2
        j       99f
5:      movi    a2, s_qq
        call0   puts
        mov     a2, a8
        call0   rd3
        extui   a2, a2, 0, 16
        movi    a3, 4
        call0   phexn
        addi    a8, a8, 2
        j       99f
4:      mov     a2, a8                  # 3. instrukcja 3 B
        call0   rd3
        s32i    a2, a1, 4
        extui   a3, a2, 0, 6
        bnei    a3, 5, 20f
        slli    a3, a2, 8               # call0
        srai    a3, a3, 14
        slli    a3, a3, 2
        movi    a4, -4
        and     a4, a8, a4
        addi    a4, a4, 4
        add     a2, a3, a4
        movi    a3, pd_lit
        beq     a2, a3, 11f
        movi    a3, pd_str
        beq     a2, a3, 12f
        movi    a3, pd_trc
        beq     a2, a3, 13f
        call0   name_of
        addi    a8, a8, 3
        j       99f
11:     addi    a2, a8, 3               # duża liczba
        l32i    a2, a2, 0
        call0   pnum
        addi    a8, a8, 7
        j       99f
12:     movi    a2, '.'                 # ." tekst"
        call0   putc
        movi    a2, '"'
        call0   putc
        addi    a8, a8, 3
121:    mov     a2, a8
        call0   rdbyte
        addi    a8, a8, 1
        beqz    a2, 122f
        call0   putc
        j       121b
122:    movi    a2, '"'
        call0   putc
        j       99f
13:     movi    a2, s_trcn
        call0   puts
        addi    a2, a8, 3
        l32i    a2, a2, 0
        call0   puts
        addi    a8, a8, 7
        j       99f
20:     bnei    a3, 6, 30f              # j
        movi    a2, s_jmp
        call0   puts
        l32i    a2, a1, 4
        slli    a2, a2, 8
        srai    a2, a2, 14
        add     a2, a2, a8
        addi    a2, a2, 4
        s32i    a2, a1, 8
        extui   a2, a2, 0, 16           # przeskok nad stałą (do 8 B danych): pomiń dane
        movi    a3, 4
        call0   phexn
        l32i    a2, a1, 8
        sub     a3, a2, a8
        addi    a8, a8, 3
        bltui   a3, 4, 99f
        bgeui   a3, 12, 99f
        mov     a8, a2
        j       99f
21:     extui   a2, a2, 0, 16
        movi    a3, 4
        call0   phexn
        addi    a8, a8, 3
        j       99f
30:     l32i    a2, a1, 4               # beqz / bnez
        extui   a3, a2, 0, 8
        movi    a5, s_bz
        movi    a4, 0x16
        beq     a3, a4, 31f
        movi    a5, s_bnz
        movi    a4, 0x56
        bne     a3, a4, 40f
31:     mov     a2, a5
        call0   puts
        l32i    a2, a1, 4
        slli    a2, a2, 8
        srai    a2, a2, 20
        add     a2, a2, a8
        addi    a2, a2, 4
        j       21b
40:     movi    a3, 0xF0FF              # movi a2, n (+ push = liczba)
        and     a3, a2, a3
        movi    a4, 0xA022
        bne     a3, a4, 50f
        extui   a3, a2, 8, 4
        slli    a3, a3, 8
        extui   a4, a2, 16, 8
        or      a3, a3, a4
        slli    a3, a3, 20
        srai    a3, a3, 20
        s32i    a3, a1, 8
        addi    a2, a8, 3
        movi    a3, hidtab
        call0   tpl_match
        beqz    a2, 41f
        add     a8, a8, a2
        l32i    a2, a1, 8
        call0   pnum
        addi    a8, a8, 3
        j       99f
41:     movi    a2, s_movi
        call0   puts
        l32i    a2, a1, 8
        call0   pnum
        addi    a8, a8, 3
        j       99f
50:     extui   a3, a2, 0, 16           # addi a1 / l32i,s32i a2,a1 / ret / prolog
        movi    a5, s_a1
        movi    a4, 0xC112
        beq     a3, a4, 51f
        movi    a5, s_a1at
        movi    a4, 0x2122
        beq     a3, a4, 52f
        movi    a5, s_a1st
        movi    a4, 0x6122
        beq     a3, a4, 52f
        movi    a5, s_retn
        movi    a4, 0x80
        beq     a2, a4, 53f
        movi    a5, s_in
        movi    a4, 0x006102
        beq     a2, a4, 53f
        movi    a5, s_out
        movi    a4, 0x002102
        beq     a2, a4, 53f
        mov     a3, a8                  # pełny deasembler (tabela asemblera)
        call0   dis3
        beqz    a2, 54f
        addi    a8, a8, 3
        j       99f
54:     movi    a2, s_qq
        call0   puts
        l32i    a2, a1, 4
        movi    a3, 6
        call0   phexn
        addi    a8, a8, 3
        j       99f
51:     mov     a2, a5
        call0   puts
        l32i    a2, a1, 4
        slli    a2, a2, 8
        srai    a2, a2, 24
        call0   pnum
        addi    a8, a8, 3
        j       99f
52:     mov     a2, a5
        call0   puts
        l32i    a2, a1, 4
        extui   a2, a2, 16, 8
        slli    a2, a2, 2
        call0   pnum
        addi    a8, a8, 3
        j       99f
53:     mov     a2, a5
        call0   puts
        addi    a8, a8, 3
99:     l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .text
cmd_words:                              # lista słów PĘD-u
        ENT
        movi    a2, inltab
        movi    a3, 16
        call0   print_tab
        movi    a2, kwtab
        movi    a3, 12
        call0   print_tab
        movi    a2, wordtab
        movi    a3, 12
        call0   print_tab
        call0   crlf
        movi    a2, DICT                # definicje użytkownika (bez znaczników plików)
        l32i    a3, a12, V_NDEF
        slli    a3, a3, 4
        add     a3, a2, a3
        s32i    a3, a1, 4
1:      l32i    a3, a1, 4
        bgeu    a2, a3, 2f
        s32i    a2, a1, 8
        l8ui    a3, a2, 0
        beqi    a3, 1, 3f
        call0   puts
        movi    a2, ' '
        call0   putc
3:      l32i    a2, a1, 8
        addi    a2, a2, 16
        j       1b
2:      call0   crlf
        LEAVE

print_tab:                              # a2 tabela, a3 krok
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
1:      l32i    a2, a1, 4
        l8ui    a3, a2, 0
        beqz    a3, 2f
        call0   puts
        movi    a2, ' '
        call0   putc
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        add     a2, a2, a3
        s32i    a2, a1, 4
        j       1b
2:      LEAVE

# ─── nowe słowa ───────────────────────────────────────────────────
        .align 4
w_dots: j       dot_s
        .align 4
w_doth: ENT                             # .h ( n -- ) szesnastkowo
        call0   pd_pop
        call0   phex8
        movi    a2, ' '
        call0   putc
        LEAVE
        .align 4
w_type: ENT                             # type ( adr -- )
        call0   pd_pop
        call0   puts
        LEAVE
        .align 4
w_slen: ENT                             # slen ( adr -- n )
        call0   pd_pop
        call0   strlen
        j       wpush
strlen: mov     a3, a2
1:      l8ui    a4, a3, 0
        beqz    a4, 2f
        addi    a3, a3, 1
        j       1b
2:      sub     a2, a3, a2
        ret
        .align 4
w_seq:  ENT                             # s= ( a b -- 1|0 )
        call0   pd_pop2
1:      l8ui    a4, a2, 0
        l8ui    a5, a3, 0
        bne     a4, a5, 2f
        addi    a2, a2, 1
        addi    a3, a3, 1
        bnez    a4, 1b
        movi    a2, 1
        j       wpush
2:      movi    a2, 0
        j       wpush
        .align 4
w_scat: ENT                             # scat ( src dst -- ) dopisz
        call0   pd_pop2
1:      l8ui    a4, a3, 0
        beqz    a4, 2f
        addi    a3, a3, 1
        j       1b
        .align 4
w_scpy: ENT                             # scpy ( src dst -- )
        call0   pd_pop2
2:      l8ui    a4, a2, 0
        s8i     a4, a3, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        bnez    a4, 2b
        LEAVE
        .align 4
w_num:  ENT                             # num ( adr -- n ) tekst -> liczba (0 gdy zły)
        call0   pd_pop
        s32i    a2, a1, 4
        call0   strlen
        l32i    a3, a1, 4
        add     a3, a3, a2
        s32i    a3, a1, 8
        l32i    a2, a1, 4
        call0   parse_num
        bnez    a3, 1f
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        call0   parse_fix
        bnez    a3, 1f
        movi    a2, 0
1:      j       wpush
        .align 4
w_accept:                               # accept ( bufor max -- n ) linia z klawiatury
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 8
        call0   pd_pop2
        s32i    a2, a1, 12
        mov     a8, a2
        add     a11, a2, a3
        addi    a11, a11, -1
1:      call0   getc
        movi    a3, 13
        beq     a2, a3, 3f
        beqi    a2, 10, 3f
        beqi    a2, 8, 2f
        movi    a3, 127
        beq     a2, a3, 2f
        movi    a3, 32
        bltu    a2, a3, 1b
        bgeu    a8, a11, 1b
        s8i     a2, a8, 0
        addi    a8, a8, 1
        call0   putc
        j       1b
2:      l32i    a3, a1, 12
        beq     a8, a3, 1b
        addi    a8, a8, -1
        movi    a2, 8
        call0   putc
        j       1b
3:      movi    a2, 0
        s8i     a2, a8, 0
        call0   crlf
        l32i    a3, a1, 12
        sub     a2, a8, a3
        call0   pd_push
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 8
        addi    a1, a1, 32
        ret
        .align 4
w_fdiv: ENT                             # f/ ( a b -- a/b ) 16.16
        call0   pd_pop2
        beqz    a3, 3f
        xor     a7, a2, a3
        abs     a2, a2
        abs     a3, a3
        quou    a4, a2, a3
        remu    a5, a2, a3
        movi    a6, 16
1:      slli    a5, a5, 1
        slli    a4, a4, 1
        bltu    a5, a3, 2f
        sub     a5, a5, a3
        addi    a4, a4, 1
2:      addi    a6, a6, -1
        bnez    a6, 1b
        neg     a5, a4
        movltz  a4, a5, a7
        mov     a2, a4
        j       wpush
3:      movi    a2, 0
        j       wpush
        .align 4
w_fdot: ENT                             # f. ( f -- ) np. 3.1415
        call0   pd_pop
        s32i    a8, a1, 4
        bgez    a2, 1f
        s32i    a2, a1, 8
        movi    a2, '-'
        call0   putc
        l32i    a2, a1, 8
        neg     a2, a2
1:      mov     a8, a2
        srli    a2, a2, 16
        call0   pdec
        movi    a2, '.'
        call0   putc
        extui   a2, a8, 0, 16
        movi    a3, 10000
        mull    a2, a2, a3
        srli    a8, a2, 16
        movi    a3, 1000
        s32i    a3, a1, 12
2:      l32i    a3, a1, 12
        quou    a2, a8, a3
        remu    a8, a8, a3
        addi    a2, a2, '0'
        call0   putc
        l32i    a3, a1, 12
        movi    a4, 10
        quou    a3, a3, a4
        s32i    a3, a1, 12
        bnez    a3, 2b
        movi    a2, ' '
        call0   putc
        l32i    a8, a1, 4
        LEAVE
        .align 4
w_cos:  ENT                             # cos ( stopnie -- f )
        call0   pd_pop
        addi    a2, a2, 90
        j       1f
        .align 4
w_sin:  ENT                             # sin ( stopnie -- f )
        call0   pd_pop
1:      movi    a3, 360
        rems    a2, a2, a3
        bgez    a2, 2f
        add     a2, a2, a3
2:      movi    a5, 0
        movi    a3, 180
        blt     a2, a3, 3f
        sub     a2, a2, a3
        movi    a5, 1
3:      movi    a3, 90
        bge     a3, a2, 4f
        movi    a3, 180
        sub     a2, a3, a2
4:      movi    a3, sintab
        addx4   a2, a2, a3
        l32i    a2, a2, 0
        neg     a3, a2
        movnez  a2, a3, a5
        j       wpush
        .align 4
w_sqrt: ENT                             # sqrt ( n -- pierwiastek całkowity )
        call0   pd_pop
        movi    a3, 0
        movi    a4, 1
        slli    a4, a4, 30
1:      beqz    a4, 4f
        bgeu    a2, a4, 2f
        srli    a4, a4, 2
        j       1b
2:      beqz    a4, 4f
        add     a5, a3, a4
        bltu    a2, a5, 3f
        sub     a2, a2, a5
        srli    a3, a3, 1
        add     a3, a3, a4
        srli    a4, a4, 2
        j       2b
3:      srli    a3, a3, 1
        srli    a4, a4, 2
        j       2b
4:      mov     a2, a3
        j       wpush

parse_fix:                              # a2..a3 "12.375" -> a2 = 16.16, a3 = 1 / 0
        addi    a1, a1, -16
        s32i    a8, a1, 0
        movi    a7, 0
        l8ui    a5, a2, 0
        movi    a6, '-'
        bne     a5, a6, 1f
        movi    a7, 1
        addi    a2, a2, 1
1:      s32i    a7, a1, 4
        movi    a4, 0
        mov     a8, a2
2:      bgeu    a2, a3, 9f
        l8ui    a5, a2, 0
        addi    a2, a2, 1
        movi    a6, '.'
        beq     a5, a6, 3f
        addi    a5, a5, -'0'
        bgeui   a5, 10, 9f
        movi    a6, 10
        mull    a4, a4, a6
        add     a4, a4, a5
        j       2b
3:      addi    a6, a2, -1              # cyfry po obu stronach kropki
        beq     a6, a8, 9f
        bgeu    a2, a3, 9f
        movi    a5, 0
        movi    a6, 1
4:      bgeu    a2, a3, 5f
        l8ui    a8, a2, 0
        addi    a2, a2, 1
        addi    a8, a8, -'0'
        bgeui   a8, 10, 9f
        movi    a7, 10000
        bgeu    a6, a7, 4b
        movi    a7, 10
        mull    a5, a5, a7
        add     a5, a5, a8
        mull    a6, a6, a7
        j       4b
5:      slli    a5, a5, 16
        quou    a5, a5, a6
        slli    a4, a4, 16
        add     a4, a4, a5
        l32i    a7, a1, 4
        neg     a5, a4
        movnez  a4, a5, a7
        mov     a2, a4
        movi    a3, 1
        j       10f
9:      movi    a3, 0
10:     l32i    a8, a1, 0
        addi    a1, a1, 16
        ret


# ─── PĘD v0.6: const, case, ', błędy z linią ──────────────────────
        .align 4                        # cel call0 z innej sekcji
err_line:                               # "linia N: " gdy tekst ma wiele linii
        ENT
        s32i    a8, a1, 4
        l32i    a2, a12, V_TXT0
        l32i    a3, a12, V_TXTE
1:      bgeu    a2, a3, 9f              # jest jakiś \n?
        l8ui    a4, a2, 0
        addi    a2, a2, 1
        bnei    a4, 10, 1b
        l32i    a2, a12, V_TXT0
        l32i    a3, a12, V_TOK
        movi    a8, 1
2:      bgeu    a2, a3, 3f
        l8ui    a4, a2, 0
        addi    a2, a2, 1
        bnei    a4, 10, 2b
        addi    a8, a8, 1
        j       2b
3:      l32i    a2, a12, V_UDEPTH       # linia błędu dla vi (nie w bibliotece)
        bnez    a2, 31f
        s32i    a8, a12, V_ERRL
31:     movi    a2, s_linia
        call0   puts
        mov     a2, a8
        call0   pdec
        l32i    a2, a12, V_UDEPTH       # w bibliotece: jej nazwa
        beqz    a2, 5f
        movi    a2, s_w
        call0   puts
        l32i    a8, a12, V_UN0
4:      l32i    a3, a12, V_UN1
        bgeu    a8, a3, 5f
        l8ui    a2, a8, 0
        call0   putc
        addi    a8, a8, 1
        j       4b
5:      movi    a2, ':'
        call0   putc
        movi    a2, ' '
        call0   putc
9:      l32i    a8, a1, 4
        LEAVE

pc_const:                               # const nazwa liczba
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        mov     a2, a3
        call0   next_tok
        s32i    a3, a1, 4
        s32i    a2, a12, V_TOK
        call0   parse_num
        bnez    a3, 1f
        l32i    a2, a12, V_TOK
        l32i    a3, a1, 4
        call0   parse_fix
        beqz    a3, pc_unk
1:      s32i    a2, a12, V_TMPA
        l32i    a2, a1, 8
        l32i    a3, a1, 12
        call0   dict_add
        movi    a3, 1
        s8i     a3, a2, 7
        l32i    a3, a12, V_TMPA
        s32i    a3, a2, 8
        j       pc_adv

pc_tick:                                # ' słowo -> adres kodu na stos
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        s32i    a2, a1, 8
        call0   dict_find
        beqz    a2, 1f
        l32i    a2, a2, 8
        j       2f
1:      l32i    a2, a1, 8
        l32i    a3, a1, 4
        movi    a4, wordtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, pc_unk
        l32i    a2, a2, 8
2:      call0   emit_lit
        j       pc_adv

pc_case:                                # x case  v of ... endof ...  endcase
        movi    a2, 'c'
        movi    a3, 0                   # łańcuch skoków endof
        call0   ctl_push
        j       pc_adv
pc_of:  movi    a2, t_over              # over = { drop
        movi    a3, e_over
        call0   emit_tpl
        movi    a2, t_eq
        movi    a3, e_eq
        call0   emit_tpl
        call0   emit_pop
        movi    a2, I_BNEZ2
        call0   emit3
        movi    a2, 'o'
        l32i    a3, a12, V_EMIT
        call0   ctl_push
        l32i    a2, a12, V_EMIT
        call0   emit_j
        movi    a2, t_drop
        movi    a3, e_drop
        call0   emit_tpl
        j       pc_adv
pc_endof:
        movi    a2, 'o'
        call0   ctl_pop
        s32i    a3, a1, 8
        addi    a4, a10, -8             # pod spodem musi być case
        l32i    a2, a4, 0
        movi    a5, 'c'
        bne     a2, a5, err_nest
        l32i    a2, a4, 4               # skok na poprzednie ogniwo (albo na siebie)
        l32i    a3, a12, V_EMIT
        s32i    a3, a4, 4
        moveqz  a2, a3, a2
        call0   emit_j
        l32i    a3, a1, 8
        call0   patch_j
        j       pc_adv
pc_endcase:
        movi    a2, 'c'
        call0   ctl_pop
        s32i    a3, a1, 8
        movi    a2, t_drop              # bez dopasowania: zdejmij selektor
        movi    a3, e_drop
        call0   emit_tpl
        l32i    a3, a1, 8
1:      beqz    a3, 3f                  # przejdź łańcuch, łatając na "tutaj" (za drop)
        s32i    a3, a1, 8
        mov     a2, a3
        call0   rd3
        slli    a2, a2, 8
        srai    a2, a2, 14
        l32i    a3, a1, 8
        add     a2, a2, a3
        addi    a2, a2, 4
        s32i    a2, a1, 12
        call0   patch_j
        l32i    a2, a1, 12
        l32i    a3, a1, 8
        beq     a2, a3, 3f
        mov     a3, a2
        j       1b
3:      j       pc_adv

        .align 4
w_exec: ENT                             # exec ( adres -- )
        call0   pd_pop
        callx0  a2
        LEAVE
        .align 4
w_seed: ENT                             # seed ( n -- )
        call0   pd_pop
        movi    a3, 1
        moveqz  a2, a3, a2
        s32i    a2, a12, V_RND
        LEAVE
        .align 4
w_us:   ENT                             # us ( -- mikrosekundy od startu )
        call0   us_now
        j       wpush

us_now:                                 # -> a2 = µs (rdzeń 0; rdzeń 1: z ticków)
        rsil    a7, 15
        l32i    a2, a12, V_TICKS
        rsr     a3, PRID
        movi    a4, 0xABAB
        beq     a3, a4, 2f
        rsr     a3, CCOMPARE0
        rsr     a4, CCOUNT
        l32i    a5, a12, V_HZ
        sub     a3, a3, a5
        sub     a4, a4, a3              # cykle od ostatniego ticka
        bltu    a4, a5, 1f
        addi    a2, a2, 1
        sub     a4, a4, a5
1:      movi    a3, 1000
        mull    a2, a2, a3
        mull    a4, a4, a3
        quou    a4, a4, a5
        add     a2, a2, a4
        j       3f
2:      movi    a3, 1000
        mull    a2, a2, a3
3:      wsr     a7, PS
        rsync
        ret

cmd_prof:                               # prof kod — czas wykonania w µs
        addi    a1, a1, -16
        s32i    a0, a1, 0
        mov     a2, a9
        call0   strlen
        add     a3, a9, a2
        mov     a2, a9
        call0   tmp_area
        call0   pd_build
        beqz    a2, 9f
        s32i    a2, a1, 4
        call0   us_now
        s32i    a2, a1, 8
        l32i    a2, a1, 4
        call0   pd_exec
        call0   us_now
        l32i    a3, a1, 8
        sub     a2, a2, a3
        s32i    a2, a1, 8
        l32i    a2, a12, V_CX
        beqz    a2, 1f
        call0   crlf
1:      l32i    a2, a1, 8
        call0   pdec
        movi    a2, s_us
        call0   puts
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

cmd_eco:                                # eco 0|1 — zwalnianie zegaru w bezczynności
        ENT
        call0   getnum
        s32i    a2, a12, V_ECO
        LEAVE

cmd_top:                                # obciążenie, zadania (CPU, stos), pamięć
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a2, s_cpu
        call0   puts
        l32i    a2, a12, V_LOAD
        call0   pdec
        movi    a2, s_c1
        call0   puts
        movi    a2, s_c1oled
        l32i    a3, a12, V_C1JOB
        beqz    a3, 1f
        movi    a2, s_c1job
1:      call0   puts
        movi    a2, s_tophd
        call0   puts
        l32i    a2, a12, V_TICKS        # okno od poprzedniego top
        l32i    a3, a12, V_TOPT
        s32i    a2, a12, V_TOPT
        sub     a2, a2, a3
        movi    a3, 1
        max     a2, a2, a3
        s32i    a2, a1, 12
        movi    a8, 0
2:      addmi   a10, a12, V_TCB
        slli    a2, a8, 4
        add     a10, a10, a2
        l32i    a2, a10, 0
        beqz    a2, 6f
        mov     a2, a8
        call0   pdec
        movi    a2, ' '
        call0   putc
        l32i    a2, a10, 12
        call0   puts
        movi    a2, ' '
        call0   putc
        addx4   a3, a8, a12             # CPU % w oknie
        l32i    a2, a3, V_TCPU
        movi    a4, TOPLAST
        addx4   a4, a8, a4
        l32i    a5, a4, 0
        s32i    a2, a4, 0
        sub     a2, a2, a5
        movi    a3, 100
        mull    a2, a2, a3
        l32i    a3, a1, 12
        quou    a2, a2, a3
        call0   pdec
        movi    a2, s_pct
        call0   puts
        slli    a2, a8, 11              # stos: ile bajtów kiedykolwiek użyto
        movi    a3, STK_BASE+4
        add     a2, a2, a3
        movi    a4, STKPAT
3:      l32i    a5, a2, 0
        bne     a5, a4, 4f
        addi    a2, a2, 4
        j       3b
4:      slli    a3, a8, 11
        movi    a4, STK_BASE+0x800
        add     a3, a3, a4
        sub     a2, a3, a2
        call0   pdec
        movi    a2, s_stk
        call0   puts
6:      addi    a8, a8, 1
        bltui   a8, 8, 2b
        movi    a2, s_mkod              # pamięć PĘD-u
        call0   puts
        l32i    a2, a12, V_CPERM
        movi    a3, CODE_PERM
        sub     a2, a2, a3
        call0   pdec
        movi    a2, s_k48
        call0   puts
        l32i    a2, a12, V_DPTR
        movi    a3, DATA_AREA
        sub     a2, a2, a3
        call0   pdec
        movi    a2, s_k20
        call0   puts
        l32i    a2, a12, V_NDEF
        call0   pdec
        movi    a2, s_k128
        call0   puts
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 32
        ret

# ─── tablice ──────────────────────────────────────────────────────
        .section .rodata
        .macro INL str, lab
1:      .ascii  "\str"
        .space  8 - (. - 1b)
        .word   t_\lab, e_\lab
        .endm
        .align 4
schktab: INL "(stos?)", schk
        INL "(wej?)", wchk
        INL "(co256)", lb
hidtab: INL "(push)", push              # wewnętrzne (tylko dla see), push musi być pierwszy
        INL "(pop)", pop
inltab: INL "+", add
        INL "-", sub
        INL "*", mul
        INL "/", div
        INL "mod", mod
        INL "and", and
        INL "or", or
        INL "xor", xor
        INL "min", min
        INL "max", max
        INL "<<", shl
        INL ">>", shr
        INL "=", eq
        INL "<>", ne
        INL "<", lt
        INL ">", gt
        INL "f*", fmul
        INL "!", st
        INL "c!", cst
        INL "+!", pst
        INL "1+", inc
        INL "1-", dec
        INL "2*", mul2
        INL "2/", div2
        INL "negate", neg
        INL "abs", abs
        INL "not", not
        INL "0<", zlt
        INL "@", at
        INL "c@", cat
        INL ">f", tof
        INL "f>", fro
        INL "dup", dup
        INL "over", over
        INL "swap", swap
        INL "nip", nip
        INL "rot", rot
        INL "i", i
        INL "j", j
        INL "drop", drop
        .word   0
ktab:   INL "+", kadd
        INL "-", ksub
        INL "*", kmul
        INL "and", kand
        INL "or", kor
        INL "xor", kxor
        INL "min", kmin
        INL "max", kmax
        INL "<<", kshl
        INL ">>", kshr
        INL "/", kdiv
        INL "mod", kmod
        INL "=", keq
        INL "<>", kne
        INL "<", klt
        INL ">", kgt
        INL "@", kat
        INL "!", kst
        INL "+!", kpst
        INL "c!", kcst
        INL "c@", kcat
        .word   0
        .align 4
kwtab:  CMD var,    pc_var
        CMD arr,    pc_arr
        CMD else,   pc_else
        CMD begin,  pc_begin
        CMD until,  pc_until
        CMD while,  pc_while
        CMD repeat, pc_repeat
        CMD exit,   pc_exit
        CMDS "loc{", pc_loc
        CMD to,     pc_to
        CMD uses,   pc_uses
        CMD const,  pc_const
        CMD buf,    pc_buf
        CMD case,   pc_case
        CMD of,     pc_of
        CMD endof,  pc_endof
        CMD endcase, pc_endcase
        CMDS "n:", pc_ndef
        CMD code,   pc_code
        .word   0
spectab:
        CMDS "(push)", pd_push
        CMDS "(pop)", pd_pop
        CMDS "(brk)", pd_brk
        CMDS "(chk)", pd_chk
        CMDS "(brk)", pd_brk
        .word   0
        .align 4
sintab: .word   0,1144,2287,3430,4572,5712,6850,7987,9121,10252,11380,12505,13626,14742,15855,16962,18064,19161,20252,21336,22415,23486,24550,25607,26656,27697,28729,29753,30767,31772,32768,33754,34729,35693,36647,37590,38521,39441,40348,41243,42126,42995,43852,44695,45525,46341,47143,47930,48703,49461,50203,50931,51643,52339,53020,53684,54332,54963,55578,56175,56756,57319,57865,58393,58903,59396,59870,60326,60764,61183,61584,61966,62328,62672,62997,63303,63589,63856,64104,64332,64540,64729,64898,65048,65177,65287,65376,65446,65496,65526,65536
s_qq:     .asciz "?? "
s_jmp:    .asciz "skok "
s_bz:     .asciz "gdy0 "
s_bnz:    .asciz "gdy!0 "
s_movi:   .asciz "movi "
s_a1:     .asciz "a1+ "
s_a1at:   .asciz "lok@ "
s_a1st:   .asciz "lok! "
s_retn:   .asciz "ret"
s_in:     .asciz "(wejscie)"
s_out:    .asciz "(wyjscie)"
s_trcn:   .asciz "(slad) "
s_builtin: .asciz "wbudowane lub brak\n"
s_linia:  .asciz "linia "
s_w:      .asciz " w "
s_us:     .asciz " us\n"
s_tophd:  .asciz "nr zadanie CPU stos\n"
s_pct:    .asciz "% "
s_stk:    .asciz "B\n"
s_mkod:   .asciz "kod "
s_k48:    .asciz "/40960 dane "
s_k20:    .asciz "/20480 slowa "
s_k128:   .asciz "/256\n"
s_const:  .asciz "stala = "
        .text
