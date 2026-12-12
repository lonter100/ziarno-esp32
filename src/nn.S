        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)
# ═══ NN: silnik sieci neuronowych (tensory 16.16) ═══════════════════
# Uwaga: a13..a15 (GPIO, UART) wolno pożyczać tylko w pętlach bez I/O; błąd przywraca je.
# Sterta tensorów 0x3FFB8800..0x3FFC0000 (30 KB). Tensor: [0] wiersze [4] kolumny [8..] dane.
# Słowa PĘD-u: tensor nnreset nnfree tdim tlen t@ t! tfill trand tcopy t+ t- t* tscale taxpy
#   tclip dot tsum argmax mse mxv mtxv outer+ relu sigmoid tanh softmax drelu dsigm dtanh t.
        .equ NNH,       0x3FFB8800      # [0] wskaźnik sterty
        .equ NNBEG,     0x3FFB8810
        .equ NNEND,     0x3FFC0000

        .macro NENT                     # ramka 32 B: a0 a8 a11 a13 a14 a15 + [24] [28] wolne
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 8
        s32i    a13, a1, 12
        s32i    a14, a1, 16
        s32i    a15, a1, 20
        .endm
        .macro NLEAVE
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 8
        l32i    a13, a1, 12
        l32i    a14, a1, 16
        l32i    a15, a1, 20
        addi    a1, a1, 32
        ret
        .endm
        .macro FMUL d, x, y, t          # d = x*y w 16.16 (t różne od d, x, y)
        mull    \t, \x, \y
        mulsh   \d, \x, \y
        srli    \t, \t, 16
        slli    \d, \d, 16
        or      \d, \d, \t
        .endm

nn_bad: movi    a2, s_nnt
        j       nn_die
nn_dim: movi    a2, s_nndim
        j       nn_die
nn_mem: movi    a2, s_nnmem
nn_die: movi    a13, GPIO               # a13..a15 to globalne rejestry jądra (GPIO, UART):
        movi    a14, UART0_AHB          #   silnik pożycza je w pętlach bez wołania I/O
        movi    a15, UART0
        call0   puts
        j       pd_abort

        .align 4
nn_chk:                                 # a2 = tensor -> a2 dane, a3 długość, a4 wiersze, a5 kolumny
        movi    a6, NNH
        l32i    a7, a6, 0
        addi    a6, a6, 16
        bltu    a2, a6, nn_bad
        bgeu    a2, a7, nn_bad
        extui   a6, a2, 0, 2
        bnez    a6, nn_bad
        l32i    a4, a2, 0
        l32i    a5, a2, 4
        srli    a6, a4, 13
        bnez    a6, nn_bad
        srli    a6, a5, 13
        bnez    a6, nn_bad
        mull    a3, a4, a5
        addi    a2, a2, 8
        addx4   a6, a3, a2
        bltu    a7, a6, nn_bad
        ret

        .align 4
nn_pop:                                 # zdejmij tensor -> jak nn_chk
        ENT
        call0   pd_pop
        call0   nn_chk
        LEAVE

nn_rnd:                                 # -> a2 = losowe 32 b (xorshift, wspólne z rnd)
        l32i    a2, a12, V_RND
        bnez    a2, 1f
        rsr     a2, CCOUNT
        addi    a2, a2, 1
1:      slli    a3, a2, 13
        xor     a2, a2, a3
        srli    a3, a2, 17
        xor     a2, a2, a3
        slli    a3, a2, 5
        xor     a2, a2, a3
        s32i    a2, a12, V_RND
        ret

nn_expn:                                # a2 = y >= 0 (16.16) -> a2 = exp(-y); niszczy a3..a7
        movi    a3, 94548               # log2(e)
        FMUL    a4, a2, a3, a5          # z = y*log2(e)
        srli    a5, a4, 16              # część całkowita: przesunięcie
        movi    a6, 17
        bgeu    a5, a6, 8f
        extui   a6, a4, 12, 4           # 16 odcinków 2^-x
        extui   a7, a4, 0, 12
        movi    a3, nn_e2
        addx4   a3, a6, a3
        l32i    a2, a3, 0
        l32i    a3, a3, 4
        sub     a3, a2, a3
        mull    a3, a3, a7
        srli    a3, a3, 12
        sub     a2, a2, a3
        ssr     a5
        srl     a2, a2
        ret
8:      movi    a2, 0
        ret

nn_sig:                                 # a2 = x -> a2 = 1/(1+exp(-x)); niszczy a3..a7
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        abs     a2, a2
        call0   nn_expn
        movi    a3, 65536
        add     a3, a3, a2              # d = 1 + e
        movi    a4, -1
        quou    a2, a4, a3              # 2^32 / d (z poprawką dokładnego podziału)
        addi    a4, a2, 1
        mull    a5, a4, a3
        moveqz  a2, a4, a5
        l32i    a3, a1, 4
        bgez    a3, 1f
        movi    a3, 65536
        sub     a2, a3, a2
1:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

# ─── przydział ────────────────────────────────────────────────────
        .align 4
w_tensor: ENT                           # tensor ( r c -- t )
        call0   pd_pop2
        beqz    a2, nn_dim
        beqz    a3, nn_dim
        srli    a4, a2, 13
        bnez    a4, nn_dim
        srli    a4, a3, 13
        bnez    a4, nn_dim
        mull    a4, a2, a3
        movi    a5, NNH
        l32i    a6, a5, 0
        addi    a7, a6, 8
        addx4   a7, a4, a7
        movi    a4, NNEND
        bltu    a4, a7, nn_mem
        s32i    a7, a5, 0
        s32i    a2, a6, 0
        s32i    a3, a6, 4
        addi    a4, a6, 8
        movi    a5, 0
1:      bgeu    a4, a7, 2f
        s32i    a5, a4, 0
        addi    a4, a4, 4
        j       1b
2:      mov     a2, a6
        j       wpush
        .align 4
w_nnreset: movi a2, NNBEG               # nnreset ( -- ) usuń wszystkie tensory
        movi    a3, NNH
        s32i    a2, a3, 0
        ret
        .align 4
w_nnfree: ENT                           # nnfree ( -- bajty )
        movi    a3, NNH
        l32i    a3, a3, 0
        movi    a2, NNEND
        sub     a2, a2, a3
        j       wpush
        .align 4
w_tdim: ENT                             # tdim ( t -- r c )
        call0   nn_pop
        s32i    a5, a1, 4
        mov     a2, a4
        call0   pd_push
        l32i    a2, a1, 4
        j       wpush
        .align 4
w_tlen: ENT                             # tlen ( t -- n )
        call0   nn_pop
        mov     a2, a3
        j       wpush
        .align 4
nn_idx: ENT                             # ( t i -- ) -> a2 = adres elementu
        call0   pd_pop
        s32i    a2, a1, 4
        call0   nn_pop
        l32i    a4, a1, 4
        bgeu    a4, a3, nn_dim
        addx4   a2, a4, a2
        LEAVE
        .align 4
w_tat:  ENT                             # t@ ( t i -- f )
        call0   nn_idx
        l32i    a2, a2, 0
        j       wpush
        .align 4
w_tst:  ENT                             # t! ( f t i -- )
        call0   nn_idx
        s32i    a2, a1, 4
        call0   pd_pop
        l32i    a3, a1, 4
        s32i    a2, a3, 0
        LEAVE

# ─── wypełnianie ──────────────────────────────────────────────────
        .align 4
nn_tf:  ENT                             # ( t f -- ) -> a2 dane a3 n, [a1+16+4] = f wołającego
        call0   pd_pop
        s32i    a2, a1, 4
        call0   nn_pop
        l32i    a4, a1, 4
        LEAVE                           # a4 = f
        .align 4
w_tfill: ENT                            # tfill ( t f -- )
        call0   nn_tf
1:      beqz    a3, 2f
        s32i    a4, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        j       1b
2:      LEAVE
        .align 4
w_trand: NENT                           # trand ( t f -- ) losowo z [-f, f)
        call0   nn_tf
        mov     a13, a2
        mov     a14, a3
        mov     a15, a4
1:      beqz    a14, 2f
        call0   nn_rnd
        srli    a2, a2, 15
        movi    a3, 65536
        sub     a2, a2, a3
        FMUL    a2, a2, a15, a3
        s32i    a2, a13, 0
        addi    a13, a13, 4
        addi    a14, a14, -1
        j       1b
2:      NLEAVE
        .align 4
w_tscale: ENT                           # tscale ( t f -- ) t = t*f
        call0   nn_tf
1:      beqz    a3, 2f
        l32i    a5, a2, 0
        FMUL    a5, a5, a4, a6
        s32i    a5, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        j       1b
2:      LEAVE
        .align 4
w_tclip: ENT                            # tclip ( t f -- ) przytnij do [-f, f]
        call0   nn_tf
        neg     a6, a4
1:      beqz    a3, 2f
        l32i    a5, a2, 0
        min     a5, a5, a4
        max     a5, a5, a6
        s32i    a5, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        j       1b
2:      LEAVE

# ─── dwa tensory tej samej długości ───────────────────────────────
        .align 4
nn_two: ENT                             # ( a b -- ) -> a2 = a, a3 = b (dane), a4 = n
        call0   nn_pop
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        call0   nn_pop
        l32i    a4, a1, 8
        bne     a3, a4, nn_dim
        l32i    a3, a1, 4
        LEAVE
        .align 4
w_tcopy: ENT                            # tcopy ( a b -- ) b = a
        call0   nn_two
1:      beqz    a4, 2f
        l32i    a5, a2, 0
        s32i    a5, a3, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        j       1b
2:      LEAVE
        .align 4
w_tdotp: ENT                            # dot ( a b -- f ) iloczyn skalarny
        call0   nn_two
        movi    a7, 0
1:      beqz    a4, 2f
        l32i    a5, a2, 0
        l32i    a6, a3, 0
        FMUL    a5, a5, a6, a0
        add     a7, a7, a5
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        j       1b
2:      mov     a2, a7
        j       wpush
        .align 4
w_mse:  ENT                             # mse ( a b -- f ) średni kwadrat różnicy
        call0   nn_two
        s32i    a4, a1, 4
        movi    a7, 0
1:      beqz    a4, 2f
        l32i    a5, a2, 0
        l32i    a6, a3, 0
        sub     a5, a5, a6
        FMUL    a5, a5, a5, a6
        add     a7, a7, a5
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        j       1b
2:      l32i    a4, a1, 4
        quos    a2, a7, a4
        j       wpush
        .align 4
nn_dact: ENT                            # a2 = rodzaj ( y d -- ): 0 relu 1 sigmoid 2 tanh
        s32i    a2, a1, 12
        call0   nn_two
        l32i    a7, a1, 12
        movi    a6, 65536
1:      beqz    a4, 9f
        l32i    a5, a2, 0
        bnez    a7, 2f
        bgez    a5, 3f                  # relu: d = 0 gdy y <= 0
        movi    a5, 0
        s32i    a5, a3, 0
3:      bnez    a5, 8f
        s32i    a5, a3, 0
        j       8f
2:      bbsi    a7, 1, 4f
        sub     a6, a6, a5              # sigmoid: y(1-y)
        FMUL    a5, a5, a6, a0
        j       5f
4:      FMUL    a5, a5, a5, a6          # tanh: 1-y^2
        movi    a6, 65536
        sub     a5, a6, a5
5:      l32i    a6, a3, 0
        FMUL    a5, a5, a6, a0
        s32i    a5, a3, 0
        movi    a6, 65536
8:      addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        j       1b
9:      LEAVE
        .align 4
w_drelu: ENT                            # drelu ( y d -- ) d = d*relu'(y)
        movi    a2, 0
        call0   nn_dact
        LEAVE
        .align 4
w_dsigm: ENT                            # dsigm ( y d -- ) d = d*y*(1-y)
        movi    a2, 1
        call0   nn_dact
        LEAVE
        .align 4
w_dtanh: ENT                            # dtanh ( y d -- ) d = d*(1-y*y)
        movi    a2, 2
        call0   nn_dact
        LEAVE

# ─── trzy tensory / a f b ─────────────────────────────────────────
        .align 4
nn_ew:  NENT                            # a2 = działanie 0 + 1 - 2 * ; ( a b c -- ) c = a op b
        mov     a15, a2
        call0   nn_pop
        mov     a13, a2
        mov     a14, a3
        call0   nn_two
        bne     a4, a14, nn_dim
1:      beqz    a4, 9f
        l32i    a5, a2, 0
        l32i    a6, a3, 0
        bnez    a15, 2f
        add     a5, a5, a6
        j       8f
2:      bbsi    a15, 1, 3f
        sub     a5, a5, a6
        j       8f
3:      FMUL    a5, a5, a6, a7
8:      s32i    a5, a13, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a13, a13, 4
        addi    a4, a4, -1
        j       1b
9:      NLEAVE
        .align 4
w_tadd: ENT                             # t+ ( a b c -- ) c = a+b
        movi    a2, 0
        call0   nn_ew
        LEAVE
        .align 4
w_tsub: ENT                             # t- ( a b c -- ) c = a-b
        movi    a2, 1
        call0   nn_ew
        LEAVE
        .align 4
w_tmul: ENT                             # t* ( a b c -- ) c = a*b (element po elemencie)
        movi    a2, 2
        call0   nn_ew
        LEAVE
        .align 4
w_taxpy: NENT                           # taxpy ( a f b -- ) b = b + f*a
        call0   nn_pop
        mov     a13, a2
        mov     a14, a3
        call0   pd_pop
        mov     a15, a2
        call0   nn_pop
        bne     a3, a14, nn_dim
1:      beqz    a3, 2f
        l32i    a5, a2, 0
        FMUL    a5, a5, a15, a6
        l32i    a6, a13, 0
        add     a5, a5, a6
        s32i    a5, a13, 0
        addi    a2, a2, 4
        addi    a13, a13, 4
        addi    a3, a3, -1
        j       1b
2:      NLEAVE

# ─── redukcje ─────────────────────────────────────────────────────
        .align 4
w_tsum: ENT                             # tsum ( t -- f )
        call0   nn_pop
        movi    a4, 0
1:      beqz    a3, 2f
        l32i    a5, a2, 0
        add     a4, a4, a5
        addi    a2, a2, 4
        addi    a3, a3, -1
        j       1b
2:      mov     a2, a4
        j       wpush
        .align 4
w_argmax: ENT                           # argmax ( t -- i ) indeks największego
        call0   nn_pop
        movi    a4, 0                   # i
        movi    a6, 0                   # najlepszy indeks
        l32i    a7, a2, 0               # najlepsza wartość
1:      bgeu    a4, a3, 2f
        l32i    a5, a2, 0
        bge     a7, a5, 3f
        mov     a7, a5
        mov     a6, a4
3:      addi    a2, a2, 4
        addi    a4, a4, 1
        j       1b
2:      mov     a2, a6
        j       wpush

# ─── algebra: macierz x wektor ────────────────────────────────────
        .align 4
nn_wxy0:                                # a2 tryb; ( W x y -- ) -> a13 W a14 r a15 c a8 x a11 y
        addi    a1, a1, -32             #   tryb 0: x dł. c, y dł. r; 1: x dł. r, y dł. c
        s32i    a0, a1, 0               #   (a8.. zapisał wołający)
        s32i    a2, a1, 4
        call0   nn_pop
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        call0   nn_pop
        mov     a8, a2
        s32i    a3, a1, 16
        call0   nn_pop
        mov     a13, a2
        mov     a14, a4
        mov     a15, a5
        l32i    a11, a1, 8
        l32i    a2, a1, 16
        l32i    a3, a1, 12
        l32i    a4, a1, 4
        bnez    a4, 1f
        bne     a2, a15, nn_dim
        bne     a3, a14, nn_dim
        j       2f
1:      bne     a2, a14, nn_dim
        bne     a3, a15, nn_dim
2:      beq     a8, a11, nn_dim         # wynik nie może nadpisać wejścia
        l32i    a0, a1, 0
        addi    a1, a1, 32
        ret
        .align 4
w_mxv:  NENT                            # mxv ( W x y -- ) y = W*x
        movi    a2, 0
        call0   nn_wxy0
        mov     a7, a14                 # wiersze
1:      beqz    a7, 9f
        movi    a2, 0
        mov     a3, a8
        mov     a4, a15
        bbci    a4, 0, 2f               # nieparzysta liczba kolumn: jedna osobno
        l32i    a5, a13, 0
        l32i    a6, a3, 0
        FMUL    a5, a5, a6, a0
        add     a2, a2, a5
        addi    a13, a13, 4
        addi    a3, a3, 4
2:      srli    a4, a4, 1
        beqz    a4, 3f
4:      l32i    a5, a13, 0              # po dwie
        l32i    a6, a3, 0
        FMUL    a5, a5, a6, a0
        add     a2, a2, a5
        l32i    a5, a13, 4
        l32i    a6, a3, 4
        FMUL    a5, a5, a6, a0
        add     a2, a2, a5
        addi    a13, a13, 8
        addi    a3, a3, 8
        addi    a4, a4, -1
        bnez    a4, 4b
3:      s32i    a2, a11, 0
        addi    a11, a11, 4
        addi    a7, a7, -1
        j       1b
9:      NLEAVE
        .align 4
w_mtxv: NENT                            # mtxv ( W d e -- ) e = W^T * d
        movi    a2, 1
        call0   nn_wxy0
        mov     a2, a11
        mov     a3, a15
        movi    a4, 0
1:      beqz    a3, 2f
        s32i    a4, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        j       1b
2:      mov     a7, a14
3:      beqz    a7, 9f
        l32i    a6, a8, 0               # d_i
        addi    a8, a8, 4
        mov     a3, a11
        mov     a4, a15
        bbci    a4, 0, 6f
        l32i    a5, a13, 0
        FMUL    a5, a5, a6, a2
        l32i    a2, a3, 0
        add     a5, a5, a2
        s32i    a5, a3, 0
        addi    a13, a13, 4
        addi    a3, a3, 4
6:      srli    a4, a4, 1
        beqz    a4, 5f
4:      l32i    a5, a13, 0
        FMUL    a5, a5, a6, a2
        l32i    a2, a3, 0
        add     a5, a5, a2
        s32i    a5, a3, 0
        l32i    a5, a13, 4
        FMUL    a5, a5, a6, a2
        l32i    a2, a3, 4
        add     a5, a5, a2
        s32i    a5, a3, 4
        addi    a13, a13, 8
        addi    a3, a3, 8
        addi    a4, a4, -1
        bnez    a4, 4b
5:      addi    a7, a7, -1
        j       3b
9:      NLEAVE
        .align 4
w_outer: NENT                           # outer+ ( d x f W -- ) W = W + f * d x^T
        call0   nn_pop
        mov     a13, a2
        mov     a14, a4
        mov     a15, a5
        call0   pd_pop
        s32i    a2, a1, 24              # f
        call0   nn_pop
        bne     a3, a15, nn_dim
        mov     a11, a2                 # x
        call0   nn_pop
        bne     a3, a14, nn_dim
        mov     a8, a2                  # d
1:      beqz    a14, 9f
        l32i    a6, a8, 0
        l32i    a5, a1, 24
        FMUL    a6, a6, a5, a7          # g = f*d_i
        addi    a8, a8, 4
        mov     a3, a11
        mov     a4, a15
        bbci    a4, 0, 4f
        l32i    a5, a3, 0
        FMUL    a5, a5, a6, a7
        l32i    a7, a13, 0
        add     a5, a5, a7
        s32i    a5, a13, 0
        addi    a13, a13, 4
        addi    a3, a3, 4
4:      srli    a4, a4, 1
        beqz    a4, 3f
2:      l32i    a5, a3, 0
        FMUL    a5, a5, a6, a7
        l32i    a7, a13, 0
        add     a5, a5, a7
        s32i    a5, a13, 0
        l32i    a5, a3, 4
        FMUL    a5, a5, a6, a7
        l32i    a7, a13, 4
        add     a5, a5, a7
        s32i    a5, a13, 4
        addi    a13, a13, 8
        addi    a3, a3, 8
        addi    a4, a4, -1
        bnez    a4, 2b
3:      addi    a14, a14, -1
        j       1b
9:      NLEAVE

# ─── aktywacje (w miejscu) ────────────────────────────────────────
        .align 4
w_relu: ENT                             # relu ( t -- )
        call0   nn_pop
        movi    a4, 0
1:      beqz    a3, 2f
        l32i    a5, a2, 0
        max     a5, a5, a4
        s32i    a5, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        j       1b
2:      LEAVE
        .align 4
nn_act: NENT                            # a2 = 0 sigmoid / 1 tanh; ( t -- )
        mov     a15, a2
        call0   nn_pop
        mov     a13, a2
        mov     a14, a3
1:      beqz    a14, 9f
        l32i    a2, a13, 0
        beqz    a15, 2f
        add     a2, a2, a2              # tanh(x) = 2*sig(2x) - 1
2:      call0   nn_sig
        beqz    a15, 3f
        add     a2, a2, a2
        movi    a3, 65536
        sub     a2, a2, a3
3:      s32i    a2, a13, 0
        addi    a13, a13, 4
        addi    a14, a14, -1
        j       1b
9:      NLEAVE
        .align 4
w_sigm: ENT                             # sigmoid ( t -- )
        movi    a2, 0
        call0   nn_act
        LEAVE
        .align 4
w_tanh: ENT                             # tanh ( t -- )
        movi    a2, 1
        call0   nn_act
        LEAVE
        .align 4
w_softmax: NENT                         # softmax ( t -- ) exp(x-max) / suma
        call0   nn_pop
        mov     a13, a2
        mov     a14, a3
        l32i    a15, a2, 0              # max
1:      beqz    a3, 2f
        l32i    a4, a2, 0
        max     a15, a15, a4
        addi    a2, a2, 4
        addi    a3, a3, -1
        j       1b
2:      movi    a11, 0                  # suma
        mov     a8, a14
3:      beqz    a8, 4f
        addi    a8, a8, -1
        addx4   a4, a8, a13
        l32i    a2, a4, 0
        sub     a2, a15, a2
        call0   nn_expn
        addx4   a4, a8, a13
        s32i    a2, a4, 0
        add     a11, a11, a2
        j       3b
4:      beqz    a14, 9f
        addi    a14, a14, -1
        addx4   a4, a14, a13
        l32i    a2, a4, 0
        slli    a2, a2, 15
        quou    a2, a2, a11
        add     a2, a2, a2
        s32i    a2, a4, 0
        j       4b
9:      NLEAVE

# ─── druk ─────────────────────────────────────────────────────────
        .align 4
w_tdot: NENT                            # t. ( t -- ) wiersz po wierszu (bez a13..a15: woła I/O)
        call0   nn_pop
        mov     a8, a2
        s32i    a4, a1, 24              # wiersze
        s32i    a5, a1, 28              # kolumny
1:      l32i    a2, a1, 24
        beqz    a2, 9f
        l32i    a11, a1, 28
2:      beqz    a11, 3f
        l32i    a2, a8, 0
        call0   pd_push
        call0   w_fdot
        addi    a8, a8, 4
        addi    a11, a11, -1
        j       2b
3:      movi    a2, 10
        call0   putc
        l32i    a2, a1, 24
        addi    a2, a2, -1
        s32i    a2, a1, 24
        j       1b
9:      NLEAVE

        .section .rodata
        .align 4
nn_e2:  .word   65536, 62757, 60097, 57549, 55109, 52773, 50535, 48393, 46341, 44376, 42495, 40693, 38968, 37316, 35734, 34219, 32768                    # 2^(-k/16) w 16.16
s_nnt:  .asciz  "NN: to nie tensor\n"
s_nndim: .asciz "NN: zle wymiary\n"
s_nnmem: .asciz "NN: brak pamieci (nnreset?)\n"
        .section .t2, "ax"              # IRAM 0x40078000 (obszar pamięci podręcznej rdzenia 1)
