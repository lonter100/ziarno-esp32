# ═══ ed — liniowy edytor plików ════════════════════════════════════
#  l lista | a tekst dopisz | i n tekst wstaw przed n | d n usuń
#  r n tekst zastąp | w zapisz | q wyjdź
cmd_ed:
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        movi    a10, 0
        call0   getname
        beq     a2, a3, ed_bad
        call0   mkhdr
        movi    a2, EDITBUF+8
        mov     a3, a2
1:      l8ui    a4, a3, 0
        beqz    a4, 2f
        addi    a3, a3, 1
        j       1b
2:      call0   fs_find
        bltz    a2, 3f
        movi    a3, EDITBUF
        call0   fs_read
3:      movi    a2, EDITBUF
        l32i    a2, a2, 4
        call0   pdec
        movi    a2, s_bytes
        call0   puts
ed_loop:
        movi    a2, s_edp
        call0   puts
        call0   getline
        l8ui    a10, a9, 0
        addi    a9, a9, 1
        movi    a2, 'q'
        beq     a10, a2, ed_out
        movi    a2, 'l'
        beq     a10, a2, ed_list
        movi    a2, 'w'
        beq     a10, a2, ed_w
        movi    a2, 'a'
        beq     a10, a2, ed_app
        movi    a2, 'i'
        beq     a10, a2, ed_ins
        movi    a2, 'd'
        beq     a10, a2, ed_del
        movi    a2, 'r'
        beq     a10, a2, ed_rep
        beqz    a10, ed_loop
ed_bad: movi    a2, s_what
        call0   puts
        bnez    a10, ed_loop            # (a10 = 0 tylko przy złej nazwie)
ed_out: l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

ed_list:
        movi    a10, 1                  # numer linii
        movi    a8, EDITBUF+32
1:      call0   ed_end
        bgeu    a8, a2, ed_loop
        mov     a2, a10
        call0   pdec
        movi    a2, ' '
        call0   putc
2:      call0   ed_end
        bgeu    a8, a2, 3f
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        beqi    a2, 10, 3f
        call0   putc
        j       2b
3:      call0   crlf
        addi    a10, a10, 1
        j       1b

ed_w:   call0   save_editbuf
        j       ed_loop

ed_app: call0   ed_end                  # a tekst
        mov     a8, a2
        j       ed_put
ed_ins: call0   getnum                  # i n tekst
        call0   ed_lp
        mov     a8, a2
        j       ed_put
ed_del: call0   getnum                  # d n
        call0   ed_lp
        call0   ed_cut
        j       ed_loop
ed_rep: call0   getnum                  # r n tekst
        call0   ed_lp
        s32i    a2, a1, 8+0             # (pozycja: a8 niżej)
        mov     a8, a2
        call0   ed_cut
ed_put: l8ui    a2, a9, 0               # tekst od a9 (po jednej spacji)
        movi    a3, ' '
        bne     a2, a3, 1f
        addi    a9, a9, 1
1:      mov     a11, a9                 # długość
2:      l8ui    a2, a11, 0
        beqz    a2, 3f
        addi    a11, a11, 1
        j       2b
3:      sub     a11, a11, a9
        movi    a2, EDITBUF             # miejsce?
        l32i    a3, a2, 4
        add     a3, a3, a11
        addi    a3, a3, 1
        movi    a4, FS_MAX
        bltu    a4, a3, ed_bad
        s32i    a3, a2, 4               # nowa długość
        sub     a5, a3, a11
        addi    a5, a5, -1              # stara długość
        addi    a4, a2, 32
        add     a4, a4, a5              # stary koniec
        addi    a6, a11, 1              # przesunięcie
4:      bgeu    a8, a4, 5f              # przesuń ogon w prawo (od końca)
        addi    a4, a4, -1
        l8ui    a7, a4, 0
        add     a3, a4, a6
        s8i     a7, a3, 0
        j       4b
5:      beqz    a11, 6f                 # wpisz tekst + \n
        l8ui    a7, a9, 0
        s8i     a7, a8, 0
        addi    a8, a8, 1
        addi    a9, a9, 1
        addi    a11, a11, -1
        j       5b
6:      movi    a7, 10
        s8i     a7, a8, 0
        j       ed_loop

ed_end:                                 # -> a2 = koniec tekstu
        movi    a2, EDITBUF
        l32i    a3, a2, 4
        addi    a2, a2, 32
        add     a2, a2, a3
        ret

ed_lp:                                  # a2 = n -> a2 = początek linii n (albo koniec)
        movi    a3, EDITBUF
        l32i    a4, a3, 4
        addi    a3, a3, 32
        add     a4, a3, a4
        movi    a5, 1
1:      bgeu    a5, a2, 2f
        bgeu    a3, a4, 2f
        l8ui    a6, a3, 0
        addi    a3, a3, 1
        bnei    a6, 10, 1b
        addi    a5, a5, 1
        j       1b
2:      mov     a2, a3
        ret

ed_cut:                                 # a2 = początek linii: usuń ją razem z \n
        movi    a3, EDITBUF
        l32i    a4, a3, 4
        addi    a3, a3, 32
        add     a4, a3, a4              # koniec
        bgeu    a2, a4, 3f
        mov     a5, a2                  # a5 = za końcem linii
1:      bgeu    a5, a4, 2f
        l8ui    a6, a5, 0
        addi    a5, a5, 1
        bnei    a6, 10, 1b
2:      sub     a7, a5, a2              # ile usunąć
        mov     a3, a2
21:     bgeu    a5, a4, 22f             # przesuń ogon w lewo
        l8ui    a6, a5, 0
        s8i     a6, a3, 0
        addi    a3, a3, 1
        addi    a5, a5, 1
        j       21b
22:     movi    a3, EDITBUF
        l32i    a4, a3, 4
        sub     a4, a4, a7
        s32i    a4, a3, 4
3:      ret
