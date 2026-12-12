# ═══════════════════════════════════════════════════════════════════
#  PĘD v2 — kompilator do kodu maszynowego Xtensa
#  Każdy program/definicja staje się funkcją w IRAM:
#    słowo      -> call0 procedura
#    liczba     -> movi a2,n + call0 pd_push   (duże: call0 pd_lit + .word)
#    n [ ... ]  -> licznik na stosie a1, skoki wstecz
#    w { ... }  -> beqz / j
#  a9 = kontekst: [a9+0] sp do przerwania; a9+16.. stos danych (128 słów);
#  a9+528.. stos sterowania kompilatora (16 x 8 B); a10 = wierzchołek stosu.
# ═══════════════════════════════════════════════════════════════════
        .equ PD_FRAME,  688
        .equ CODE_PERM, 0x4008B000      # definicje (wspólne; do 0x4008B000 jądro)
        .equ PERM_END,  0x40098000
        .equ CODE_TMP,  0x40098000      # programy: obszar n = +n*0x1000 (kod spoza definicji)
        .equ TMP_SIZE,  0x1000
        .equ DATA_AREA, 0x3FFD8000      # zmienne, tablice, napisy (28 KB)
        .equ DATA_END,  0x3FFDF000
        .equ STK0,      80              # stos danych: a9+80 .. a9+464 (96 słów),
        .equ STKTOP,    464             #   pod i nad nim 64 B zapasu na wklejany kod

        # kodowanie instrukcji
        .equ I_PRO1,  0xF0C112          # addi a1,a1,-16
        .equ I_PRO2,  0x006102          # s32i a0,a1,0
        .equ I_EPI1,  0x002102          # l32i a0,a1,0
        .equ I_EPI2,  0x10C112          # addi a1,a1,16
        .equ I_RET,   0x000080          # ret
        .equ I_SA2_0, 0x006122          # s32i a2,a1,0
        .equ I_SA2_4, 0x016122          # s32i a2,a1,4
        .equ I_LA2_0, 0x002122          # l32i a2,a1,0
        .equ I_LA2_4, 0x012122          # l32i a2,a1,4
        .equ I_INC2,  0x01C222          # addi a2,a2,1
        .equ I_DEC2,  0xFFC222          # addi a2,a2,-1
        .equ I_MOV0,  0x00A022          # movi a2,0
        .equ I_BNEZ2, 0x002256          # bnez a2,+2 (przeskocz następny j)
        .equ I_BEQZ2, 0x002216          # beqz a2,+2
        .equ I_NOP,   0x0020F0
        .equ I_NOPN,  0xF03D

# ─── uruchamianie ──────────────────────────────────────────────────
        .macro PDENTER                  # ramka PD_FRAME, kontekst a9, stos a10
        movi    a6, -PD_FRAME
        add     a1, a1, a6
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        rsr     a6, PS
        s32i    a6, a1, 20
        addi    a9, a1, 32
        s32i    a1, a9, 0
        addi    a10, a9, STK0
        .endm

pd_ret: movi    a2, HOLDF               # program trzymał OLED (hold)? oddaj
        l32i    a3, a2, 0
        beqz    a3, 1f
        movi    a3, 0
        s32i    a3, a2, 0
        s32i    a3, a12, V_PAUSE
        memw
1:      l32i    a2, a1, 20              # wspólne wyjście (też po przerwaniu)
        wsr     a2, PS
        rsync
        l32i    a2, a1, 24              # wynik
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        movi    a6, PD_FRAME
        add     a1, a1, a6
        ret
pd_abort:
        l32i    a1, a9, 0
        movi    a2, 0
        s32i    a2, a1, 24
        j       pd_ret

pd_run:                                 # a2..a3 tekst, a4 obszar kodu: kompiluj i wykonaj
        ENT
        call0   pd_build
        beqz    a2, 1f
        call0   pd_exec
1:      LEAVE

        .align 4                        # cel call0 z innej sekcji
tmp_area:                               # -> a4 = obszar kodu bieżącego zadania
        l32i    a4, a12, V_CUR
        srli    a4, a4, 4
        movi    a5, TMP_SIZE
        mull    a4, a4, a5
        movi    a5, CODE_TMP
        add     a4, a4, a5
        ret

        .align 4                        # cel call0 z innej sekcji
pd_exec:                                # a2 = funkcja programu
        PDENTER
        callx0  a2
        call0   stk_chk
        movi    a2, 1
        s32i    a2, a1, 24
        j       pd_ret

        .align 4                        # cel call0 z innej sekcji
pd_build:                               # a2..a3 tekst, a4 obszar -> a2 = funkcja / 0
        ENT                             # błąd: wycofaj definicje/zmienne z tej kompilacji
        call0   pd_build0
        bnez    a2, 1f
        l32i    a3, a12, V_BNDEF
        s32i    a3, a12, V_NDEF
        l32i    a3, a12, V_BCPERM
        s32i    a3, a12, V_CPERM
        l32i    a3, a12, V_BDPTR
        s32i    a3, a12, V_DPTR
1:      LEAVE
pd_build0:
        PDENTER
        mov     a8, a2
        mov     a11, a3
        s32i    a2, a12, V_TXT0
        s32i    a3, a12, V_TXTE
        s32i    a2, a12, V_TOK
        s32i    a4, a1, 24              # wynik = początek funkcji
        rsil    a2, 15                  # kompilacja niepodzielna
        s32i    a4, a12, V_EMIT
        movi    a5, TMP_SIZE
        add     a5, a4, a5
        s32i    a5, a12, V_ELIM
        movi    a2, 0
        s32i    a2, a12, V_INDEF
        s32i    a2, a12, V_UDEPTH
        s32i    a2, a12, V_LOCN
        movi    a3, KLIT
        s32i    a2, a3, 0
        s32i    a2, a12, V_LOCSZ
        l32i    a2, a12, V_NDEF
        s32i    a2, a12, V_BNDEF
        l32i    a2, a12, V_CPERM
        s32i    a2, a12, V_BCPERM
        l32i    a2, a12, V_DPTR
        s32i    a2, a12, V_BDPTR
        addmi   a10, a9, 512            # stos sterowania
        addi    a10, a10, 16
        call0   pd_compile
        isync
        j       pd_ret

# ─── emisja kodu do IRAM (tylko zapisy 32-bitowe) ──────────────────
emit1:                                  # a2 = bajt; niszczy a3..a7
        l32i    a3, a12, V_EMIT
        l32i    a4, a12, V_ELIM
        bgeu    a3, a4, err_code
        movi    a4, -4
        and     a4, a3, a4
        l32i    a5, a4, 0
        extui   a6, a3, 0, 2
        slli    a6, a6, 3
        ssl     a6
        movi    a6, 0xFF
        sll     a6, a6
        movi    a7, -1
        xor     a6, a6, a7
        and     a5, a5, a6
        extui   a6, a2, 0, 8
        sll     a6, a6
        or      a5, a5, a6
        s32i    a5, a4, 0
        addi    a3, a3, 1
        s32i    a3, a12, V_EMIT
        ret
err_name:
        call0   err_line
        movi    a2, s_longn
        call0   puts
        j       pd_abort
err_code:
        call0   err_line
        movi    a2, s_nocode
        call0   puts
        j       pd_abort

emitn:                                  # a2 = wartość, a3 = liczba bajtów
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
1:      l32i    a2, a1, 4
        call0   emit1
        l32i    a2, a1, 4
        srli    a2, a2, 8
        s32i    a2, a1, 4
        l32i    a3, a1, 8
        addi    a3, a3, -1
        s32i    a3, a1, 8
        bnez    a3, 1b
        LEAVE
emit3:  movi    a3, 3
        j       emitn
emit4:  movi    a3, 4
        j       emitn

emit_call:                              # a2 = cel (wyrównany do 4) -> call0
        l32i    a3, a12, V_EMIT
        movi    a4, -4
        and     a3, a3, a4
        addi    a3, a3, 4
        sub     a2, a2, a3
        srai    a2, a2, 2
        slli    a2, a2, 14              # 18 bitów przesunięcia -> bity 6..23
        srli    a2, a2, 8
        addi    a2, a2, 0x05
        j       emit3

emit_j:                                 # a2 = cel -> j
        l32i    a3, a12, V_EMIT
        addi    a3, a3, 4
        sub     a2, a2, a3
        slli    a2, a2, 14              # 18 bitów przesunięcia -> bity 6..23
        srli    a2, a2, 8
        addi    a2, a2, 0x06
        j       emit3

emit_lit:                               # a2 = liczba -> kod wkładający ją na stos
        ENT
        movi    a3, 2
        call0   emit_kr
        call0   emit_push
        LEAVE

emit_kr:                                # a2 = liczba, a3 = rejestr (2/3): załaduj stałą
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a4, 2048
        add     a4, a2, a4
        movi    a5, 4096
        bgeu    a4, a5, 1f
        extui   a4, a2, 8, 4            # movi aR, n
        slli    a4, a4, 8
        extui   a5, a2, 0, 8
        slli    a5, a5, 16
        or      a2, a4, a5
        slli    a3, a3, 4
        or      a2, a2, a3
        movi    a3, 0xA002
        or      a2, a2, a3
        call0   emit3
        LEAVE
1:      l32i    a2, a12, V_EMIT         # duża: j L; .word n; L: l32r aR, n
        addi    a2, a2, 6
        movi    a3, -4
        and     a2, a2, a3              # adres słowa
        s32i    a2, a1, 12
        addi    a2, a2, 4
        call0   emit_j
2:      l32i    a2, a12, V_EMIT
        l32i    a3, a1, 12
        bgeu    a2, a3, 3f
        movi    a2, 0
        call0   emit1
        j       2b
3:      l32i    a2, a1, 4
        call0   emit4
        l32i    a2, a1, 8
        slli    a2, a2, 4
        movi    a3, 0xFFFF01
        or      a2, a2, a3
        call0   emit3
        LEAVE

emit_cw:                                # a2 = cel, a3 = słowo: call0 na adresie = 1 (mod 4), za nim słowo
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
1:      l32i    a3, a12, V_EMIT
        extui   a3, a3, 0, 2
        beqi    a3, 1, 3f
        bnei    a3, 2, 2f
        movi    a2, I_NOP
        call0   emit3
        j       1b
2:      movi    a2, I_NOPN
        movi    a3, 2
        call0   emitn
        j       1b
3:      l32i    a2, a1, 4
        call0   emit_call
        l32i    a2, a1, 8
        call0   emit4
        LEAVE

emit_tpl:                               # a2..a3 wzorzec w IRAM -> kopia w emitowanym kodzie
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 8
        mov     a8, a2
        mov     a11, a3
1:      bgeu    a8, a11, 2f
        mov     a2, a8
        call0   rdbyte
        call0   emit1
        addi    a8, a8, 1
        j       1b
2:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 8
        addi    a1, a1, 16
        ret
emit_push:
        movi    a2, t_push
        movi    a3, e_push
        j       emit_tpl
emit_pop:
        movi    a2, t_pop
        movi    a3, e_pop
        j       emit_tpl

emit_a1add:                             # a2 = n: addi a1, a1, n (w kawałkach)
        ENT
        s32i    a2, a1, 4
1:      l32i    a2, a1, 4
        beqz    a2, 2f
        movi    a3, 112
        min     a4, a2, a3
        sub     a2, a2, a4
        s32i    a2, a1, 4
        extui   a4, a4, 0, 8
        slli    a4, a4, 16
        movi    a3, 0xC112
        or      a2, a4, a3
        call0   emit3
        j       1b
2:      LEAVE

emit_lget:                              # a2 = przesunięcie: l32i a2,a1,off + push
        ENT
        srli    a2, a2, 2
        slli    a2, a2, 16
        movi    a3, 0x002122
        or      a2, a2, a3
        call0   emit3
        call0   emit_push
        LEAVE
emit_lset:                              # a2 = przesunięcie: pop + s32i a2,a1,off
        ENT
        s32i    a2, a1, 4
        call0   emit_pop
        l32i    a2, a1, 4
        srli    a2, a2, 2
        slli    a2, a2, 16
        movi    a3, 0x006122
        or      a2, a2, a3
        call0   emit3
        LEAVE

patch_j:                                # a3 = miejsce skoku-zaślepki: skocz tutaj
        ENT
        l32i    a2, a12, V_EMIT
        s32i    a2, a1, 4
        s32i    a3, a12, V_EMIT
        call0   emit_j
        l32i    a2, a1, 4
        s32i    a2, a12, V_EMIT
        LEAVE

emit_pro:                               # prolog + kontrola głębokości stosu
        movi    a2, I_PRO1
        ENT
        call0   emit3
        movi    a2, I_PRO2
        call0   emit3
        movi    a2, t_wchk              # szybka kontrola stosów (wywołanie tylko przy błędzie)
        movi    a3, e_wchk
        call0   emit_tpl
        movi    a2, pd_chk
        call0   emit_call
        LEAVE
emit_epi:
        ENT
        movi    a2, I_EPI1
        call0   emit3
        movi    a2, I_EPI2
        call0   emit3
        movi    a2, I_RET
        call0   emit3
        LEAVE

ctl_push:                               # a2 = typ, a3 = adres
        addmi   a4, a9, 512
        addi    a4, a4, 16+128
        bgeu    a10, a4, err_nest
        s32i    a2, a10, 0
        s32i    a3, a10, 4
        addi    a10, a10, 8
        ret
ctl_pop:                                # a2 = oczekiwany typ -> a3 = adres
        addmi   a4, a9, 512
        addi    a4, a4, 16
        bgeu    a4, a10, err_nest
        addi    a10, a10, -8
        l32i    a4, a10, 0
        bne     a4, a2, err_nest
        l32i    a3, a10, 4
        ret
err_nest:
        call0   err_line
        movi    a2, s_nest
        call0   puts
        j       pd_abort

# ─── kompilator ────────────────────────────────────────────────────
        .align 4                        # cel call0 z innej sekcji
next_tok:                               # a2 = od -> a2..a3 następne słowo (a11 koniec)
1:      bgeu    a2, a11, 2f
        l8ui    a3, a2, 0
        movi    a4, 33
        bgeu    a3, a4, 2f
        addi    a2, a2, 1
        j       1b
2:      mov     a3, a2
3:      bgeu    a3, a11, 4f
        l8ui    a4, a3, 0
        movi    a5, 33
        bltu    a4, a5, 4f
        addi    a3, a3, 1
        j       3b
4:      ret

pd_compile:                             # a8 tekst, a11 koniec, a10 stos sterowania
        ENT
        call0   emit_pro
pc_next:
        bgeu    a8, a11, pc_end
        l8ui    a2, a8, 0
        movi    a3, 33
        bgeu    a2, a3, 1f
        addi    a8, a8, 1
        j       pc_next
1:      s32i    a8, a12, V_TOK
        mov     a2, a8
        mov     a3, a11
        call0   tok_end
        s32i    a2, a1, 4               # [4] = koniec słowa
        mov     a3, a2
        mov     a2, a8
        call0   parse_num
        bnez    a3, 11f
        mov     a2, a8
        l32i    a3, a1, 4
        call0   parse_fix
        beqz    a3, 2f
11:     movi    a4, KLIT
        l32i    a3, a12, V_EMIT
        s32i    a3, a4, 8               # (wpis tymczasowy: pozycja)
        s32i    a2, a4, 4
        call0   emit_lit
        movi    a4, KLIT
        l32i    a3, a4, 8
        s32i    a3, a4, 0               # liczba właśnie wyemitowana
        l32i    a8, a1, 4
        j       pc_next
2:      l8ui    a2, a8, 0
        l8ui    a4, a8, 1
        movi    a5, '"'
        bne     a4, a5, 3f
        movi    a4, '.'                 # ." tekst"
        beq     a2, a4, pc_str
        movi    a4, 's'                 # s" tekst"
        beq     a2, a4, pc_sstr
3:      l32i    a3, a1, 4
        sub     a3, a3, a8
        bnei    a3, 1, 4f
        movi    a4, '['
        beq     a2, a4, pc_loop
        movi    a4, ']'
        beq     a2, a4, pc_endloop
        movi    a4, '{'
        beq     a2, a4, pc_if
        movi    a4, '}'
        beq     a2, a4, pc_endif
        movi    a4, '|'
        beq     a2, a4, pc_else
        movi    a4, ':'
        beq     a2, a4, pc_def
        movi    a4, ';'
        beq     a2, a4, pc_enddef
        movi    a4, '('
        beq     a2, a4, pc_cmt
        movi    a4, 0x27                # ' słowo -> adres
        beq     a2, a4, pc_tick
4:      mov     a2, a8                  # zmienna lokalna
        l32i    a3, a1, 4
        call0   loc_find
        bltz    a2, 5f
        call0   emit_lget
        j       pc_adv
5:      mov     a2, a8                  # słowo kompilatora
        l32i    a3, a1, 4
        movi    a4, kwtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, 6f
        l32i    a2, a2, 8
        jx      a2
6:      mov     a2, a8                  # słowo użytkownika
        l32i    a3, a1, 4
        call0   dict_find
        beqz    a2, 7f
        l8ui    a3, a2, 7               # stała: wstaw liczbę
        beqz    a3, 61f
        l32i    a2, a2, 8
        j       11b
61:     s32i    a2, a1, 8
        call0   pc_trace
        l32i    a2, a1, 8
        l32i    a2, a2, 8
        call0   emit_call
        j       pc_adv
7:      movi    a4, KLIT                # liczba + operacja -> jedna operacja ze stałą
        l32i    a4, a4, 0
        beqz    a4, 71f
        l32i    a4, a12, V_DBG
        bnez    a4, 71f
        mov     a2, a8
        l32i    a3, a1, 4
        movi    a4, ktab
        movi    a5, 16
        call0   tab_find
        beqz    a2, 71f
        s32i    a2, a1, 8
        movi    a4, KLIT
        l32i    a2, a4, 0
        s32i    a2, a12, V_EMIT         # cofnij literał
        l32i    a2, a4, 4
        movi    a3, 3
        call0   emit_kr                 # a3 = stała
        l32i    a4, a1, 8
        l32i    a2, a4, 8
        l32i    a3, a4, 12
        call0   emit_tpl
        j       pc_adv
71:     mov     a2, a8                  # wklejane (optymalizator)
        l32i    a3, a1, 4
        movi    a4, inltab
        movi    a5, 16
        call0   tab_find
        beqz    a2, 8f
        s32i    a2, a1, 8
        call0   pc_trace
        l32i    a4, a1, 8
        l32i    a2, a4, 8
        l32i    a3, a4, 12
        call0   emit_tpl
        j       pc_adv
8:      mov     a2, a8                  # wbudowane w asemblerze
        l32i    a3, a1, 4
        movi    a4, wordtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, pc_unk
        s32i    a2, a1, 8
        call0   pc_trace
        l32i    a2, a1, 8
        l32i    a2, a2, 8
        call0   emit_call
pc_adv: movi    a2, KLIT                # następne słowo nie skleja się z liczbą
        movi    a3, 0
        s32i    a3, a2, 0
        l32i    a8, a1, 4
        j       pc_next
pc_end: l32i    a2, a12, V_UDEPTH       # koniec biblioteki: znacznik + powrót
        beqz    a2, 1f
        l32i    a2, a12, V_INDEF
        bnez    a2, err_nest
        movi    a2, 0
        s32i    a2, a12, V_UDEPTH
        l32i    a2, a12, V_UN0
        l32i    a3, a12, V_UN1
        call0   word_begin
        call0   word_end
        l32i    a8, a12, V_US8
        l32i    a11, a12, V_US11
        l32i    a2, a12, V_US0
        s32i    a2, a12, V_TXT0
        l32i    a2, a12, V_US1
        s32i    a2, a12, V_TXTE
        j       pc_next
1:      addmi   a4, a9, 512             # niedomknięte [ { : begin
        addi    a4, a4, 16
        bne     a10, a4, err_nest
        call0   emit_epi
        LEAVE

pc_trace:                               # a2 = wpis z nazwą: w trybie dbg wstaw call0 pd_trc
        l32i    a3, a12, V_DBG
        beqz    a3, 1f
        mov     a3, a2
        movi    a2, pd_trc
        j       emit_cw
1:      ret

tab_find:                               # a2..a3 słowo, a4 tabela, a5 krok -> a2 wpis / 0
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        s32i    a4, a1, 12
        s32i    a5, a1, 16
1:      l32i    a4, a1, 12
        l8ui    a2, a4, 0
        beqz    a2, 3f
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        call0   tok_eq
        bnez    a2, 2f
        l32i    a4, a1, 12
        l32i    a5, a1, 16
        add     a4, a4, a5
        s32i    a4, a1, 12
        j       1b
2:      l32i    a2, a1, 12
        j       4f
3:      movi    a2, 0
4:      l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

loop_depth:                             # -> a2 = liczba otwartych [ w bieżącej definicji
        movi    a2, 0
        mov     a3, a10
        addmi   a4, a9, 512
        addi    a4, a4, 16
1:      bgeu    a4, a3, 3f
        addi    a3, a3, -8
        l32i    a5, a3, 0
        movi    a6, ':'
        beq     a5, a6, 3f
        movi    a6, 'L'
        beq     a5, a6, 2f
        movi    a6, '['
        bne     a5, a6, 1b
2:      addi    a2, a2, 1
        j       1b
3:      ret

loc_find:                               # a2..a3 słowo -> a2 = przesunięcie na a1 / -1
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        movi    a8, 0
        l32i    a4, a12, V_INDEF
        beqz    a4, 3f
1:      l32i    a4, a12, V_LOCN
        bgeu    a8, a4, 3f
        slli    a4, a8, 3
        movi    a5, LOCNAMES
        add     a4, a4, a5
        l32i    a2, a1, 8
        l32i    a3, a1, 12
        call0   tok_eq
        bnez    a2, 2f
        addi    a8, a8, 1
        j       1b
2:      call0   loop_depth
        slli    a2, a2, 4
        addx4   a2, a8, a2
        j       4f
3:      movi    a2, -1
4:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 32
        ret

pc_else:                                # w { a | b }  (też: else)
        movi    a2, '{'
        call0   ctl_pop
        s32i    a3, a1, 8
        movi    a2, '{'
        l32i    a3, a12, V_EMIT
        call0   ctl_push
        l32i    a2, a12, V_EMIT         # skok nad gałęzią "nie"
        call0   emit_j
        l32i    a3, a1, 8
        call0   patch_j
        j       pc_adv

pc_begin:
        movi    a2, 'b'
        l32i    a3, a12, V_EMIT
        call0   ctl_push
        j       pc_adv
pc_until:                               # begin ... w until: powtarzaj aż w <> 0
        movi    a2, pd_brk
        call0   emit_call
        call0   emit_pop
        movi    a2, I_BNEZ2
        call0   emit3
        movi    a2, 'b'
        call0   ctl_pop
        mov     a2, a3
        call0   emit_j
        j       pc_adv
pc_while:                               # begin ... w while ... repeat
        call0   emit_pop
        movi    a2, I_BNEZ2
        call0   emit3
        movi    a2, 'w'
        l32i    a3, a12, V_EMIT
        call0   ctl_push
        l32i    a2, a12, V_EMIT
        call0   emit_j
        j       pc_adv
pc_repeat:
        movi    a2, 'w'
        call0   ctl_pop
        s32i    a3, a1, 8
        movi    a2, 'b'
        call0   ctl_pop
        s32i    a3, a1, 12
        movi    a2, pd_brk
        call0   emit_call
        l32i    a2, a1, 12
        call0   emit_j
        l32i    a3, a1, 8
        call0   patch_j
        j       pc_adv

pc_exit:                                # wyjście ze słowa: zdejmij pętle i lokalne
        call0   loop_depth
        slli    a2, a2, 4
        l32i    a3, a12, V_INDEF
        beqz    a3, 1f
        l32i    a3, a12, V_LOCSZ
        add     a2, a2, a3
1:      call0   emit_a1add
        call0   emit_epi
        j       pc_adv

pc_loc:                                 # loc{ a b c } — lokalne z wierzchu stosu
        l32i    a2, a12, V_INDEF
        beqz    a2, err_nest
        l32i    a2, a12, V_LOCN
        bnez    a2, err_nest
        addi    a3, a10, -8             # tylko zaraz w definicji (nie w pętli)
        l32i    a2, a3, 0
        movi    a4, ':'
        bne     a2, a4, err_nest
1:      l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        beq     a2, a3, err_nest
        sub     a4, a3, a2
        bnei    a4, 1, 2f
        l8ui    a5, a2, 0
        movi    a6, '}'
        beq     a5, a6, 4f
2:      l32i    a5, a12, V_LOCN
        bgeui   a5, 8, err_nest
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
4:      l32i    a2, a12, V_LOCN
        beqz    a2, pc_adv
        slli    a2, a2, 2
        addi    a2, a2, 15
        movi    a3, -16
        and     a2, a2, a3
        s32i    a2, a12, V_LOCSZ
        neg     a2, a2
        call0   emit_a1add
        l32i    a2, a12, V_LOCN         # zdejmij ze stosu od ostatniej
        s32i    a2, a1, 8
5:      l32i    a2, a1, 8
        beqz    a2, pc_adv
        addi    a2, a2, -1
        s32i    a2, a1, 8
        slli    a2, a2, 2
        call0   emit_lset
        j       5b

pc_to:                                  # to x — zapis do lokalnej
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        call0   loc_find
        bltz    a2, pc_unk
        call0   emit_lset
        j       pc_adv

pc_uses:                                # uses plik — wczytaj bibliotekę raz
        l32i    a2, a12, V_INDEF
        bnez    a2, err_nest
        l32i    a2, a12, V_UDEPTH
        bnez    a2, err_nest
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        beq     a2, a3, pc_unk
        s32i    a2, a1, 8
        call0   dict_find               # już wczytana?
        bnez    a2, pc_adv
        l32i    a2, a1, 8
        l32i    a3, a1, 4
        call0   fs_find
        bltz    a2, pc_unk
        movi    a3, LIBBUF
        call0   fs_read
        l32i    a2, a1, 8
        s32i    a2, a12, V_UN0
        l32i    a2, a1, 4
        s32i    a2, a12, V_UN1
        s32i    a2, a12, V_US8
        s32i    a11, a12, V_US11
        movi    a2, 1
        s32i    a2, a12, V_UDEPTH
        l32i    a2, a12, V_TXT0
        s32i    a2, a12, V_US0
        l32i    a2, a12, V_TXTE
        s32i    a2, a12, V_US1
        movi    a8, LIBBUF
        l32i    a11, a8, 4
        addi    a8, a8, 32
        add     a11, a8, a11
        s32i    a8, a12, V_TXT0
        s32i    a11, a12, V_TXTE
        j       pc_next

pc_sstr:                                # s" tekst" -> adres napisu (w obszarze danych)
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
        call0   emit_lit
        j       pc_adv

pc_unk: call0   err_line
        movi    a2, s_unk
        call0   puts
1:      l32i    a3, a1, 4
        bgeu    a8, a3, 2f
        l8ui    a2, a8, 0
        call0   putc
        addi    a8, a8, 1
        j       1b
2:      call0   crlf
        j       pd_abort

pc_str: movi    a2, pd_str              # call0 pd_str; bajty; 0
        call0   emit_call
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
        call0   emit1
        j       1b
2:      movi    a2, 0
        call0   emit1
        s32i    a8, a1, 4
        j       pc_adv

pc_loop:                                # n [  -> pop; a1-=16; [a1]=n; [a1+4]=0
        movi    a4, KLIT
        l32i    a2, a4, 0
        beqz    a2, 1f
        s32i    a2, a12, V_EMIT         # stała liczba obiegów: bez stosu
        l32i    a2, a4, 4
        s32i    a2, a1, 8
        movi    a3, 2
        call0   emit_kr
        movi    a2, 'L'                 # znana, niezerowa: pętla bez testu "bez końca"
        l32i    a3, a1, 8
        bnez    a3, 3f
        j       2f
1:      call0   emit_pop
2:      movi    a2, '['
3:      s32i    a2, a1, 12
        movi    a2, I_PRO1
        call0   emit3
        movi    a2, I_SA2_0
        call0   emit3
        movi    a2, I_MOV0
        call0   emit3
        movi    a2, I_SA2_4
        call0   emit3
        l32i    a2, a1, 12
        l32i    a3, a12, V_EMIT
        call0   ctl_push
        j       pc_adv
pc_endloop:
        addi    a4, a10, -8             # '[' albo 'L' (stała liczba obiegów)
        l32i    a2, a4, 0
        s32i    a2, a1, 12
        movi    a3, 'L'
        beq     a2, a3, 1f
        movi    a2, '['
1:      call0   ctl_pop
        s32i    a3, a1, 8               # początek ciała
        movi    a2, t_schk              # stos w granicach? (szybko, co obieg)
        movi    a3, e_schk
        call0   emit_tpl
        movi    a2, stk_chk
        call0   emit_call
        movi    a2, I_LA2_4             # i++
        call0   emit3
        movi    a2, I_INC2
        call0   emit3
        movi    a2, I_SA2_4
        call0   emit3
        movi    a2, t_lb                # Ctrl+C co 256 obiegów
        movi    a3, e_lb
        call0   emit_tpl
        movi    a2, pd_brk
        call0   emit_call
        l32i    a2, a1, 12
        movi    a3, 'L'
        beq     a2, a3, 1f
        movi    a2, I_LA2_0             # n == 0: bez końca
        call0   emit3
        movi    a2, I_BNEZ2
        call0   emit3
        l32i    a2, a1, 8
        call0   emit_j
1:      movi    a2, I_LA2_0             # --n, powtórz jeśli > 0
        call0   emit3
        movi    a2, I_DEC2              # --n, powtórz jeśli > 0
        call0   emit3
        movi    a2, I_SA2_0
        call0   emit3
        movi    a2, I_BEQZ2
        call0   emit3
        l32i    a2, a1, 8
        call0   emit_j
        movi    a2, I_EPI2              # a1 += 16
        call0   emit3
        j       pc_adv

pc_if:  call0   emit_pop                # w { -> pop; bnez +2; j koniec
        movi    a2, I_BNEZ2
        call0   emit3
        movi    a2, '{'
        l32i    a3, a12, V_EMIT
        call0   ctl_push
        l32i    a2, a12, V_EMIT         # skok tymczasowo na siebie
        call0   emit_j
        j       pc_adv
pc_endif:
        movi    a2, '{'
        call0   ctl_pop
        call0   patch_j
        j       pc_adv

pc_cmt: l32i    a2, a1, 4
1:      bgeu    a2, a11, 2f
        l8ui    a3, a2, 0
        addi    a2, a2, 1
        movi    a4, ')'
        bne     a3, a4, 1b
2:      s32i    a2, a1, 4
        j       pc_adv

pc_def:                                 # : nazwa ... ;
        l32i    a2, a12, V_INDEF
        bnez    a2, err_nest
        l32i    a2, a1, 4
        call0   next_tok
        s32i    a3, a1, 4
        call0   word_begin
        movi    a2, 1
        s32i    a2, a12, V_INDEF
        movi    a2, 0
        s32i    a2, a12, V_LOCN
        s32i    a2, a12, V_LOCSZ
        movi    a2, ':'
        movi    a3, 0
        call0   ctl_push
        j       pc_adv
pc_enddef:
        movi    a2, ':'
        call0   ctl_pop
        l32i    a2, a12, V_LOCSZ        # zwolnij lokalne
        call0   emit_a1add
        movi    a2, 0
        s32i    a2, a12, V_LOCN
        s32i    a2, a12, V_LOCSZ
        call0   word_end
        movi    a2, 0
        s32i    a2, a12, V_INDEF
        j       pc_adv

pc_var: l32i    a2, a1, 4               # var nazwa
        call0   next_tok
        s32i    a3, a1, 4
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        movi    a2, 1
        j       pc_mk
pc_arr: l32i    a2, a1, 4               # arr nazwa n
        call0   next_tok
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        mov     a2, a3
        call0   next_tok
        s32i    a3, a1, 4
        call0   parse_num
        beqz    a3, pc_unk
        j       pc_mk
pc_buf: l32i    a2, a1, 4               # buf nazwa n (bajtów)
        call0   next_tok
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        mov     a2, a3
        call0   next_tok
        s32i    a3, a1, 4
        call0   parse_num
        beqz    a3, pc_unk
        addi    a2, a2, 3
        srli    a2, a2, 2
pc_mk:  l32i    a3, a12, V_DPTR         # przydział a2 słów (wyzerowanych)
        slli    a4, a2, 2
        add     a4, a3, a4
        movi    a5, DATA_END
        bltu    a5, a4, err_code
        s32i    a4, a12, V_DPTR
        s32i    a3, a12, V_TMPA
        movi    a6, 0
1:      bgeu    a3, a4, 2f
        s32i    a6, a3, 0
        addi    a3, a3, 4
        j       1b
2:      l32i    a2, a1, 8               # słowo = stała z adresem (wklejana w kod)
        l32i    a3, a1, 12
        call0   dict_add
        l32i    a4, a12, V_NDEF         # znacznik: dane sprzed przydziału
        addi    a4, a4, -1
        movi    a5, DMARK
        addx8   a5, a4, a5
        l32i    a4, a12, V_TMPA
        s32i    a4, a5, 4
        movi    a3, 1
        s8i     a3, a2, 7
        l32i    a3, a12, V_TMPA
        s32i    a3, a2, 8
        j       pc_adv

word_begin:                             # a2..a3 nazwa: przełącz emisję na obszar stały
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        l32i    a4, a12, V_EMIT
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
        call0   dict_add
        l32i    a4, a12, V_EMIT
        s32i    a4, a2, 8
        call0   emit_pro
        LEAVE

        .align 4                        # cel call0 z innej sekcji
dict_add:                               # a2..a3 nazwa -> a2 = nowy wpis (wyzerowany)
        addi    a1, a1, -16             # nazwa słowa wbudowanego? -> ostrzeżenie
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        call0   dict_cien
        l32i    a0, a1, 0
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        addi    a1, a1, 16
        sub     a6, a3, a2
        bgeui   a6, 8, err_name         # nazwa najwyżej 7 znaków
        l32i    a7, a12, V_NDEF
        movi    a6, NDICT
        bgeu    a7, a6, err_code
        movi    a6, DMARK               # znacznik dla forget: stan sprzed tego słowa
        addx8   a6, a7, a6
        l32i    a4, a12, V_CPERM
        s32i    a4, a6, 0
        l32i    a4, a12, V_DPTR
        s32i    a4, a6, 4
        slli    a5, a7, 4
        movi    a6, DICT
        add     a5, a5, a6
        movi    a6, 0
        s32i    a6, a5, 0
        s32i    a6, a5, 4
        s32i    a6, a5, 8
        s32i    a6, a5, 12
        mov     a4, a5
        movi    a6, 7
1:      bgeu    a2, a3, 2f
        beqz    a6, 2f
        l8ui    a7, a2, 0
        s8i     a7, a5, 0
        addi    a2, a2, 1
        addi    a5, a5, 1
        addi    a6, a6, -1
        j       1b
2:      l32i    a7, a12, V_NDEF
        addi    a7, a7, 1
        s32i    a7, a12, V_NDEF
        mov     a2, a4
        ret

        .align 4
dict_cien:                              # a2..a3 nazwa: wbudowana (inltab/wordtab) -> "uwaga: X = wbudowane"
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a4, inltab
        movi    a5, 16
        call0   tab_find
        bnez    a2, 5f
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        movi    a4, wordtab
        movi    a5, 12
        call0   tab_find
        beqz    a2, 9f
5:      movi    a2, s_cien1
        call0   puts_i
        l32i    a2, a1, 4
6:      l32i    a3, a1, 8
        bgeu    a2, a3, 7f
        s32i    a2, a1, 12
        l8ui    a2, a2, 0
        call0   putc
        l32i    a2, a1, 12
        addi    a2, a2, 1
        j       6b
7:      movi    a2, s_cien2
        call0   puts_i
9:      l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

        .align 4
puts_i:                                 # a2 = napis w IRAM (wyrównany, tylko odczyt 32-bit), zero na końcu
        addi    a1, a1, -16
        s32i    a0, a1, 0
1:      l32i    a3, a2, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a4, 4
2:      s32i    a4, a1, 12
        l32i    a3, a1, 8
        extui   a2, a3, 0, 8
        beqz    a2, 9f
        srli    a3, a3, 8
        s32i    a3, a1, 8
        call0   putc
        l32i    a4, a1, 12
        addi    a4, a4, -1
        bnez    a4, 2b
        l32i    a2, a1, 4
        addi    a2, a2, 4
        j       1b
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
        .align 4
s_cien1: .asciz "uwaga: "
        .align 4
s_cien2: .asciz " przykrywa slowo wbudowane\n"
        .align 4

word_end:
        ENT
        call0   emit_epi
        call0   word_fin
        LEAVE
        .align 4                        # cel call0 z innej sekcji
word_fin:                               # zamknij słowo bez epilogu (nibblekod, code)
        l32i    a2, a12, V_NDEF         # koniec kodu do wpisu (dla see)
        addi    a2, a2, -1
        slli    a2, a2, 4
        movi    a3, DICT+12
        add     a2, a2, a3
        l32i    a3, a12, V_EMIT
        s32i    a3, a2, 0
        l32i    a2, a12, V_EMIT
        s32i    a2, a12, V_CPERM
        l32i    a2, a12, V_SAVEP
        s32i    a2, a12, V_EMIT
        l32i    a2, a12, V_SAVEL
        s32i    a2, a12, V_ELIM
        ret

# ─── procedury wołane z kodu skompilowanego (cele call0: wyrównane) ─
        .align 4
pd_push:                                # a2 -> stos; niszczy a3
        movi    a3, STKTOP
        add     a3, a9, a3
        bgeu    a10, a3, 1f
        s32i    a2, a10, 0
        addi    a10, a10, 4
        ret
1:      movi    a2, s_ovf
        call0   puts
        j       pd_abort
        .align 4
pd_pop:                                 # stos -> a2; niszczy a3
        addi    a3, a9, STK0
        bgeu    a3, a10, 1f
        addi    a10, a10, -4
        l32i    a2, a10, 0
        ret
1:      movi    a2, s_und
        call0   puts
        j       pd_abort
        .align 4
pd_chk: addi    a2, a9, STK0            # stos danych w granicach?
        bltu    a10, a2, stk_und
        movi    a2, STKTOP
        add     a2, a9, a2
        bltu    a2, a10, stk_ovf
        extui   a2, a1, 0, 11           # stosy po 2 KB: blisko dna -> błąd
        movi    a3, 320
        bgeu    a2, a3, 1f
        movi    a2, s_deep
        call0   puts
        j       pd_abort
1:      ret
        .align 4
pd_lit: l32i    a2, a0, 0               # liczba zapisana za call0
        addi    a0, a0, 4
        j       pd_push
        .align 4
pd_str: addi    a1, a1, -16             # tekst za call0, zakończony zerem
        s32i    a8, a1, 4
        mov     a8, a0
1:      mov     a2, a8
        call0   rdbyte
        beqz    a2, 2f
        call0   putc
        addi    a8, a8, 1
        j       1b
2:      addi    a0, a8, 1
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret
        .align 4
pd_brk:                                 # w pętlach: Ctrl+C (shell) / kill1 (rdzeń 1)
        addi    a2, a9, STK0
        bltu    a10, a2, stk_und
        movi    a2, STKTOP
        add     a2, a9, a2
        bltu    a2, a10, stk_ovf
        rsr     a2, PRID
        movi    a3, 0xABAB
        bne     a2, a3, 1f
        l32i    a2, a12, V_C1STOP
        beqz    a2, 3f
        j       pd_abort
1:      l32i    a2, a12, V_CUR
        bnez    a2, 3f
        l32i    a2, a15, 0x1C
        extui   a2, a2, 0, 8
        beqz    a2, 3f
        l32i    a2, a15, 0
        extui   a2, a2, 0, 8
        bnei    a2, 3, 2f
        movi    a2, s_brk
        call0   puts
        j       pd_abort
2:      movi    a3, KEYBUF              # inny klawisz: do bufora (getc/key? go odczytają)
        l32i    a4, a3, 0
        l32i    a5, a3, 4
        sub     a5, a4, a5
        bgeui   a5, 16, 1b
        extui   a5, a4, 0, 4
        add     a5, a5, a3
        s8i     a2, a5, 8
        addi    a4, a4, 1
        s32i    a4, a3, 0
        j       1b
3:      ret

        .align 4
stk_chk:
        addi    a2, a9, STK0
        bltu    a10, a2, stk_und
        movi    a2, STKTOP
        add     a2, a9, a2
        bltu    a2, a10, stk_ovf
        ret
stk_und:
        movi    a2, s_und
        call0   puts
        j       pd_abort
stk_ovf:
        movi    a2, s_ovf
        call0   puts
        j       pd_abort

pd_pop2:                                # ( a b -- ) -> a2 = a, a3 = b
        ENT
        call0   pd_pop
        s32i    a2, a1, 4
        call0   pd_pop
        l32i    a3, a1, 4
        LEAVE

        .align 4                        # cel call0 z innej sekcji
tok_end:                                # a2 start, a3 koniec -> a2 = koniec słowa
        bgeu    a2, a3, 1f
        l8ui    a4, a2, 0
        movi    a5, 33
        bltu    a4, a5, 1f
        addi    a2, a2, 1
        j       tok_end
1:      ret

        .align 4                        # cel call0 z innej sekcji
tok_eq:                                 # a2..a3 słowo, a4 nazwa (z zerem) -> a2 = 1/0
1:      l8ui    a5, a4, 0
        bgeu    a2, a3, 3f
        beqz    a5, 2f
        l8ui    a6, a2, 0
        bne     a5, a6, 2f
        addi    a2, a2, 1
        addi    a4, a4, 1
        j       1b
3:      movi    a2, 1
        beqz    a5, 4f
2:      movi    a2, 0
4:      ret

tok_pre:                                # a2..a3 prefiks, a4 nazwa -> a2 = 1 gdy nazwa zaczyna się prefiksem
1:      bgeu    a2, a3, 3f
        l8ui    a5, a4, 0
        l8ui    a6, a2, 0
        bne     a5, a6, 2f
        addi    a2, a2, 1
        addi    a4, a4, 1
        j       1b
3:      movi    a2, 1
        ret
2:      movi    a2, 0
        ret

        .align 4                        # cel call0 z innej sekcji
parse_num:                              # a2..a3 -> a2 wartość, a3 = 1 liczba / 0 nie
        movi    a4, 0
        movi    a6, 10
        movi    a7, 0
        l8ui    a5, a2, 0
        addi    a5, a5, -'-'
        bnez    a5, 1f
        movi    a7, 1
        addi    a2, a2, 1
1:      l8ui    a5, a2, 0
        addi    a5, a5, -'$'
        bnez    a5, 2f
        movi    a6, 16
        addi    a2, a2, 1
2:      bgeu    a2, a3, 9f
3:      l8ui    a5, a2, 0
        addi    a5, a5, -'0'
        bltui   a5, 10, 5f
        addi    a5, a5, '0'-'.'
        beqz    a5, pn_frac
        addi    a5, a5, '.'-'0'
        addi    a5, a5, '0'-'a'
        bltui   a5, 6, 4f
        addi    a5, a5, 'a'-'A'
        bltui   a5, 6, 4f
        j       9f
4:      addi    a5, a5, 10
5:      bgeu    a5, a6, 9f
        mull    a4, a4, a6
        add     a4, a4, a5
        addi    a2, a2, 1
        bltu    a2, a3, 3b
        neg     a5, a4
        movnez  a4, a5, a7
        mov     a2, a4
        movi    a3, 1
        ret
9:      movi    a3, 0
        ret

pn_frac:                                # 12.375 -> 16.16 (dziesiętnie, min. jedna cyfra po kropce)
        movi    a5, 10
        bne     a6, a5, 9b
        addi    a1, a1, -16
        s32i    a8, a1, 0
        s32i    a7, a1, 4               # znak
        slli    a4, a4, 16
        movi    a6, 0                   # licznik ułamka
        movi    a8, 1                   # mianownik
1:      addi    a2, a2, 1
        bgeu    a2, a3, 3f
        l8ui    a5, a2, 0
        addi    a5, a5, -'0'
        bgeui   a5, 10, 8f
        movi    a7, 100000000
        bgeu    a8, a7, 1b              # dalsze cyfry bez znaczenia
        addx4   a6, a6, a6
        add     a6, a6, a6
        add     a6, a6, a5
        addx4   a8, a8, a8
        add     a8, a8, a8
        j       1b
3:      beqi    a8, 1, 8f               # "12." to nie liczba
        movi    a7, 0                   # 16 bitów ułamka dzieleniem pisemnym
        movi    a5, 16
4:      add     a6, a6, a6
        add     a7, a7, a7
        bltu    a6, a8, 5f
        sub     a6, a6, a8
        addi    a7, a7, 1
5:      addi    a5, a5, -1
        bnez    a5, 4b
        add     a6, a6, a6              # zaokrąglenie
        bltu    a6, a8, 6f
        addi    a7, a7, 1
6:      add     a4, a4, a7
        l32i    a7, a1, 4
        neg     a5, a4
        movnez  a4, a5, a7
        mov     a2, a4
        movi    a3, 1
        j       7f
8:      movi    a3, 0
7:      l32i    a8, a1, 0
        addi    a1, a1, 16
        ret

        .align 4                        # cel call0 z innej sekcji
dict_find:                              # a2..a3 słowo -> a2 = wpis albo 0 (od najnowszych)
        ENT
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        l32i    a8, a12, V_NDEF
1:      beqz    a8, 2f
        addi    a8, a8, -1
        slli    a4, a8, 4
        movi    a5, DICT
        add     a4, a4, a5
        l32i    a2, a1, 8
        l32i    a3, a1, 12
        call0   tok_eq
        beqz    a2, 1b
        slli    a2, a8, 4
        movi    a5, DICT
        add     a2, a2, a5
        j       3f
2:      movi    a2, 0
3:      l32i    a8, a1, 4
        LEAVE

# ─── słowa wbudowane ───────────────────────────────────────────────





wzero:  movi    a2, 0
wpush:  call0   pd_push
        LEAVE










        .align 4
w_dot:  ENT
        call0   pd_pop
        call0   pnum
        LEAVE
        .align 4
pnum:                                   # a2 ze znakiem + spacja
        ENT
        bgez    a2, 1f
        s32i    a2, a1, 4
        movi    a2, '-'
        call0   putc
        l32i    a2, a1, 4
        neg     a2, a2
1:      call0   pdec
        movi    a2, ' '
        call0   putc
        LEAVE
        .align 4
w_emit: ENT
        call0   pd_pop
        call0   putc
        LEAVE
        .align 4
w_cr:   j       crlf
        .align 4
w_ms:   ENT
        call0   pd_pop
        call0   msleep
        call0   pd_brk                  # po czekaniu: Ctrl+C / kill1 od razu
        LEAVE
        .align 4
w_pin:  ENT                             # ( pin wartość -- )
        call0   pd_pop2
        s32i    a3, a1, 4
        s32i    a2, a1, 8
        call0   pin_out
        l32i    a2, a1, 8
        l32i    a3, a1, 4
        call0   pin_set
        LEAVE
        .align 4
w_get:  ENT                             # ( pin -- 0/1 )
        call0   pd_pop
        call0   pin_read
        j       wpush


        .align 4
w_t:    ENT                             # ( -- ms od startu )
        l32i    a2, a12, V_TICKS
        j       wpush
        .align 4
w_keyq: ENT                             # ( -- znak | 0 ) bez czekania
        call0   keyq
        j       wpush
        .align 4
w_key:  ENT                             # ( -- znak ) czeka
1:      call0   keyq
        bnez    a2, wpush
        call0   relax
        call0   pd_brk
        j       1b
        .align 4
w_rnd:  ENT                             # ( n -- 0..n-1 )
        l32i    a2, a12, V_RND          # xorshift32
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
        s32i    a2, a1, 4
        call0   pd_pop
        l32i    a3, a1, 4
        beqz    a2, wzero
        remu    a2, a3, a2
        j       wpush
        .align 4
w_bye:  j       pd_abort                # koniec programu
        .align 4
w_send: ENT                             # ( wartość kolejka -- ) czeka gdy pełna
        call0   pd_pop2
        s32i    a2, a1, 4
        extui   a3, a3, 0, 2
        movi    a4, 80
        mull    a3, a3, a4
        movi    a4, QUEUES
        add     a3, a3, a4
        s32i    a3, a1, 8
1:      l32i    a3, a1, 8
        rsil    a7, 15
        l32i    a4, a3, 0               # głowa
        extui   a4, a4, 0, 4
        l32i    a5, a3, 4               # ogon
        addi    a6, a4, 1
        extui   a6, a6, 0, 4
        beq     a6, a5, 2f              # pełna
        addx4   a5, a4, a3
        l32i    a2, a1, 4
        s32i    a2, a5, 8
        s32i    a6, a3, 0
        wsr     a7, PS
        rsync
        LEAVE
2:      wsr     a7, PS
        rsync
        call0   relax
        j       1b
        .align 4
w_recv: ENT                             # ( kolejka -- wartość ) czeka gdy pusta
        call0   pd_pop
        extui   a3, a2, 0, 2
        movi    a4, 80
        mull    a3, a3, a4
        movi    a4, QUEUES
        add     a3, a3, a4
        s32i    a3, a1, 8
1:      l32i    a3, a1, 8
        rsil    a7, 15
        l32i    a4, a3, 0
        l32i    a5, a3, 4
        extui   a5, a5, 0, 4
        beq     a4, a5, 2f              # pusta
        addx4   a6, a5, a3
        l32i    a2, a6, 8
        addi    a5, a5, 1
        extui   a5, a5, 0, 4
        s32i    a5, a3, 4
        wsr     a7, PS
        rsync
        j       wpush
2:      wsr     a7, PS
        rsync
        call0   relax
        call0   pd_brk
        j       1b

# ─── grafika (tryb gfx: cały ekran 128x64 dla programu) ────────────
        .align 4
w_gfx:  movi    a2, 1
        s32i    a2, a12, V_GFX
        j       fb_clear
        .align 4
w_txt:  movi    a2, 0
        s32i    a2, a12, V_GFX
        j       cmd_cls
        .align 4
w_clr:  j       fb_clear
        .align 4
w_plot: ENT                             # ( x y kolor -- ) 0 zgaś 1 zapal 2 odwróć
        call0   pd_pop
        s32i    a2, a1, 4
        call0   pd_pop2
        l32i    a4, a1, 4
        call0   gplot
        LEAVE
        .align 4
w_line: addi    a1, a1, -48             # ( x0 y0 x1 y1 -- )
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 8
        call0   pd_pop2
        s32i    a2, a1, 12              # x1
        s32i    a3, a1, 16              # y1
        call0   pd_pop2
        s32i    a2, a1, 20              # x0
        s32i    a3, a1, 24              # y0
        l32i    a4, a1, 12
        sub     a4, a4, a2
        s32i    a4, a1, 28              # dx
        l32i    a5, a1, 16
        sub     a5, a5, a3
        s32i    a5, a1, 32              # dy
        abs     a4, a4
        abs     a5, a5
        mov     a11, a4                 # kroki = max(|dx|,|dy|)
        bgeu    a4, a5, 1f
        mov     a11, a5
1:      movi    a8, 0
2:      l32i    a2, a1, 28
        mull    a2, a2, a8
        beqz    a11, 3f
        quos    a2, a2, a11
3:      l32i    a3, a1, 20
        add     a2, a2, a3
        l32i    a3, a1, 32
        mull    a3, a3, a8
        beqz    a11, 4f
        quos    a3, a3, a11
4:      l32i    a4, a1, 24
        add     a3, a3, a4
        movi    a4, 1
        call0   gplot
        addi    a8, a8, 1
        bge     a11, a8, 2b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 8
        addi    a1, a1, 48
        ret
        .align 4
w_box:  addi    a1, a1, -48             # ( x y w h kolor -- ) wypełniony prostokąt
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a11, a1, 8
        call0   pd_pop
        s32i    a2, a1, 12              # kolor
        call0   pd_pop2
        s32i    a2, a1, 16              # w
        s32i    a3, a1, 20              # h
        call0   pd_pop2
        s32i    a2, a1, 24              # x
        s32i    a3, a1, 28              # y
        movi    a8, 0
1:      l32i    a5, a1, 20
        bge     a8, a5, 4f
        movi    a11, 0
2:      l32i    a5, a1, 16
        bge     a11, a5, 3f
        l32i    a2, a1, 24
        add     a2, a2, a11
        l32i    a3, a1, 28
        add     a3, a3, a8
        l32i    a4, a1, 12
        call0   gplot
        addi    a11, a11, 1
        j       2b
3:      addi    a8, a8, 1
        j       1b
4:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a11, a1, 8
        addi    a1, a1, 48
        ret
        .align 4
w_chr:  ENT                             # ( kolumna wiersz znak -- ) znak 8x8
        call0   pd_pop
        s32i    a2, a1, 4
        call0   pd_pop2
        extui   a3, a3, 0, 3
        extui   a2, a2, 0, 4
        l32i    a4, a1, 4
        addi    a4, a4, -32
        movi    a5, 96
        bltu    a4, a5, 1f
        movi    a4, '?'-32
1:      movi    a5, font
        addx8   a5, a4, a5
        slli    a6, a3, 7
        add     a6, a6, a12
        addmi   a6, a6, V_FB
        addx8   a6, a2, a6
        l32i    a7, a5, 0
        s32i    a7, a6, 0
        l32i    a7, a5, 4
        s32i    a7, a6, 4
        addi    a6, a12, V_DIRTY
        add     a6, a6, a3
        movi    a7, 1
        s8i     a7, a6, 0
        LEAVE

gplot:                                  # a2 x, a3 y, a4 kolor; niszczy a5..a7
        movi    a5, 128
        bgeu    a2, a5, 9f
        movi    a5, 64
        bgeu    a3, a5, 9f
        srli    a5, a3, 3               # strona
        addi    a6, a12, V_DIRTY
        add     a6, a6, a5
        movi    a7, 1
        s8i     a7, a6, 0
        slli    a5, a5, 7
        add     a5, a5, a2
        add     a5, a5, a12
        addmi   a5, a5, V_FB
        l8ui    a6, a5, 0
        extui   a7, a3, 0, 3
        ssl     a7
        movi    a7, 1
        sll     a7, a7                  # maska bitu
        beqz    a4, 1f
        bnei    a4, 2, 2f
        xor     a6, a6, a7
        j       3f
1:      movi    a3, -1
        xor     a7, a7, a3
        and     a6, a6, a7
        j       3f
2:      or      a6, a6, a7
3:      s8i     a6, a5, 0
9:      ret

fb_clear:                               # czyści cały bufor ekranu
        addmi   a3, a12, V_FB
        movi    a2, 0
        movi    a4, 256
1:      s32i    a2, a3, 0
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        j       dirty_all

# ─── PWM / dźwięk (LEDC, kanały szybkie 0 i 1) ─────────────────────
        .align 4
w_pwm:  ENT                             # ( pin 0..255 -- ) 5 kHz, 8 bitów
        call0   pd_pop2
        s32i    a3, a1, 4
        movi    a3, 0                   # kanał/timer 0
        movi    a4, 16000               # 80 MHz / (5 kHz * 256) w formacie 10.8
        movi    a5, 8                   # 8 bitów
        call0   ledc_setup
        l32i    a2, a1, 4
        slli    a2, a2, 4
        movi    a3, 0                   # kanał 0
        call0   ledc_duty
        LEAVE
        .align 4
w_tone: ENT                             # ( pin Hz -- ) 0 Hz = cisza
        call0   pd_pop2
        bnez    a3, 1f
        movi    a2, 0
        movi    a3, 1
        call0   ledc_duty
        LEAVE
1:      movi    a4, 20000000            # 80 MHz / (f * 1024) w formacie 10.8 = 20e6/f
        quou    a4, a4, a3
        movi    a3, 1
        movi    a5, 10
        call0   ledc_setup
        movi    a2, 512<<4              # 50%
        movi    a3, 1
        call0   ledc_duty
        LEAVE

ledc_setup:                             # a2 pin, a3 kanał(0/1), a4 dzielnik 10.8, a5 bity
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a6, 0x3FF000C0          # zegar LEDC + koniec resetu
        l32i    a7, a6, 0
        movi    a2, 1<<11
        or      a7, a7, a2
        s32i    a7, a6, 0
        movi    a6, 0x3FF000C4
        l32i    a7, a6, 0
        movi    a2, ~(1<<11)
        and     a7, a7, a2
        s32i    a7, a6, 0
        movi    a6, 0x3FF59140          # HSTIMERn_CONF (n = kanał)
        slli    a7, a3, 3
        add     a6, a6, a7
        slli    a4, a4, 5
        or      a4, a4, a5
        movi    a7, 1<<25               # APB
        or      a4, a4, a7
        s32i    a4, a6, 0
        movi    a6, 0x3FF59000          # HSCHn: CONF0 = timer n, wyjście on
        l32i    a3, a1, 8
        slli    a7, a3, 4
        add     a6, a6, a7
        addi    a7, a3, 4
        s32i    a7, a6, 0
        movi    a7, 0
        s32i    a7, a6, 4               # HPOINT
        l32i    a2, a1, 4               # pin: GPIO przez macierz -> sygnał 71+n
        call0   pin_out
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        movi    a4, GPIO+0x530
        addx4   a4, a2, a4
        addi    a3, a3, 71
        s32i    a3, a4, 0
        LEAVE

ledc_duty:                              # a2 wypełnienie (<<4), a3 kanał
        movi    a4, 0x3FF59000
        slli    a5, a3, 4
        add     a4, a4, a5
        s32i    a2, a4, 8               # DUTY
        movi    a5, (1<<31)|(1<<30)|(1<<20)|(1<<10)
        s32i    a5, a4, 12              # CONF1: duty_start
        ret

# ─── pomocnicze ────────────────────────────────────────────────────
kb_get:                                 # -> a2 znak z bufora pd_brk albo 0
        movi    a3, KEYBUF
        l32i    a4, a3, 0
        l32i    a5, a3, 4
        movi    a2, 0
        beq     a4, a5, 1f
        extui   a4, a5, 0, 4
        add     a4, a4, a3
        l8ui    a2, a4, 8
        addi    a5, a5, 1
        s32i    a5, a3, 4
1:      ret
keyq:                                   # -> a2 znak albo 0; strzałki ESC [ A..D -> 128..131
        ENT
        call0   rawq
        movi    a3, 27
        bne     a2, a3, 9f
        call0   rawq_t
        movi    a3, '['
        bne     a2, a3, 8f
        call0   rawq_t
        addi    a3, a2, -'A'
        bgeui   a3, 4, 8f
        addi    a2, a3, 128
        j       9f
8:      movi    a2, 27
9:      LEAVE
rawq_t:                                 # znak z czekaniem do ~2 ms -> a2 / 0
        ENT
        rsr     a2, CCOUNT
        s32i    a2, a1, 4
1:      call0   rawq
        bnez    a2, 2f
        rsr     a3, CCOUNT
        l32i    a4, a1, 4
        sub     a3, a3, a4
        movi    a4, 480000
        bltu    a3, a4, 1b
2:      LEAVE
rawq:                                   # -> a2 znak albo 0 (bufor z pd_brk, potem UART)
        mov     a6, a0
        call0   kb_get
        mov     a0, a6
        bnez    a2, 2f
1:      l32i    a2, a15, 0x1C
        extui   a2, a2, 0, 8
        beqz    a2, 2f
        l32i    a2, a15, 0
        extui   a2, a2, 0, 8
2:      ret

relax:                                  # czekanie: rdzeń 0 śpi 1 ms, rdzeń 1 nic
        rsr     a2, PRID
        movi    a3, 0xABAB
        beq     a2, a3, 1f
        movi    a2, 1
        j       sleep
1:      ret

msleep:                                 # a2 = ms; na rdzeniu 1 aktywne czekanie
        rsr     a3, PRID
        movi    a4, 0xABAB
        bne     a3, a4, sleep
        l32i    a3, a12, V_TICKS
        add     a3, a3, a2
1:      l32i    a4, a12, V_TICKS
        sub     a4, a4, a3
        bltz    a4, 1b
        ret

        .align 4
w_cls:  j       cmd_cls
