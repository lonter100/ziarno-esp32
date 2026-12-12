# ═══ X25519 (RFC 7748): wymiana kluczy ECDHE dla TLS ═══
#  Liczby mod p = 2^255 - 19 jako 8 słów 32 b (od najmłodszego), trzymane < 2^256
#  (redukcja częściowa: 2^256 = 38 mod p); pełna redukcja tylko na wyjściu.
#  Konwencja jak w tls.S: call0, a2..a7 niszczone, a8..a11 zachowane.
#  Drabinka nie jest stała czasowo (zamiana przez warunkowe kopiowanie) — klucz jest
#  jednorazowy (nowy przy każdym połączeniu), więc pomiar czasu niewiele by dał.
        .text
        .equ XB,      NBIG+0x10         # obszar roboczy (liczby RSA nieużywane przy ECDHE)
        .equ X_T,     XB                # iloczyn 16 słów
        .equ X_X1,    XB+0x040
        .equ X_X2,    XB+0x060
        .equ X_Z2,    XB+0x080
        .equ X_X3,    XB+0x0A0
        .equ X_Z3,    XB+0x0C0
        .equ X_A,     XB+0x0E0
        .equ X_AA,    XB+0x100
        .equ X_B,     XB+0x120
        .equ X_BB,    XB+0x140
        .equ X_E,     XB+0x160
        .equ X_C,     XB+0x180
        .equ X_D,     XB+0x1A0
        .equ X_DA,    XB+0x1C0
        .equ X_CB,    XB+0x1E0
        .equ X_K,     XB+0x200          # skalar (32 B, przycięty)
        .equ X_R,     XB+0x220          # wynik / potęga
        .equ X_Q,     XB+0x240
        .equ X_SP,    XB+0x260          # klucz publiczny serwera (z ServerKeyExchange)
        .equ X_PRIV,  XB+0x280          # nasz klucz prywatny (losowy przy każdym połączeniu)
        .equ X_PUB,   XB+0x2A0          # nasz klucz publiczny

        .align  4
fe_mul:                                 # a2 = r, a3 = a, a4 = b: r = a*b (mod p, częściowo)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        s32i    a2, a1, 20
        movi    a5, X_T                 # T = 0
        movi    a6, 16
        movi    a7, 0
1:      s32i    a7, a5, 0
        addi    a5, a5, 4
        addi    a6, a6, -1
        bnez    a6, 1b
        movi    a8, 0                   # i
2:      addx4   a5, a8, a3
        l32i    a9, a5, 0               # a[i]
        movi    a10, 0                  # przeniesienie
        movi    a11, 0                  # j
        movi    a5, X_T
        addx4   a5, a8, a5              # &T[i]
3:      addx4   a6, a11, a4
        l32i    a6, a6, 0               # b[j]
        mull    a7, a9, a6
        muluh   a6, a9, a6              # (a6:a7) = a[i]*b[j]
        l32i    a2, a5, 0
        add     a7, a7, a2
        bgeu    a7, a2, 4f
        addi    a6, a6, 1
4:      add     a7, a7, a10
        bgeu    a7, a10, 5f
        addi    a6, a6, 1
5:      s32i    a7, a5, 0
        mov     a10, a6
        addi    a5, a5, 4
        addi    a11, a11, 1
        bnei    a11, 8, 3b
        s32i    a10, a5, 0              # T[i+8]
        addi    a8, a8, 1
        bnei    a8, 8, 2b
        l32i    a2, a1, 20              # r = T[0..7] + 38 * T[8..15]
        movi    a5, X_T
        movi    a10, 0
        movi    a11, 8
        movi    a9, 38
6:      l32i    a6, a5, 32
        mull    a7, a6, a9
        muluh   a6, a6, a9
        l32i    a8, a5, 0
        add     a7, a7, a8
        bgeu    a7, a8, 7f
        addi    a6, a6, 1
7:      add     a7, a7, a10
        bgeu    a7, a10, 8f
        addi    a6, a6, 1
8:      s32i    a7, a2, 0
        mov     a10, a6
        addi    a2, a2, 4
        addi    a5, a5, 4
        addi    a11, a11, -1
        bnez    a11, 6b
        l32i    a2, a1, 20
        mull    a10, a10, a9            # przeniesienie (< 2^6) * 38
        call0   fe_fold
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
fe_fold:                                # a2 = r, a10 = dodaj (mała); przeniesienie z 2^256 -> +38
        mov     a5, a2
        movi    a6, 8
1:      l32i    a7, a5, 0
        add     a7, a7, a10
        s32i    a7, a5, 0
        movi    a3, 0
        bgeu    a7, a10, 2f
        movi    a3, 1
2:      mov     a10, a3
        addi    a5, a5, 4
        addi    a6, a6, -1
        beqz    a10, 3f
        bnez    a6, 1b
        movi    a10, 38                 # przeniesienie za 2^256
        j       fe_fold
3:      ret

        .align  4
fe_add:                                 # a2 = r, a3 = a, a4 = b
        mov     a5, a2
        movi    a6, 8
        movi    a10, 0
1:      l32i    a7, a3, 0
        add     a7, a7, a10
        movi    a10, 0
        l32i    a2, a3, 0
        bgeu    a7, a2, 2f
        movi    a10, 1
2:      l32i    a2, a4, 0
        add     a7, a7, a2
        bgeu    a7, a2, 3f
        movi    a10, 1
3:      s32i    a7, a5, 0
        addi    a3, a3, 4
        addi    a4, a4, 4
        addi    a5, a5, 4
        addi    a6, a6, -1
        bnez    a6, 1b
        addi    a2, a5, -32
        beqz    a10, 9f
        movi    a10, 38
        j       fe_fold
9:      ret

        .align  4
fe_sub:                                 # a2 = r, a3 = a, a4 = b: r = a - b (mod p, częściowo)
        addi    a1, a1, -16
        s32i    a8, a1, 0
        s32i    a9, a1, 4
        mov     a5, a2
        movi    a6, 8
        movi    a10, 0                  # pożyczka
1:      l32i    a7, a3, 0
        l32i    a2, a4, 0
        sub     a8, a7, a2
        movi    a9, 0
        bgeu    a7, a2, 2f
        movi    a9, 1
2:      sub     a7, a8, a10
        bgeu    a8, a10, 3f
        movi    a9, 1
3:      mov     a10, a9
        s32i    a7, a5, 0
        addi    a3, a3, 4
        addi    a4, a4, 4
        addi    a5, a5, 4
        addi    a6, a6, -1
        bnez    a6, 1b
        addi    a2, a5, -32
        beqz    a10, 9f
        movi    a10, 38                 # wynik + 2^256 -> odejmij 38 (mod p)
4:      mov     a5, a2
        movi    a6, 8
5:      l32i    a7, a5, 0
        sub     a3, a7, a10
        movi    a4, 0
        bgeu    a7, a10, 6f
        movi    a4, 1
6:      s32i    a3, a5, 0
        mov     a10, a4
        addi    a5, a5, 4
        addi    a6, a6, -1
        beqz    a10, 9f
        bnez    a6, 5b
        movi    a10, 38                 # znów pod zero: jeszcze raz
        j       4b
9:      l32i    a8, a1, 0
        l32i    a9, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
fe_cpy:                                 # a2 = r, a3 = a (32 B)
        movi    a4, 8
1:      l32i    a5, a3, 0
        s32i    a5, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        ret

        .align  4
fe_set:                                 # a2 = r, a3 = mała liczba
        s32i    a3, a2, 0
        movi    a3, 0
        movi    a4, 7
1:      addi    a2, a2, 4
        s32i    a3, a2, 0
        addi    a4, a4, -1
        bnez    a4, 1b
        ret

        .align  4
fe_swap:                                # a2, a3 = adresy: zamień 32 B
        movi    a4, 8
1:      l32i    a5, a2, 0
        l32i    a6, a3, 0
        s32i    a6, a2, 0
        s32i    a5, a3, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        ret

        .align  4
fe_full:                                # a2 = r: pełna redukcja (r < p)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        movi    a8, 2                   # (wołający nie trzyma nic w a8 — x25519 zachowuje)
1:      movi    a2, X_Q                 # t = r + 19; gdy t >= 2^255: r = t - 2^255
        l32i    a3, a1, 4
        call0   fe_cpy
        movi    a2, X_Q
        movi    a10, 19
        call0   fe_fold
        movi    a2, X_Q
        l32i    a3, a2, 28
        bbci    a3, 31, 2f
        slli    a3, a3, 1
        srli    a3, a3, 1
        s32i    a3, a2, 28
        l32i    a2, a1, 4
        movi    a3, X_Q
        call0   fe_cpy
2:      addi    a8, a8, -1
        bnez    a8, 1b
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
x25519:                                 # a2 = wynik 32 B, a3 = skalar 32 B, a4 = u 32 B (bajty LE)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        s32i    a2, a1, 20
        mov     a8, a3
        movi    a2, X_K                 # skalar: kopia przycięta
        movi    a5, 0
1:      add     a6, a8, a5
        l8ui    a6, a6, 0
        add     a7, a2, a5
        s8i     a6, a7, 0
        addi    a5, a5, 1
        bnei    a5, 32, 1b
        l8ui    a6, a2, 0
        movi    a7, 248
        and     a6, a6, a7
        s8i     a6, a2, 0
        l8ui    a6, a2, 31
        movi    a7, 127
        and     a6, a6, a7
        movi    a7, 64
        or      a6, a6, a7
        s8i     a6, a2, 31
        movi    a2, X_X1                # x1 = u (bit 255 wyzerowany)
        movi    a5, 0
2:      add     a6, a4, a5
        l8ui    a6, a6, 0
        add     a7, a2, a5
        s8i     a6, a7, 0
        addi    a5, a5, 1
        bnei    a5, 32, 2b
        l32i    a6, a2, 28
        slli    a6, a6, 1
        srli    a6, a6, 1
        s32i    a6, a2, 28
        movi    a2, X_X2
        movi    a3, 1
        call0   fe_set
        movi    a2, X_Z2
        movi    a3, 0
        call0   fe_set
        movi    a2, X_X3
        movi    a3, X_X1
        call0   fe_cpy
        movi    a2, X_Z3
        movi    a3, 1
        call0   fe_set
        movi    a9, 0                   # swap
        movi    a8, 254                 # t
3:      movi    a2, X_K
        srli    a3, a8, 3
        add     a2, a2, a3
        l8ui    a2, a2, 0
        extui   a3, a8, 0, 3
        ssr     a3
        srl     a2, a2
        extui   a11, a2, 0, 1           # k_t
        xor     a9, a9, a11
        beqz    a9, 4f
        movi    a2, X_X2
        movi    a3, X_X3
        call0   fe_swap
        movi    a2, X_Z2
        movi    a3, X_Z3
        call0   fe_swap
4:      mov     a9, a11
        movi    a2, X_A                 # A = x2 + z2
        movi    a3, X_X2
        movi    a4, X_Z2
        call0   fe_add
        movi    a2, X_AA                # AA = A^2
        movi    a3, X_A
        movi    a4, X_A
        call0   fe_mul
        movi    a2, X_B                 # B = x2 - z2
        movi    a3, X_X2
        movi    a4, X_Z2
        call0   fe_sub
        movi    a2, X_BB                # BB = B^2
        movi    a3, X_B
        movi    a4, X_B
        call0   fe_mul
        movi    a2, X_E                 # E = AA - BB
        movi    a3, X_AA
        movi    a4, X_BB
        call0   fe_sub
        movi    a2, X_C                 # C = x3 + z3
        movi    a3, X_X3
        movi    a4, X_Z3
        call0   fe_add
        movi    a2, X_D                 # D = x3 - z3
        movi    a3, X_X3
        movi    a4, X_Z3
        call0   fe_sub
        movi    a2, X_DA                # DA = D * A
        movi    a3, X_D
        movi    a4, X_A
        call0   fe_mul
        movi    a2, X_CB                # CB = C * B
        movi    a3, X_C
        movi    a4, X_B
        call0   fe_mul
        movi    a2, X_X3                # x3 = (DA + CB)^2
        movi    a3, X_DA
        movi    a4, X_CB
        call0   fe_add
        movi    a2, X_X3
        movi    a3, X_X3
        movi    a4, X_X3
        call0   fe_mul
        movi    a2, X_Z3                # z3 = x1 * (DA - CB)^2
        movi    a3, X_DA
        movi    a4, X_CB
        call0   fe_sub
        movi    a2, X_Z3
        movi    a3, X_Z3
        movi    a4, X_Z3
        call0   fe_mul
        movi    a2, X_Z3
        movi    a3, X_X1
        movi    a4, X_Z3
        call0   fe_mul
        movi    a2, X_X2                # x2 = AA * BB
        movi    a3, X_AA
        movi    a4, X_BB
        call0   fe_mul
        movi    a2, X_C                 # z2 = E * (AA + a24 * E)
        movi    a3, 121665
        call0   fe_set
        movi    a2, X_C
        movi    a3, X_C
        movi    a4, X_E
        call0   fe_mul
        movi    a2, X_C
        movi    a3, X_C
        movi    a4, X_AA
        call0   fe_add
        movi    a2, X_Z2
        movi    a3, X_E
        movi    a4, X_C
        call0   fe_mul
        addi    a8, a8, -1
        bgez    a8, 3b
        beqz    a9, 5f
        movi    a2, X_X2
        movi    a3, X_X3
        call0   fe_swap
        movi    a2, X_Z2
        movi    a3, X_Z3
        call0   fe_swap
5:      movi    a2, X_R                 # R = z2^(p-2) = z2^(2^255 - 21)
        movi    a3, 1
        call0   fe_set
        movi    a8, 254                 # bity wykładnika od 254: wszystkie 1 oprócz 2 i 4
6:      movi    a2, X_R
        movi    a3, X_R
        movi    a4, X_R
        call0   fe_mul
        beqi    a8, 2, 7f
        beqi    a8, 4, 7f
        movi    a2, X_R
        movi    a3, X_R
        movi    a4, X_Z2
        call0   fe_mul
7:      addi    a8, a8, -1
        bgez    a8, 6b
        movi    a2, X_R                 # wynik = x2 * z2^-1
        movi    a3, X_X2
        movi    a4, X_R
        call0   fe_mul
        movi    a2, X_R
        call0   fe_full
        l32i    a2, a1, 20              # bajty LE
        movi    a3, X_R
        movi    a5, 0
8:      add     a6, a3, a5
        l8ui    a6, a6, 0
        add     a7, a2, a5
        s8i     a6, a7, 0
        addi    a5, a5, 1
        bnei    a5, 32, 8b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret
