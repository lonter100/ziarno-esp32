# ═══════════════════════════════════════════════════════════════════
#  ZIARNO v0.9 — ultralekki system wielozadaniowy dla ESP32
#  czysty asembler Xtensa (ABI call0), bez ESP-IDF i FreeRTOS
#
#  • CPU 240 MHz, dwa rdzenie, wywłaszczanie (1 ms), wyjątki, eco
#  • system plików v2 (fs.S): pliki do 16 KB, bezpieczny zapis, indeks w RAM
#  • język PĘD kompilowany do Xtensa (ped.S, pedx.S), edytory ed i vi (vi.S)
#  • konsola UART + OLED SH1106 128x64 (I2C bit-bang ~800 kHz)
# ═══════════════════════════════════════════════════════════════════
#  Rejestry:
#    a0 powrót, a1 stos, a2..a7 robocze (niszczone przez wywołania)
#    a8,a10,a11 zachowywane przez wywoływanego, a9 wskaźnik parsera
#    a12 VARS, a13 GPIO, a14 UART0 AHB (zapis FIFO), a15 UART0
# ═══════════════════════════════════════════════════════════════════

        .equ UART0,     0x3FF40000
        .equ UART0_AHB, 0x60000000
        .equ GPIO,      0x3FF44000
        .equ IOMUX,     0x3FF49000
        .equ RTCCNTL,   0x3FF48000
        .equ TIMG0,     0x3FF5F000
        .equ TIMG1,     0x3FF60000
        .equ WDT_KEY,   0x50D83AA1
        .equ ROM_I2C_WR, 0x400041A4     # rom_i2c_writeReg(blok, host, reg, dane)

        .equ VARS,      0x3FFB8000
        .equ VECBASE0,  0x40080000      # tablica wektorów (0x000-0x2FF: kod z .vgap)
        .equ V_CX,      0               # kursor konsoli: kolumna
        .equ V_CY,      4               #                 wiersz (1..7)
        .equ V_OFF,     8               # przesunięcie kolumn OLED
        .equ V_I2CD,    12              # półokres I2C w cyklach
        .equ V_CUR,     16              # bieżące zadanie (offset TCB)
        .equ V_TICKS,   20              # milisekundy od startu
        .equ V_HZ,      24              # cykli CPU na 1 ms
        .equ V_C1,      28              # drugi rdzeń działa
        .equ V_DIRTY,   32              # 8 bajtów: brudne strony OLED
        .equ V_TOK,     40              # PĘD: początek bieżącego słowa (błędy)
        .equ V_TXT0,    44              #      tekst źródłowy
        .equ V_TXTE,    48
        .equ V_US0,     52              #      tekst programu na czas biblioteki
        .equ V_US1,     56
        .equ V_ECO,     60              # oszczędzanie: idle zwalnia zegar do 80 MHz
        .equ V_SLOW,    64              # zegar właśnie zwolniony
        .equ V_TOPT,    68              # ticki przy ostatnim top
        .equ V_TCPU,    72              # 8 x ticki CPU zadań (72..100)
        .equ V_C1CNT,   104             # licznik obiegów rdzenia 1
        .equ V_PAUSE,   108             # rdzeń 0 prosi rdzeń 1 o oddanie I2C
        .equ V_ACK,     112             # rdzeń 1 oddał I2C
        .equ V_ARG6,    116             # 6. argument wywołań ROM
        .equ V_NDEF,    120             # liczba słów PĘD-u użytkownika
        .equ V_C0FL,    124             # rdzeń 0 właśnie rysuje OLED
        .equ V_FB,      256             # bufor ekranu (1024 B)
        .equ V_TCB,     0x500           # 8 x {stan, sp, pobudka, nazwa}
        .equ V_UNLK,    128             # flash odblokowany
        .equ V_EMIT,    132             # kompilator: miejsce emisji
        .equ V_ELIM,    136             #             granica obszaru
        .equ V_SAVEP,   140             #             zachowane przy ':'
        .equ V_SAVEL,   144
        .equ V_CPERM,   148             # koniec obszaru definicji
        .equ V_DPTR,    152             # koniec obszaru zmiennych
        .equ V_INDEF,   156             # wewnątrz ':'
        .equ V_TMPA,    160
        .equ V_KEY,     164             # klawisz odłożony przez Ctrl+C-test
        .equ V_RND,     168
        .equ V_GFX,     172             # tryb grafiki (konsola nie rysuje)
        .equ V_C1STOP,  176             # zatrzymaj zadanie rdzenia 1
        .equ V_C1JOB,   180             # funkcja do wykonania na rdzeniu 1
        .equ V_IDLEC,   184             # ticki spędzone w idle
        .equ V_LOAD,    188             # obciążenie CPU0 w %
        .equ V_HPOS,    192             # historia: następny wpis
        .equ V_HCNT,    196             #           liczba wpisów
        .equ V_LIDLE,   200
        .equ V_LTICK,   204
        .equ V_DBG,     208             # PĘD: śledzenie (1) / krokowo (2)
        .equ V_LOCN,    212             #      liczba zmiennych lokalnych
        .equ V_LOCSZ,   216             #      ich ramka na a1
        .equ V_UDEPTH,  220             #      wewnątrz biblioteki (uses)
        .equ V_US8,     224
        .equ V_US11,    228
        .equ V_UN0,     232             #      nazwa biblioteki
        .equ V_UN1,     236
        .equ V_BNDEF,   240             #      stan sprzed kompilacji (wycofanie)
        .equ V_BCPERM,  244
        .equ V_BDPTR,   248
        .equ V_ERRL,    252             # PĘD: linia ostatniego błędu kompilacji (vi)
        .equ HDR,       VARS+0x5A0      # nagłówek pliku (32 B)
        .equ WDTV,      VARS+0x5C0      # {watchdog wł., przyczyna ostatniego restartu}
        .equ V_SIZE,    0x600

        .equ STK_BASE,  0x3FFC0000      # stosy zadań po 2 KB
        .equ BOOT_STK,  0x3FFC8000
        .equ C1_STK,    0x3FFC9000      # stos rdzenia 1 (2 KB, 0x3FFC8800..)
        .equ EDITBUF,   0x3FFC9100      # bufor edycji/odczytu plików (32 + 16256 B)
        .equ LIBBUF,    0x3FFD0000      # bufor biblioteki (uses), fread/fwrite
        .equ FSIDX,     0x3FFD6800      # indeks systemu plików v3: 128 x 32 B (0x3FFD4000: tabele sektorów)
        .equ TNAMES,    0x3FFD4800      # nazwy zadań z plików: 8 x 16 B
        .equ CHAINB,    0x3FFD4880      # chain: nazwa następnego programu
        .equ VIV,       0x3FFD4900      # zmienne edytora vi
        .equ VICLIP,    0x3FFD5000      # vi: schowek (wycięta linia, 256 B)
        .equ C1BUSY,    0x3FFD489C      # rdzeń 1 wysyła ekran (eco nie zwalnia zegara)
        .equ HOLDF,     0x3FFD4898      # PĘD: program wstrzymał odświeżanie OLED (hold)
        .equ SYSV,      0x3FFD48A0      # PĘD: sys — 8 komórek przetrwających new/chain
        .equ DICT,      0x3FFE0800      # słownik PĘD-u: 512 x {nazwa[8], kod, koniec kodu}
        # 0x3FFE0440..0x3FFE3F20: DRAM wolna po starcie (ROM: 0x3FFE0000..0440 i 0x3FFE3F20..4350;
        #   sprawdzone wzorem po Wi-Fi, HTTPS, zapisie plików, help, grafice)
        .equ DMARK,     0x3FFE2800      # przy każdym słowie: {koniec kodu, koniec danych} sprzed niego (forget)
        .equ NDICT,     512
        .equ TOPLAST,   0x3FFE3800      # top: poprzednie liczniki CPU (8 słów)
        .equ HIST,      0x3FFDF000      # historia: 16 x 128 B
        .equ LINEBUF,   0x3FFDF800      # linia poleceń (120 znaków)
        .equ LINEMAX,   120
        .equ KLIT,      0x3FFE3B00      # kompilator: ostatnia liczba {pozycja, wartość, tymcz.}
        .equ KEYBUF,    0x3FFE3A80      # bufor klawiszy z pd_brk: głowa, ogon, 16 B
        .equ STKPAT,    0xA5A5A5A5      # wypełnienie stosu (pomiar zużycia)
        .equ QUEUES,    0x3FFE3900      # 4 kolejki x {głowa, ogon, 16 słów}
        .equ LOCNAMES,  0x3FFE3A40      # nazwy zmiennych lokalnych: 8 x 8 B
        .equ CANARY,    0x5A17A5A5      # strażnik na dnie stosu zadania
        .equ IDLE,      112             # offset TCB zadania bezczynności

        .equ FS_BASE,   0x360000        # system plików: 64 sektory po 4 KB
        .equ FS_SEC0,   0x360
        .equ FS_N,      64
        .equ FS_MAGIC,  0x31414950      # "PIA1" sektor główny pliku
        .equ FS_MAGIC2, 0x32414950      # "PIA2" sektor dalszy
        .equ FS_DATA,   4096-32         # danych w sektorze
        .equ FS_MAX,    4*FS_DATA       # plik do 16256 B
        .equ FS_NAME,   15              # długość nazwy pliku

        .equ R_SPIREAD,  0x40062ED8     # funkcje ROM (sprawdzone w esp32_rev300_rom.elf)
        .equ R_SPIWRITE, 0x40062D50
        .equ R_SPIERASE, 0x40062CCC
        .equ R_SPIUNLK,  0x400628B0
        .equ R_SPIATT,   0x40062A6C
        .equ R_SPIPAR,   0x40063238
        .equ R_APPBOOT,  0x4000689C
        .equ FRAME,     80              # ramka kontekstu na stosie zadania
        .equ PS_TASK,   0x10            # EXCM=1 (rfe go zdejmie), INTLEVEL=0

        .equ SDA_BIT,   1<<21
        .equ SCL_BIT,   1<<22
        .equ OLED_W,    0x78

        .macro CMD name, fn
1:      .ascii  "\name"
        .space  8 - (. - 1b)
        .word   \fn
        .endm
        .macro CMDS str, fn
1:      .ascii  "\str"
        .space  8 - (. - 1b)
        .word   \fn
        .endm
        .macro ENT
        addi    a1, a1, -16
        s32i    a0, a1, 0
        .endm
        .macro LEAVE
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
        .endm

# ═══ wektory (VECBASE) ═════════════════════════════════════════════
        .section .vectors, "ax"         # wspólne dla obu rdzeni (rozróżnia PRID)
        .global _vectors
_vectors:                               # = VECBASE + 0x300 (patrz ziarno.ld)
        wsr     a0, EXCSAVE1            # KernelExceptionVector
        rsr     a0, PRID
        bbci    a0, 2, 1f               # rdzeń 1: PRID 0xABAB (bit 2 = 0)
        rsr     a0, EXCSAVE1
        j       kexc
1:      rsr     a0, EXCCAUSE            # rdzeń 1: przerwanie timera = tylko pobudka
        bnei    a0, 4, 2f
        rsr     a0, CCOUNT              # skasuj przerwanie (porównanie daleko w przód)
        addi    a0, a0, -1
        wsr     a0, CCOMPARE0
        rsr     a0, EXCSAVE1
        rfe
2:      rsr     a0, EXCSAVE1
        j       c1_exc
        .org    0x40                    # UserExceptionVector
        wsr     a0, EXCSAVE1
        rsr     a0, PRID
        bbci    a0, 2, 1f
        rsr     a0, EXCSAVE1
        j       kexc
1:      rsr     a0, EXCSAVE1
        j       c1_exc
        .org    0xC0                    # DoubleExceptionVector
        j       dexc

# ═══ start ═════════════════════════════════════════════════════════
        .text
        .literal_position
        .align 4
        .global _start
_start:
        movi    a2, 0x0F                # wszystkie przerwania zamaskowane
        wsr     a2, PS
        movi    a2, 0
        wsr     a2, INTENABLE
        wsr     a2, LCOUNT
        rsr     a2, WINDOWBASE          # czyste okna rejestrów (dla callx8 do ROM)
        ssl     a2
        movi    a3, 1
        sll     a3, a3
        wsr     a3, WINDOWSTART
        rsync
        movi    a1, BOOT_STK
        call0   setg
        movi    a3, WDT_KEY             # watchdogi: TIMG0, TIMG1, RTC
        movi    a4, 0
        movi    a2, TIMG0
        call0   wdt_off
        movi    a2, TIMG1
        call0   wdt_off
        movi    a2, RTCCNTL
        s32i    a3, a2, 0xA4
        s32i    a4, a2, 0x8C
        s32i    a4, a2, 0xA4
        mov     a2, a12                 # zerowanie zmiennych, ekranu, TCB
        movi    a3, V_SIZE/4
1:      s32i    a4, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 1b
        movi    a2, 1
        s32i    a2, a12, V_CY
        movi    a2, 2                   # DST-013 = SH1106
        s32i    a2, a12, V_OFF
        movi    a2, 100
        s32i    a2, a12, V_I2CD
        movi    a2, 40000
        s32i    a2, a12, V_HZ
        call0   dirty_all
        movi    a2, QUEUES              # kolejki puste
        movi    a3, 80
        movi    a5, 0
1:      s32i    a5, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 1b
        movi    a2, KEYBUF
        movi    a3, 0
        s32i    a3, a2, 0
        s32i    a3, a2, 4
        movi    a2, TLSP                # TLS: bez pinu, skrót klucza = 0
        movi    a4, 18
2:      s32i    a3, a2, 0
        addi    a2, a2, 4
        addi    a4, a4, -1
        bnez    a4, 2b
        movi    a2, TOPLAST
        s32i    a3, a2, 0
        s32i    a3, a2, 4
        s32i    a3, a2, 8
        s32i    a3, a2, 12
        s32i    a3, a2, 16
        s32i    a3, a2, 20
        s32i    a3, a2, 24
        s32i    a3, a2, 28
        movi    a2, 1                   # oszczędzanie energii domyślnie włączone
        s32i    a2, a12, V_ECO
        movi    a2, CODE_PERM
        s32i    a2, a12, V_CPERM
        movi    a2, DATA_AREA
        s32i    a2, a12, V_DPTR
        call0   w_nnreset               # sterta tensorów pusta
        call0   clk240
        movi    a2, R_SPIATT            # flash: podłącz i ustaw parametry 4 MB
        movi    a3, 0
        movi    a4, 0
        call0   romcall
        movi    a2, 0xFFFF
        s32i    a2, a12, V_ARG6
        movi    a2, R_SPIPAR
        movi    a3, 0
        movi    a4, 0x400000
        movi    a5, 0x10000
        movi    a6, 0x1000
        movi    a7, 0x100
        call0   romcall
        call0   fs_mount                # indeks plików (+ sprzątanie po zaniku zasilania)
        call0   nb_init                 # nibblekod: wzorce jako procedury
        movi    a2, CHAINB          # chain i sys wyzerowane
        movi    a3, 0
        movi    a4, 16
1:      s32i    a3, a2, 0
        addi    a2, a2, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a2, IOMUX+0x7C          # piny I2C
        movi    a3, 0x2B00
        s32i    a3, a2, 0
        s32i    a3, a2, 4
        movi    a2, GPIO+0x584
        movi    a3, 0x100
        s32i    a3, a2, 0
        s32i    a3, a2, 4
        movi    a2, SDA_BIT|SCL_BIT
        s32i    a2, a13, 0x0C
        s32i    a2, a13, 0x28
        movi    a2, oled_init_seq
        movi    a3, oled_init_len
        call0   oled_cmds
        movi    a2, s_banner
        call0   puts
        call0   rst_why
        call0   wdt_on
        # zadania: 0 = shell, 1 = pasek stanu
        movi    a2, shell_boot
        movi    a3, n_shell
        movi    a4, 0
        movi    a5, 0
        call0   task_init
        movi    a2, t_bar
        movi    a3, n_bar
        movi    a4, 0
        movi    a5, 16
        call0   task_init
        movi    a2, t_idle
        movi    a3, n_idle
        movi    a4, 0
        movi    a5, IDLE
        call0   task_init
        movi    a3, 3                   # stan 3: wybierane tylko gdy nic innego
        s32i    a3, a7, 0
        call0   core1_start
        movi    a2, VECBASE0
        wsr     a2, VECBASE
        rsr     a2, CCOUNT              # timer 1 ms
        l32i    a3, a12, V_HZ
        add     a2, a2, a3
        wsr     a2, CCOMPARE0
        movi    a2, 1<<6
        wsr     a2, INTENABLE
        movi    a3, 0
        s32i    a3, a12, V_CUR
        addmi   a4, a12, V_TCB
        l32i    a1, a4, 4
        j       restore

setg:   movi    a12, VARS
        movi    a13, GPIO
        movi    a14, UART0_AHB
        movi    a15, UART0
        ret

wdt_off:
        s32i    a3, a2, 0x64
        s32i    a4, a2, 0x48
        s32i    a4, a2, 0x64
        ret

# ═══ watchdog: TIMG0 MWDT karmiony w przerwaniu zegara rdzenia 0 ════
#  Gdy rdzeń 0 stoi z wyłączonymi przerwaniami (lub w pętli wyjątków)
#  dłużej niż 2 s — restart całego układu. Rejestry zostają odblokowane,
#  żeby tick karmił jednym zapisem. Przy eco (APB 40 MHz) limit rośnie do 4 s.
wdt_on:
        movi    a2, TIMG0
        movi    a3, WDT_KEY
        s32i    a3, a2, 0x64
        movi    a3, 40000<<16           # preskaler: 0,5 ms przy APB 80 MHz
        s32i    a3, a2, 0x4C
        movi    a3, 4000                # etap 0: 4000 x 0,5 ms = 2 s
        s32i    a3, a2, 0x50
        s32i    a3, a2, 0x60            # nakarm (licznik od zera)
        movi    a3, (1<<31)|(3<<29)|(7<<18)|(7<<15)  # wł., etap 0 = reset systemu
        s32i    a3, a2, 0x48
        movi    a2, WDTV
        movi    a3, 1
        s32i    a3, a2, 0
        ret
wdt_dis:
        movi    a2, TIMG0
        movi    a3, WDT_KEY
        s32i    a3, a2, 0x64
        movi    a3, 0
        s32i    a3, a2, 0x48
        movi    a2, WDTV
        s32i    a3, a2, 0
        ret

rst_why:                                # przyczyna restartu (RTC_CNTL_RESET_STATE, rdzeń 0)
        ENT
        movi    a2, RTCCNTL
        l32i    a2, a2, 0x34
        extui   a2, a2, 0, 6
        movi    a3, WDTV
        s32i    a2, a3, 4
        beqi    a2, 1, 1f               # zwykłe włączenie / przycisk EN: cisza
        movi    a2, s_rst
        call0   puts
        call0   rst_name
        call0   crlf
1:      LEAVE

rst_name:                               # wypisz nazwę przyczyny z WDTV+4
        ENT
        movi    a2, WDTV
        l32i    a2, a2, 4
        movi    a3, rst_tab
1:      l8ui    a4, a3, 0               # kod
        beqz    a4, 3f                  # nieznana: kod liczbowy
        addi    a3, a3, 1               # a3 = napis
        beq     a4, a2, 4f
5:      l8ui    a4, a3, 0               # przeskocz napis
        addi    a3, a3, 1
        bnez    a4, 5b
        j       1b
4:      mov     a2, a3
        call0   puts
        LEAVE
3:      movi    a2, s_rstk
        call0   puts
        movi    a2, WDTV
        l32i    a2, a2, 4
        call0   pdec
        LEAVE

cmd_wdt:                                # wdt — stan; wdt 0 / 1 — wył./wł.; wdt t — test (zawieszenie)
        ENT
        call0   skipsp
        movi    a3, '0'
        bne     a2, a3, 1f
        call0   wdt_dis
        j       9f
1:      movi    a3, '1'
        bne     a2, a3, 2f
        call0   wdt_on
        j       9f
2:      movi    a3, 't'
        bne     a2, a3, 9f
        movi    a2, s_wdtt
        call0   puts
        rsil    a2, 15                  # bez przerwań nikt nie karmi
3:      j       3b
9:      movi    a2, s_wdt0
        movi    a3, WDTV
        l32i    a3, a3, 0
        beqz    a3, 1f
        movi    a2, s_wdt1
1:      call0   puts
        movi    a2, s_rst
        call0   puts
        call0   rst_name
        call0   crlf
        LEAVE

        .align 4                        # cel call0 z innej sekcji
dly_cyc:                                # a2 = liczba cykli; niszczy a5,a6
        rsr     a5, CCOUNT
1:      rsr     a6, CCOUNT
        sub     a6, a6, a5
        bltu    a6, a2, 1b
        ret

# ═══ zegar 240 MHz ═════════════════════════════════════════════════
clk240:
        ENT
1:      l32i    a2, a15, 0x1C           # poczekaj aż UART wyśle wszystko
        extui   a2, a2, 16, 8
        bnez    a2, 1b
        movi    a2, 20000
        call0   dly_cyc
        movi    a7, RTCCNTL             # włącz zasilanie BBPLL i jego I2C
        l32i    a2, a7, 0
        movi    a3, ~((1<<18)|(1<<10)|(1<<8)|(1<<6))
        and     a2, a2, a3
        s32i    a2, a7, 0
        movi    a2, 0
        movi    a3, 0x18
        call0   bbpll_wr
        movi    a2, 1
        movi    a3, 0x20
        call0   bbpll_wr
        movi    a2, 4
        movi    a3, 0x9A
        call0   bbpll_wr
        movi    a2, 10
        movi    a3, 0
        call0   bbpll_wr
        movi    a2, 12
        movi    a3, 0
        call0   bbpll_wr
        movi    a7, RTCCNTL             # napięcie rdzenia 1.25 V
        l32i    a2, a7, 0x7C
        movi    a3, ~(7<<11)
        and     a2, a2, a3
        movi    a3, 7<<11
        or      a2, a2, a3
        s32i    a2, a7, 0x7C
        movi    a2, 400
        call0   dly_cyc
        movi    a2, 11                  # PLL 480 MHz z kwarcu 40 MHz
        movi    a3, 0xC3
        call0   bbpll_wr
        movi    a2, 9
        movi    a3, 0x74
        call0   bbpll_wr
        movi    a2, 2
        movi    a3, 0x00
        call0   bbpll_wr
        movi    a2, 3
        movi    a3, 28
        call0   bbpll_wr
        movi    a2, 5
        movi    a3, 0xC6
        call0   bbpll_wr
        movi    a2, 8000
        call0   dly_cyc
        movi    a2, 0x3FF0003C          # DPORT_CPU_PER_CONF = 240 MHz
        movi    a3, 2
        s32i    a3, a2, 0
        movi    a2, 0x3FF66008          # SYSCON_PLL_TICK_CONF
        movi    a3, 79
        s32i    a3, a2, 0
        movi    a7, RTCCNTL             # SOC_CLK_SEL = PLL
        l32i    a2, a7, 0x70
        movi    a3, ~(3<<27)
        and     a2, a2, a3
        movi    a3, 1<<27
        or      a2, a2, a3
        s32i    a2, a7, 0x70
        movi    a2, (11<<20)|8          # UART z REF_TICK 1 MHz: 115200 niezależnie od zegara
        s32i    a2, a15, 0x14
        l32i    a2, a15, 0x20
        movi    a3, ~(1<<27)
        and     a2, a2, a3
        s32i    a2, a15, 0x20
        movi    a2, 240000
        s32i    a2, a12, V_HZ
        movi    a2, 150                 # I2C ~800 kHz (SH1106 potwierdza też przy 80)
        s32i    a2, a12, V_I2CD
        LEAVE

bbpll_wr:                               # a2 = rejestr BBPLL, a3 = wartość
        mov     a5, a2
        mov     a6, a3
        movi    a3, 0x66                # blok I2C_BBPLL
        movi    a4, 4                   # host id
        movi    a2, ROM_I2C_WR
romcall:                                # a2 = funkcja ROM, a3..a7 (+V_ARG6) = argumenty
        addi    a1, a1, -32             # -> a2 = wynik; ABI okienkowe przez callx8,
        s32i    a0, a1, 0               #    przerwania zamaskowane na czas wywołania
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        rsr     a8, PS
        s32i    a8, a1, 20
        l32i    a15, a12, V_ARG6        # argumenty wywoływanego = nasze a10..a15
        mov     a10, a3
        mov     a11, a4
        mov     a12, a5
        mov     a13, a6
        mov     a14, a7
        mov     a9, a1                  # jego a1 = nasz a9
        movi    a8, (1<<18)|0x0F        # WOE=1, INTLEVEL=15
        wsr     a8, PS
        rsync
        mov     a8, a2
        callx8  a8
        mov     a2, a10
        l32i    a8, a1, 20
        wsr     a8, PS
        rsync
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        l32i    a0, a1, 0
        addi    a1, a1, 32
        j       setg

# ═══ jądro: wyjątki, przerwania, planista ══════════════════════════
kexc:   addi    a1, a1, -FRAME
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        s32i    a4, a1, 16
        s32i    a5, a1, 20
        s32i    a6, a1, 24
        s32i    a7, a1, 28
        s32i    a8, a1, 32
        s32i    a9, a1, 36
        s32i    a10, a1, 40
        s32i    a11, a1, 44
        s32i    a12, a1, 48
        s32i    a13, a1, 52
        s32i    a14, a1, 56
        s32i    a15, a1, 60
        rsr     a2, EXCSAVE1
        s32i    a2, a1, 0
        rsr     a2, EPC1
        s32i    a2, a1, 64
        rsr     a2, SAR
        s32i    a2, a1, 68
        rsr     a2, PS
        s32i    a2, a1, 72
        call0   setg
        rsr     a2, EXCCAUSE
        beqi    a2, 4, irq
        beqi    a2, 1, sysc
        j       panic

irq:    l32i    a2, a12, V_SLOW         # idle przełączył na kwarc: z powrotem PLL 240 MHz
        beqz    a2, 0f
        rsr     a5, CCOUNT              # d = cykle 40 MHz od ticka
        rsr     a6, CCOMPARE0
        sub     a5, a5, a6
        movi    a3, RTCCNTL
        l32i    a2, a3, 0x70
        movi    a4, 1<<27
        or      a2, a2, a4
        s32i    a2, a3, 0x70
        memw
        l32i    a2, a3, 0x70            # odczyt czeka aż zapis do RTC dotrze
        rsr     a7, CCOUNT              # tick "był" 6d cykli 240 MHz temu
        addx2   a5, a5, a5              # 3d
        slli    a5, a5, 1               # 6d
        sub     a7, a7, a5              # a7 = poprawiona podstawa ticka
        movi    a5, 714                 # stały koszt przełączenia (skalibrowany: dryf <0,02%)
        add     a7, a7, a5
        movi    a2, 0
        s32i    a2, a12, V_SLOW
        j       1f
0:      movi    a7, 0
1:      rsr     a2, INTERRUPT
        bbci    a2, 6, sched
        l32i    a3, a12, V_HZ
        rsr     a2, CCOMPARE0
        movnez  a2, a7, a7
        add     a2, a2, a3
        rsr     a4, CCOUNT
        sub     a5, a2, a4
        bgez    a5, 1f
        add     a2, a4, a3              # spóźnienie: od teraz
1:      wsr     a2, CCOMPARE0
        l32i    a2, a12, V_TICKS
        addi    a2, a2, 1
        s32i    a2, a12, V_TICKS
        movi    a3, TIMG0               # karm watchdoga (2 s bez ticka = restart)
        s32i    a2, a3, 0x60
        l32i    a2, a12, V_CUR      # czas CPU zadania
        srli    a3, a2, 4
        addx4   a3, a3, a12
        l32i    a4, a3, V_TCPU
        addi    a4, a4, 1
        s32i    a4, a3, V_TCPU
        movi    a3, IDLE
        bne     a2, a3, sched
        l32i    a2, a12, V_IDLEC
        addi    a2, a2, 1
        s32i    a2, a12, V_IDLEC
        j       sched

sysc:   l32i    a3, a1, 64              # PC za instrukcję SYSCALL
        addi    a3, a3, 3
        s32i    a3, a1, 64
        l32i    a3, a1, 8               # a2 zadania = numer usługi
        beqz    a3, sched               # 0 = yield
        call0   cur_tcb                 # 1 = koniec zadania
        movi    a3, 0
        s32i    a3, a4, 0
        j       pick

sched:  call0   cur_tcb
        s32i    a1, a4, 4
        l32i    a3, a12, V_CUR          # strażnik na dnie stosu cały?
        srli    a3, a3, 4
        slli    a3, a3, 11
        movi    a5, STK_BASE
        add     a3, a3, a5
        l32i    a5, a3, 0
        movi    a6, CANARY
        beq     a5, a6, pick
        movi    a2, s_stack
        call0   puts
        call0   cur_tcb
        l32i    a2, a4, 12
        call0   puts
        call0   crlf
        j       panic_kill
pick:   l32i    a3, a12, V_CUR
        movi    a5, 8
1:      addi    a3, a3, 16
        extui   a3, a3, 0, 7
        addmi   a4, a12, V_TCB
        add     a4, a4, a3
        l32i    a6, a4, 0
        beqi    a6, 1, 3f
        bnei    a6, 2, 2f
        l32i    a6, a4, 8               # śpi: czy już pora?
        l32i    a7, a12, V_TICKS
        sub     a7, a7, a6
        bltz    a7, 2f
        movi    a6, 1
        s32i    a6, a4, 0
        j       3f
2:      addi    a5, a5, -1
        bnez    a5, 1b
        movi    a3, IDLE                # nic gotowego: zadanie bezczynności
        addmi   a4, a12, V_TCB
        add     a4, a4, a3
3:      s32i    a3, a12, V_CUR
        l32i    a1, a4, 4
restore:
        l32i    a2, a1, 72
        wsr     a2, PS
        l32i    a2, a1, 64
        wsr     a2, EPC1
        l32i    a2, a1, 68
        wsr     a2, SAR
        l32i    a0, a1, 0
        l32i    a2, a1, 8
        l32i    a3, a1, 12
        l32i    a4, a1, 16
        l32i    a5, a1, 20
        l32i    a6, a1, 24
        l32i    a7, a1, 28
        l32i    a8, a1, 32
        l32i    a9, a1, 36
        l32i    a10, a1, 40
        l32i    a11, a1, 44
        l32i    a12, a1, 48
        l32i    a13, a1, 52
        l32i    a14, a1, 56
        l32i    a15, a1, 60
        addi    a1, a1, FRAME
        rsync
        rfe

panic:  movi    a2, s_panic
        call0   puts
        l32i    a2, a12, V_CUR
        srli    a2, a2, 4
        call0   pdec
        movi    a2, ' '
        call0   putc
        call0   cur_tcb
        l32i    a2, a4, 12
        call0   puts
        movi    a2, s_cause
        call0   puts
        rsr     a2, EXCCAUSE
        call0   pdec
        movi    a2, s_pc
        call0   puts
        l32i    a2, a1, 64
        call0   phex8
        movi    a2, s_va
        call0   puts
        rsr     a2, EXCVADDR
        call0   phex8
        call0   crlf
panic_kill:
        call0   cur_tcb
        movi    a3, 0
        s32i    a3, a4, 0
        l32i    a3, a12, V_CUR
        bnez    a3, pick
        movi    a2, mainloop            # zginął shell: postaw go od nowa
        movi    a3, n_shell
        movi    a4, 0
        movi    a5, 0
        call0   task_init
        j       pick

dexc:   movi    a2, '!'                 # wyjątek w obsłudze wyjątku: reset
        movi    a3, UART0_AHB
        s32i    a2, a3, 0
        j       cmd_reset

cur_tcb:                                # -> a4 = TCB bieżącego zadania
        l32i    a3, a12, V_CUR
        addmi   a4, a12, V_TCB
        add     a4, a4, a3
        ret

task_init:                              # a2 wejście, a3 nazwa, a4 argument, a5 offset TCB
        addmi   a7, a12, V_TCB
        add     a7, a7, a5
        s32i    a3, a7, 12
        srli    a6, a5, 4
        addi    a6, a6, 1
        slli    a6, a6, 11
        movi    a3, STK_BASE
        add     a6, a6, a3
        addi    a6, a6, -FRAME
        movi    a3, task_exit
        s32i    a3, a6, 0               # a0 = powrót do task_exit
        s32i    a4, a6, 8               # a2 = argument
        s32i    a12, a6, 48
        s32i    a13, a6, 52
        s32i    a14, a6, 56
        s32i    a15, a6, 60
        s32i    a2, a6, 64              # PC
        movi    a3, 0
        s32i    a3, a6, 68
        movi    a3, PS_TASK
        s32i    a3, a6, 72
        movi    a3, FRAME-0x800         # strażnik na dnie stosu
        add     a4, a6, a3
        movi    a3, CANARY
        s32i    a3, a4, 0
        movi    a3, STKPAT              # reszta stosu: wzór (pomiar zużycia)
1:      addi    a4, a4, 4
        bgeu    a4, a6, 2f
        s32i    a3, a4, 0
        j       1b
2:      srli    a3, a5, 4
        addx4   a3, a3, a12
        movi    a4, 0
        s32i    a4, a3, V_TCPU
        s32i    a6, a7, 4
        movi    a3, 1
        s32i    a3, a7, 0
        ret

free_slot:                              # -> a5 = offset wolnego TCB (1..6) albo -1
        movi    a5, 16
1:      addmi   a7, a12, V_TCB
        add     a7, a7, a5
        l32i    a6, a7, 0
        beqz    a6, 2f
        addi    a5, a5, 16
        movi    a6, IDLE
        bltu    a5, a6, 1b
        movi    a5, -1
2:      ret

spawn:                                  # a2 wejście, a3 nazwa, a4 arg -> a2 = nr / -1
        ENT
        rsil    a6, 15
        s32i    a6, a1, 4
        call0   free_slot
        movi    a6, -1
        bne     a5, a6, 2f
        movi    a2, -1
        j       3f
2:      s32i    a5, a1, 8
        call0   task_init
        l32i    a2, a1, 8
        srli    a2, a2, 4
3:      l32i    a6, a1, 4
        wsr     a6, PS
        rsync
        LEAVE

t_idle: rsil    a2, 15                  # śpij do przerwania (eco: przy 40 MHz z kwarcu)
        l32i    a2, a12, V_ECO
        beqz    a2, 1f
        l32i    a2, a12, V_C1JOB        # rdzeń 1 liczy: nie zwalniaj
        bnez    a2, 1f
        movi    a3, C1BUSY              # rdzeń 1 wysyła ekran albo ma co wysłać: nie zwalniaj
        l32i    a2, a3, 0
        bnez    a2, 1f
        l32i    a2, a12, V_DIRTY
        l32i    a3, a12, V_DIRTY+4
        or      a2, a2, a3
        bnez    a2, 1f
        movi    a3, 0x3FF000C0          # PWM (LEDC) liczy z APB: nie zwalniaj
        l32i    a2, a3, 0
        bbsi    a2, 11, 1f
        rsr     a4, CCOMPARE0           # pozostałe cykle do ticka / 6
        rsr     a5, CCOUNT
        sub     a4, a4, a5
        movi    a6, 3000
        blt     a4, a6, 1f
        movi    a6, 6
        quou    a4, a4, a6
        movi    a3, RTCCNTL             # CPU i APB z kwarcu 40 MHz
        l32i    a2, a3, 0x70
        movi    a6, ~(3<<27)
        and     a2, a2, a6
        s32i    a2, a3, 0x70
        memw
        l32i    a2, a3, 0x70            # odczyt czeka aż zapis do RTC dotrze
        movi    a2, 1
        s32i    a2, a12, V_SLOW
        rsr     a5, CCOUNT
        add     a5, a5, a4
        wsr     a5, CCOMPARE0
1:      waiti   0
        j       t_idle

yield:  movi    a2, 0
        syscall
        ret
        .align 4                        # cel call0 z innej sekcji
sleep:                                  # a2 = ms
        l32i    a3, a12, V_TICKS
        add     a3, a3, a2
        l32i    a4, a12, V_CUR
        addmi   a5, a12, V_TCB
        add     a5, a5, a4
        s32i    a3, a5, 8
        movi    a3, 2
        s32i    a3, a5, 0
        j       yield
task_exit:
        movi    a2, 1
        syscall

# ═══ pętla shella (zadanie 0) ══════════════════════════════════════
shell_boot:                             # pierwszy start shella: plik "start"?
        movi    a8, 50                  # 0,5 s: klawisz lub wciśnięty BOOT = bez autostartu
1:      l32i    a2, a13, 0x3C           # GPIO_IN bit 0 = przycisk BOOT (wciśnięty: 0)
        bbci    a2, 0, 3f
        l32i    a2, a15, 0x1C           # bajty w FIFO UART?
        extui   a2, a2, 0, 8
        bnez    a2, 3f
        movi    a2, 10
        call0   sleep
        addi    a8, a8, -1
        bnez    a8, 1b
        movi    a2, k_start
        addi    a3, a2, 5
        call0   fs_find
        bltz    a2, mainloop
        call0   run_idx
        j       mainloop
3:      movi    a2, 20                  # przepuść resztę klawiszy (np. Enter po literze)
        call0   sleep
        l32i    a2, a15, 0x1C
        extui   a2, a2, 0, 8
        beqz    a2, 4f
        l32i    a2, a15, 0
        j       3b
4:      movi    a2, s_noauto
        call0   puts
mainloop:
        call0   chain_chk               # program poprosił o następny (chain)?
        movi    a2, s_prompt
        call0   puts
        call0   getline
        call0   skipsp
        beqz    a2, mainloop
        movi    a3, cmdtab
1:      l8ui    a4, a3, 0
        beqz    a4, 6f
        mov     a5, a9
        mov     a6, a3
2:      l8ui    a4, a6, 0
        l8ui    a7, a5, 0
        beqz    a4, 4f
        bne     a4, a7, 5f
        addi    a5, a5, 1
        addi    a6, a6, 1
        j       2b
4:      beqz    a7, 7f
        movi    a4, ' '
        beq     a7, a4, 7f
5:      addi    a3, a3, 12
        j       1b
6:      mov     a2, a9                  # nie polecenie: wykonaj jako PĘD
        mov     a3, a9
8:      l8ui    a4, a3, 0
        beqz    a4, 9f
        addi    a3, a3, 1
        j       8b
9:      call0   tmp_area
        call0   pd_run
        l32i    a2, a12, V_CX
        beqz    a2, mainloop
        call0   crlf
        j       mainloop
7:      mov     a9, a5
        l32i    a4, a3, 8
        callx0  a4
        j       mainloop

# ═══ UART / konsola ════════════════════════════════════════════════
        .align 4                        # cel call0 z innej sekcji
uputc:  l32i    a4, a15, 0x1C
        extui   a4, a4, 16, 8
        bgeui   a4, 64, uputc
        s32i    a2, a14, 0
        ret

        .align 4                        # cel call0 z innej sekcji
getc:                                   # czekając oddaje CPU i odświeża OLED
        ENT
0:      call0   kb_get                  # najpierw znaki odłożone (pd_brk, chain z tła)
        beqz    a2, 1f
        LEAVE
1:      movi    a2, 1                   # rysuje rdzeń 1? jeśli nie, rysuj tu
        s32i    a2, a12, V_C0FL
        memw
        l32i    a2, a12, V_C1
        bnez    a2, 3f
        call0   oled_flush
3:      movi    a2, 0
        s32i    a2, a12, V_C0FL
        memw
        l32i    a2, a15, 0x1C
        extui   a2, a2, 0, 8
        bnez    a2, 2f
        movi    a2, 1                   # nic nie ma: prześpij 1 ms (idle liczy obciążenie)
        call0   sleep
        j       0b
2:      l32i    a2, a15, 0
        extui   a2, a2, 0, 8
        LEAVE

        .align 4
putc:   ENT
        s32i    a2, a1, 4
        movi    a3, 10
        bne     a2, a3, 1f
        movi    a2, 13
        call0   uputc
        movi    a2, 10
        j       2f
1:      movi    a3, 8
        bne     a2, a3, 3f
        call0   uputc
        movi    a2, 32
        call0   uputc
        movi    a2, 8
        j       2f
3:      bnei    a2, 1, 2f               # 1 = kursor w lewo (bez kasowania)
        movi    a2, 8
2:      call0   uputc
        l32i    a2, a1, 4
        call0   conputc
        LEAVE

        .align 4
puts:   ENT
        s32i    a8, a1, 4
        mov     a8, a2
1:      l8ui    a2, a8, 0
        beqz    a2, 2f
        call0   putc
        addi    a8, a8, 1
        j       1b
2:      l32i    a8, a1, 4
        LEAVE

        .align 4
crlf:   movi    a2, 10
        j       putc

        .align 4
phex8:  movi    a3, 8
        j       phexn
        .align 4                        # cel call0 z innej sekcji
phex2:  movi    a3, 2
        j       phexn
        .align 4
phexn:  ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        mov     a8, a2
        mov     a10, a3
1:      addi    a10, a10, -1
        slli    a2, a10, 2
        ssr     a2
        srl     a2, a8
        extui   a2, a2, 0, 4
        addi    a2, a2, '0'
        movi    a3, '9'+1
        bltu    a2, a3, 2f
        addi    a2, a2, 7
2:      call0   putc
        bnez    a10, 1b
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

        .align 4
pdec:                                   # a2 = liczba bez znaku, dziesiętnie
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        addi    a8, a1, 31
        movi    a3, 0
        s8i     a3, a8, 0
        movi    a4, 10
1:      remu    a3, a2, a4
        quou    a2, a2, a4
        addi    a3, a3, '0'
        addi    a8, a8, -1
        s8i     a3, a8, 0
        bnez    a2, 1b
        mov     a2, a8
        call0   puts
        l32i    a8, a1, 4
        l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

conputc:                                # konsola w wierszach 1..7 (0 = pasek)
        l32i    a3, a12, V_GFX
        bnez    a3, cp_ret
        ENT
        l32i    a3, a12, V_CX
        l32i    a4, a12, V_CY
        movi    a5, 10
        beq     a2, a5, 3f
        movi    a5, 8
        beq     a2, a5, 4f
        beqi    a2, 1, 6f
        bltui   a3, 16, 1f
        call0   newline
1:      call0   cell
        addi    a5, a2, -32
        movi    a6, 96
        bltu    a5, a6, 2f
        movi    a5, '?'-32
2:      movi    a6, font
        addx8   a6, a5, a6
        l32i    a5, a6, 0
        s32i    a5, a7, 0
        l32i    a5, a6, 4
        s32i    a5, a7, 4
        addi    a3, a3, 1
        j       5f
3:      call0   newline
        j       5f
4:      beqz    a3, 5f
        addi    a3, a3, -1
        call0   cell
        movi    a5, 0
        s32i    a5, a7, 0
        s32i    a5, a7, 4
        j       5f
6:      beqz    a3, 7f                  # w lewo (też do poprzedniego wiersza)
        addi    a3, a3, -1
        j       5f
7:      bltui   a4, 2, 5f
        addi    a4, a4, -1
        movi    a3, 15
5:      s32i    a3, a12, V_CX
        s32i    a4, a12, V_CY
        LEAVE
cp_ret: ret

cell:                                   # (a3,a4) -> a7 adres; strona a4 brudna
        slli    a7, a4, 7
        add     a7, a7, a12
        addmi   a7, a7, V_FB
        addx8   a7, a3, a7
        addi    a5, a12, V_DIRTY
        add     a5, a5, a4
        movi    a6, 1
        s8i     a6, a5, 0
        ret

newline:
        movi    a3, 0
        addi    a4, a4, 1
        bltui   a4, 8, 2f
        movi    a5, V_FB+128            # przewiń strony 2..7 -> 1..6
        add     a5, a5, a12
        movi    a6, 192
1:      l32i    a7, a5, 128
        s32i    a7, a5, 0
        addi    a5, a5, 4
        addi    a6, a6, -1
        bnez    a6, 1b
        movi    a6, 0
        movi    a7, 32
1:      s32i    a6, a5, 0
        addi    a5, a5, 4
        addi    a7, a7, -1
        bnez    a7, 1b
        movi    a4, 7
        j       dirty_all
        .align 4                        # cel call0 z innej sekcji
dirty_all:
        movi    a5, 0x01010101
        s32i    a5, a12, V_DIRTY
        s32i    a5, a12, V_DIRTY+4
2:      ret

# ═══ pasek stanu (zadanie 1) ═══════════════════════════════════════
t_bar:
1:      l32i    a2, a12, V_TICKS        # obciążenie = 100 - idle% w oknie
        l32i    a3, a12, V_LTICK
        sub     a4, a2, a3
        s32i    a2, a12, V_LTICK
        l32i    a2, a12, V_IDLEC
        l32i    a3, a12, V_LIDLE
        sub     a5, a2, a3
        s32i    a2, a12, V_LIDLE
        beqz    a4, 2f
        movi    a3, 100
        mull    a5, a5, a3
        quou    a5, a5, a4
        sub     a5, a3, a5
        movi    a3, 99
        bgeu    a3, a5, 11f
        movi    a5, 99
11:     s32i    a5, a12, V_LOAD
2:      l32i    a2, a12, V_GFX
        bnez    a2, 9f
        movi    a8, s_bar
        movi    a10, 0
3:      l8ui    a2, a8, 0
        beqz    a2, 4f
        mov     a3, a10
        call0   bar_put
        addi    a8, a8, 1
        addi    a10, a10, 1
        j       3b
4:      l32i    a2, a12, V_LOAD
        movi    a3, 4
        call0   bar_2d
        l32i    a11, a12, V_TICKS
        movi    a3, 1000
        quou    a11, a11, a3            # sekundy
        movi    a3, 3600
        quou    a2, a11, a3
        movi    a3, 100
        remu    a2, a2, a3
        movi    a3, 8
        call0   bar_2d
        movi    a2, ':'
        movi    a3, 10
        call0   bar_put
        movi    a3, 60
        quou    a2, a11, a3
        remu    a2, a2, a3
        movi    a3, 11
        call0   bar_2d
        movi    a2, ':'
        movi    a3, 13
        call0   bar_put
        movi    a3, 60
        remu    a2, a11, a3
        movi    a3, 14
        call0   bar_2d
        movi    a2, 1
        s8i     a2, a12, V_DIRTY
9:      movi    a2, 500
        call0   sleep
        j       1b

bar_put:                                # a2 znak, a3 kolumna; negatyw na stronie 0
        addi    a5, a2, -32
        movi    a6, font
        addx8   a6, a5, a6
        addmi   a7, a12, V_FB
        addx8   a7, a3, a7
        movi    a4, -1
        l32i    a5, a6, 0
        xor     a5, a5, a4
        s32i    a5, a7, 0
        l32i    a5, a6, 4
        xor     a5, a5, a4
        s32i    a5, a7, 4
        ret

bar_2d:                                 # a2 = 0..99, a3 = kolumna
        ENT
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a4, 10
        quou    a2, a2, a4
        addi    a2, a2, '0'
        call0   bar_put
        l32i    a2, a1, 4
        movi    a4, 10
        remu    a2, a2, a4
        addi    a2, a2, '0'
        l32i    a3, a1, 8
        addi    a3, a3, 1
        call0   bar_put
        LEAVE

# ═══ I2C bit-bang ══════════════════════════════════════════════════
dly:    l32i    a4, a12, V_I2CD         # niszczy a4,a5,a6
        rsr     a5, CCOUNT
1:      rsr     a6, CCOUNT
        sub     a6, a6, a5
        bltu    a6, a4, 1b
        ret
sda_lo: movi    a4, SDA_BIT
        s32i    a4, a13, 0x24
        j       dly
sda_hi: movi    a4, SDA_BIT
        s32i    a4, a13, 0x28
        j       dly
scl_lo: movi    a4, SCL_BIT
        s32i    a4, a13, 0x24
        j       dly
scl_hi: movi    a4, SCL_BIT
        s32i    a4, a13, 0x28
        j       dly

i2c_start:
        mov     a7, a0
        call0   sda_hi
        call0   scl_hi
        call0   sda_lo
        call0   scl_lo
        jx      a7
i2c_stop:
        mov     a7, a0
        call0   sda_lo
        call0   scl_hi
        call0   sda_hi
        jx      a7
i2c_wb:                                 # a2 bajt -> a2 = 0 ACK / 1 NACK
        mov     a7, a0
        movi    a3, 8
1:      bbsi    a2, 7, 2f
        call0   sda_lo
        j       3f
2:      call0   sda_hi
3:      call0   scl_hi
        call0   scl_lo
        slli    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
        call0   sda_hi
        call0   scl_hi
        l32i    a2, a13, 0x3C
        extui   a2, a2, 21, 1
        call0   scl_lo
        jx      a7

# ═══ OLED ══════════════════════════════════════════════════════════
oled_cmds:
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        mov     a8, a2
        mov     a10, a3
        call0   i2c_start
        movi    a2, OLED_W
        call0   i2c_wb
        movi    a2, 0x00
        call0   i2c_wb
1:      l8ui    a2, a8, 0
        call0   i2c_wb
        addi    a8, a8, 1
        addi    a10, a10, -1
        bnez    a10, 1b
        call0   i2c_stop
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

oled_flush:                             # wysyła strony oznaczone jako brudne
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        movi    a8, 0
1:      addi    a2, a12, V_DIRTY
        add     a2, a2, a8
        l8ui    a3, a2, 0
        beqz    a3, 3f
        movi    a3, 0
        s8i     a3, a2, 0
        call0   i2c_start
        movi    a2, OLED_W
        call0   i2c_wb
        movi    a2, 0x00
        call0   i2c_wb
        movi    a2, 0xB0
        add     a2, a2, a8
        call0   i2c_wb
        l32i    a2, a12, V_OFF
        extui   a2, a2, 0, 4
        call0   i2c_wb
        l32i    a2, a12, V_OFF
        extui   a2, a2, 4, 4
        addi    a2, a2, 0x10
        call0   i2c_wb
        call0   i2c_stop
        call0   i2c_start
        movi    a2, OLED_W
        call0   i2c_wb
        movi    a2, 0x40
        call0   i2c_wb
        slli    a10, a8, 7
        add     a10, a10, a12
        addmi   a10, a10, V_FB
        movi    a11, 128
2:      l8ui    a2, a10, 0
        call0   i2c_wb
        addi    a10, a10, 1
        addi    a11, a11, -1
        bnez    a11, 2b
        call0   i2c_stop
3:      addi    a8, a8, 1
        bltui   a8, 8, 1b
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

# ═══ linia poleceń ═════════════════════════════════════════════════
getline:                                # -> LINEBUF, a9 = początek; ←→ edycja, ↑↓ historia, Tab
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        movi    a8, LINEBUF             # a8 = kursor, a11 = koniec
        mov     a11, a8
        movi    a10, 0                  # ile kroków wstecz w historii
gl_key: call0   getc
gl_k2:  movi    a3, 13
        beq     a2, a3, gl_end
        beqi    a2, 10, gl_end
        beqi    a2, 8, gl_bs
        movi    a3, 127
        beq     a2, a3, gl_bs
        movi    a3, 27
        beq     a2, a3, gl_esc
        movi    a3, 9
        beq     a2, a3, gl_tab
        beqi    a2, 1, gl_home          # Ctrl+A
        beqi    a2, 5, gl_endk          # Ctrl+E
        beqi    a2, 2, gl_lk            # Ctrl+B
        beqi    a2, 6, gl_rk            # Ctrl+F
        beqi    a2, 4, gl_dk            # Ctrl+D
        movi    a3, 32
        bltu    a2, a3, gl_key
        call0   gl_ins
        j       gl_key
gl_lk:  call0   gl_left
        j       gl_key
gl_rk:  call0   gl_right
        j       gl_key
gl_dk:  call0   gl_del
        j       gl_key
gl_bs:  movi    a3, LINEBUF
        beq     a8, a3, gl_key
        call0   gl_left
        call0   gl_del
        j       gl_key
gl_home:
        call0   gl_left
        movi    a3, LINEBUF
        bne     a8, a3, gl_home
        j       gl_key
gl_endk:
        call0   gl_right
        bne     a8, a11, gl_endk
        j       gl_key
gl_esc: call0   getc                    # ESC [ x  /  ESC O x  /  ESC [ n ~
        movi    a3, '['
        beq     a2, a3, 1f
        movi    a3, 'O'
        bne     a2, a3, gl_k2
1:      call0   getc
        movi    a3, 'A'
        beq     a2, a3, gl_up
        movi    a3, 'B'
        beq     a2, a3, gl_down
        movi    a3, 'C'
        beq     a2, a3, gl_rk
        movi    a3, 'D'
        beq     a2, a3, gl_lk
        movi    a3, 'H'
        beq     a2, a3, gl_home
        movi    a3, 'F'
        beq     a2, a3, gl_endk
        addi    a3, a2, -'0'
        bgeui   a3, 10, gl_key
        s32i    a3, a1, 16
2:      call0   getc                    # do '~'
        movi    a3, '~'
        bne     a2, a3, 2b
        l32i    a3, a1, 16
        beqi    a3, 3, gl_dk
        beqi    a3, 1, gl_home
        beqi    a3, 7, gl_home
        beqi    a3, 4, gl_endk
        beqi    a3, 8, gl_endk
        j       gl_key
gl_up:  l32i    a3, a12, V_HCNT
        bgeu    a10, a3, gl_key
        addi    a10, a10, 1
        j       gl_show
gl_down:
        beqz    a10, gl_key
        addi    a10, a10, -1
gl_show:
        call0   gl_erase
        beqz    a10, gl_key
        l32i    a2, a12, V_HPOS         # wpis (HPOS - kroki) & 15
        sub     a2, a2, a10
        extui   a2, a2, 0, 4
        slli    a2, a2, 7
        movi    a3, HIST
        add     a2, a2, a3
        s32i    a2, a1, 16
1:      l32i    a3, a1, 16
        l8ui    a2, a3, 0
        beqz    a2, gl_key
        addi    a3, a3, 1
        s32i    a3, a1, 16
        call0   gl_ins
        j       1b
gl_tab: bne     a8, a11, gl_key         # uzupełnij ostatnie słowo (kursor na końcu)
        mov     a5, a8
1:      movi    a3, LINEBUF
        beq     a5, a3, 2f
        addi    a3, a5, -1
        l8ui    a3, a3, 0
        movi    a4, ' '
        beq     a3, a4, 2f
        addi    a5, a5, -1
        j       1b
2:      beq     a5, a8, gl_key
        s32i    a5, a1, 16
        movi    a2, cmdtab
        movi    a3, 12
        movi    a4, 255
        call0   find_pre
        bnez    a2, 3f
        movi    a2, wordtab
        movi    a3, 12
        movi    a4, 255
        l32i    a5, a1, 16
        call0   find_pre
        bnez    a2, 3f
        movi    a2, inltab
        movi    a3, 16
        movi    a4, 255
        l32i    a5, a1, 16
        call0   find_pre
        bnez    a2, 3f
        movi    a2, kwtab
        movi    a3, 12
        movi    a4, 255
        l32i    a5, a1, 16
        call0   find_pre
        bnez    a2, 3f
        movi    a2, DICT
        movi    a3, 16
        l32i    a4, a12, V_NDEF
        l32i    a5, a1, 16
        call0   find_pre
        beqz    a2, gl_key
3:      l32i    a3, a1, 16              # dopisz resztę nazwy
        sub     a3, a8, a3
        add     a2, a2, a3
        s32i    a2, a1, 16
4:      l32i    a3, a1, 16
        l8ui    a2, a3, 0
        beqz    a2, gl_key
        addi    a3, a3, 1
        s32i    a3, a1, 16
        call0   gl_ins
        j       4b
gl_end: movi    a2, 0
        s8i     a2, a11, 0
        call0   crlf
        movi    a2, LINEBUF             # niepusta linia -> historia
        beq     a11, a2, 3f
        l32i    a3, a12, V_HPOS
        slli    a4, a3, 7
        movi    a5, HIST
        add     a4, a4, a5
1:      l8ui    a5, a2, 0
        s8i     a5, a4, 0
        addi    a2, a2, 1
        addi    a4, a4, 1
        bnez    a5, 1b
        addi    a3, a3, 1
        extui   a3, a3, 0, 4
        s32i    a3, a12, V_HPOS
        l32i    a3, a12, V_HCNT
        bgeui   a3, 16, 3f
        addi    a3, a3, 1
        s32i    a3, a12, V_HCNT
3:      movi    a9, LINEBUF
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

gl_ins:                                 # a2 = znak: wstaw w miejscu kursora
        ENT
        movi    a3, LINEBUF+LINEMAX
        bgeu    a11, a3, 9f
        bne     a8, a11, 1f
        s8i     a2, a8, 0               # na końcu: po prostu dopisz
        addi    a8, a8, 1
        addi    a11, a11, 1
        call0   putc
        LEAVE
1:      mov     a3, a11                 # w środku: przesuń ogon w prawo
2:      beq     a3, a8, 3f
        addi    a3, a3, -1
        l8ui    a4, a3, 0
        s8i     a4, a3, 1
        j       2b
3:      s8i     a2, a8, 0
        addi    a11, a11, 1
        movi    a2, 0
        call0   gl_draw
        call0   gl_right
9:      LEAVE

gl_del:                                 # usuń znak pod kursorem
        ENT
        bgeu    a8, a11, 9f
        mov     a3, a8
1:      addi    a4, a3, 1
        bgeu    a4, a11, 2f
        l8ui    a5, a4, 0
        s8i     a5, a3, 0
        mov     a3, a4
        j       1b
2:      addi    a11, a11, -1
        movi    a2, 1
        call0   gl_draw
9:      LEAVE

gl_draw:                                # wypisz a8..a11 + a2 spacji, wróć kursorem do a8
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a8, a1, 8
        sub     a3, a11, a8
        add     a3, a3, a2
        s32i    a3, a1, 12
1:      l32i    a3, a1, 8
        bgeu    a3, a11, 2f
        l8ui    a2, a3, 0
        addi    a3, a3, 1
        s32i    a3, a1, 8
        call0   putc
        j       1b
2:      l32i    a3, a1, 4
        beqz    a3, 3f
        addi    a3, a3, -1
        s32i    a3, a1, 4
        movi    a2, ' '
        call0   putc
        j       2b
3:      l32i    a3, a1, 12
        beqz    a3, 4f
        addi    a3, a3, -1
        s32i    a3, a1, 12
        movi    a2, 1
        call0   putc
        j       3b
4:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

gl_left:
        movi    a3, LINEBUF
        beq     a8, a3, 1f
        addi    a8, a8, -1
        movi    a2, 1
        j       putc
1:      ret
gl_right:
        bgeu    a8, a11, 1f
        l8ui    a2, a8, 0
        addi    a8, a8, 1
        j       putc
1:      ret
gl_erase:                               # skasuj całą linię
        ENT
1:      bgeu    a8, a11, 2f
        call0   gl_right
        j       1b
2:      movi    a3, LINEBUF
        beq     a11, a3, 3f
        addi    a11, a11, -1
        movi    a2, 8
        call0   putc
        j       2b
3:      mov     a8, a11
        LEAVE

find_pre:                               # a2 tabela, a3 krok, a4 ile -> a2 nazwa z prefiksem linii / 0
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        s32i    a8, a1, 16              # koniec prefiksu (a8 wołającego)
        s32i    a5, a1, 20              # początek prefiksu
        mov     a8, a2
        mov     a10, a3
        mov     a11, a4
1:      beqz    a11, 3f
        l8ui    a2, a8, 0
        beqz    a2, 3f
        l32i    a2, a1, 20
        l32i    a3, a1, 16
        mov     a4, a8
        call0   tok_pre
        bnez    a2, 2f
        add     a8, a8, a10
        addi    a11, a11, -1
        j       1b
2:      mov     a2, a8
        j       4f
3:      movi    a2, 0
4:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        addi    a1, a1, 32
        ret

        .align 4                        # cel call0 z innej sekcji
skipsp: l8ui    a2, a9, 0
        movi    a3, ' '
        bne     a2, a3, 1f
        addi    a9, a9, 1
        j       skipsp
1:      ret

        .align 4                        # cel call0 z innej sekcji
getnum:                                 # -> a2 wartość, a3 liczba cyfr; $ff / 0xff / 123
        mov     a7, a0
        call0   skipsp
        movi    a4, 0
        movi    a3, 0
        movi    a6, 10
        movi    a5, '$'
        bne     a2, a5, 1f
        movi    a6, 16
        addi    a9, a9, 1
        j       2f
1:      movi    a5, '0'
        bne     a2, a5, 2f
        l8ui    a2, a9, 1
        movi    a5, 'x'
        bne     a2, a5, 2f
        movi    a6, 16
        addi    a9, a9, 2
2:      l8ui    a2, a9, 0
        addi    a5, a2, -'0'
        bltui   a5, 10, 4f
        addi    a5, a2, -'a'
        bltui   a5, 6, 3f
        addi    a5, a2, -'A'
        bltui   a5, 6, 3f
        j       5f
3:      addi    a5, a5, 10
4:      bgeu    a5, a6, 5f
        mull    a4, a4, a6
        add     a4, a4, a5
        addi    a9, a9, 1
        addi    a3, a3, 1
        j       2b
5:      mov     a2, a4
        jx      a7

        .align 4
rdbyte: movi    a3, -4
        and     a3, a2, a3
        l32i    a3, a3, 0
        ssa8l   a2
        srl     a2, a3
        extui   a2, a2, 0, 8
        ret

pin_mux:                                # a2 = GPIO: funkcja GPIO + wejście
        movi    a3, iomux_tab
        add     a3, a3, a2
        l8ui    a3, a3, 0
        beqz    a3, 1f
        movi    a4, IOMUX
        add     a3, a3, a4
        movi    a4, 0x2A00
        s32i    a4, a3, 0
1:      ret

pin_out:                                # a2 = GPIO 0..31 jako wyjście
        mov     a7, a0
        call0   pin_mux
        movi    a3, GPIO+0x530
        addx4   a3, a2, a3
        movi    a4, 0x100
        s32i    a4, a3, 0
        ssl     a2
        movi    a3, 1
        sll     a3, a3
        s32i    a3, a13, 0x24
        jx      a7

pin_set:                                # a2 = GPIO, a3 = 0/1
        ssl     a2
        movi    a4, 1
        sll     a4, a4
        beqz    a3, 1f
        s32i    a4, a13, 0x08
        ret
1:      s32i    a4, a13, 0x0C
        ret

# ═══ zadanie LED ═══════════════════════════════════════════════════
t_led:                                  # a2 = pin | (ms << 8)
        mov     a8, a2
        extui   a2, a8, 0, 8
        call0   pin_out
1:      extui   a2, a8, 0, 8
        ssl     a2
        movi    a4, 1
        sll     a4, a4
        l32i    a3, a13, 0x04           # GPIO_OUT
        and     a3, a3, a4
        movi    a5, 0
        movi    a6, 1
        moveqz  a5, a6, a3              # nowy stan = odwrotność obecnego
        mov     a3, a5
        call0   pin_set
        srli    a2, a8, 8
        call0   sleep
        j       1b

# ═══ polecenia ═════════════════════════════════════════════════════
cmd_help:                               # help — polecenia; help słowo — opis z src/pomoc.txt
        ENT
        s32i    a8, a1, 4
        call0   getname
        beq     a2, a3, 30f
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        call0   fs_take                 # opisy są spakowane: rozpakuj do bufora edycji
        movi    a2, EDITBUF+32
        call0   wifi_kzwej              # KZ zajmie SRAM1: odbiór Wi-Fi stoi
        call0   kz_help
        call0   wifi_kzwyj
        call0   fs_give
        movi    a8, EDITBUF+32
11:     l8ui    a4, a8, 0               # linia: słowo TAB opis
        beqz    a4, 20f
        l32i    a2, a1, 8
        l32i    a3, a1, 12
        mov     a5, a8
12:     bgeu    a2, a3, 13f
        l8ui    a6, a5, 0
        l8ui    a7, a2, 0
        bne     a6, a7, 15f
        addi    a2, a2, 1
        addi    a5, a5, 1
        j       12b
13:     l8ui    a6, a5, 0
        movi    a7, 9
        bne     a6, a7, 15f
        mov     a8, a8                  # znalezione: słowo, dwie spacje, opis
14:     l8ui    a2, a8, 0
        beqz    a2, 16f
        movi    a3, 10
        beq     a2, a3, 16f
        movi    a3, 9
        bne     a2, a3, 17f
        movi    a2, ' '
        call0   putc
        movi    a2, ' '
17:     call0   putc
        addi    a8, a8, 1
        j       14b
16:     call0   crlf
        j       2f
15:     l8ui    a6, a8, 0               # następna linia
        addi    a8, a8, 1
        beqz    a6, 20f
        bnei    a6, 10, 15b
        j       11b
20:     l32i    a2, a1, 8               # słowo użytkownika?
        l32i    a3, a1, 12
        call0   dict_find
        movi    a3, s_what
        beqz    a2, 21f
        movi    a3, s_huser
21:     mov     a2, a3
        call0   puts
        j       2f
30:     movi    a8, cmdtab
1:      l8ui    a2, a8, 0
        beqz    a2, 2f
        mov     a2, a8
        call0   puts
        movi    a2, ' '
        call0   putc
        addi    a8, a8, 12
        j       1b
2:      call0   crlf
        l32i    a8, a1, 4
        LEAVE

cmd_mem:                                # mem adres [ile]
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        call0   getnum
        mov     a8, a2
        call0   getnum
        mov     a10, a2
        bnez    a3, 1f
        movi    a10, 64
1:      mov     a2, a8
        call0   phex8
        movi    a2, ':'
        call0   putc
        movi    a11, 8
2:      mov     a2, a8
        call0   rdbyte
        call0   phex2
        addi    a8, a8, 1
        addi    a10, a10, -1
        beqz    a10, 3f
        addi    a11, a11, -1
        bnez    a11, 2b
        call0   crlf
        j       1b
3:      call0   crlf
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

cmd_poke:                               # poke adres wartość
        ENT
        call0   getnum
        s32i    a2, a1, 4
        call0   getnum
        l32i    a3, a1, 4
        s32i    a2, a3, 0
        memw
        LEAVE

cmd_go: ENT                             # go adres
        call0   getnum
        callx0  a2
        call0   setg
        LEAVE

cmd_pin:                                # pin n 0/1
        ENT
        call0   getnum
        s32i    a2, a1, 4
        call0   pin_out
        call0   getnum
        mov     a3, a2
        l32i    a2, a1, 4
        call0   pin_set
        LEAVE

cmd_get:                                # get n
        ENT
        call0   getnum
        call0   pin_read
        call0   pdec
        call0   crlf
        LEAVE

pin_read:                               # a2 = GPIO 0..39 -> a2 = 0/1
        mov     a7, a0
        call0   pin_mux
        l32i    a3, a13, 0x3C
        movi    a4, 32
        bltu    a2, a4, 1f
        l32i    a3, a13, 0x40
        addi    a2, a2, -32
1:      ssr     a2
        srl     a3, a3
        extui   a2, a3, 0, 1
        jx      a7

cmd_led:                                # led [pin [ms]] — mruganie w tle
        ENT
        call0   getnum
        s32i    a2, a1, 4
        bnez    a3, 1f
        movi    a2, 2
        s32i    a2, a1, 4
1:      call0   getnum
        bnez    a3, 2f
        movi    a2, 500
2:      slli    a4, a2, 8
        l32i    a2, a1, 4
        or      a4, a4, a2
        movi    a2, t_led
        movi    a3, n_led
        call0   spawn
        j       print_id

cmd_ps:
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a8, 0
1:      addmi   a10, a12, V_TCB
        add     a10, a10, a8
        l32i    a2, a10, 0
        beqz    a2, 3f
        srli    a2, a8, 4
        call0   pdec
        movi    a2, ' '
        call0   putc
        l32i    a3, a10, 0
        movi    a2, 'R'
        bnei    a3, 2, 2f
        movi    a2, 'S'
2:      bnei    a3, 3, 21f
        movi    a2, 'I'
21:     call0   putc
        movi    a2, ' '
        call0   putc
        l32i    a2, a10, 12
        call0   puts
        call0   crlf
3:      addi    a8, a8, 16
        bltui   a8, 128, 1b
        l32i    a2, a12, V_C1JOB
        beqz    a2, 4f
        movi    a2, s_c1ps
        call0   puts
4:      l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

cmd_kill:                               # kill n (1..7)
        ENT
        call0   getnum
        addi    a3, a2, -1
        bltui   a3, 7, 1f
        movi    a2, s_what
        call0   puts
        LEAVE
1:      slli    a2, a2, 4
        addmi   a3, a12, V_TCB
        add     a3, a3, a2
        movi    a4, 0
        s32i    a4, a3, 0
        LEAVE

cmd_i2c:                                # skan magistrali
        ENT
        s32i    a8, a1, 4
        call0   i2c_grab
        movi    a8, 1
1:      call0   i2c_start
        slli    a2, a8, 1
        call0   i2c_wb
        s32i    a2, a1, 8
        call0   i2c_stop
        l32i    a2, a1, 8
        bnez    a2, 2f
        mov     a2, a8
        call0   phex2
        movi    a2, ' '
        call0   putc
2:      addi    a8, a8, 1
        bltui   a8, 128, 1b
        call0   i2c_free
        call0   crlf
        l32i    a8, a1, 4
        LEAVE

        .align 4                        # cel call0 z innej sekcji
cmd_cls:
        movi    a2, 0
        s32i    a2, a12, V_CX
        movi    a3, 1
        s32i    a3, a12, V_CY
        l32i    a3, a12, V_GFX          # tryb grafiki: ekran należy do programu
        bnez    a3, 9f
        movi    a3, V_FB+128
        add     a3, a3, a12
        movi    a4, 224
1:      s32i    a2, a3, 0
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        j       dirty_all
9:      ret

cmd_oled:                               # oled n — przesunięcie kolumn
        ENT
        call0   getnum
        s32i    a2, a12, V_OFF
        call0   dirty_all
        LEAVE

cmd_up: ENT                             # czas od startu w ms
        l32i    a2, a12, V_TICKS
        call0   pdec
        movi    a2, s_ms
        call0   puts
        LEAVE

cmd_mhz:
        ENT
        l32i    a2, a12, V_HZ
        movi    a3, 1000
        quou    a2, a2, a3
        call0   pdec
        movi    a2, s_mhz
        call0   puts
        LEAVE

cmd_bench:                              # 10 mln obiegów pętli: czas w ms
        ENT
        s32i    a8, a1, 4
        l32i    a8, a12, V_TICKS
        movi    a2, 10000000
1:      addi    a2, a2, -1
        bnez    a2, 1b
        l32i    a2, a12, V_TICKS
        sub     a2, a2, a8
        call0   pdec
        movi    a2, s_ms
        call0   puts
        l32i    a8, a1, 4
        LEAVE

cmd_boom:                               # test paniki
        ill

cmd_reset:
        movi    a2, RTCCNTL
        l32i    a3, a2, 0
        movi    a4, 0x80000000
        or      a3, a3, a4
        s32i    a3, a2, 0
1:      j       1b

print_id:                               # (w ramce ENT) a2 = nr zadania / -1
        bgez    a2, 1f
        movi    a2, s_what
        call0   puts
        LEAVE
1:      call0   pdec
        call0   crlf
        LEAVE

# ═══ rdzeń 1 (APP CPU): odświeżanie OLED ═══════════════════════════
core1_start:
        ENT
        movi    a2, 0x3FF00030          # APPCPU_CTRL_B: zegar
        l32i    a3, a2, 0
        movi    a4, 1
        or      a3, a3, a4
        s32i    a3, a2, 0
        movi    a2, 0x3FF00034          # APPCPU_CTRL_C: zdejmij RUNSTALL
        l32i    a3, a2, 0
        movi    a4, -2
        and     a3, a3, a4
        s32i    a3, a2, 0
        movi    a2, 0x3FF0002C          # APPCPU_CTRL_A: impuls resetu
        movi    a3, 1
        s32i    a3, a2, 0
        movi    a3, 0
        s32i    a3, a2, 0
        movi    a2, R_APPBOOT           # ROM rdzenia 1 skoczy tutaj
        movi    a3, c1_entry
        call0   romcall
        LEAVE

c1_entry:
        movi    a2, 0x0F
        wsr     a2, PS
        rsync
        movi    a1, C1_STK
        call0   setg
        movi    a2, 0
        wsr     a2, LCOUNT
        movi    a2, VECBASE0
        wsr     a2, VECBASE
        rsync
        movi    a2, 1<<6                # timer rdzenia 1 (budzi z waiti)
        wsr     a2, INTENABLE
        movi    a2, 1
        s32i    a2, a12, V_C1
        memw
c1_loop:
        l32i    a2, a12, V_C1JOB        # zadanie PĘD-u dla rdzenia 1?
        beqz    a2, 0f
        movi    a3, 0                   # na czas zadania OLED rysuje rdzeń 0
        s32i    a3, a12, V_C1
        memw
        call0   pd_exec
c1_done:
        movi    a2, 0
        s32i    a2, a12, V_C1JOB
        movi    a2, 1
        s32i    a2, a12, V_C1
        memw
5:      l32i    a2, a12, V_C0FL         # poczekaj aż rdzeń 0 skończy rysować
        bnez    a2, 5b
0:      l32i    a2, a12, V_PAUSE        # rdzeń 0 chce I2C?
        beqz    a2, 2f
        movi    a2, 1
        s32i    a2, a12, V_ACK
        memw
1:      l32i    a2, a12, V_PAUSE
        bnez    a2, 1b
        movi    a2, 0
        s32i    a2, a12, V_ACK
        memw
2:      l32i    a2, a12, V_DIRTY        # nic do roboty? śpij ~1 ms (prąd + IRAM dla rdzenia 0)
        l32i    a3, a12, V_DIRTY+4
        or      a2, a2, a3
        bnez    a2, 3f
        l32i    a2, a12, V_C1JOB
        bnez    a2, c1_loop
        l32i    a2, a12, V_PAUSE
        bnez    a2, c1_loop
        rsil    a2, 15
        rsr     a2, CCOUNT
        movi    a3, 240000
        add     a2, a2, a3
        wsr     a2, CCOMPARE0
        waiti   0
        rsil    a2, 15
        j       4f
3:      movi    a3, C1BUSY              # zegar jest wspólny: eco nie może go
        movi    a2, 1                   # zwolnić w trakcie wysyłania
        s32i    a2, a3, 0
        memw
        call0   oled_flush
        movi    a3, C1BUSY
        movi    a2, 0
        s32i    a2, a3, 0
        memw
4:      l32i    a2, a12, V_C1CNT
        addi    a2, a2, 1
        s32i    a2, a12, V_C1CNT
        j       c1_loop

c1_exc:                                 # wyjątek na rdzeniu 1: zgłoś i wróć do pętli
        movi    a1, C1_STK
        call0   setg
        movi    a2, s_c1exc
        call0   puts
        rsr     a2, EXCCAUSE
        call0   pdec
        movi    a2, s_pc
        call0   puts
        rsr     a2, EPC1
        call0   phex8
        call0   crlf
        movi    a2, 0x0F                # zdejmij EXCM
        wsr     a2, PS
        rsync
        j       c1_done

i2c_grab:                               # rdzeń 0 przejmuje magistralę I2C
        l32i    a2, a12, V_C1
        beqz    a2, 2f
        movi    a2, 1
        s32i    a2, a12, V_PAUSE
        memw
1:      l32i    a2, a12, V_ACK
        beqz    a2, 1b
2:      ret
i2c_free:
        movi    a2, 0
        s32i    a2, a12, V_PAUSE
        memw
        ret

cmd_core:                               # core — licznik obiegów rdzenia 1
        ENT
        l32i    a2, a12, V_C1CNT
        call0   pdec
        call0   crlf
        LEAVE

        .include "ped.S"
        .include "ed.S"
        .include "pedx.S"
        .include "fs.S"
        .include "vi.S"
        .include "nib.S"
        .include "asm.S"
        .include "kz.S"
        .include "dis.S"
        .include "nn.S"
        .include "wifi.S"
        .include "wpa.S"
        .include "ip.S"
        .include "tls.S"
        .include "x25519.S"
        .include "x509.S"
        .include "net.S"

# ═══ dane ══════════════════════════════════════════════════════════
        .section .rodata
        .align 4
cmdtab:
        CMD help,  cmd_help
        CMD ps,    cmd_ps
        CMD led,   cmd_led
        CMD kill,  cmd_kill
        CMD mem,   cmd_mem
        CMD poke,  cmd_poke
        CMD go,    cmd_go
        CMD pin,   cmd_pin
        CMD get,   cmd_get
        CMD i2c,   cmd_i2c
        CMD cls,   cmd_cls
        CMD oled,  cmd_oled
        CMD up,    cmd_up
        CMD mhz,   cmd_mhz
        CMD bench, cmd_bench
        CMD boom,  cmd_boom
        CMD reset, cmd_reset
        CMD ls,    cmd_ls
        CMD cat,   cmd_cat
        CMD save,  cmd_save
        CMD rm,    cmd_rm
        CMD run,   cmd_run
        CMD load,  cmd_load
        CMD fmem,  cmd_fmem
        CMD core,  cmd_core
        CMD words, cmd_words
        CMD ed,    cmd_ed
        CMD top,   cmd_top
        CMD run1,  cmd_run1
        CMD kill1, cmd_kill1
        CMD see,   cmd_see
        CMD dbg,   cmd_dbg
        CMD new,   cmd_new
        CMD prof,  cmd_prof
        CMD eco,   cmd_eco
        CMD cp,    cmd_cp
        CMD mv,    cmd_mv
        CMD df,    cmd_df
        CMD rx,    cmd_rx
        CMD tx,    cmd_tx
        CMD pakuj, cmd_pakuj
        CMD forget, cmd_forget
        CMD vi,    cmd_vi
        CMD wdt,   cmd_wdt
        CMD wifi,  cmd_wifi
        CMD udp,   cmd_udp
        CMD wget,  cmd_wget
        .word   0

wordtab:
        CMDS ".", w_dot
        CMD emit,  w_emit
        CMD cr,    w_cr
        CMD ms,    w_ms
        CMD pin,   w_pin
        CMD get,   w_get
        CMD t,     w_t
        CMD cls,   w_cls
        CMD key?,  w_keyq
        CMD key,   w_key
        CMD rnd,   w_rnd
        CMD bye,   w_bye
        CMD send,  w_send
        CMD recv,  w_recv
        CMD gfx,   w_gfx
        CMD txt,   w_txt
        CMD clr,   w_clr
        CMD plot,  w_plot
        CMD line,  w_line
        CMD box,   w_box
        CMD chr,   w_chr
        CMD pwm,   w_pwm
        CMD tone,  w_tone
        CMDS ".s", w_dots
        CMDS ".h", w_doth
        CMD type,  w_type
        CMD slen,  w_slen
        CMDS "s=", w_seq
        CMD scpy,  w_scpy
        CMD scat,  w_scat
        CMD num,   w_num
        CMD accept, w_accept
        CMDS "f/", w_fdiv
        CMDS "f.", w_fdot
        CMD sin,   w_sin
        CMD cos,   w_cos
        CMD sqrt,  w_sqrt
        CMD exec,  w_exec
        CMD seed,  w_seed
        CMD us,    w_us
        CMD ip,    w_ip
        CMDS "ip.", w_ipdot
        CMD myip,  w_myip
        CMDS "udp>", w_udps
        CMDS "udp<", w_udpr
        CMD udpod, w_udpod
        CMD wget,  w_wget
        CMD sh,    w_sh
        CMD fread, w_fread
        CMD fwrite, w_fwrite
        CMD chain, w_chain
        CMD fname, w_fname
        CMD fsize, w_fsize
        CMD sys,   w_sys
        CMD hold,  w_hold
        CMD show,  w_show
        CMD tensor, w_tensor
        CMD nnreset, w_nnreset
        CMD nnfree, w_nnfree
        CMD tdim,  w_tdim
        CMD tlen,  w_tlen
        CMDS "t@", w_tat
        CMDS "t!", w_tst
        CMD tfill, w_tfill
        CMD trand, w_trand
        CMD tcopy, w_tcopy
        CMDS "t+", w_tadd
        CMDS "t-", w_tsub
        CMDS "t*", w_tmul
        CMD tscale, w_tscale
        CMD taxpy, w_taxpy
        CMD tclip, w_tclip
        CMD dot,   w_tdotp
        CMD tsum,  w_tsum
        CMD argmax, w_argmax
        CMD mse,   w_mse
        CMD mxv,   w_mxv
        CMD mtxv,  w_mtxv
        CMDS "outer+", w_outer
        CMD relu,  w_relu
        CMD sigmoid, w_sigm
        CMD tanh,  w_tanh
        CMD softmax, w_softmax
        CMD drelu, w_drelu
        CMD dsigm, w_dsigm
        CMD dtanh, w_dtanh
        CMDS "t.", w_tdot
        CMD tlspin, w_tlspin          # (poza zasięgiem n: — B0..DF to pierwsze 48 słów)
        CMD tlskey, w_tlskey
        CMD tlsca, w_tlsca
        .word   0

oled_init_seq:
        .byte 0xAE, 0xD5,0x80, 0xA8,0x3F, 0xD3,0x00, 0x40, 0x20,0x02
        .byte 0x8D,0x14, 0xA1, 0xC8, 0xDA,0x12, 0x81,0xCF, 0xD9,0xF1
        .byte 0xDB,0x40, 0xA4, 0xA6, 0xAF
        .equ oled_init_len, . - oled_init_seq

iomux_tab:
        .byte 0x44,0x88,0x40,0x84,0x48,0x6c,0x60,0x64,0x68,0x54
        .byte 0x58,0x5c,0x34,0x38,0x30,0x3c,0x4c,0x50,0x70,0x74
        .byte 0x78,0x7c,0x80,0x8c,0x90,0x24,0x28,0x2c,0,0
        .byte 0,0,0x1c,0x20,0x14,0x18,0x04,0x08,0x0c,0x10

s_banner: .asciz "ZIARNO v0.16\n"
s_rst:    .asciz "restart: "
s_noauto: .asciz "autostart pominiety\n"
s_rstk:   .asciz "kod "
s_wdt0:   .asciz "watchdog: wylaczony\n"
s_wdt1:   .asciz "watchdog: 2 s (rdzen 0)\n"
s_wdtt:   .asciz "zawieszam rdzen 0 bez przerwan...\n"
rst_tab:                                # {kod, napis} — RTC_CNTL_RESET_STATE
        .byte 1
        .asciz "wlaczenie zasilania"
        .byte 3
        .asciz "programowy"
        .byte 5
        .asciz "wybudzenie z uspienia"
        .byte 7
        .asciz "watchdog (TG0)"
        .byte 8
        .asciz "watchdog (TG1)"
        .byte 9
        .asciz "watchdog RTC"
        .byte 11
        .asciz "watchdog (rdzen)"
        .byte 12
        .asciz "programowy (rdzen)"
        .byte 13
        .asciz "watchdog RTC (rdzen)"
        .byte 15
        .asciz "spadek napiecia"
        .byte 16
        .asciz "watchdog RTC (calosc)"
        .byte 0
s_bar:    .asciz "CPU   % "
s_prompt: .asciz "> "
s_what:   .asciz "?\n"
s_panic:  .asciz "\n!PANIKA zad "
s_cause:  .asciz " przycz "
s_pc:     .asciz "\npc "
s_va:     .asciz " adr "
s_ms:     .asciz " ms\n"
s_mhz:    .asciz " MHz\n"
n_shell:  .asciz "shell"
n_bar:    .asciz "pasek"
n_led:    .asciz "led"
n_idle:   .asciz "idle"
s_nofile: .asciz "brak pliku\n"
s_txh:    .asciz "TX "
s_saveh:  .asciz "(koniec: .)\n"
s_bytes:  .asciz " B\n"
s_ovf:    .asciz "stos pelny\n"
s_und:    .asciz "stos pusty\n"
s_brk:    .asciz "^C\n"
s_unk:    .asciz "? "
s_nocode: .asciz "brak miejsca\n"
s_longn:  .asciz "nazwa dluzsza niz 7 znakow\n"
s_nest:   .asciz "zle [ ] { } : ;\n"
s_stack:  .asciz "\n!STOS przepelniony: "
s_c1exc:  .asciz "\n!rdzen1 przycz "
s_cpu:    .asciz "CPU0 "
s_c1:     .asciz "%  rdzen1: "
s_c1oled: .asciz "OLED\n"
s_c1job:  .asciz "program\n"
s_c1ps:   .asciz "c1 program\n"
s_busy:   .asciz "dziala program w tle (rdzen 1 lub run) - najpierw go zatrzymaj\n"
s_fgt:    .asciz " slow usunieto\n"
s_huser:  .asciz "slowo uzytkownika (see nazwa pokaze kod)\n"
s_fbusy:  .asciz "(program w tle: stara wersja zostaje w pamieci)\n"
s_edp:    .asciz "* "
k_start:  .asciz "start"
s_deep:   .asciz "\n!za gleboko (stos)\n"
s_sek1:   .asciz "  ["
s_kzls:   .asciz " ("
s_kzbad:  .asciz "\n!plik spakowany innym slownikiem\n"
s_df1:    .asciz " plikow, zajete "
s_df2:    .asciz " B, wolne "
s_df3:    .asciz " KB\n"
s_df4:    .asciz "kasowania sektorow: max "
s_df5:    .asciz ", razem "
s_dfro:   .asciz "\n!format plikow nowszy niz ten system: tylko odczyt"
