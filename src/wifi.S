# ═══ Wi-Fi bez bibliotek: radio odtworzone z pomiaru sondą ═════════
#  Stan rejestrów radia (zasilanie, zegary, FE/BB/AGC, bloki analogowe I2C,
#  MAC) po inicjalizacji przez biblioteki Espressif zmierzyła jednorazowo
#  sonda (sonda/, tools/sonda_zbierz.py); tools/wifi_tab.py zrobił z tego
#  tabele src/wifi_tab.inc. Tu nie ma żadnego kodu Espressif: tabele są
#  wpisywane do rejestrów, a odbiór ramek idzie przez DMA MAC (układ
#  rejestrów wg esp32-open-mac, MIT).
#  Deskryptor DMA: [0] właściciel<<31 | eof<<30 | długość<<12 | rozmiar,
#  [4] bufor, [8] następny. Bufor: 28 B nagłówka sprzętowego (RSSI = [0] - 96),
#  od [28] ramka 802.11.
        .section .t2, "ax"
        .equ WMAC,      0x3FF73000
        .equ WRXCTL,    0x3FF73084      # bit 31 odbiór wł., bit 0 przeładuj deskryptory
        .equ WRXBASE,   0x3FF73088
        .equ WRXNEXT,   0x3FF7308C
        .equ WN,        9               # deskryptorów (bufory po 1600 B)
        .equ WBSZ,      1600
        .equ wifi_txb,  0x3FFCD200      # luka między EDITBUF (do 0x3FFCD0A0) a FS_SBUF (0x3FFCE000):
        .equ wifi_mbx,  wifi_txb+1600   #  nadawanie 1600 B, skrzynka (ramka do nas) 4+1600 B (do 0x3FFCDE84)
        .equ WRING,     0x3FFE8000      # SRAM1: po starcie radia sekwencja już niepotrzebna;
        .equ WBUF,      WRING+128       #  dzieli pamięć z KZ (wifi_kzwej / wifi_kzwyj)
        .equ WAP,       EDITBUF+128+WN*WBSZ   # znalezione sieci: 32 x 48 B
        .equ WAPN,      32
        .equ WDSC0,     0x80000000|(WBSZ<<12)|WBSZ
        .equ CLK_WIFI,  0x3FF000CC

        .include "wifi_tab.inc"

        .align 4
wifi_i2c:                               # a3 blok, a4 host, a5 rejestr, a6 wartość
        movi    a2, ROM_I2C_WR
wifi_romj:                              # (romcall z .t2: cel call0 musi być w tej sekcji)
        j       romcall

wifi_on:                                # radio z tabel; drugi raz nic nie robi
        ENT
        s32i    a8, a1, 4
        movi    a2, wifi_v
        l32i    a3, a2, 0
        bnez    a3, 9f
        l32i    a3, a12, V_ECO          # MAC potrzebuje APB 80 MHz: bez oszczędzania
        s32i    a3, a2, 4
        movi    a3, 0
        s32i    a3, a12, V_ECO
        call0   wifi_play               # sekwencja startu radia ze śladu sondy (kanał 6)
        movi    a2, wifi_v
        movi    a3, 6
        s32i    a3, a2, 8
        movi    a2, wifi_v
        movi    a3, 1
        s32i    a3, a2, 0
9:      l32i    a8, a1, 4
        LEAVE

# Sekwencja leży w obrazie ZIARNA (segment ładowany pod 0x3FFE8000), ale KZ używa
# tej pamięci jako roboczej — przed odtworzeniem czytamy segment ponownie z flasha
# (obraz pod 0x1000). Gdy we flashu nie ma ZIARNA (test z RAM), zostaje kopia w RAM.
        .align  4
wifi_ladsek:
        ENT
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        movi    a3, 0x1000
        movi    a4, wifi_kv
        movi    a5, 8
        movi    a2, R_SPIREAD
        call0   wifi_romj
        movi    a2, wifi_kv
        l8ui    a3, a2, 0
        movi    a4, 0xE9
        bne     a3, a4, 9f
        l8ui    a9, a2, 1               # liczba segmentów
        movi    a8, 0x1000+24
1:      beqz    a9, 9f
        mov     a3, a8
        movi    a4, wifi_kv
        movi    a5, 8
        movi    a2, R_SPIREAD
        call0   wifi_romj
        movi    a2, wifi_kv
        l32i    a3, a2, 0               # adres ładowania
        l32i    a5, a2, 4               # długość
        movi    a4, wifi_sek
        beq     a3, a4, 2f
        addi    a8, a8, 8
        add     a8, a8, a5
        addi    a9, a9, -1
        j       1b
2:      addi    a3, a8, 8
        movi    a2, R_SPIREAD
        call0   wifi_romj
9:      l32i    a8, a1, 4
        l32i    a9, a1, 8
        LEAVE

# ─── nadawanie (zdekodowane ze śladu esp_wifi_80211_tx, kolejka 0) ───
        .align  4
wifi_domnie:                            # a2 = adres 6 B -> a2 = 1 gdy to MAC płytki (0x3FF73040/44)
        l8ui    a3, a2, 0
        l8ui    a4, a2, 1
        slli    a4, a4, 8
        or      a3, a3, a4
        l8ui    a4, a2, 2
        slli    a4, a4, 16
        or      a3, a3, a4
        l8ui    a4, a2, 3
        slli    a4, a4, 24
        or      a3, a3, a4
        movi    a5, 0x3FF73040
        l32i    a6, a5, 0
        bne     a3, a6, 8f
        l8ui    a3, a2, 4
        l8ui    a4, a2, 5
        slli    a4, a4, 8
        or      a3, a3, a4
        l32i    a6, a5, 4
        extui   a6, a6, 0, 16
        bne     a3, a6, 8f
        movi    a2, 1
        ret
8:      movi    a2, 0
        ret

        .align  4
wifi_tx:                                # ramka w wifi_txb, a3 = długość bez FCS -> a2 = 1 nadana, 0 czas minął
        addi    a3, a3, 4               # + FCS (liczy sprzęt)
        movi    a2, wifi_txd
        slli    a4, a3, 12
        addi    a5, a3, 3
        movi    a6, -4
        and     a5, a5, a6
        or      a4, a4, a5
        movi    a5, 0xC0000000          # właściciel: sprzęt, eof
        or      a4, a4, a5
        s32i    a4, a2, 0
        movi    a4, wifi_txb
        s32i    a4, a2, 4
        movi    a4, 0
        s32i    a4, a2, 8
        memw
        movi    a5, 0x3FF73D1C
        l32i    a4, a5, 0
        movi    a6, 0x3FE
        or      a4, a4, a6
        s32i    a4, a5, 0
        memw
        slli    a4, a2, 12              # PLCP0: deskryptor (20 b) | 0x600000
        srli    a4, a4, 12
        movi    a6, 0x600000
        or      a4, a4, a6
        s32i    a4, a5, 4
        movi    a6, 0x3FF74258          # PLCP1: długość | 0x10000000; PLCP2 = 0x20
        movi    a7, 0x10000000
        or      a7, a7, a3
        s32i    a7, a6, 0
        movi    a7, 0x20
        s32i    a7, a6, 4
        movi    a7, 0
        s32i    a7, a6, 16
        memw
        l32i    a7, a5, 0
        movi    a6, 0x02000000
        or      a7, a7, a6
        s32i    a7, a5, 0
        memw
        l32i    a7, a5, 0               # licznik w bitach 12..15 + 1
        movi    a6, 0x1000
        add     a6, a7, a6
        movi    a2, 0xF000
        and     a6, a6, a2
        movi    a2, ~0xF000
        and     a7, a7, a2
        or      a7, a7, a6
        s32i    a7, a5, 0
        memw
        movi    a6, 0xC0000000          # start
        or      a4, a4, a6
        s32i    a4, a5, 4
        memw
        movi    a5, 0x3FF73C48          # koniec: bit 7 przerwania (bez przerwań: odpytanie)
        movi    a6, 240000              # ~10 ms
1:      l32i    a4, a5, 0
        bbsi    a4, 7, 2f
        addi    a6, a6, -1
        bnez    a6, 1b
        movi    a2, 0
        ret
2:      movi    a7, 0x00800080
        and     a4, a4, a7
        s32i    a4, a5, 4               # skasuj (0x3FF73C4C)
        movi    a5, 0x3FF73CC4
        movi    a4, 1
        s32i    a4, a5, 0
        memw
        movi    a2, 1
        ret

# ─── skan, skrzynka ramek do nas, dołączanie do sieci ───
        .align  4
wifi_skanuj:                            # (odbiór wł.) kanały 1..13 po 150 ms -> tabela sieci
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a8, 1
2:      mov     a2, a8
        call0   wifi_ch
        l32i    a10, a12, V_TICKS
3:      call0   wifi_poll
        movi    a2, 2
        call0   sleep
        l32i    a2, a12, V_TICKS
        sub     a2, a2, a10
        movi    a3, 150
        bltu    a2, a3, 3b
        addi    a8, a8, 1
        movi    a3, 14
        bne     a8, a3, 2b
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

        .align  4
wifi_lap:                               # a8 = bufor, a10 = długość z nagłówkiem; zachowuje a8-a15
        mov     a7, a0                  #  do nas, albo (po WPA2) grupowe dane od naszego AP
        addi    a2, a8, 28+4
        call0   wifi_domnie
        beqz    a2, 8f
        l8ui    a3, a8, 28              # deauth (C0) / disassoc (A0) do nas: koniec połączenia
        movi    a4, 0xC0
        beq     a3, a4, 10f
        movi    a4, 0xA0
        bne     a3, a4, 11f
10:     movi    a2, wifi_grp
        l32i    a2, a2, 0
        beqz    a2, 11f
        movi    a2, wifi_rozl
        movi    a3, 1
        s32i    a3, a2, 0
11:     movi    a2, wifi_rty            # statystyka: ramki do nas / z bitem Retry (brak ACK)
        l32i    a3, a2, 0
        addi    a3, a3, 1
        s32i    a3, a2, 0
        l8ui    a4, a8, 28+1
        extui   a4, a4, 3, 1
        l32i    a3, a2, 4
        add     a3, a3, a4
        s32i    a3, a2, 4
        j       7f
8:      movi    a2, wifi_grp
        l32i    a3, a2, 0               # BSSID / 0
        beqz    a3, 9f
        l8ui    a4, a8, 28+4
        bbci    a4, 0, 9f
        l8ui    a4, a8, 28
        movi    a5, 0x0C
        and     a4, a4, a5
        bnei    a4, 8, 9f
        movi    a4, 0
6:      add     a5, a8, a4
        l8ui    a5, a5, 28+10
        add     a6, a3, a4
        l8ui    a6, a6, 0
        bne     a5, a6, 9f
        addi    a4, a4, 1
        bnei    a4, 6, 6b
7:      movi    a2, wifi_mbx
        l32i    a3, a2, 0
        bnez    a3, 9f                  # skrzynka zajęta
        l16ui   a4, a8, 24              # sig_len (12 bitów, z FCS) -> dokładna długość ramki
        extui   a4, a4, 0, 12
        addi    a4, a4, -4
        addi    a3, a10, -28
        minu    a4, a4, a3
        movi    a3, 1600
        minu    a4, a4, a3
        s32i    a4, a2, 0
        addi    a3, a8, 28
        addi    a2, a2, 4
1:      l8ui    a5, a3, 0
        s8i     a5, a2, 0
        addi    a3, a3, 1
        addi    a2, a2, 1
        addi    a4, a4, -1
        bnez    a4, 1b
9:      jx      a7

        .align  4
wifi_bssf:                              # a2 = 6 B -> filtr BSSID slot 0 (0x3FF73000/04, 0x3FF73024 bit 16)
        movi    a3, 0x3FF73000
        l32i    a4, a3, 0x24
        movi    a5, 0x10000
        xor     a5, a5, a4
        and     a4, a4, a5              # wyłącz
        s32i    a4, a3, 0x24
        memw
        l8ui    a4, a2, 0
        l8ui    a5, a2, 1
        slli    a5, a5, 8
        or      a4, a4, a5
        l8ui    a5, a2, 2
        slli    a5, a5, 16
        or      a4, a4, a5
        l8ui    a5, a2, 3
        slli    a5, a5, 24
        or      a4, a4, a5
        s32i    a4, a3, 0
        l8ui    a4, a2, 4
        l8ui    a5, a2, 5
        slli    a5, a5, 8
        or      a4, a4, a5
        s32i    a4, a3, 4
        movi    a4, -1
        s32i    a4, a3, 0x20
        movi    a4, 0x1FFFF             # maska + włącz
        s32i    a4, a3, 0x24
        memw
        ret

        .align  4
wifi_czekaj:                            # a2 = maska<<8 | wartość FC[0], a3 = ms -> a2 = ramka / 0, a3 = długość
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        mov     a8, a2
        mov     a11, a3
        l32i    a10, a12, V_TICKS
1:      call0   wifi_poll
        movi    a2, wifi_mbx
        l32i    a7, a2, 0
        beqz    a7, 3f
        movi    a3, 0
        s32i    a3, a2, 0               # zwolnij (dane zostają do następnego wifi_poll)
        l8ui    a4, a2, 4
        extui   a5, a8, 8, 8
        and     a4, a4, a5
        extui   a5, a8, 0, 8
        bne     a4, a5, 3f
        addi    a2, a2, 4               # a2 = ramka, a3 = długość (z FCS)
        mov     a3, a7
        j       9f
3:      movi    a2, 1
        call0   sleep
        l32i    a2, a12, V_TICKS
        sub     a2, a2, a10
        bltu    a2, a11, 1b
        movi    a2, 0
9:      l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

        .align  4
wifi_hdr:                               # a2 = FC[0], a3 = BSSID -> nagłówek w wifi_txb, a2 = treść
        movi    a4, wifi_txb
        s8i     a2, a4, 0
        movi    a5, 0
        s8i     a5, a4, 1
        s8i     a5, a4, 2
        s8i     a5, a4, 3
        movi    a5, 0
1:      add     a6, a3, a5
        l8ui    a6, a6, 0
        add     a7, a4, a5
        s8i     a6, a7, 4
        s8i     a6, a7, 16
        addi    a5, a5, 1
        bnei    a5, 6, 1b
        movi    a5, 0x3FF73040          # nasz MAC
        l32i    a6, a5, 0
        s8i     a6, a4, 10
        srli    a6, a6, 8
        s8i     a6, a4, 11
        srli    a6, a6, 8
        s8i     a6, a4, 12
        srli    a6, a6, 8
        s8i     a6, a4, 13
        l32i    a6, a5, 4
        s8i     a6, a4, 14
        srli    a6, a6, 8
        s8i     a6, a4, 15
        movi    a5, wifi_seq
        l32i    a6, a5, 0
        addi    a6, a6, 16
        s32i    a6, a5, 0
        s8i     a6, a4, 22
        srli    a6, a6, 8
        s8i     a6, a4, 23
        addi    a2, a4, 24
        ret

        .align  4
wifi_cpy:                               # a2 = cel, a3 = źródło, a4 = n -> a2 = cel + n
        beqz    a4, 2f
1:      l8ui    a5, a3, 0
        s8i     a5, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
2:      ret

        .align  4
wifi_txa:                               # a2 = koniec treści w wifi_txb -> nadaj
        movi    a3, wifi_txb
        sub     a3, a2, a3
        j       wifi_tx

        .align  4
wifi_join:                              # a2..a3 = nazwa sieci; brak nazwy: wifi.cfg (nazwa + hasło, WPA2)
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        movi    a4, wpa_pw
        movi    a5, 0
        s32i    a5, a4, 4
        movi    a4, wpa_sn              # nowy SNonce przy pierwszym 1/4
        s32i    a5, a4, 0
        bne     a2, a3, 1f
        call0   wpa_cfg_wczytaj
        movi    a3, s_jcfg
        bnez    a2, 2f
        mov     a2, a3
        call0   puts
        j       99f
2:      movi    a4, wifi_jn             # PMK z hasła (przed radiem: ok. 0,3 s)
        l32i    a4, a4, 0
        movi    a5, wifi_jn
        l32i    a5, a5, 4
        movi    a3, wpa_pw
        l32i    a2, a3, 0
        l32i    a3, a3, 4
        call0   pbkdf2
        j       3f
1:      movi    a4, wifi_jn
        s32i    a2, a4, 0
        sub     a3, a3, a2
        s32i    a3, a4, 4
3:      call0   wifi_on
        movi    a2, wifi_v
        movi    a3, 0
        s32i    a3, a2, 20
        s32i    a3, a2, 16
        movi    a2, wifi_mbx
        s32i    a3, a2, 0
        call0   wifi_rxon
        call0   wifi_skanuj
        movi    a2, wifi_v              # szukaj nazwy w tabeli
        l32i    a8, a2, 20
        movi    a11, WAP
1:      movi    a2, s_jbrak
        beqz    a8, 90f
        movi    a4, wifi_jn
        l32i    a2, a4, 0
        l32i    a3, a4, 4
        movi    a4, 0
2:      beq     a4, a3, 3f
        add     a5, a2, a4
        l8ui    a5, a5, 0
        add     a6, a11, a4
        l8ui    a6, a6, 8
        bne     a5, a6, 4f
        addi    a4, a4, 1
        j       2b
3:      add     a6, a11, a3
        l8ui    a6, a6, 8
        beqz    a6, 5f
4:      addi    a11, a11, 48
        addi    a8, a8, -1
        j       1b
5:      l8ui    a2, a11, 6              # kanał sieci
        call0   wifi_ch
        movi    a2, s_jkan
        call0   puts
        l8ui    a2, a11, 6
        call0   pdec
        movi    a2, s_wifi2
        call0   puts
        movi    a8, 4                   # uwierzytelnienie (open system), do 4 prób
10:     movi    a2, 0xB0
        mov     a3, a11
        call0   wifi_hdr
        movi    a3, wifi_jauth
        movi    a4, 6
        call0   wifi_cpy
        call0   wifi_txa
        movi    a2, 0xFCB0
        movi    a3, 300
        call0   wifi_czekaj
        bnez    a2, 11f
        addi    a8, a8, -1
        bnez    a8, 10b
        movi    a2, s_jauthn
        j       90f
11:     l8ui    a3, a2, 28              # status
        l8ui    a4, a2, 29
        slli    a4, a4, 8
        or      a10, a3, a4
        movi    a2, s_jauth
        call0   puts
        mov     a2, a10
        call0   pdec
        movi    a2, s_wifi2
        call0   puts
        movi    a2, s_jkon
        bnez    a10, 90f
        movi    a8, 4                   # asocjacja z RSN (WPA2-PSK, CCMP), do 4 prób
20:     movi    a2, 0x00
        mov     a3, a11
        call0   wifi_hdr
        movi    a3, wifi_jcap
        movi    a4, 4
        call0   wifi_cpy
        movi    a3, 0                   # SSID
        s8i     a3, a2, 0
        movi    a4, wifi_jn
        l32i    a3, a4, 0
        l32i    a4, a4, 4
        s8i     a4, a2, 1
        addi    a2, a2, 2
        call0   wifi_cpy
        movi    a3, wifi_rasoc          # prędkości do 24 Mb/s (wyższe OFDM płytka gubi)
        movi    a4, 10
        call0   wifi_cpy
        movi    a3, wifi_rsn
        movi    a4, 22
        call0   wifi_cpy
        call0   wifi_txa
        movi    a2, 0xFC10
        movi    a3, 300
        call0   wifi_czekaj
        bnez    a2, 21f
        addi    a8, a8, -1
        bnez    a8, 20b
        movi    a2, s_jasn
        j       90f
21:     l8ui    a3, a2, 26              # status, AID
        l8ui    a4, a2, 27
        slli    a4, a4, 8
        or      a10, a3, a4
        l8ui    a3, a2, 28
        l8ui    a4, a2, 29
        slli    a4, a4, 8
        or      a8, a3, a4
        movi    a2, s_jas
        call0   puts
        mov     a2, a10
        call0   pdec
        movi    a2, s_jaid
        call0   puts
        extui   a2, a8, 0, 14
        call0   pdec
        movi    a2, s_wifi2
        call0   puts
        movi    a2, s_jkon
        bnez    a10, 90f
        mov     a2, a11                 # filtr BSSID = router (tryb klienta: sprzęt potwierdza ACK)
        call0   wifi_bssf
        l32i    a10, a12, V_TICKS       # EAPOL 1/4: do 3 s
30:     movi    a2, 0x0C08
        movi    a3, 300
        call0   wifi_czekaj
        beqz    a2, 32f
        l8ui    a3, a2, 0               # nagłówek 24 B, QoS 26 B
        movi    a4, 24
        bbci    a3, 7, 31f
        movi    a4, 26
31:     add     a3, a2, a4
        l8ui    a4, a3, 6
        l8ui    a5, a3, 7
        movi    a6, 0x88
        bne     a4, a6, 32f
        movi    a6, 0x8E
        bne     a5, a6, 32f
        movi    a4, wpa_pw              # bez hasła: tylko pokaż
        l32i    a4, a4, 4
        bnez    a4, 33f
        movi    a2, s_jeap
        j       90f
33:     l8ui    a4, a3, 14              # informacja o kluczu (niski bajt): 3/4 ma Install
        bbsi    a4, 6, 34f
        addi    a2, a3, 8               # 1/4 -> 2/4
        mov     a3, a11
        call0   wpa_msg1
        j       32f
34:     addi    a2, a3, 8               # 3/4 -> sprawdź MIC, 4/4
        mov     a3, a11
        call0   wpa_msg3
        movi    a3, s_jzly
        bnez    a2, 36f
        mov     a2, a3
        j       90f
36:     movi    a2, s_jwpa              # klucze są: DHCP przez CCMP
        call0   puts
        movi    a2, wifi_grp
        s32i    a11, a2, 0
        movi    a2, ip_pn
        movi    a3, 0
        s32i    a3, a2, 0
        movi    a3, 0x20000             # kryptografia MAC: bez bitu 16 (on odrzuca zaszyfrowany unicast)
        movi    a2, 0x3FF73800
        s32i    a3, a2, 0
        s32i    a3, a2, 4
        memw
        call0   dhcp
        movi    a3, s_jdhn
        bnez    a2, 37f
        mov     a2, a3
        j       90f
37:     movi    a2, s_jip
        call0   puts
        movi    a2, ip_ja
        call0   ip_pisz
        movi    a2, s_jbr
        call0   puts
        movi    a2, ip_brama
        call0   ip_pisz
        movi    a2, s_jma
        call0   puts
        movi    a2, ip_maska
        call0   ip_pisz
        movi    a2, wifi_rty
        movi    a3, 0
        s32i    a3, a2, 0
        s32i    a3, a2, 4
        movi    a2, wifi_rozl
        s32i    a3, a2, 0
        call0   ip_start                # sieć w tle (ARP, ping, UDP)
        movi    a3, s_jsrv
        bnez    a2, 38f
        movi    a2, s_jnz               # brak wolnego zadania
        j       90f
38:     mov     a2, a3
        call0   puts
        j       99f
32:     l32i    a2, a12, V_TICKS
        sub     a2, a2, a10
        movi    a3, 4000
        bltu    a2, a3, 30b
        movi    a2, s_jeapn
90:     call0   puts
        movi    a2, 0x3FF73040          # filtr BSSID z powrotem = nasz MAC (skanowanie)
        call0   wifi_bssf
        call0   wifi_rxoff
        movi    a2, wifi_grp
        movi    a3, 0
        s32i    a3, a2, 0
99:     l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

# ─── odtwarzanie sekwencji startu (tools/wifi_sek.py, format tam) ───
        .align  4
wifi_play:
        ENT
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        call0   wifi_ladsek             # świeża kopia z flasha (KZ zamazuje SRAM1)
        movi    a2, wifi_kv             # ostatnie zapisane wartości: zera
        movi    a3, 240
        movi    a4, 0
1:      s32i    a4, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 1b
        movi    a2, wifi_v
        s32i    a4, a2, 24              # licznik przekroczonych czasów odpytania
        movi    a9, wifi_sek            # a9+4 = adresy
        l32i    a3, a9, 0
        addx4   a10, a3, a9
        l32i    a3, a10, 4              # npoll
        addi    a10, a10, 8             # a10 = tabela odpytań {adres, maska, oczekiwane}
        movi    a4, 12
        mull    a3, a3, a4
        add     a8, a10, a3             # a8 = operacje
2:      movi    a2, wifi_lim            # diagnostyka: tylko pierwsze N operacji
        l32i    a3, a2, 0
        beqz    a3, 21f
        addi    a3, a3, -1
        s32i    a3, a2, 0
        bnez    a3, 21f
        movi    a2, 0xFF
        j       22f
21:     l8ui    a2, a8, 0
        addi    a8, a8, 1
22:     movi    a3, 0xF0
        bltu    a2, a3, 3f
        beq     a2, a3, 5f
        movi    a3, 0xF1
        beq     a2, a3, 6f
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        LEAVE
3:      l8ui    a3, a8, 0               # zapis: f bajtów różnicy
        addi    a8, a8, 1
        movi    a4, 0
        beqz    a3, 4f
        l8ui    a4, a8, 0
        addi    a8, a8, 1
        beqi    a3, 1, 4f
        l8ui    a5, a8, 0
        slli    a5, a5, 8
        or      a4, a4, a5
        addi    a8, a8, 1
        beqi    a3, 2, 4f
        l8ui    a5, a8, 0
        slli    a5, a5, 16
        or      a4, a4, a5
        l8ui    a5, a8, 1
        slli    a5, a5, 24
        or      a4, a4, a5
        addi    a8, a8, 2
4:      movi    a5, wifi_kv
        addx4   a5, a2, a5
        l32i    a6, a5, 0
        xor     a6, a6, a4
        s32i    a6, a5, 0
        addx4   a5, a2, a9
        l32i    a5, a5, 4
        s32i    a6, a5, 0
        memw
        j       2b
5:      l8ui    a2, a8, 0               # przerwa w µs
        l8ui    a3, a8, 1
        slli    a3, a3, 8
        or      a2, a2, a3
        addi    a8, a8, 2
        movi    a3, 240
        mull    a2, a2, a3
        call0   dly_cyc
        j       2b
6:      l8ui    a2, a8, 0               # odpytanie
        addi    a8, a8, 1
        movi    a3, 12
        mull    a2, a2, a3
        add     a2, a2, a10
        l32i    a3, a2, 0
        l32i    a4, a2, 4
        l32i    a5, a2, 8
        movi    a6, 1000000
7:      memw
        l32i    a7, a3, 0
        and     a7, a7, a4
        beq     a7, a5, 2b
        addi    a6, a6, -1
        bnez    a6, 7b
        movi    a2, wifi_v
        l32i    a3, a2, 24
        addi    a3, a3, 1
        s32i    a3, a2, 24
        j       2b

wifi_off:
        ENT
        movi    a2, wifi_v
        l32i    a3, a2, 0
        beqz    a3, 9f
        call0   wifi_rxoff
        movi    a2, wifi_v
        movi    a3, 0
        s32i    a3, a2, 0
        l32i    a3, a2, 4               # oszczędzanie jak przedtem
        s32i    a3, a12, V_ECO
        movi    a2, CLK_WIFI            # zegary Wi-Fi wył. (wartość sprzed włączenia)
        movi    a3, 0xFFFC8000
        s32i    a3, a2, 0
        memw
9:      LEAVE

wifi_agc_off:                           # jak disable_wifi_agc (zdekodowane z libphy)
        movi    a2, 0x3FF5C01C
        l32i    a3, a2, 0
        movi    a4, 0xFF00FFFF
        and     a3, a3, a4
        movi    a4, 0x007F0000
        or      a3, a3, a4
        s32i    a3, a2, 0
        memw
        l32i    a3, a2, 0x1C            # 0x3FF5C038 |= 1<<26
        movi    a4, 0x04000000
        or      a3, a3, a4
        s32i    a3, a2, 0x1C
        memw
        l32i    a3, a2, 0x14            # 0x3FF5C030 &= ~0x30
        movi    a4, ~0x30
        and     a3, a3, a4
        s32i    a3, a2, 0x14
        memw
        l32i    a3, a2, 0x64            # 0x3FF5C080 |= 1
        movi    a4, 1
        or      a3, a3, a4
        s32i    a3, a2, 0x64
        memw
        ret
wifi_agc_on:                            # jak enable_wifi_agc
        movi    a2, 0x3FF5C01C
        l32i    a3, a2, 0x64            # 0x3FF5C080 &= ~1
        movi    a4, -2
        and     a3, a3, a4
        s32i    a3, a2, 0x64
        memw
        l32i    a3, a2, 0x14            # 0x3FF5C030 = (& ~0x30) | 0x10
        movi    a4, ~0x30
        and     a3, a3, a4
        movi    a4, 0x10
        or      a3, a3, a4
        s32i    a3, a2, 0x14
        memw
        l32i    a3, a2, 0               # 0x3FF5C01C = (& 0xFF00FFFF) | 0x000C0000
        movi    a4, 0xFF00FFFF
        and     a3, a3, a4
        movi    a4, 0x000C0000
        or      a3, a3, a4
        s32i    a3, a2, 0
        memw
        l32i    a3, a2, 0x1C            # 0x3FF5C038 |= 1<<26
        movi    a4, 0x04000000
        or      a3, a3, a4
        s32i    a3, a2, 0x1C
        memw
        ret
        .equ MAC_CTRL,  0x3FF73CB8
wifi_mac_off:                           # jak deinit_mac w esp32-open-mac
        movi    a2, MAC_CTRL
        l32i    a3, a2, 0
        movi    a4, 0x17FF
        or      a3, a3, a4
        s32i    a3, a2, 0
        memw
        movi    a5, 100000
1:      l32i    a3, a2, 0
        bbci    a3, 13, 2f
        addi    a5, a5, -1
        bnez    a5, 1b
2:      ret
wifi_mac_on:                            # init_mac
        movi    a2, MAC_CTRL
        l32i    a3, a2, 0
        movi    a4, 0xFFFFE800
        and     a3, a3, a4
        s32i    a3, a2, 0
        memw
        ret

wifi_ch:                                # a2 = kanał 1..13
        ENT
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        call0   wifi_mac_off
        call0   wifi_agc_off
        l32i    a2, a1, 8
        movi    a3, wifi_v
        s32i    a2, a3, 8
        addi    a2, a2, -1
        slli    a2, a2, 4
        movi    a8, wifi_kan
        add     a8, a8, a2
        l32i    a2, a8, 8               # FE: zależne od kanału
        movi    a3, 0x3FF46004
        s32i    a2, a3, 0
        l32i    a2, a8, 12
        s32i    a2, a3, 4
        memw
        l32i    a2, a8, 0               # syntezator: 63/0 r3..r5, potem VCO 62/1 r1
        movi    a3, 0x63
        movi    a4, 0
        movi    a5, 3
        extui   a6, a2, 8, 8
        call0   wifi_i2c
        l32i    a2, a8, 0
        movi    a3, 0x63
        movi    a4, 0
        movi    a5, 4
        extui   a6, a2, 16, 8
        call0   wifi_i2c
        l32i    a2, a8, 0
        movi    a3, 0x63
        movi    a4, 0
        movi    a5, 5
        extui   a6, a2, 24, 8
        call0   wifi_i2c
        l32i    a2, a8, 0
        movi    a3, 0x62
        movi    a4, 1
        movi    a5, 1
        extui   a6, a2, 0, 8
        call0   wifi_i2c
        l32i    a2, a8, 4               # 64/0 r4, r7; 6b/2 r2
        movi    a3, 0x64
        movi    a4, 0
        movi    a5, 4
        extui   a6, a2, 0, 8
        call0   wifi_i2c
        l32i    a2, a8, 4
        movi    a3, 0x64
        movi    a4, 0
        movi    a5, 7
        extui   a6, a2, 8, 8
        call0   wifi_i2c
        l32i    a2, a8, 4
        movi    a3, 0x6B
        movi    a4, 2
        movi    a5, 2
        extui   a6, a2, 16, 8
        call0   wifi_i2c
        call0   wifi_agc_on
        call0   wifi_mac_on
        l32i    a8, a1, 4
        LEAVE

wifi_rxon:                              # pierścień deskryptorów, odbiór wł.
        ENT
        movi    a2, WRING
        movi    a3, WBUF
        movi    a4, WN
        movi    a5, WDSC0
1:      s32i    a5, a2, 0
        s32i    a3, a2, 4
        addi    a6, a2, 12
        s32i    a6, a2, 8
        addi    a2, a2, 12
        movi    a6, WBSZ
        add     a3, a3, a6
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a6, WRING               # ostatni -> pierwszy (pierścień)
        addi    a2, a2, -12
        s32i    a6, a2, 8
        movi    a2, wifi_v
        s32i    a6, a2, 12              # bieżący
        movi    a2, WRXBASE
        s32i    a6, a2, 0
        memw
        call0   wifi_reload
        movi    a2, WRXCTL
        l32i    a3, a2, 0
        movi    a4, 0x80000000
        or      a3, a3, a4
        s32i    a3, a2, 0
        memw
        movi    a2, wifi_kz
        movi    a3, 1
        s32i    a3, a2, 12              # odbiór aktywny
        LEAVE

wifi_rxoff:
        movi    a2, WRXCTL
        l32i    a3, a2, 0
        movi    a4, 0x7FFFFFFF
        and     a3, a3, a4
        s32i    a3, a2, 0
        memw
        movi    a2, wifi_kz
        movi    a3, 0
        s32i    a3, a2, 12
        ret

# KZ (kompresja plików, help) używa SRAM1 0x3FFE4400.. — tam też pierścień odbioru.
# Wejście: zatrzymaj odbiór (poczekaj, aż wifi_poll wyjdzie), oznacz pierścień do odbudowy.
# Zachowują a2..a7.
        .align  4
wifi_kzwej:
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        s32i    a4, a1, 12
        s32i    a5, a1, 16
        s32i    a6, a1, 20
        s32i    a7, a1, 24
        movi    a2, wifi_kz
        rsil    a3, 15
        movi    a4, 1
        s32i    a4, a2, 0
        l32i    a4, a2, 16
        addi    a4, a4, 1
        s32i    a4, a2, 16
        wsr     a3, PS
        rsync
1:      movi    a2, wifi_kz
        l32i    a4, a2, 4
        beqz    a4, 2f
        movi    a2, 1
        call0   sleep
        j       1b
2:      l32i    a4, a2, 12
        beqz    a4, 3f
        call0   wifi_rxoff
        movi    a2, wifi_kz
        movi    a4, 1
        s32i    a4, a2, 8               # do odbudowy
        movi    a2, 2                   # ramka w locie dojdzie do końca
        call0   sleep
3:      l32i    a0, a1, 0
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        l32i    a4, a1, 12
        l32i    a5, a1, 16
        l32i    a6, a1, 20
        l32i    a7, a1, 24
        addi    a1, a1, 32
        ret

        .align  4
wifi_kzwyj:
        addi    a1, a1, -16
        s32i    a3, a1, 0
        s32i    a4, a1, 4
        movi    a3, wifi_kz
        movi    a4, 0
        s32i    a4, a3, 0
        memw
        l32i    a3, a1, 0
        l32i    a4, a1, 4
        addi    a1, a1, 16
        ret

wifi_reload:                            # MAC: przeczytaj deskryptory od nowa
        movi    a2, WRXCTL
        l32i    a3, a2, 0
        movi    a4, 1
        or      a3, a3, a4
        s32i    a3, a2, 0
        memw
        movi    a5, 100000
1:      l32i    a3, a2, 0
        bbci    a3, 0, 2f
        addi    a5, a5, -1
        bnez    a5, 1b
2:      ret

wifi_poll:                              # gotowe ramki -> wifi_frame; deskryptor wraca do MAC
        ENT
        s32i    a8, a1, 4
        movi    a2, wifi_kz             # KZ używa pamięci pierścienia: nie ruszać
        rsil    a3, 15
        l32i    a4, a2, 0
        bnez    a4, 0f
        movi    a5, 1
        s32i    a5, a2, 4               # jesteśmy w środku (KZ poczeka)
0:      wsr     a3, PS
        rsync
        bnez    a4, 99f
        l32i    a4, a2, 8               # po KZ: pierścień od nowa
        beqz    a4, 1f
        movi    a4, 0
        s32i    a4, a2, 8
        call0   wifi_rxon
1:      movi    a2, wifi_grp            # po dołączeniu: pełna skrzynka -> reszta czeka w pierścieniu
        l32i    a2, a2, 0
        beqz    a2, 0f
        movi    a2, wifi_mbx
        l32i    a2, a2, 0
        bnez    a2, 9f
0:      movi    a2, wifi_v
        l32i    a8, a2, 12              # a8 = bieżący deskryptor
        l32i    a3, a8, 0
        bbsi    a3, 30, 3f              # eof: ramka gotowa
        mov     a4, a8                  # MAC nie zawsze pisze po kolei (przeładowanie zaczyna
        movi    a5, WN-1                #  od WRXBASE): szukaj gotowej w całym pierścieniu
4:      l32i    a4, a4, 8
        l32i    a3, a4, 0
        bbsi    a3, 30, 5f
        addi    a5, a5, -1
        bnez    a5, 4b
        j       9f
5:      mov     a8, a4
3:
        movi    a2, wifi_v
        l32i    a4, a2, 16
        addi    a4, a4, 1
        s32i    a4, a2, 16              # licznik ramek
        mov     a2, a8
        call0   wifi_frame
        movi    a3, WDSC0
        s32i    a3, a8, 0
        memw
        l32i    a3, a8, 8
        movi    a2, wifi_v
        s32i    a3, a2, 12
        movi    a2, WRXNEXT             # MAC stanął (brak wolnych): ruszy od pierwszego wolnego
        l32i    a3, a2, 0               #  licząc od naszego wskaźnika (inaczej kolejność się rozjeżdża)
        movi    a4, 0x3FF00000
        bne     a3, a4, 2f
        movi    a2, wifi_v
        l32i    a4, a2, 12
        movi    a5, WN
7:      l32i    a3, a4, 0
        bbsi    a3, 31, 8f
        l32i    a4, a4, 8
        addi    a5, a5, -1
        bnez    a5, 7b
        mov     a4, a8
8:      movi    a2, WRXBASE
        s32i    a4, a2, 0
        memw
2:      call0   wifi_reload
        j       1b
9:      movi    a2, wifi_kz
        movi    a3, 0
        s32i    a3, a2, 4
        memw
99:     l32i    a8, a1, 4
        LEAVE

wifi_frame:                             # a2 = deskryptor: beacon / odpowiedź na sondowanie -> tabela sieci
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a11, a1, 12
        l32i    a3, a2, 0
        extui   a10, a3, 12, 12         # a10 = długość (z nagłówkiem)
        l32i    a8, a2, 4               # a8 = bufor
        movi    a3, 28+24
        bltu    a10, a3, 9f
        call0   wifi_lap                # ramka do nas -> skrzynka (dołączanie)
        l8ui    a3, a8, 28              # FC: 0x80 beacon, 0x50 odpowiedź
        movi    a4, 0x80
        beq     a3, a4, 1f
        movi    a4, 0x50
        bne     a3, a4, 9f
        addi    a2, a8, 28+4            # odpowiedź do nas? (test nadawania)
        call0   wifi_domnie
        beqz    a2, 1f
        movi    a2, wifi_v
        l32i    a3, a2, 28
        addi    a3, a3, 1
        s32i    a3, a2, 28
1:      movi    a3, 28+36+4
        bltu    a10, a3, 9f
        addi    a2, a8, 28+16           # BSSID: znana sieć?
        call0   wifi_find
        mov     a11, a2
        bnez    a2, 3f
        movi    a2, wifi_v              # nowa: jest miejsce?
        l32i    a3, a2, 20
        bgeui   a3, WAPN, 9f
        addi    a4, a3, 1
        s32i    a4, a2, 20
        movi    a4, 48
        mull    a3, a3, a4
        movi    a11, WAP
        add     a11, a11, a3
        movi    a3, 0                   # BSSID, SSID pusty, kanał/RSSI
        movi    a4, 6
2:      add     a5, a8, a3
        l8ui    a6, a5, 28+16
        add     a5, a11, a3
        s8i     a6, a5, 0
        addi    a3, a3, 1
        bne     a3, a4, 2b
        movi    a3, 0
        s8i     a3, a11, 8
        movi    a3, wifi_v              # kanał odbioru (zastąpi go IE 3)
        l32i    a3, a3, 8
        s8i     a3, a11, 6
        movi    a3, -128
        s8i     a3, a11, 7
3:      l8ui    a2, a8, 0               # RSSI = [0] - 96 (IDF dopisuje -96 jako szum w [8]); najlepszy
        addi    a2, a2, -96
        bgez    a2, 4f
        l8ui    a3, a11, 7
        sext    a3, a3, 7
        bge     a3, a2, 4f
        s8i     a2, a11, 7
4:      addi    a3, a8, 28+36           # IE od ramki+36 do końca (bez FCS)
        add     a4, a8, a10
        addi    a4, a4, -4
5:      addi    a5, a3, 2
        bltu    a4, a5, 9f
        l8ui    a5, a3, 0               # id
        l8ui    a6, a3, 1               # długość
        addi    a3, a3, 2
        add     a7, a3, a6
        bltu    a4, a7, 9f
        bnez    a5, 7f
        movi    a7, 32                  # SSID (do 32 znaków)
        bgeu    a7, a6, 51f
        mov     a6, a7
51:     movi    a7, 0
6:      beq     a7, a6, 61f
        add     a2, a3, a7
        l8ui    a2, a2, 0
        add     a5, a11, a7
        s8i     a2, a5, 8
        addi    a7, a7, 1
        j       6b
61:     add     a5, a11, a7
        movi    a2, 0
        s8i     a2, a5, 8
        l8ui    a6, a3, -1
        j       8f
7:      bnei    a5, 3, 8f               # DS: kanał
        l8ui    a2, a3, 0
        s8i     a2, a11, 6
8:      add     a3, a3, a6
        j       5b
9:      l32i    a8, a1, 4
        l32i    a10, a1, 8
        l32i    a11, a1, 12
        LEAVE

wifi_find:                              # a2 = BSSID -> a2 = wpis / 0
        movi    a3, wifi_v
        l32i    a3, a3, 20
        movi    a4, WAP
1:      beqz    a3, 8f
        movi    a5, 0
2:      add     a6, a2, a5
        l8ui    a6, a6, 0
        add     a7, a4, a5
        l8ui    a7, a7, 0
        bne     a6, a7, 3f
        addi    a5, a5, 1
        bnei    a5, 6, 2b
        mov     a2, a4
        ret
3:      addi    a4, a4, 48
        addi    a3, a3, -1
        j       1b
8:      movi    a2, 0
        ret

cmd_wifi:                               # wifi — stan; wifi skan; wifi 0 — wył.
        ENT
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        call0   skipsp
        movi    a3, '0'
        bne     a2, a3, 1f
        call0   ip_stop
        call0   wifi_off
        j       90f
1:      movi    a3, ip_stan             # połączenie w tle: inne użycie radia dopiero po wifi 0
        l32i    a3, a3, 0
        beqz    a3, 2f
        movi    a3, 33
        bltu    a2, a3, 90f             # samo wifi: stan
        movi    a2, s_wpol
        call0   puts
        j       99f
2:      movi    a3, 'a'                 # wifi a: odczyt bloków analogowych (diagnostyka)
        bne     a2, a3, 10f
        movi    a8, wifi_ana
11:     l32i    a2, a8, 0
        beqz    a2, 90f
        extui   a3, a2, 16, 8
        bnez    a3, 13f                 # początek bloku: nagłówek
        call0   crlf
        l32i    a2, a8, 0
        extui   a2, a2, 0, 8
        call0   phex2
        movi    a2, '/'
        call0   putc
        l32i    a2, a8, 0
        extui   a2, a2, 8, 8
        call0   phex2
        movi    a2, ':'
        call0   putc
13:     l32i    a2, a8, 0
        extui   a3, a2, 0, 8
        extui   a4, a2, 8, 8
        extui   a5, a2, 16, 8
        movi    a2, 0x40004148          # rom_i2c_readReg
        call0   wifi_romj
        call0   phex2
        movi    a2, ' '
        call0   putc
        addi    a8, a8, 4
        j       11b
10:     movi    a3, 'j'                 # wifi j NAZWA: dołącz do sieci
        bne     a2, a3, 24f
        addi    a9, a9, 1
        call0   getname
        call0   wifi_join
        j       90f
24:     movi    a3, 'e'                 # wifi e: AES-128 na wektorze FIPS-197 (szyfr. i odwrotnie)
        bne     a2, a3, 26f
        movi    a2, aes_t               # klucz 00..0F, tekst 00 11 .. FF
        movi    a3, 0
27:     add     a4, a2, a3
        s8i     a3, a4, 0
        movi    a5, 0x11
        mull    a5, a5, a3
        s8i     a5, a4, 16
        addi    a3, a3, 1
        bnei    a3, 16, 27b
        movi    a2, aes_t
        movi    a3, 0
        call0   aes_klucz
        movi    a2, aes_t+16
        mov     a3, a2
        call0   aes_blok
        movi    a2, aes_t+16
        movi    a3, 16
        call0   wpa_hex
        movi    a2, aes_t
        movi    a3, 4
        call0   aes_klucz
        movi    a2, aes_t+16
        mov     a3, a2
        call0   aes_blok
        movi    a2, aes_t+16
        movi    a3, 16
        call0   wpa_hex
        j       90f
26:     movi    a3, 'k'                 # wifi k HASŁO SIEĆ: PMK = PBKDF2-SHA1 (sprawdzian)
        bne     a2, a3, 25f
        addi    a9, a9, 1
        call0   getname
        sub     a3, a3, a2
        s32i    a2, a1, 12
        mov     a10, a3
        call0   getname
        sub     a5, a3, a2
        mov     a4, a2
        l32i    a2, a1, 12
        mov     a3, a10
        call0   pbkdf2
        movi    a2, wpa_pmk
        movi    a3, 32
        call0   wpa_hex
        j       90f
25:     movi    a3, 't'                 # wifi t N: odtwórz N operacji sekwencji (szukanie błędów)
        bne     a2, a3, 23f
        addi    a9, a9, 1
        call0   getnum
        addi    a2, a2, 1
        movi    a3, wifi_lim
        s32i    a2, a3, 0
        call0   wifi_on
        movi    a2, s_wtx3
        call0   puts
        j       90f
23:     movi    a3, 'p'                 # wifi p: 20 x probe request na kanale 6, liczy odpowiedzi do nas
        bne     a2, a3, 17f
        call0   wifi_on
        movi    a2, wifi_v
        movi    a3, 0
        s32i    a3, a2, 20
        s32i    a3, a2, 16
        s32i    a3, a2, 28
        s32i    a3, a2, 24
        call0   wifi_rxon
        movi    a8, 0
18:     movi    a2, wifi_txb            # szablon + MAC płytki + numer
        movi    a3, wifi_probe
        movi    a4, 42
19:     l8ui    a5, a3, 0
        s8i     a5, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 19b
        movi    a2, wifi_txb
        movi    a3, 0x3FF73040
        l32i    a4, a3, 0
        s8i     a4, a2, 10
        srli    a4, a4, 8
        s8i     a4, a2, 11
        srli    a4, a4, 8
        s8i     a4, a2, 12
        srli    a4, a4, 8
        s8i     a4, a2, 13
        l32i    a4, a3, 4
        s8i     a4, a2, 14
        srli    a4, a4, 8
        s8i     a4, a2, 15
        slli    a4, a8, 4
        s8i     a4, a2, 22
        srli    a4, a4, 8
        s8i     a4, a2, 23
        movi    a3, 42
        call0   wifi_tx
        movi    a3, wifi_v              # [24] nadanych
        l32i    a4, a3, 24
        add     a4, a4, a2
        s32i    a4, a3, 24
        l32i    a10, a12, V_TICKS
20:     call0   wifi_poll
        movi    a2, 2
        call0   sleep
        l32i    a2, a12, V_TICKS
        sub     a2, a2, a10
        movi    a3, 50
        bltu    a2, a3, 20b
        addi    a8, a8, 1
        movi    a3, 20
        bne     a8, a3, 18b
        movi    a2, s_wtx1
        call0   puts
        movi    a2, wifi_v
        l32i    a2, a2, 24
        call0   pdec
        movi    a2, s_wtx2
        call0   puts
        movi    a2, wifi_v
        l32i    a2, a2, 28
        call0   pdec
        movi    a2, s_wifi2
        call0   puts
        j       16f
17:     movi    a3, 'r'                 # wifi r: start z sekwencji, 3 s nasłuchu na bieżącym kanale
        bne     a2, a3, 14f
        call0   wifi_on
        movi    a2, wifi_v
        movi    a3, 0
        s32i    a3, a2, 20
        s32i    a3, a2, 16
        call0   wifi_rxon
        l32i    a10, a12, V_TICKS
15:     call0   wifi_poll
        movi    a2, 2
        call0   sleep
        l32i    a2, a12, V_TICKS
        sub     a2, a2, a10
        movi    a3, 3000
        bltu    a2, a3, 15b
        j       16f
14:     movi    a3, 's'
        bne     a2, a3, 90f
        call0   wifi_on
        movi    a2, wifi_v
        movi    a3, 0
        s32i    a3, a2, 20              # tabela sieci pusta
        s32i    a3, a2, 16
        call0   wifi_rxon
        call0   wifi_skanuj
16:     call0   wifi_rxoff
        movi    a2, wifi_v              # wynik: kan rssi bssid ssid
        l32i    a8, a2, 20
        movi    a10, WAP
4:      beqz    a8, 90f
        l8ui    a2, a10, 6
        call0   pdec
        movi    a2, ' '
        call0   putc
        l8ui    a2, a10, 7
        sext    a2, a2, 7
        neg     a2, a2
        movi    a3, '-'
        s32i    a2, a1, 12
        mov     a2, a3
        call0   putc
        l32i    a2, a1, 12
        call0   pdec
        movi    a2, ' '
        call0   putc
        movi    a3, 0
5:      s32i    a3, a1, 12
        add     a2, a10, a3
        l8ui    a2, a2, 0
        call0   phex2
        l32i    a3, a1, 12
        addi    a3, a3, 1
        bnei    a3, 6, 5b
        movi    a2, ' '
        call0   putc
        addi    a2, a10, 8
        call0   puts
        call0   crlf
        addi    a10, a10, 48
        addi    a8, a8, -1
        j       4b
90:     movi    a2, s_wifi0             # stan
        movi    a3, wifi_v
        l32i    a3, a3, 0
        beqz    a3, 91f
        movi    a2, s_wifi1
91:     call0   puts
        movi    a2, wifi_v
        l32i    a2, a2, 16
        call0   pdec
        movi    a2, ip_stan
        l32i    a2, a2, 0
        beqz    a2, 92f
        movi    a2, s_wip               # połączenie w tle
        call0   puts
        movi    a2, ip_ja
        call0   ip_pisz
        movi    a2, wpa_gnum            # odnowienia klucza grupowego
        l32i    a2, a2, 0
        beqz    a2, 93f
        movi    a2, s_wgtk
        call0   puts
        movi    a2, wpa_gnum
        l32i    a2, a2, 0
        call0   pdec
93:     movi    a2, wifi_rozl
        l32i    a2, a2, 0
        beqz    a2, 92f
        movi    a2, s_wroz
        call0   puts
92:     movi    a2, s_wifi2
        call0   puts
99:     l32i    a8, a1, 4
        l32i    a10, a1, 8
        LEAVE

        .section .rodata
s_wip:    .asciz ", IP "
s_wroz:   .asciz " (AP rozlaczyl)"
s_wgtk:   .asciz ", GTK odnowiony x"
s_wifi0:  .asciz "wifi: wylaczone, ramek "
s_wifi1:  .asciz "wifi: wlaczone, ramek "
s_wifi2:  .asciz "\n"
s_wtx1:   .asciz "nadane "
s_jbrak:  .asciz "nie ma takiej sieci\n"
s_jkan:   .asciz "kanal "
s_jauthn: .asciz "brak odpowiedzi na uwierzytelnienie\n"
s_jauth:  .asciz "uwierzytelnienie: status "
s_jkon:   .asciz "odmowa\n"
s_jasn:   .asciz "brak odpowiedzi na asocjacje\n"
s_jas:    .asciz "asocjacja: status "
s_jaid:   .asciz ", AID "
s_jeap:   .asciz "EAPOL 1/4 od routera: polaczenie gotowe do uzgodnienia kluczy WPA2\n"
s_jeapn:  .asciz "brak EAPOL od routera\n"
s_jcfg:   .asciz "brak pliku wifi.cfg (linia 1: siec, linia 2: haslo)\n"
s_jzly:   .asciz "WPA2: zly MIC w 3/4 (zle haslo?)\n"
s_jwpa:   .asciz "WPA2: klucze uzgodnione (4/4 wyslane)\n"
s_jdhn:   .asciz "DHCP: brak odpowiedzi\n"
s_jsrv:   .asciz "\nsiec dziala w tle (ARP, ping, udp); wifi 0 = rozlacz\n"
s_wpol:   .asciz "polaczono - najpierw wifi 0\n"
s_jnz:    .asciz "\nbrak wolnego zadania\n"
s_jip:    .asciz "IP "
s_jbr:    .asciz ", brama "
s_jma:    .asciz ", maska "
s_wtx3:   .asciz "odtworzono, UART dziala\n"
s_wtx2:   .asciz "/20, odpowiedzi do nas "
        .section .data
        .align 4
wifi_lim: .word 0
wifi_seq: .word 0
wifi_rty: .word 0, 0
wifi_rozl: .word 0                     # AP nas rozłączył
wifi_kz:  .word 0, 0, 0, 0, 0          # KZ zajęty, w wifi_poll, pierścień do odbudowy, odbiór aktywny,
                                        #  [16] licznik wejść KZ (pobieranie w SRAM1 wie, że zamazane)
wifi_grp: .word 0, 0, 0              # BSSID AP (ramki grupowe do skrzynki) / 0; poprawnych, złych
wifi_v: .word 0, 0, 0, 0, 0, 0, 0, 0                      # [0] wł. [4] eco sprzed [8] kanał [12] bieżący deskryptor
                                        # [16] ramek [20] sieci w tabeli [24] nadanych [28] odpowiedzi do nas
        .section .t2, "ax"

        .section .sek, "a"
        .align  4
wifi_sek:
        .incbin "src/wifi_sek.bin"

        .section .bss
        .align  4
wifi_kv: .space 960
wifi_txd: .space 12
wifi_jn:  .space 8                      # dołączanie: nazwa, długość
        .section .rodata
wifi_jauth: .byte 0, 0, 1, 0, 0, 0      # open system, krok 1, status 0
wifi_rasoc: .byte 1, 8, 0x82, 0x84, 0x8b, 0x96, 0x0c, 0x12, 0x18, 0x30
wifi_jcap:  .byte 0x31, 0x04, 10, 0     # ESS | prywatność | krótka preambuła | krótki slot; interwał 10
wifi_rsn:   .byte 0x30, 20, 1, 0, 0x00, 0x0F, 0xAC, 4, 1, 0, 0x00, 0x0F, 0xAC, 4, 1, 0, 0x00, 0x0F, 0xAC, 2, 0, 0
wifi_probe:                             # probe request: do wszystkich, SSID dowolny, prędkości 1-54
        .byte   0x40, 0, 0, 0, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0, 0, 0
        .byte   0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0, 1, 8, 0x82, 0x84, 0x8b, 0x96
        .byte   0x0c, 0x12, 0x18, 0x24, 0x32, 4, 0x30, 0x48, 0x60, 0x6c
