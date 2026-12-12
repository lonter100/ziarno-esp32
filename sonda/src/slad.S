/* ŚLAD: zapis każdej instrukcji zapisu do rejestrów radia, krok po kroku.
 *
 * ICOUNT = -2 i icountlevel = 4: przed każdą instrukcją (na poziomach
 * przerwań < 4) wyjątek debugowania (poziom 6). IDF kieruje go do słabego
 * symbolu xt_debugexception — ten plik daje własny. Procedura dekoduje
 * instrukcję pod EPC6 (jeszcze niewykonaną): dla zapisu (s32i, s32i.n,
 * s16i, s8i, s32ri, s32c1i) liczy adres i wartość z rejestrów przerwanego
 * kodu; gdy adres należy do bloków radia, wysyła ramkę przez UART0:
 *   [0] 0xA0|rozmiar(1,2,3=4B) [1..4] adres [5..8] wartość
 *   [9..10] instrukcji od poprzedniej ramki (nasycone) [11] xor bajtów 0..10
 *   0xB0|rozmiar: odczyt (wartość po wykonaniu; powtórzenia tego samego pomijane)
 * slad_znak(k) wysyła ramkę 0xAF z k jako adresem (znacznik etapu).
 */
        .section .iram1, "ax"
        .literal_position
        .align  4
        .global xt_debugexception
        .type   xt_debugexception, @function
xt_debugexception:
        movi    a0, slad_r
        s32i    a1, a0, 4
        s32i    a2, a0, 8
        s32i    a3, a0, 12
        s32i    a4, a0, 16
        s32i    a5, a0, 20
        s32i    a6, a0, 24
        s32i    a7, a0, 28
        s32i    a8, a0, 32
        s32i    a9, a0, 36
        s32i    a10, a0, 40
        s32i    a11, a0, 44
        s32i    a12, a0, 48
        s32i    a13, a0, 52
        s32i    a14, a0, 56
        s32i    a15, a0, 60
        rsr     a1, excsave6
        s32i    a1, a0, 0
        rsr     a1, sar
        s32i    a1, a0, 64
        mov     a15, a0                 /* a15 = slad_r */
        rsr     a2, debugcause
        bbci    a2, 0, .Lstoj           /* nie ICOUNT: nie obsługujemy */
        l32i    a3, a15, 68             /* licznik instrukcji */
        addi    a3, a3, 1
        s32i    a3, a15, 68
        l32i    a3, a15, 72             /* odczyt z poprzedniego kroku: wartość jest już w t */
        beqz    a3, .Ldek
        movi    a4, 0
        s32i    a4, a15, 72
        addi    a3, a3, -1
        addx4   a3, a3, a15
        l32i    a10, a3, 0
        l32i    a9, a15, 76
        l32i    a12, a15, 80
        call0   .Lmaska
        l32i    a3, a15, 84             /* ten sam adres i wartość co ostatnio: pomiń (pętle czekania) */
        bne     a3, a9, 1f
        l32i    a3, a15, 88
        beq     a3, a10, .Ldek
1:      s32i    a9, a15, 84
        s32i    a10, a15, 88
        movi    a2, 0xB0
        or      a2, a2, a12
        call0   .Lramka
.Ldek:  rsr     a2, epc6                /* następna instrukcja */
        movi    a5, -4
        and     a6, a2, a5
        l32i    a7, a6, 0
        l32i    a8, a6, 4
        extui   a9, a2, 0, 2
        slli    a9, a9, 3
        ssr     a9
        src     a7, a8, a7              /* a7 = bajty instrukcji od PC */
        extui   a9, a7, 0, 4            /* op0 */
        movi    a10, 9
        beq     a9, a10, .Ln32s
        movi    a10, 8
        beq     a9, a10, .Ln32l
        bnei    a9, 2, .Lkoniec
        extui   a10, a7, 12, 4          /* r */
        extui   a11, a7, 16, 8          /* imm8 */
        movi    a12, 3                  /* zapisy: s32i, s32c1i, s32ri */
        movi    a13, 6
        beq     a10, a13, .Lsx4
        movi    a13, 14
        beq     a10, a13, .Lsx4
        movi    a13, 15
        beq     a10, a13, .Lsx4
        movi    a12, 2                  /* s16i */
        bnei    a10, 5, 1f
        slli    a11, a11, 1
        j       .Lsw
1:      movi    a12, 1                  /* s8i */
        beqi    a10, 4, .Lsw
        movi    a12, 3                  /* odczyty: l32i, l32ai */
        movi    a13, 2
        beq     a10, a13, .Llx4
        movi    a13, 11
        beq     a10, a13, .Llx4
        movi    a12, 1                  /* l8ui */
        beqz    a10, .Llw
        movi    a12, 2                  /* l16ui, l16si */
        slli    a11, a11, 1
        beqi    a10, 1, .Llw
        movi    a13, 9
        beq     a10, a13, .Llw
        j       .Lkoniec
.Ln32l: extui   a11, a7, 12, 4
        movi    a12, 3
.Llx4:  slli    a11, a11, 2
.Llw:   call0   .Ladr
        beqz    a2, .Lkoniec
        extui   a3, a7, 4, 4            /* t + 1: wartość odczytamy w następnym kroku */
        addi    a3, a3, 1
        s32i    a3, a15, 72
        s32i    a9, a15, 76
        s32i    a12, a15, 80
        j       .Lkoniec
.Ln32s: extui   a11, a7, 12, 4
        movi    a12, 3
.Lsx4:  slli    a11, a11, 2
.Lsw:   call0   .Ladr
        beqz    a2, .Lkoniec
        extui   a10, a7, 4, 4           /* t: dane */
        addx4   a10, a10, a15
        l32i    a10, a10, 0
        call0   .Lmaska
        movi    a3, 0
        s32i    a3, a15, 84             /* po zapisie odczyty znów raportowane */
        movi    a2, 0xA0
        or      a2, a2, a12
        call0   .Lramka
.Lkoniec:
        movi    a2, -2                  /* następny krok */
        wsr     a2, icount
        isync
        l32i    a1, a15, 64
        wsr     a1, sar
        l32i    a0, a15, 0
        l32i    a1, a15, 4
        l32i    a2, a15, 8
        l32i    a3, a15, 12
        l32i    a4, a15, 16
        l32i    a5, a15, 20
        l32i    a6, a15, 24
        l32i    a7, a15, 28
        l32i    a8, a15, 32
        l32i    a9, a15, 36
        l32i    a10, a15, 40
        l32i    a11, a15, 44
        l32i    a12, a15, 48
        l32i    a13, a15, 52
        l32i    a14, a15, 56
        l32i    a15, a15, 60
        rfi     6
.Lstoj: j       .Lstoj

        .align  4
.Ladr:                                  /* a9 = reg[s] + a11, alias 0x600xxxxx -> 0x3FFxxxxx; a2 = 1 gdy blok radia */
        extui   a9, a7, 8, 4
        addx4   a9, a9, a15
        l32i    a9, a9, 0
        add     a9, a9, a11
        extui   a4, a9, 18, 14
        movi    a13, 0x1800             /* 0x60000000 >> 18 */
        bne     a4, a13, 2f
        movi    a13, 0x60000000 - 0x3FF40000
        sub     a9, a9, a13
2:      movi    a13, slad_zak
        movi    a2, 0
3:      l32i    a14, a13, 0
        beqz    a14, 9f
        bltu    a9, a14, 4f
        l32i    a14, a13, 4
        bltu    a9, a14, 8f
4:      addi    a13, a13, 8
        j       3b
8:      movi    a2, 1
9:      ret

        .align  4
.Lmaska:                                /* a10 &= maska rozmiaru a12 */
        bnei    a12, 1, 1f
        extui   a10, a10, 0, 8
        ret
1:      bnei    a12, 2, 2f
        extui   a10, a10, 0, 16
2:      ret

        .align  4
.Lramka:                                /* a2 typ, a9 adres, a10 wartość -> 12 bajtów; niszczy a2-a8, a11, a13, a14 */
        mov     a14, a0
        l32i    a11, a15, 68
        movi    a13, 65535
        minu    a11, a11, a13
        movi    a13, 0
        s32i    a13, a15, 68
        mov     a8, a2
        call0   .Lbajt
        mov     a5, a9
        call0   .Lslowo
        mov     a5, a10
        call0   .Lslowo
        mov     a2, a11
        xor     a8, a8, a2
        call0   .Lbajt
        extui   a2, a11, 8, 8
        xor     a8, a8, a2
        call0   .Lbajt
        extui   a2, a8, 0, 8
        call0   .Lbajt
        mov     a0, a14
        ret

        .align  4
.Lslowo:                                /* a5 = słowo: 4 bajty, xor do a8 (a0 = powrót) */
        mov     a6, a0
        movi    a7, 4
7:      extui   a2, a5, 0, 8
        xor     a8, a8, a2
        call0   .Lbajt
        srli    a5, a5, 8
        addi    a7, a7, -1
        bnez    a7, 7b
        mov     a0, a6
        ret
        .align  4
.Lbajt:                                 /* a2 = bajt -> UART0 (czeka na miejsce); niszczy a3, a4 */
        movi    a3, 0x3FF40000
8:      l32i    a4, a3, 0x1C
        extui   a4, a4, 16, 8
        addi    a4, a4, -120
        bgez    a4, 8b
        s32i    a2, a3, 0
        memw
        ret

        .global slad_start
        .type   slad_start, @function
        .align  4
slad_start:                             /* od następnej instrukcji: krok po kroku */
        entry   a1, 16
        movi    a2, slad_r
        movi    a3, 0
        s32i    a3, a2, 68
        s32i    a3, a2, 72
        s32i    a3, a2, 84
        movi    a2, -2
        wsr     a2, icount
        movi    a2, 4
        wsr     a2, icountlevel
        isync
        retw

        .global slad_stop
        .type   slad_stop, @function
        .align  4
slad_stop:
        entry   a1, 16
        movi    a2, 0
        wsr     a2, icountlevel
        isync
        retw

        .global slad_znak
        .type   slad_znak, @function
        .align  4
slad_znak:                              /* a2 = numer znacznika (bez śledzenia w trakcie) */
        entry   a1, 32
        rsil    a9, 15
        mov     a11, a0                 /* call0 niszczy a0 (powrót retw) */
        mov     a10, a2
        movi    a15, slad_r
        movi    a2, 0xAF
        mov     a8, a2
        call0   .Lbajt
        mov     a5, a10
        call0   .Lslowo
        movi    a5, 0
        call0   .Lslowo
        movi    a2, 0
        call0   .Lbajt
        call0   .Lbajt
        extui   a2, a8, 0, 8
        call0   .Lbajt
        wsr     a9, ps
        rsync
        mov     a0, a11
        retw

        .data
        .align  4
        .global slad_r
slad_r: .space  96                      /* a0..a15, SAR, licznik, odczyt w toku {t+1, adres, rozmiar}, ostatni odczyt {adres, wartość} */
slad_zak:                               /* bloki radia (adresy 0x3FF..) */
        .word   0x3FF00000, 0x3FF01000  /* DPORT */
        .word   0x3FF45000, 0x3FF47000  /* FE2, FE */
        .word   0x3FF48000, 0x3FF49000  /* RTC, SENS, RTC_I2C */
        .word   0x3FF4A000, 0x3FF4B000
        .word   0x3FF4E000, 0x3FF4F000  /* sterownik I2C bloków analogowych */
        .word   0x3FF5C000, 0x3FF5E000  /* AGC, NRX, BB */
        .word   0x3FF66000, 0x3FF67000  /* APB */
        .word   0x3FF72000, 0x3FF76000  /* MAC */
        .word   0
