# ═══ asembler Xtensa w PĘD-zie:  code nazwa ... end-code ═══════════
#  Dwa przebiegi po tekście: 1) etykiety i rozmiary, 2) kod do IRAM.
#  Słowo code nie ma prologu: kończy je ret. a9/a10 = kontekst i stos PĘD-u,
#  a2..a7 wolne, a8/a11 zachować. Pseudo: push aN, pop aN, li aN stała, .align
#  Etykiety: nazwa:   cele call0: etykieta, słowo PĘD-u, słowo wbudowane.

        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)
        .equ ASV,       0x3FFD6400      # [0] przebieg [4] adres [8] liczba etykiet [12] start tekstu
        .equ ASLAB,     0x3FFD6420      # 32 x {wskaźnik, długość, adres}
        .equ AS_NLAB,   32
        .equ AF_R3, 1                   # op ar, as, at
        .equ AF_R2T, 2                  # op ar, at        (neg abs srl sra)
        .equ AF_R2S, 3                  # op ar, as        (sll)
        .equ AF_S, 4                    # op as            (ssl ssr callx0 jx)
        .equ AF_0, 5                    # op               (ret nop memw)
        .equ AF_RI8, 6                  # op at, as, imm8  (addi)
        .equ AF_RI8M, 7                 # addmi at, as, imm (wielokrotność 256)
        .equ AF_LS1, 8                  # op at, as, off   (l8ui s8i)
        .equ AF_LS2, 9                  #                  (l16ui l16si s16i)
        .equ AF_LS4, 10                 #                  (l32i s32i)
        .equ AF_MOVI, 11                # movi at, imm12
        .equ AF_SLLI, 12                # slli ar, as, 1..31
        .equ AF_SRLI, 13                # srli ar, at, 0..15
        .equ AF_SRAI, 14                # srai ar, at, 0..31
        .equ AF_EXTUI, 15               # extui ar, at, przes, bity
        .equ AF_BR, 16                  # beq as, at, cel
        .equ AF_BZ, 17                  # beqz as, cel
        .equ AF_BI, 18                  # beqi as, stała, cel
        .equ AF_BIU, 19                 # bltui as, stała, cel
        .equ AF_BB, 20                  # bbci as, bit, cel
        .equ AF_J, 21                   # j cel
        .equ AF_CALL, 22                # call0 cel
        .equ AF_SR, 23                  # rsr/wsr at, rejestr specjalny
        .equ AF_MOV, 24                 # mov ar, as
        .equ AF_PUSH, 25                # push aN
        .equ AF_POP, 26                 # pop aN
        .equ AF_LI, 27                  # li aN, stała 32 b
        .equ AF_ALIGN, 28               # .align

        .macro ASI name, fmt, base
1:      .ascii  "\name"
        .space  8 - (. - 1b)
        .word   (\fmt << 24) | \base
        .endm

pc_code:                                # code nazwa ... end-code
        l32i    a2, a12, V_INDEF
        bnez    a2, as_err_nest
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        beq     a2, a3, as_pc_unk
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        l32i    a4, a12, V_EMIT         # emisja do obszaru stałego (jak word_begin, bez prologu)
        s32i    a4, a12, V_SAVEP
        l32i    a4, a12, V_ELIM
        s32i    a4, a12, V_SAVEL
        l32i    a4, a12, V_CPERM
        addi    a4, a4, 3
        movi    a5, -4
        and     a4, a4, a5
        s32i    a4, a12, V_EMIT
        movi    a5, PERM_END
        s32i    a5, a12, V_ELIM
        l32i    a2, a1, 8
        l32i    a3, a1, 12
        call0   dict_add
        l32i    a4, a12, V_EMIT
        s32i    a4, a2, 8
        l32i    a2, a1, 4
        call0   as_block                # -> a2 = tekst za end-code
        s32i    a2, a1, 4
        call0   word_fin                # koniec kodu do wpisu (see), obszar stały dalej
        j       pc_adv

as_block:                               # a2 = tekst po nazwie -> a2 = tekst za end-code
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        movi    a3, ASV
        s32i    a2, a3, 12
        movi    a4, 0
        s32i    a4, a3, 8               # etykiety
        s32i    a4, a3, 0               # przebieg 1
1:      movi    a3, ASV
        l32i    a8, a3, 12
        l32i    a4, a12, V_EMIT
        s32i    a4, a3, 4
2:      call0   as_line
        bnez    a2, 2b
        movi    a3, ASV
        l32i    a4, a3, 0
        bnez    a4, 3f
        movi    a4, 1                   # przebieg 2
        s32i    a4, a3, 0
        j       1b
3:      mov     a2, a8
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

as_tok:                                 # a8 -> a2..a3 słowo (bez przecinka), a8 za nim; brak: a2 = a3
        mov     a2, a8
        mov     a7, a0
        call0   next_tok
        mov     a0, a7
        mov     a8, a3
        beq     a2, a3, 2f
        addi    a4, a3, -1
        l8ui    a5, a4, 0
        movi    a6, ','
        bne     a5, a6, 1f
        mov     a3, a4
1:      beq     a2, a3, as_tok          # samotny przecinek
2:      ret

as_line:                                # jedna instrukcja / etykieta -> a2 = 0 gdy end-code
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4               # (miejsce błędu)
        call0   as_tok
        beq     a2, a3, as_eof
        s32i    a2, a12, V_TOK
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        sub     a4, a3, a2
        movi    a5, 8                   # end-code?
        bne     a4, a5, 1f
        movi    a4, s_endcode
        call0   tok_eq
        beqz    a2, 1f
        movi    a2, 0
        j       as_ret
1:      l32i    a2, a1, 8
        l8ui    a4, a2, 0
        movi    a5, '('
        bne     a4, a5, 2f
        addi    a8, a2, 1               # komentarz: od znaku za (
3:      bgeu    a8, a11, as_eof
        l8ui    a4, a8, 0
        addi    a8, a8, 1
        movi    a5, ')'
        bne     a4, a5, 3b
        j       as_ok
2:      l32i    a3, a1, 12              # etykieta "nazwa:"
        addi    a4, a3, -1
        l8ui    a5, a4, 0
        movi    a6, ':'
        bne     a5, a6, 4f
        call0   as_label
        j       as_ok
4:      l32i    a2, a1, 8               # mnemonik
        l32i    a3, a1, 12
        movi    a4, astab
        movi    a5, 12
        call0   tab_find
        beqz    a2, as_bad
        l32i    a2, a2, 8
        extui   a3, a2, 24, 8           # format
        movi    a4, 0xFFFFFF
        and     a2, a2, a4              # wzorzec
        s32i    a2, a1, 16
        movi    a4, as_ftab
        addx4   a4, a3, a4
        l32i    a4, a4, 0
        jx      a4
as_ok:  movi    a2, 1
as_ret: l32i    a0, a1, 0
        addi    a1, a1, 32
        ret
as_eof: movi    a2, s_noend
        j       as_fail
as_bad: movi    a2, s_asbad
as_fail:                                # a2 = komunikat; miejsce błędu = V_TOK
        s32i    a2, a1, 8
        call0   err_line
        l32i    a2, a1, 8
        call0   puts
        l32i    a2, a12, V_TOK
        mov     a3, a11
        call0   tok_end
        l32i    a3, a12, V_TOK
        s32i    a2, a1, 12
1:      l32i    a2, a1, 12
        bgeu    a3, a2, 2f
        l8ui    a2, a3, 0
        s32i    a3, a1, 16
        call0   putc
        l32i    a3, a1, 16
        addi    a3, a3, 1
        j       1b
2:      call0   crlf
        j       pd_abort
as_range:
        movi    a2, s_asrng
        j       as_fail

# ─── operandy ──────────────────────────────────────────────────────
as_reg:                                 # -> a2 = numer rejestru aN
        addi    a1, a1, -16
        s32i    a0, a1, 0
        call0   as_tok
        beq     a2, a3, as_bad2
        s32i    a2, a12, V_TOK
        l8ui    a4, a2, 0
        movi    a5, 'a'
        bne     a4, a5, as_bad2
        addi    a2, a2, 1
        call0   parse_num
        beqz    a3, as_bad2
        bgeui   a2, 16, as_bad2
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
as_bad2:                                # błąd z procedury pomocniczej (ramka 16 nad ramką as_line)
        addi    a1, a1, 16
        j       as_bad
as_rng2:
        addi    a1, a1, 16
        j       as_range

as_imm:                                 # -> a2 = liczba
        addi    a1, a1, -16
        s32i    a0, a1, 0
        call0   as_tok
        beq     a2, a3, as_bad2
        s32i    a2, a12, V_TOK
        call0   parse_num
        beqz    a3, as_bad2
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

as_tgt:                                 # -> a2 = adres celu (etykieta, słowo, liczba)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        call0   as_tok
        beq     a2, a3, as_bad2
        s32i    a2, a12, V_TOK
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        call0   parse_num               # liczba = adres
        bnez    a3, 9f
        movi    a3, ASV                 # etykieta
        l32i    a3, a3, 8
        movi    a4, ASLAB
1:      beqz    a3, 3f
        l32i    a5, a4, 4
        l32i    a2, a1, 4
        l32i    a6, a1, 8
        sub     a6, a6, a2
        bne     a5, a6, 2f
        l32i    a6, a4, 0
11:     beqz    a5, 12f
        l8ui    a7, a6, 0
        l8ui    a0, a2, 0
        bne     a7, a0, 2f
        addi    a2, a2, 1
        addi    a6, a6, 1
        addi    a5, a5, -1
        j       11b
12:     l32i    a2, a4, 8
        j       9f
2:      addi    a4, a4, 12
        addi    a3, a3, -1
        j       1b
3:      l32i    a2, a1, 4               # słowo PĘD-u
        l32i    a3, a1, 8
        call0   dict_find
        beqz    a2, 4f
        l32i    a2, a2, 8
        j       9f
4:      l32i    a2, a1, 4               # słowo wbudowane
        l32i    a3, a1, 8
        movi    a4, wordtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, 5f
        l32i    a2, a2, 8
        j       9f
5:      movi    a3, ASV                 # przebieg 1: etykieta jeszcze nieznana
        l32i    a3, a3, 0
        bnez    a3, as_bad2
        movi    a2, ASV
        l32i    a2, a2, 4
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

as_label:                               # a2..a3 "nazwa:" (w ramce as_line)
        addi    a3, a3, -1
        movi    a4, ASV
        l32i    a5, a4, 0
        bnez    a5, 1f                  # przebieg 2: już zapisana
        l32i    a5, a4, 8
        bgeui   a5, AS_NLAB, 1f
        movi    a6, 12
        mull    a6, a5, a6
        movi    a7, ASLAB
        add     a6, a6, a7
        s32i    a2, a6, 0
        sub     a7, a3, a2
        s32i    a7, a6, 4
        l32i    a7, a4, 4
        s32i    a7, a6, 8
        addi    a5, a5, 1
        s32i    a5, a4, 8
1:      ret

as_out:                                 # a2 = instrukcja 24 b
        movi    a3, ASV
        l32i    a4, a3, 4
        addi    a4, a4, 3
        s32i    a4, a3, 4
        l32i    a4, a3, 0
        beqz    a4, 1f
        j       emit3
1:      ret
as_outn:                                # a2 = wartość, a3 = bajty (bez instrukcji)
        movi    a4, ASV
        l32i    a5, a4, 4
        add     a5, a5, a3
        s32i    a5, a4, 4
        l32i    a5, a4, 0
        beqz    a5, 1f
        j       emitn
1:      ret
as_pc:  movi    a2, ASV                 # -> a2 = adres bieżącej instrukcji
        l32i    a2, a2, 4
        ret
as_off: addi    a1, a1, -16             # a2 = cel -> a2 = cel - (pc+4)
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        call0   as_pc
        l32i    a3, a1, 4
        sub     a2, a3, a2
        addi    a2, a2, -4
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
as_p2:  movi    a3, ASV                 # -> a3 = 1 w przebiegu 2 (sprawdzaj zasięg)
        l32i    a3, a3, 0
        ret

# ─── formaty (skok z as_line; [16] = wzorzec) ──────────────────────
af_r3:  call0   as_reg                  # op ar, as, at
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 8
        s32i    a2, a1, 24
        call0   as_reg
        slli    a2, a2, 4
        l32i    a3, a1, 20
        or      a2, a2, a3
        l32i    a3, a1, 24
        or      a2, a2, a3
af_emit:
        l32i    a3, a1, 16
        or      a2, a2, a3
        call0   as_out
        j       as_ok
af_r2t: call0   as_reg                  # op ar, at
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 4
af_or20:
        l32i    a3, a1, 20
        or      a2, a2, a3
        j       af_emit
af_r2s: call0   as_reg                  # op ar, as
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 8
        j       af_or20
af_s:   call0   as_reg                  # op as
        slli    a2, a2, 8
        j       af_emit
af_0:   movi    a2, 0
        j       af_emit
af_mov: call0   as_reg                  # mov ar, as = or ar, as, as
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a3, a2, 8
        slli    a2, a2, 4
        or      a2, a2, a3
        j       af_or20
af_ri8: call0   as_reg                  # addi at, as, -128..127
        slli    a2, a2, 4
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 8
        s32i    a2, a1, 24
        call0   as_imm
        addi    a3, a2, 128
        movi    a4, 256
        bgeu    a3, a4, as_range
af_i8:  extui   a2, a2, 0, 8            # imm8 do bitów 16..23
        slli    a2, a2, 16
        l32i    a3, a1, 24
        or      a2, a2, a3
        j       af_or20
af_ri8m:
        call0   as_reg                  # addmi at, as, n*256
        slli    a2, a2, 4
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 8
        s32i    a2, a1, 24
        call0   as_imm
        extui   a3, a2, 0, 8
        bnez    a3, as_range
        srai    a2, a2, 8
        addi    a3, a2, 128
        movi    a4, 256
        bgeu    a3, a4, as_range
        j       af_i8
af_ls1: movi    a5, 0
        j       af_ls
af_ls2: movi    a5, 1
        j       af_ls
af_ls4: movi    a5, 2
af_ls:  s32i    a5, a1, 28              # op at, as, przesunięcie (0..255 << skala)
        call0   as_reg
        slli    a2, a2, 4
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 8
        s32i    a2, a1, 24
        call0   as_imm
        l32i    a5, a1, 28
        ssr     a5
        srl     a3, a2
        ssl     a5
        sll     a4, a3
        bne     a4, a2, as_range        # niewyrównane
        movi    a4, 256
        bgeu    a3, a4, as_range
        mov     a2, a3
        j       af_i8
af_movi:
        call0   as_reg                  # movi at, -2048..2047
        slli    a2, a2, 4
        s32i    a2, a1, 20
        call0   as_imm
        movi    a3, 2048
        add     a3, a2, a3
        movi    a4, 4096
        bgeu    a3, a4, as_range
af_movi2:                               # a2 = stała 12 b, [20] = t<<4
        extui   a3, a2, 8, 4
        slli    a3, a3, 8
        extui   a2, a2, 0, 8
        slli    a2, a2, 16
        or      a2, a2, a3
        j       af_or20
af_slli:
        call0   as_reg                  # slli ar, as, 1..31
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 8
        s32i    a2, a1, 24
        call0   as_imm
        addi    a3, a2, -1
        movi    a4, 31
        bgeu    a3, a4, as_range
        movi    a3, 32
        sub     a2, a3, a2              # 32 - sa
        extui   a3, a2, 4, 1
        slli    a3, a3, 20
        extui   a2, a2, 0, 4
        slli    a2, a2, 4
        or      a2, a2, a3
        l32i    a3, a1, 24
        or      a2, a2, a3
        j       af_or20
af_srli:
        call0   as_reg                  # srli ar, at, 0..15
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 4
        s32i    a2, a1, 24
        call0   as_imm
        bgeui   a2, 16, as_range
        slli    a2, a2, 8
        l32i    a3, a1, 24
        or      a2, a2, a3
        j       af_or20
af_srai:
        call0   as_reg                  # srai ar, at, 0..31
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 4
        s32i    a2, a1, 24
        call0   as_imm
        bgeui   a2, 32, as_range
        extui   a3, a2, 4, 1
        slli    a3, a3, 20
        extui   a2, a2, 0, 4
        slli    a2, a2, 8
        or      a2, a2, a3
        l32i    a3, a1, 24
        or      a2, a2, a3
        j       af_or20
af_extui:
        call0   as_reg                  # extui ar, at, przesunięcie 0..31, bity 1..16
        slli    a2, a2, 12
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 4
        s32i    a2, a1, 24
        call0   as_imm
        bgeui   a2, 32, as_range
        extui   a3, a2, 4, 1
        slli    a3, a3, 16
        extui   a2, a2, 0, 4
        slli    a2, a2, 8
        or      a2, a2, a3
        l32i    a3, a1, 24
        or      a2, a2, a3
        s32i    a2, a1, 24
        call0   as_imm
        addi    a2, a2, -1
        bgeui   a2, 16, as_range
        slli    a2, a2, 20
        l32i    a3, a1, 24
        or      a2, a2, a3
        j       af_or20
af_br:  call0   as_reg                  # beq as, at, cel
        slli    a2, a2, 8
        s32i    a2, a1, 20
        call0   as_reg
        slli    a2, a2, 4
        s32i    a2, a1, 24
af_b8:  call0   as_tgt                  # przesunięcie 8 b do bitów 16..23
        call0   as_off
        call0   as_p2
        beqz    a3, 1f
        addi    a3, a2, 128
        movi    a4, 256
        bgeu    a3, a4, as_range
1:      j       af_i8
af_bz:  call0   as_reg                  # beqz as, cel (12 b)
        slli    a2, a2, 8
        s32i    a2, a1, 20
        call0   as_tgt
        call0   as_off
        call0   as_p2
        beqz    a3, 1f
        movi    a3, 2048
        add     a3, a2, a3
        movi    a4, 4096
        bgeu    a3, a4, as_range
1:      extui   a2, a2, 0, 12
        slli    a2, a2, 12
        j       af_or20
af_bi:  movi    a5, b4const
        j       af_bk
af_biu: movi    a5, b4constu
af_bk:  s32i    a5, a1, 28              # beqi as, stała z tablicy, cel
        call0   as_reg
        slli    a2, a2, 8
        s32i    a2, a1, 20
        call0   as_imm
        l32i    a5, a1, 28
        movi    a4, 0
1:      l32i    a6, a5, 0
        beq     a6, a2, 2f
        addi    a5, a5, 4
        addi    a4, a4, 1
        bltui   a4, 16, 1b
        j       as_range
2:      slli    a4, a4, 12
        s32i    a4, a1, 24
        j       af_b8
af_bb:  call0   as_reg                  # bbci as, bit 0..31, cel
        slli    a2, a2, 8
        s32i    a2, a1, 20
        call0   as_imm
        bgeui   a2, 32, as_range
        extui   a3, a2, 4, 1
        slli    a3, a3, 12
        extui   a2, a2, 0, 4
        slli    a2, a2, 4
        or      a2, a2, a3
        s32i    a2, a1, 24
        j       af_b8
af_j:   call0   as_tgt                  # j cel (18 b)
        call0   as_off
        call0   as_p2
        beqz    a3, 1f
        movi    a3, 0x20000
        add     a3, a2, a3
        movi    a4, 0x40000
        bgeu    a3, a4, as_range
1:      slli    a2, a2, 14
        srli    a2, a2, 8
        j       af_emit
af_call:
        call0   as_tgt                  # call0 cel (wyrównany do 4)
        s32i    a2, a1, 20
        call0   as_pc
        movi    a3, -4
        and     a2, a2, a3
        addi    a2, a2, 4
        l32i    a3, a1, 20
        sub     a2, a3, a2
        call0   as_p2
        beqz    a3, 1f
        extui   a3, a2, 0, 2
        bnez    a3, as_range            # cel niewyrównany
1:      srai    a2, a2, 2
        slli    a2, a2, 14
        srli    a2, a2, 8
        j       af_emit
af_sr:  call0   as_reg                  # rsr/wsr at, nr | nazwa
        slli    a2, a2, 4
        s32i    a2, a1, 20
        call0   as_tok
        beq     a2, a3, as_bad
        s32i    a2, a12, V_TOK
        s32i    a2, a1, 24
        s32i    a3, a1, 28
        call0   parse_num
        bnez    a3, 2f
        l32i    a2, a1, 24
        l32i    a3, a1, 28
        movi    a4, srtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, as_bad
        l32i    a2, a2, 8
2:      bgeui   a2, 256, as_range
        slli    a2, a2, 8
        j       af_or20
af_push:
        call0   as_reg                  # push aN: s32i aN,a10,0 ; addi a10,a10,4
        slli    a2, a2, 4
        movi    a3, 0x006A02
        or      a2, a2, a3
        call0   as_out
        movi    a2, 0x04CAA2
        call0   as_out
        j       as_ok
af_pop: call0   as_reg                  # pop aN: addi a10,a10,-4 ; l32i aN,a10,0
        s32i    a2, a1, 20
        movi    a2, 0xFCCAA2
        call0   as_out
        l32i    a2, a1, 20
        slli    a2, a2, 4
        movi    a3, 0x002A02
        or      a2, a2, a3
        call0   as_out
        j       as_ok
af_li:  call0   as_reg                  # li aN, stała: movi albo j / .word / l32r
        s32i    a2, a1, 20
        call0   as_imm
        s32i    a2, a1, 24
        movi    a3, 2048
        add     a3, a2, a3
        movi    a4, 4096
        bgeu    a3, a4, 1f
        l32i    a3, a1, 20
        slli    a3, a3, 4
        s32i    a3, a1, 20
        movi    a3, 0x00A002            # wzorzec movi
        s32i    a3, a1, 16
        j       af_movi2
1:      call0   as_pc                   # j przez słowo: pc+3 -> wyrównaj -> słowo -> l32r
        addi    a3, a2, 3+3
        movi    a4, -4
        and     a3, a3, a4              # adres słowa
        s32i    a3, a1, 28
        addi    a3, a3, 4               # cel j = l32r
        sub     a2, a3, a2
        addi    a2, a2, -4
        slli    a2, a2, 14
        srli    a2, a2, 8
        addi    a2, a2, 0x06
        call0   as_out
2:      call0   as_pc                   # wypełnienie do słowa
        l32i    a3, a1, 28
        beq     a2, a3, 3f
        movi    a2, 0
        movi    a3, 1
        call0   as_outn
        j       2b
3:      l32i    a2, a1, 24
        movi    a3, 4
        call0   as_outn
        call0   as_pc                   # l32r aN, słowo
        addi    a2, a2, 3
        movi    a3, -4
        and     a2, a2, a3
        l32i    a3, a1, 28
        sub     a2, a3, a2
        srai    a2, a2, 2
        extui   a2, a2, 0, 16
        slli    a2, a2, 8
        l32i    a3, a1, 20
        slli    a3, a3, 4
        or      a2, a2, a3
        addi    a2, a2, 1
        call0   as_out
        j       as_ok
af_align:                               # .align: nop (3 B) / nop.n (2 B) do granicy 4
1:      call0   as_pc
        extui   a2, a2, 0, 2
        beqz    a2, as_ok
        beqi    a2, 2, 2f
        movi    a2, I_NOP
        call0   as_out
        j       1b
2:      movi    a2, I_NOPN
        movi    a3, 2
        call0   as_outn
        j       1b

as_pc_unk: j pc_unk
as_err_nest: j err_nest
as_err_code: j err_code

# ─── dane ──────────────────────────────────────────────────────────
        .section .rodata
        .align 4
as_ftab:
        .word   as_bad, af_r3, af_r2t, af_r2s, af_s, af_0, af_ri8, af_ri8m
        .word   af_ls1, af_ls2, af_ls4, af_movi, af_slli, af_srli, af_srai, af_extui
        .word   af_br, af_bz, af_bi, af_biu, af_bb, af_j, af_call, af_sr
        .word   af_mov, af_push, af_pop, af_li, af_align
b4const:  .word -1, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 16, 32, 64, 128, 256
b4constu: .word 32768, 65536, 2, 3, 4, 5, 6, 7, 8, 10, 12, 16, 32, 64, 128, 256
astab:
        ASI add,   AF_R3, 0x800000
        ASI sub,   AF_R3, 0xC00000
        ASI and,   AF_R3, 0x100000
        ASI or,    AF_R3, 0x200000
        ASI xor,   AF_R3, 0x300000
        ASI addx2, AF_R3, 0x900000
        ASI addx4, AF_R3, 0xA00000
        ASI addx8, AF_R3, 0xB00000
        ASI subx2, AF_R3, 0xD00000
        ASI subx4, AF_R3, 0xE00000
        ASI subx8, AF_R3, 0xF00000
        ASI mull,  AF_R3, 0x820000
        ASI quou,  AF_R3, 0xC20000
        ASI quos,  AF_R3, 0xD20000
        ASI remu,  AF_R3, 0xE20000
        ASI rems,  AF_R3, 0xF20000
        ASI min,   AF_R3, 0x430000
        ASI max,   AF_R3, 0x530000
        ASI minu,  AF_R3, 0x630000
        ASI maxu,  AF_R3, 0x730000
        ASI moveqz, AF_R3, 0x830000
        ASI movnez, AF_R3, 0x930000
        ASI movltz, AF_R3, 0xA30000
        ASI movgez, AF_R3, 0xB30000
        ASI mov,   AF_MOV, 0x200000
        ASI neg,   AF_R2T, 0x600000
        ASI abs,   AF_R2T, 0x600100
        ASI sll,   AF_R2S, 0xA10000
        ASI srl,   AF_R2T, 0x910000
        ASI sra,   AF_R2T, 0xB10000
        ASI ssl,   AF_S, 0x401000
        ASI ssr,   AF_S, 0x400000
        ASI callx0, AF_S, 0x0000C0
        ASI jx,    AF_S, 0x0000A0
        ASI ret,   AF_0, 0x000080
        ASI nop,   AF_0, 0x0020F0
        ASI memw,  AF_0, 0x0020C0
        ASI slli,  AF_SLLI, 0x010000
        ASI srli,  AF_SRLI, 0x410000
        ASI srai,  AF_SRAI, 0x210000
        ASI extui, AF_EXTUI, 0x040000
        ASI rsr,   AF_SR, 0x030000
        ASI wsr,   AF_SR, 0x130000
        ASI l8ui,  AF_LS1, 0x000002
        ASI s8i,   AF_LS1, 0x004002
        ASI l16ui, AF_LS2, 0x001002
        ASI l16si, AF_LS2, 0x009002
        ASI s16i,  AF_LS2, 0x005002
        ASI l32i,  AF_LS4, 0x002002
        ASI s32i,  AF_LS4, 0x006002
        ASI addi,  AF_RI8, 0x00C002
        ASI addmi, AF_RI8M, 0x00D002
        ASI movi,  AF_MOVI, 0x00A002
        ASI beq,   AF_BR, 0x001007
        ASI bne,   AF_BR, 0x009007
        ASI blt,   AF_BR, 0x002007
        ASI bge,   AF_BR, 0x00A007
        ASI bltu,  AF_BR, 0x003007
        ASI bgeu,  AF_BR, 0x00B007
        ASI bany,  AF_BR, 0x008007
        ASI bnone, AF_BR, 0x000007
        ASI ball,  AF_BR, 0x004007
        ASI bnall, AF_BR, 0x00C007
        ASI bbc,   AF_BR, 0x005007
        ASI bbs,   AF_BR, 0x00D007
        ASI bbci,  AF_BB, 0x006007
        ASI bbsi,  AF_BB, 0x00E007
        ASI beqz,  AF_BZ, 0x000016
        ASI bnez,  AF_BZ, 0x000056
        ASI bltz,  AF_BZ, 0x000096
        ASI bgez,  AF_BZ, 0x0000D6
        ASI beqi,  AF_BI, 0x000026
        ASI bnei,  AF_BI, 0x000066
        ASI blti,  AF_BI, 0x0000A6
        ASI bgei,  AF_BI, 0x0000E6
        ASI bltui, AF_BIU, 0x0000B6
        ASI bgeui, AF_BIU, 0x0000F6
        ASI j,     AF_J, 0x000006
        ASI call0, AF_CALL, 0x000005
        ASI push,  AF_PUSH, 0
        ASI pop,   AF_POP, 0
        ASI li,    AF_LI, 0
        ASI .align, AF_ALIGN, 0
        .word   0
srtab:  CMD sar,      3
        CMD ps,       230
        CMD ccount,   234
        CMD prid,     235
        .word   0
s_endcode: .asciz "end-code"
s_noend:  .asciz "brak end-code "
s_asbad:  .asciz "asm: ? "
s_asrng:  .asciz "asm: zasieg "
        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)
