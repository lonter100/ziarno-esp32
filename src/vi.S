        .section .t2, "ax"              # IRAM 0x40078000
# ═══ vi — pełnoekranowy edytor (terminal ANSI + OLED) ══════════════
#  strzałki, Home/End, PgUp/PgDn, Del, Backspace, Enter (z wcięciem), Tab
#  ^S zapis  ^Q wyjście  ^R zapis+uruchom (błąd: kursor na linii)
#  ^K wytnij linię  ^U wklej  ^F szukaj  ^G idź do linii  ^L odśwież
#  Tekst w EDITBUF+32 (do 16256 B), długość w nagłówku EDITBUF+4.

        .equ VT,        EDITBUF+32
        .equ VI_ROWS,   20              # wierszy tekstu w terminalu
        .equ VI_CUR,    0               # kursor (przesunięcie w tekście)
        .equ VI_TOPL,   4               # pierwsza linia na ekranie terminala
        .equ VI_MOD,    8               # zmieniony
        .equ VI_COLW,   12              # kolumna docelowa przy ruchu w pionie (-1 brak)
        .equ VI_MSG,    16              # komunikat na pasku (raz)
        .equ VI_OTOP,   20              # pierwsza linia na OLED
        .equ VI_HOFF,   24              # przesunięcie poziome OLED
        .equ VI_QC,     28              # ^Q drugi raz = wyjście bez zapisu
        .equ VI_NEED,   32              # 0 kursor, 1 linia, 2 cały ekran
        .equ VI_CLIPN,  36              # bajtów w schowku
        .equ VI_FIND,   64              # szukany tekst (32 B)
        .equ VI_ROWB,   96              # wiersz OLED (16 B)

        .macro VG r, off
        movi    \r, VIV
        l32i    \r, \r, \off
        .endm
        .macro VS r, off, t
        movi    \t, VIV
        s32i    \r, \t, \off
        .endm
        .macro VLEN r
        movi    \r, EDITBUF
        l32i    \r, \r, 4
        .endm
        .macro NEED2
        movi    a6, 2
        movi    a7, VIV
        s32i    a6, a7, VI_NEED
        .endm
        .macro NEED1
        movi    a7, VIV
        l32i    a6, a7, VI_NEED
        bnez    a6, .Ln1\@
        movi    a6, 1
        s32i    a6, a7, VI_NEED
.Ln1\@:
        .endm
        .macro VMSG s
        movi    a2, \s
        movi    a3, VIV
        s32i    a2, a3, VI_MSG
        .endm

cmd_vi:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        call0   getname
        bne     a2, a3, 1f
        movi    a2, s_what
        call0   puts
        j       vi_ret
1:      s32i    a2, a1, 16
        s32i    a3, a1, 20
        call0   mkhdr
        l32i    a2, a1, 16
        l32i    a3, a1, 20
        call0   fs_find
        bltz    a2, 2f
        movi    a3, EDITBUF
        call0   fs_read
2:      movi    a2, VIV                 # stan od zera
        movi    a3, 0
        movi    a4, 24
3:      s32i    a3, a2, 0
        addi    a2, a2, 4
        addi    a4, a4, -1
        bnez    a4, 3b
        movi    a3, -1
        VS      a3, VI_COLW, a2
        call0   vi_enter

vi_loop:
        call0   vi_view
        call0   vi_draw
        call0   vi_oled
        call0   vi_key
        mov     a8, a2
        addi    a3, a8, -0x80           # ruch w pionie zachowuje kolumnę
        bltui   a3, 2, 1f
        addi    a3, a8, -0x86
        bltui   a3, 2, 1f
        movi    a3, -1
        VS      a3, VI_COLW, a4
1:      movi    a3, 17                  # inny klawisz niż ^Q kasuje potwierdzenie
        beq     a8, a3, 2f
        movi    a3, 0
        VS      a3, VI_QC, a4
2:      movi    a3, vi_keys             # tabela klawiszy sterujących
3:      l8ui    a4, a3, 0
        beqz    a4, 4f
        beq     a4, a8, 5f
        addi    a3, a3, 8
        j       3b
5:      l32i    a4, a3, 4
        jx      a4
4:      addi    a3, a8, -32             # znak drukowalny: wstaw
        movi    a4, 95
        bgeu    a3, a4, vi_loop
        mov     a2, a8
        call0   vi_insc
        NEED1
        j       vi_loop

vi_ret: l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

# ─── klawisze ──────────────────────────────────────────────────────
vk_up:  call0   vi_up
        j       vi_loop
vk_down:
        call0   vi_down
        j       vi_loop
vk_pgup:
        movi    a8, VI_ROWS
1:      call0   vi_up
        addi    a8, a8, -1
        bnez    a8, 1b
        j       vi_loop
vk_pgdn:
        movi    a8, VI_ROWS
1:      call0   vi_down
        addi    a8, a8, -1
        bnez    a8, 1b
        j       vi_loop
vk_left:
        VG      a2, VI_CUR
        beqz    a2, 1f
        addi    a2, a2, -1
        VS      a2, VI_CUR, a3
1:      j       vi_loop
vk_right:
        VG      a2, VI_CUR
        VLEN    a3
        bgeu    a2, a3, 1f
        addi    a2, a2, 1
        VS      a2, VI_CUR, a3
1:      j       vi_loop
vk_home:
        VG      a2, VI_CUR
        call0   vi_ls
        VS      a2, VI_CUR, a3
        j       vi_loop
vk_end: VG      a2, VI_CUR
        call0   vi_le
        VS      a2, VI_CUR, a3
        j       vi_loop
vk_bs:  VG      a2, VI_CUR
        beqz    a2, vi_loop
        addi    a2, a2, -1
        VS      a2, VI_CUR, a3
vk_del: VG      a2, VI_CUR              # usuń znak pod kursorem
        VLEN    a3
        bgeu    a2, a3, vi_loop
        movi    a3, VT
        add     a3, a3, a2
        l8ui    a3, a3, 0
        bnei    a3, 10, 1f
        NEED2
1:      NEED1
        VG      a2, VI_CUR
        movi    a3, 1
        call0   vi_close
        j       vi_loop
vk_enter:                               # nowa linia z wcięciem jak bieżąca
        VG      a2, VI_CUR
        call0   vi_ls
        movi    a3, VT
        add     a4, a3, a2
        VG      a5, VI_CUR
        add     a5, a5, a3
        movi    a8, 0
1:      bgeu    a4, a5, 2f
        l8ui    a6, a4, 0
        bnei    a6, 32, 2f
        addi    a8, a8, 1
        addi    a4, a4, 1
        j       1b
2:      movi    a2, 10
        call0   vi_insc
3:      beqz    a8, 4f
        movi    a2, ' '
        call0   vi_insc
        addi    a8, a8, -1
        j       3b
4:      NEED2
        j       vi_loop
vk_tab: movi    a2, ' '
        call0   vi_insc
        movi    a2, ' '
        call0   vi_insc
        NEED1
        j       vi_loop
vk_redraw:
        call0   vi_enter
        j       vi_loop
vk_save:
        call0   vi_save
        j       vi_loop
vk_quit:
        VG      a2, VI_MOD
        beqz    a2, 1f
        VG      a2, VI_QC
        bnez    a2, 1f
        movi    a2, 1
        VS      a2, VI_QC, a3
        VMSG    s_vqc
        j       vi_loop
1:      call0   vi_leave
        j       vi_ret
vk_cut:                                 # ^K: linia do schowka i usunięcie
        VG      a2, VI_CUR
        call0   vi_ls
        mov     a10, a2
        VG      a2, VI_CUR
        call0   vi_le
        VLEN    a3
        bgeu    a2, a3, 1f
        addi    a2, a2, 1               # razem z \n
1:      sub     a11, a2, a10            # bajtów
        beqz    a11, vi_loop
        movi    a3, VT                  # kopia do schowka (max 255)
        add     a3, a3, a10
        movi    a4, VICLIP
        movi    a5, 0
2:      bgeu    a5, a11, 3f
        movi    a6, 254
        bgeu    a5, a6, 3f
        l8ui    a6, a3, 0
        s8i     a6, a4, 0
        addi    a3, a3, 1
        addi    a4, a4, 1
        addi    a5, a5, 1
        j       2b
3:      addi    a3, a4, -1              # zawsze kończ \n
        l8ui    a6, a3, 0
        beqi    a6, 10, 4f
        movi    a6, 10
        s8i     a6, a4, 0
        addi    a5, a5, 1
4:      VS      a5, VI_CLIPN, a3
        mov     a2, a10
        mov     a3, a11
        call0   vi_close
        VS      a10, VI_CUR, a3
        NEED2
        j       vi_loop
vk_paste:                               # ^U: schowek przed bieżącą linią
        VG      a11, VI_CLIPN
        beqz    a11, vi_loop
        VG      a2, VI_CUR
        call0   vi_ls
        mov     a10, a2
        mov     a3, a11
        call0   vi_open
        bnez    a2, 2f
        movi    a3, VT
        add     a3, a3, a10
        movi    a4, VICLIP
1:      l8ui    a5, a4, 0
        s8i     a5, a3, 0
        addi    a3, a3, 1
        addi    a4, a4, 1
        addi    a11, a11, -1
        bnez    a11, 1b
        VS      a10, VI_CUR, a3
2:      NEED2
        j       vi_loop
vk_find:                                # ^F: szukaj dalej (z zawinięciem)
        movi    a2, s_vfind
        call0   vi_prompt
        NEED2
        blti    a2, 1, vi_loop
        mov     a11, a2                 # długość wzorca
        VG      a10, VI_CUR
        movi    a8, 0                   # próba 1..len
        VLEN    a2
        s32i    a2, a1, 16
1:      addi    a8, a8, 1
        l32i    a2, a1, 16
        bltu    a2, a8, 8f
        add     a3, a10, a8             # pozycja (cur + i) mod len
        bltu    a3, a2, 2f
        sub     a3, a3, a2
2:      add     a4, a3, a11
        bltu    a2, a4, 1b
        movi    a4, VT
        add     a4, a4, a3
        movi    a5, VIV+VI_FIND
        mov     a6, a11
3:      l8ui    a7, a4, 0
        l8ui    a2, a5, 0
        bne     a7, a2, 1b
        addi    a4, a4, 1
        addi    a5, a5, 1
        addi    a6, a6, -1
        bnez    a6, 3b
        VS      a3, VI_CUR, a4
        j       vi_loop
8:      VMSG    s_vnf
        j       vi_loop
vk_goto:                                # ^G: idź do linii n
        movi    a2, s_vline
        call0   vi_prompt
        NEED2
        blti    a2, 1, vi_loop
        movi    a3, VIV+VI_FIND
        movi    a2, 0
        movi    a5, 10
1:      l8ui    a4, a3, 0
        addi    a4, a4, -'0'
        bgeui   a4, 10, 2f
        mull    a2, a2, a5
        add     a2, a2, a4
        addi    a3, a3, 1
        j       1b
2:      beqz    a2, vi_loop
        addi    a2, a2, -1
        call0   vi_lpos
        VS      a2, VI_CUR, a3
        j       vi_loop
vk_run:                                 # ^R: zapisz, skompiluj, uruchom
        call0   vi_save
        bnez    a2, vi_loop
        call0   vi_leave
        movi    a2, 0
        s32i    a2, a12, V_ERRL
        movi    a2, EDITBUF+8           # ponowne uruchomienie: usuń poprzednią wersję
        call0   fmark
        movi    a2, VT
        VLEN    a3
        add     a3, a3, a2
        call0   tmp_area
        call0   pd_build
        mov     a10, a2
        beqz    a2, 1f
        call0   pd_exec
1:      movi    a2, 0                   # program mógł zostawić grafikę
        s32i    a2, a12, V_GFX
        movi    a2, s_vkey
        call0   puts
        call0   getc
        movi    a2, EDITBUF+8           # tekst z flasha (program mógł zmienić bufor)
        addi    a3, a2, 16
        call0   tok_end0
        call0   fs_find
        bltz    a2, 2f
        movi    a3, EDITBUF
        call0   fs_read
2:      bnez    a10, 3f                 # błąd kompilacji: kursor na linii błędu
        l32i    a2, a12, V_ERRL
        beqz    a2, 3f
        addi    a2, a2, -1
        call0   vi_lpos
        VS      a2, VI_CUR, a3
3:      VLEN    a3
        VG      a2, VI_CUR
        bgeu    a3, a2, 4f
        VS      a3, VI_CUR, a2
4:      call0   vi_enter
        j       vi_loop

# ─── wejście / wyjście z trybu pełnoekranowego ─────────────────────
vi_enter:
        ENT
        movi    a2, 1
        s32i    a2, a12, V_GFX
        call0   fb_clear
        movi    a2, s_vcls
        call0   puts
        NEED2
        LEAVE

vi_leave:
        ENT
        movi    a2, s_vcls
        call0   puts
        movi    a2, 0
        s32i    a2, a12, V_GFX
        call0   cmd_cls
        LEAVE

vi_save:                                # -> a2 = 0 zapisano / -1
        ENT
        movi    a2, EDITBUF
        call0   fs_store
        s32i    a2, a1, 4
        bnez    a2, 1f
        movi    a2, 0
        VS      a2, VI_MOD, a3
        VMSG    s_vsaved
        j       2f
1:      VMSG    s_nocode
2:      l32i    a2, a1, 4
        LEAVE

# ─── tekst: pozycje i zmiany ───────────────────────────────────────
vi_ls:                                  # a2 = poz -> a2 = początek linii
        movi    a3, VT
        add     a4, a3, a2
1:      bgeu    a3, a4, 2f
        addi    a5, a4, -1
        l8ui    a6, a5, 0
        beqi    a6, 10, 2f
        mov     a4, a5
        j       1b
2:      sub     a2, a4, a3
        ret

vi_le:                                  # a2 = poz -> a2 = koniec linii (\n albo długość)
        movi    a3, VT
        VLEN    a5
        add     a5, a5, a3
        add     a4, a3, a2
1:      bgeu    a4, a5, 2f
        l8ui    a6, a4, 0
        beqi    a6, 10, 2f
        addi    a4, a4, 1
        j       1b
2:      sub     a2, a4, a3
        ret

vi_lnum:                                # a2 = poz -> a2 = numer linii (od 0)
        movi    a3, VT
        add     a4, a3, a2
        movi    a2, 0
1:      bgeu    a3, a4, 2f
        l8ui    a5, a3, 0
        addi    a3, a3, 1
        bnei    a5, 10, 1b
        addi    a2, a2, 1
        j       1b
2:      ret

vi_lpos:                                # a2 = linia n -> a2 = jej początek (ostatnia, gdy za daleko)
        movi    a3, VT
        VLEN    a5
        add     a5, a5, a3
        mov     a4, a3
1:      beqz    a2, 3f
2:      bgeu    a3, a5, 3f
        l8ui    a6, a3, 0
        addi    a3, a3, 1
        bnei    a6, 10, 2b
        mov     a4, a3
        addi    a2, a2, -1
        j       1b
3:      movi    a3, VT
        sub     a2, a4, a3
        ret

vi_open:                                # a2 = poz, a3 = n: zrób miejsce -> a2 = 0 / -1
        VLEN    a4
        add     a5, a4, a3
        movi    a6, FS_MAX
        bltu    a6, a5, 9f
        movi    a7, EDITBUF
        s32i    a5, a7, 4
        movi    a7, VT
        add     a6, a7, a4              # stary koniec
        add     a7, a7, a2
1:      bgeu    a7, a6, 2f
        addi    a6, a6, -1
        l8ui    a5, a6, 0
        add     a4, a6, a3
        s8i     a5, a4, 0
        j       1b
2:      movi    a2, 1
        VS      a2, VI_MOD, a3
        movi    a2, 0
        ret
9:      VMSG    s_vfull
        movi    a2, -1
        ret

vi_close:                               # a2 = poz, a3 = n: usuń n bajtów
        VLEN    a4
        movi    a7, VT
        add     a5, a7, a2
        add     a6, a5, a3
        add     a7, a7, a4
1:      bgeu    a6, a7, 2f
        l8ui    a2, a6, 0
        s8i     a2, a5, 0
        addi    a5, a5, 1
        addi    a6, a6, 1
        j       1b
2:      sub     a4, a4, a3
        movi    a7, EDITBUF
        s32i    a4, a7, 4
        movi    a2, 1
        VS      a2, VI_MOD, a3
        ret

vi_insc:                                # a2 = znak: wstaw w kursorze
        ENT
        s32i    a2, a1, 4
        VG      a2, VI_CUR
        movi    a3, 1
        call0   vi_open
        bnez    a2, 1f
        VG      a2, VI_CUR
        movi    a3, VT
        add     a3, a3, a2
        l32i    a4, a1, 4
        s8i     a4, a3, 0
        addi    a2, a2, 1
        VS      a2, VI_CUR, a3
1:      LEAVE

vi_colw:                                # -> a2 = kolumna dla ruchu w pionie
        ENT
        VG      a2, VI_COLW
        bgez    a2, 1f
        VG      a2, VI_CUR
        call0   vi_ls
        VG      a3, VI_CUR
        sub     a2, a3, a2
        VS      a2, VI_COLW, a3
1:      LEAVE

vi_up:  addi    a1, a1, -32
        s32i    a0, a1, 0
        VG      a2, VI_CUR
        call0   vi_ls
        beqz    a2, 9f
        s32i    a2, a1, 4
        call0   vi_colw
        s32i    a2, a1, 8
        l32i    a2, a1, 4
        addi    a2, a2, -1
        s32i    a2, a1, 12              # koniec poprzedniej linii
        call0   vi_ls
        l32i    a3, a1, 12
        sub     a4, a3, a2
        l32i    a5, a1, 8
        bgeu    a4, a5, 1f
        mov     a5, a4
1:      add     a2, a2, a5
        VS      a2, VI_CUR, a3
9:      l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

vi_down:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        VG      a2, VI_CUR
        call0   vi_le
        VLEN    a3
        bgeu    a2, a3, 9f
        s32i    a2, a1, 4
        call0   vi_colw
        s32i    a2, a1, 8
        l32i    a2, a1, 4
        addi    a2, a2, 1
        s32i    a2, a1, 12              # początek następnej
        call0   vi_le
        l32i    a3, a1, 12
        sub     a4, a2, a3
        l32i    a5, a1, 8
        bgeu    a4, a5, 1f
        mov     a5, a4
1:      add     a2, a3, a5
        VS      a2, VI_CUR, a3
9:      l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

# ─── klawiatura ────────────────────────────────────────────────────
vi_key:                                 # -> a2: znak albo 0x80.. (strzałki itd.)
        ENT
        call0   getc
        movi    a3, 27
        bne     a2, a3, 9f
        call0   getc
        movi    a3, 'O'
        bne     a2, a3, 4f
        call0   getc                    # ESC O x
        j       5f
4:
        movi    a3, '['
        bne     a2, a3, 8f
        call0   getc
        addi    a3, a2, -'0'            # ESC [ n ~
        bgeui   a3, 10, 5f
        s32i    a3, a1, 4
1:      call0   getc                    # do bajtu końcowego (0x40..)
        movi    a3, 0x40
        bltu    a2, a3, 1b
        movi    a3, '~'
        bne     a2, a3, 8f
        l32i    a3, a1, 4
        movi    a2, vi_tilde
        add     a2, a2, a3
        l8ui    a2, a2, 0
        LEAVE
5:      movi    a3, vi_esc              # ESC [ x / ESC O x: litera -> kod
6:      l8ui    a4, a3, 0
        beqz    a4, 8f
        beq     a4, a2, 7f
        addi    a3, a3, 2
        j       6b
7:      l8ui    a2, a3, 1
        LEAVE
8:      movi    a2, 0
9:      LEAVE

vi_prompt:                              # a2 = napis: linia w pasku -> a2 = długość / -1
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        movi    a2, VI_ROWS+1
        movi    a3, 1
        call0   vi_goto
        movi    a2, s_vinv
        call0   puts
        l32i    a2, a1, 8
        call0   puts
        movi    a2, s_vnorm
        call0   puts
        movi    a8, 0
1:      call0   getc
        movi    a3, 13
        beq     a2, a3, 3f
        beqi    a2, 3, 4f               # ^C / ESC: anuluj
        movi    a3, 27
        beq     a2, a3, 4f
        movi    a3, 127
        beq     a2, a3, 2f
        beqi    a2, 8, 2f
        addi    a3, a2, -32
        movi    a4, 95
        bgeu    a3, a4, 1b
        movi    a3, 30
        bgeu    a8, a3, 1b
        movi    a3, VIV+VI_FIND
        add     a3, a3, a8
        s8i     a2, a3, 0
        addi    a8, a8, 1
        call0   uputc
        j       1b
2:      beqz    a8, 1b
        addi    a8, a8, -1
        movi    a2, s_vbs
        call0   puts
        j       1b
3:      movi    a3, VIV+VI_FIND
        add     a3, a3, a8
        movi    a2, 0
        s8i     a2, a3, 0
        mov     a2, a8
        j       5f
4:      movi    a2, -1
5:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

# ─── rysowanie: terminal ───────────────────────────────────────────
vi_goto:                                # a2 = wiersz, a3 = kolumna (od 1)
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a2, 27
        call0   uputc
        movi    a2, '['
        call0   uputc
        l32i    a2, a1, 4
        call0   pdec
        movi    a2, ';'
        call0   uputc
        l32i    a2, a1, 8
        call0   pdec
        movi    a2, 'H'
        call0   uputc
        LEAVE

vi_tline:                               # a2 = początek linii: wypisz (max 79 zn.) -> a2 = koniec linii
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        movi    a3, VT
        add     a8, a3, a2
        VLEN    a10
        add     a10, a10, a3
        movi    a11, 79
1:      bgeu    a8, a10, 3f
        l8ui    a2, a8, 0
        beqi    a2, 10, 3f
        beqz    a11, 2f
        addi    a3, a2, -32
        movi    a4, 95
        bltu    a3, a4, 11f
        movi    a2, '?'
11:     call0   uputc
        addi    a11, a11, -1
2:      addi    a8, a8, 1
        j       1b
3:      movi    a3, VT
        sub     a2, a8, a3
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 16
        ret

vi_view:                                # kursor w granicach, linia kursora widoczna
        ENT
        VG      a2, VI_CUR
        VLEN    a3
        bgeu    a3, a2, 1f
        VS      a3, VI_CUR, a4
        mov     a2, a3
1:      call0   vi_lnum
        VG      a3, VI_TOPL
        bgeu    a2, a3, 2f
        VS      a2, VI_TOPL, a4         # nad ekranem
        NEED2
        LEAVE
2:      addi    a4, a3, VI_ROWS
        bltu    a2, a4, 3f
        addi    a2, a2, 1-VI_ROWS       # pod ekranem
        VS      a2, VI_TOPL, a4
        NEED2
3:      LEAVE

vi_draw:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        VG      a2, VI_NEED
        beqz    a2, 7f
        beqi    a2, 1, 6f
        movi    a2, s_vhome             # cały ekran
        call0   puts
        VG      a2, VI_TOPL
        call0   vi_lpos
        mov     a8, a2
        movi    a10, VI_ROWS
        movi    a11, 0                  # koniec tekstu osiągnięty
1:      bnez    a11, 2f
        mov     a2, a8
        call0   vi_tline
        addi    a8, a2, 1
        VLEN    a3
        bltu    a2, a3, 3f
        movi    a11, 1
        j       3f
2:      movi    a2, '~'
        call0   uputc
3:      movi    a2, s_vel
        call0   puts
        addi    a10, a10, -1
        bnez    a10, 1b
        j       7f
6:      VG      a2, VI_CUR              # tylko linia kursora
        call0   vi_lnum
        VG      a3, VI_TOPL
        sub     a2, a2, a3
        addi    a2, a2, 1
        movi    a3, 1
        call0   vi_goto
        VG      a2, VI_CUR
        call0   vi_ls
        call0   vi_tline
        movi    a2, s_vk
        call0   puts
7:      movi    a2, 0
        VS      a2, VI_NEED, a3
        movi    a2, VI_ROWS+1           # pasek stanu
        movi    a3, 1
        call0   vi_goto
        movi    a2, s_vinv
        call0   puts
        movi    a2, EDITBUF+8
        call0   puts
        movi    a2, s_vl
        call0   puts
        VG      a2, VI_CUR
        call0   vi_lnum
        mov     a8, a2
        addi    a2, a2, 1
        call0   pdec
        movi    a2, ':'
        call0   uputc
        VG      a2, VI_CUR
        call0   vi_ls
        VG      a3, VI_CUR
        sub     a10, a3, a2             # kolumna
        addi    a2, a10, 1
        call0   pdec
        movi    a2, s_vsp
        call0   puts
        VLEN    a2
        call0   pdec
        movi    a2, s_vb
        call0   puts
        VG      a2, VI_MOD
        beqz    a2, 4f
        movi    a2, s_vmod
        call0   puts
4:      movi    a2, s_vsp
        call0   puts
        VG      a2, VI_MSG
        bnez    a2, 5f
        movi    a2, s_vhelp
5:      call0   puts
        movi    a2, 0
        VS      a2, VI_MSG, a3
        movi    a2, s_vkn
        call0   puts
        VG      a3, VI_TOPL             # kursor
        sub     a2, a8, a3
        addi    a2, a2, 1
        movi    a3, 79
        bltu    a10, a3, 8f
        mov     a10, a3
8:      addi    a3, a10, 1
        call0   vi_goto
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

# ─── rysowanie: OLED (pasek + 7 linii po 16 znaków) ────────────────
vi_oled:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        VG      a2, VI_CUR
        call0   vi_lnum
        s32i    a2, a1, 16              # L
        VG      a2, VI_CUR
        call0   vi_ls
        VG      a3, VI_CUR
        sub     a3, a3, a2
        s32i    a3, a1, 20              # C
        l32i    a2, a1, 16              # OTOP: L w oknie 7 linii
        VG      a3, VI_OTOP
        bgeu    a2, a3, 1f
        mov     a3, a2
1:      addi    a4, a3, 7
        bltu    a2, a4, 2f
        addi    a3, a2, -6
2:      VS      a3, VI_OTOP, a4
        l32i    a2, a1, 20              # HOFF: C w oknie 16 kolumn
        VG      a3, VI_HOFF
        bgeu    a2, a3, 3f
        mov     a3, a2
3:      addi    a4, a3, 16
        bltu    a2, a4, 4f
        addi    a3, a2, -15
4:      VS      a3, VI_HOFF, a4
        call0   vi_rclr                 # wiersz 0: nazwa, *, numer linii
        movi    a2, EDITBUF+8
        movi    a3, VIV+VI_ROWB
        movi    a4, 10
5:      l8ui    a5, a2, 0
        beqz    a5, 6f
        s8i     a5, a3, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 5b
6:      VG      a2, VI_MOD
        beqz    a2, 7f
        movi    a2, '*'
        movi    a3, VIV+VI_ROWB+10
        s8i     a2, a3, 0
7:      l32i    a2, a1, 16
        addi    a2, a2, 1
        movi    a3, VIV+VI_ROWB+15
        movi    a5, 10
8:      remu    a4, a2, a5
        addi    a4, a4, '0'
        s8i     a4, a3, 0
        addi    a3, a3, -1
        quou    a2, a2, a5
        bnez    a2, 8b
        movi    a2, 0
        movi    a3, 16                  # całość w negatywie
        call0   vi_orow
        VG      a2, VI_OTOP             # wiersze 1..7
        mov     a10, a2                 # numer linii
        call0   vi_lpos
        mov     a8, a2                  # początek linii
        movi    a11, 1                  # wiersz OLED
        movi    a2, 0
        s32i    a2, a1, 24              # koniec tekstu
10:     call0   vi_rclr
        movi    a3, -1
        s32i    a3, a1, 28              # kolumna kursora w wierszu
        l32i    a2, a1, 24
        beqz    a2, 11f
        movi    a2, '~'
        movi    a3, VIV+VI_ROWB
        s8i     a2, a3, 0
        j       14f
11:     mov     a2, a8
        call0   vi_le
        mov     a7, a2                  # a7 = koniec linii
        VG      a3, VI_HOFF
        add     a4, a8, a3              # pierwszy widoczny
        movi    a5, VT
        movi    a6, VIV+VI_ROWB
        movi    a3, 16
12:     bgeu    a4, a7, 13f
        add     a2, a5, a4
        l8ui    a2, a2, 0
        s8i     a2, a6, 0
        addi    a4, a4, 1
        addi    a6, a6, 1
        addi    a3, a3, -1
        bnez    a3, 12b
13:     l32i    a2, a1, 16              # linia kursora?
        bne     a2, a10, 131f
        l32i    a2, a1, 20
        VG      a3, VI_HOFF
        sub     a2, a2, a3
        s32i    a2, a1, 28
131:    VLEN    a3                      # następna linia
        bltu    a7, a3, 132f
        movi    a2, 1
        s32i    a2, a1, 24
132:    addi    a8, a7, 1
        addi    a10, a10, 1
14:     mov     a2, a11
        l32i    a3, a1, 28
        call0   vi_orow
        addi    a11, a11, 1
        bltui   a11, 8, 10b
        call0   dirty_all
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

vi_rclr:                                # wiersz OLED = spacje
        movi    a2, VIV+VI_ROWB
        movi    a3, 0x20202020
        s32i    a3, a2, 0
        s32i    a3, a2, 4
        s32i    a3, a2, 8
        s32i    a3, a2, 12
        ret

vi_orow:                                # a2 = wiersz 0..7, a3 = kolumna w negatywie (16 = cały, <0 brak)
        ENT
        slli    a4, a2, 7               # cel w buforze ekranu
        add     a4, a4, a12
        addmi   a4, a4, V_FB
        movi    a5, VIV+VI_ROWB
        movi    a2, 0                   # kolumna
1:      l8ui    a6, a5, 0
        addi    a6, a6, -32
        movi    a7, 95
        bltu    a6, a7, 2f
        movi    a6, '?'-32
2:      movi    a7, font
        addx8   a7, a6, a7
        l32i    a6, a7, 0
        l32i    a7, a7, 4
        beq     a2, a3, 3f
        bnei    a3, 16, 4f
3:      movi    a0, -1
        xor     a6, a6, a0
        xor     a7, a7, a0
4:      s32i    a6, a4, 0
        s32i    a7, a4, 4
        addi    a4, a4, 8
        addi    a5, a5, 1
        addi    a2, a2, 1
        bltui   a2, 16, 1b
        LEAVE

# ─── dane edytora ──────────────────────────────────────────────────
        .section .rodata
        .align 4
        .macro VK key, fn
        .byte   \key, 0, 0, 0
        .word   \fn
        .endm
vi_keys:
        VK 0x80, vk_up
        VK 0x81, vk_down
        VK 0x82, vk_right
        VK 0x83, vk_left
        VK 0x84, vk_home
        VK 1,    vk_home
        VK 0x85, vk_end
        VK 5,    vk_end
        VK 0x86, vk_pgup
        VK 0x87, vk_pgdn
        VK 0x88, vk_del
        VK 4,    vk_del
        VK 13,   vk_enter
        VK 127,  vk_bs
        VK 8,    vk_bs
        VK 9,    vk_tab
        VK 19,   vk_save
        VK 17,   vk_quit
        VK 18,   vk_run
        VK 11,   vk_cut
        VK 21,   vk_paste
        VK 6,    vk_find
        VK 7,    vk_goto
        VK 12,   vk_redraw
        .word   0, 0
vi_tilde: .byte 0, 0x84, 0, 0x88, 0x85, 0x86, 0x87, 0x84, 0x85, 0
vi_esc:   .byte 'A', 0x80, 'B', 0x81, 'C', 0x82, 'D', 0x83, 'H', 0x84, 'F', 0x85, 0, 0
s_vcls:   .asciz "\033[2J\033[H"
s_vhome:  .asciz "\033[H"
s_vel:    .asciz "\033[K\n"
s_vk:     .asciz "\033[K"
s_vinv:   .asciz "\033[7m "
s_vnorm:  .asciz "\033[0m\033[K"
s_vkn:    .asciz " \033[K\033[0m"
s_vbs:    .asciz "\010 \010"
s_vl:     .asciz "  L"
s_vsp:    .asciz "  "
s_vb:     .asciz " B"
s_vmod:   .asciz " *"
s_vhelp:  .asciz "^S zapis ^Q wyjdz ^R uruchom ^F szukaj ^G linia ^K/^U"
s_vsaved: .asciz "zapisano"
s_vfull:  .asciz "plik pelny (16 KB)"
s_vqc:    .asciz "niezapisane! ^Q jeszcze raz = wyjdz bez zapisu"
s_vfind:  .asciz "szukaj: "
s_vline:  .asciz "linia: "
s_vnf:    .asciz "nie znaleziono"
s_vkey:   .asciz "\n[klawisz = powrot do vi]"
