# ═══ DNS, TCP, TLS (uzgadnianie, rekordy), HTTP — w zadaniu "siec"; polecenie i słowo wget ═══
#  Jedno pobranie naraz: wywołujący (powłoka / PĘD) wypełnia nq_* i czeka; zadanie sieci prowadzi
#  maszynę stanów (net_krok) i obsługuje odebrane segmenty (tcp_odb, dns_odb z ip_obsluz).
#  Treść odpowiedzi: NBODY (SRAM1, ważna do następnego wget albo operacji na plikach).
        .text
        .equ E_START, 1                 # etapy N_ETAP
        .equ E_DNSARP, 2
        .equ E_DNS,   3
        .equ E_ARP,   4
        .equ E_SYN,   5
        .equ E_POL,   6                 # połączenie nawiązane
        .equ DNSPORT, 4053              # nasz port zapytań DNS
        .equ TMSS,    1400

        .align  4
net_teraz:                              # -> a2 = ms
        l32i    a2, a12, V_TICKS
        ret

# ─── wynik / błąd ───
        .align  4
net_wynik:                              # a2 = wynik -> nq_wyn, nq_stan = 3 (gotowe)
        movi    a3, nq_wyn
        s32i    a2, a3, 0
        movi    a3, S_TCP
        movi    a4, 0
        s32i    a4, a3, N_ETAP
        movi    a3, nq_stan
        movi    a4, 3
        memw
        s32i    a4, a3, 0
        ret
        .align  4
net_blad:                               # a2 = kod (< 0): RST gdy połączeni, wynik
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        movi    a3, S_TCP
        l32i    a4, a3, N_ETAP
        bnei    a4, E_POL, 1f
        movi    a2, 0x14                # RST|ACK
        movi    a3, 0
        movi    a4, 0
        movi    a5, S_TCP
        l32i    a5, a5, N_NXT
        call0   tcp_seg
1:      l32i    a2, a1, 4
        call0   net_wynik
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret
        .align  4
net_koniec:                             # odpowiedź skończona: FIN, wynik = bajty treści / -kod HTTP
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a2, S_TCP
        l32i    a3, a2, N_ETAP
        bnei    a3, E_POL, 9f
        movi    a2, 0x11                # FIN|ACK
        movi    a3, 0
        movi    a4, 0
        movi    a5, S_TCP
        l32i    a5, a5, N_NXT
        call0   tcp_seg
        movi    a3, S_TCP
        l32i    a4, a3, H_KOD
        movi    a2, -5                  # brak odpowiedzi HTTP
        beqz    a4, 8f
        movi    a5, 200
        neg     a2, a4
        bne     a4, a5, 8f
        l32i    a2, a3, H_N
8:      call0   net_wynik
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

# ─── IP: nagłówek, następny skok ───
        .align  4
net_iph:                                # a2 = protokół, a3 = długość ładunku, a4 = IP celu (4 B):
        addi    a1, a1, -16              #  LLC + IP w wifi_txb+32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        s32i    a4, a1, 12
        movi    a8, wifi_txb+32
        addi    a3, a3, 20
        srli    a4, a3, 8
        s8i     a4, a8, 10
        s8i     a3, a8, 11
        mov     a2, a8
        movi    a3, ip_llc
        movi    a4, 8
        call0   wpa_cpy
        movi    a3, 0x45
        s8i     a3, a8, 8
        movi    a3, 0
        s8i     a3, a8, 9
        s8i     a3, a8, 15
        s8i     a3, a8, 18
        s8i     a3, a8, 19
        movi    a3, 0x40                # DF
        s8i     a3, a8, 14
        movi    a3, ip_idn
        l32i    a4, a3, 0
        addi    a4, a4, 1
        s32i    a4, a3, 0
        s8i     a4, a8, 13
        srli    a4, a4, 8
        s8i     a4, a8, 12
        movi    a3, 64
        s8i     a3, a8, 16
        l32i    a3, a1, 8
        s8i     a3, a8, 17
        addi    a2, a8, 20
        movi    a3, ip_ja
        movi    a4, 4
        call0   wpa_cpy
        l32i    a3, a1, 12
        movi    a4, 4
        call0   wpa_cpy
        addi    a2, a8, 8
        movi    a3, 20
        call0   ip_suma
        s8i     a2, a8, 19
        srli    a2, a2, 8
        s8i     a2, a8, 18
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
net_mac:                                # a2 = IP (4 B) -> MAC następnego skoku w N_MAC: a2 = 1, 0 czekaj, -1 brak
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        l32i    a3, a2, 0
        movi    a4, ip_ja
        l32i    a4, a4, 0
        xor     a3, a3, a4
        movi    a4, ip_maska
        l32i    a4, a4, 0
        and     a3, a3, a4
        beqz    a3, 1f
        movi    a2, ip_brama
1:      mov     a8, a2
        call0   ip_arp_szukaj
        beqz    a2, 2f
        mov     a3, a2
        movi    a2, S_TCP+N_MAC
        movi    a4, 6
        call0   wpa_cpy
        movi    a2, 1
        j       9f
2:      call0   net_teraz               # zapytanie ARP co 0,5 s, do 6 razy
        movi    a3, S_TCP
        l32i    a4, a3, N_AT
        sub     a4, a2, a4
        movi    a5, 500
        movi    a6, S_TCP
        l32i    a6, a6, N_AP
        beqz    a6, 3f
        movi    a2, 0
        bltu    a4, a5, 9f
3:      call0   net_teraz
        movi    a3, S_TCP
        s32i    a2, a3, N_AT
        l32i    a4, a3, N_AP
        addi    a4, a4, 1
        s32i    a4, a3, N_AP
        movi    a2, -1
        bgeui   a4, 7, 9f
        mov     a2, a8
        call0   arp_pytaj
        movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

# ─── TCP ───
        .align  4
tcp_seg:                                # a2 = flagi, a3 = dane, a4 = długość, a5 = seq -> nadaj
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a2, a1, 16
        s32i    a3, a1, 20
        s32i    a4, a1, 24
        movi    a8, wifi_txb+32+28      # nagłówek TCP
        movi    a9, S_TCP
        mov     a2, a5
        addi    a3, a8, 4
        call0   st_be
        movi    a2, 0
        l32i    a3, a1, 16
        bbci    a3, 4, 1f               # ACK
        l32i    a2, a9, N_RCV
1:      addi    a3, a8, 8
        call0   st_be
        l32i    a2, a9, N_LPORT
        s8i     a2, a8, 1
        srli    a2, a2, 8
        s8i     a2, a8, 0
        l32i    a2, a9, N_RPORT
        s8i     a2, a8, 3
        srli    a2, a2, 8
        s8i     a2, a8, 2
        movi    a10, 20                 # długość nagłówka
        l32i    a3, a1, 16
        s8i     a3, a8, 13
        bbci    a3, 1, 2f               # SYN: opcja MSS
        movi    a2, 2
        s8i     a2, a8, 20
        movi    a2, 4
        s8i     a2, a8, 21
        movi    a2, TMSS >> 8
        s8i     a2, a8, 22
        movi    a2, TMSS & 255
        s8i     a2, a8, 23
        movi    a10, 24
2:      slli    a2, a10, 2              # (długość/4) << 4
        s8i     a2, a8, 12
        movi    a2, 5600 >> 8           # okno: 4 segmenty (pierścień odbioru ma 9 miejsc)
        s8i     a2, a8, 14
        movi    a2, 5600 & 255
        s8i     a2, a8, 15
        movi    a2, 0
        s8i     a2, a8, 16
        s8i     a2, a8, 17
        s8i     a2, a8, 18
        s8i     a2, a8, 19
        add     a2, a8, a10             # dane
        l32i    a3, a1, 20
        l32i    a4, a1, 24
        call0   wpa_cpy
        movi    a3, 0
        s8i     a3, a2, 0               # wyrównanie do parzystej (dla sumy)
        l32i    a4, a1, 24
        add     a10, a10, a4            # a10 = długość segmentu
        movi    a2, ip_ja               # pseudo-nagłówek: źródło, cel, 6, długość
        call0   ld_be
        extui   a5, a2, 0, 16
        extui   a6, a2, 16, 16
        add     a5, a5, a6
        s32i    a5, a1, 28
        movi    a2, S_TCP+N_RIP
        call0   ld_be
        extui   a5, a2, 0, 16
        extui   a6, a2, 16, 16
        add     a5, a5, a6
        l32i    a4, a1, 28
        add     a4, a4, a5
        addi    a4, a4, 6
        add     a4, a4, a10
        mov     a2, a8
        addi    a3, a10, 1
        srli    a3, a3, 1
        slli    a3, a3, 1
        call0   ip_suma_od
        s8i     a2, a8, 17
        srli    a2, a2, 8
        s8i     a2, a8, 16
        movi    a2, 6
        mov     a3, a10
        movi    a4, S_TCP+N_RIP
        call0   net_iph
        addi    a3, a10, 28
        movi    a4, S_TCP+N_MAC
        call0   ip_nadaj
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 32
        ret

        .align  4
tcp_wyslij:                             # a2 = dane, a3 = n: do kolejki niepotwierdzonych i nadaj
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        movi    a8, S_TCP
        mov     a9, a3
        l32i    a4, a8, N_TXN
        add     a5, a4, a9
        movi    a6, NTXMAX
        bgeu    a6, a5, 1f
        movi    a2, -4
        call0   net_blad
        j       9f
1:      mov     a3, a2
        movi    a2, NTX
        add     a2, a2, a4
        s32i    a2, a1, 12
        mov     a4, a9
        call0   wpa_cpy
        movi    a2, 0x18                # PSH|ACK
        l32i    a3, a1, 12
        mov     a4, a9
        l32i    a5, a8, N_UNA
        l32i    a6, a8, N_TXN
        add     a5, a5, a6
        call0   tcp_seg
        l32i    a2, a8, N_TXN
        add     a2, a2, a9
        s32i    a2, a8, N_TXN
        l32i    a3, a8, N_UNA
        add     a3, a3, a2
        s32i    a3, a8, N_NXT
        call0   net_teraz
        s32i    a2, a8, N_TXT
        movi    a2, 0
        s32i    a2, a8, N_TXP
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
tcp_ack:                                # czyste ACK
        movi    a2, 0x10
        movi    a3, 0
        movi    a4, 0
        movi    a5, S_TCP
        l32i    a5, a5, N_NXT
        j       tcp_seg

        .align  4
tcp_odb:                                # a2 = treść (LLC), a3 = długość nagłówka IP, a4 = długość IP
        addi    a1, a1, -48
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        movi    a5, nq_stan
        l32i    a5, a5, 0
        bnei    a5, 2, 99f
        movi    a11, S_TCP
        l32i    a5, a11, N_ETAP
        bltui   a5, E_SYN, 99f
        addi    a8, a2, 8               # IP
        sub     a10, a4, a3             # długość TCP
        add     a9, a8, a3              # TCP
        addi    a2, a8, 12              # od serwera, do nas, właściwe porty?
        addi    a3, a11, N_RIP
        call0   ip_r4
        beqz    a2, 99f
        addi    a2, a8, 16
        movi    a3, ip_ja
        call0   ip_r4
        beqz    a2, 99f
        l8ui    a2, a9, 0
        l8ui    a3, a9, 1
        slli    a2, a2, 8
        or      a2, a2, a3
        l32i    a3, a11, N_RPORT
        bne     a2, a3, 99f
        l8ui    a2, a9, 2
        l8ui    a3, a9, 3
        slli    a2, a2, 8
        or      a2, a2, a3
        l32i    a3, a11, N_LPORT
        bne     a2, a3, 99f
        addi    a2, a9, 4
        call0   ld_be
        s32i    a2, a1, 20              # seq
        addi    a2, a9, 8
        call0   ld_be
        s32i    a2, a1, 24              # ack
        l8ui    a2, a9, 13
        s32i    a2, a1, 28              # flagi
        l8ui    a3, a9, 12
        extui   a3, a3, 4, 4
        slli    a3, a3, 2
        sub     a10, a10, a3            # a10 = długość danych
        add     a9, a9, a3              # a9 = dane
        bltz    a10, 99f
        bbci    a2, 2, 1f               # RST
        movi    a2, -3
        call0   net_wynik
        j       99f
1:      l32i    a5, a11, N_ETAP
        bnei    a5, E_SYN, 10f
        movi    a3, 0x12                # SYN|ACK z ack = ISS+1
        and     a4, a2, a3
        bne     a4, a3, 99f
        l32i    a3, a11, N_ISS
        addi    a3, a3, 1
        l32i    a4, a1, 24
        bne     a3, a4, 99f
        s32i    a3, a11, N_UNA
        s32i    a3, a11, N_NXT
        l32i    a3, a1, 20
        addi    a3, a3, 1
        s32i    a3, a11, N_RCV
        movi    a3, E_POL
        s32i    a3, a11, N_ETAP
        call0   tcp_ack
        l32i    a2, a11, N_TLS
        beqz    a2, 2f
        call0   tls_hello
        j       99f
2:      movi    a2, 3                   # HTTP bez TLS: od razu żądanie
        s32i    a2, a11, T_ST
        movi    a2, NOUT
        call0   http_zad
        mov     a3, a2
        movi    a2, NOUT
        call0   tcp_wyslij
        j       99f
10:     bnei    a5, E_POL, 99f
        bbci    a2, 4, 12f              # ACK: zwolnij potwierdzone
        l32i    a3, a1, 24
        l32i    a4, a11, N_UNA
        sub     a5, a3, a4              # potwierdzonych bajtów
        beqz    a5, 12f
        l32i    a6, a11, N_TXN
        bltu    a6, a5, 12f
        s32i    a3, a11, N_UNA
        sub     a6, a6, a5
        s32i    a6, a11, N_TXN
        movi    a2, NTX
        movi    a3, NTX
        add     a3, a3, a5
        mov     a4, a6
        call0   wpa_cpy
        movi    a2, 0
        s32i    a2, a11, N_TXP
        call0   net_teraz
        s32i    a2, a11, N_TXT
12:     movi    a2, 0
        s32i    a2, a1, 32              # potrzebne ACK
        beqz    a10, 14f
        movi    a2, 1
        s32i    a2, a1, 32
        l32i    a3, a1, 20
        l32i    a4, a11, N_RCV
        bne     a3, a4, 14f             # nie po kolei: powtórzone ACK
        add     a4, a4, a10
        s32i    a4, a11, N_RCV
        mov     a2, a9
        mov     a3, a10
        l32i    a4, a11, N_TLS
        beqz    a4, 13f
        call0   tls_wej
        j       14f
13:     call0   http_wej
14:     l32i    a5, a11, N_ETAP         # błąd w trakcie?
        bnei    a5, E_POL, 99f
        l32i    a2, a1, 28
        bbci    a2, 0, 15f              # FIN po kolei?
        l32i    a3, a1, 20
        add     a3, a3, a10
        l32i    a4, a11, N_RCV
        bne     a3, a4, 15f
        addi    a4, a4, 1
        s32i    a4, a11, N_RCV
        call0   tcp_ack
        call0   net_koniec
        j       99f
15:     l32i    a2, a1, 32
        beqz    a2, 99f
        call0   tcp_ack
99:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 48
        ret

# ─── DNS ───
        .align  4
dns_wyslij:                             # zapytanie A o nq_host do N_DNSIP
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        movi    a8, wifi_txb+32+28      # UDP
        movi    a2, DNSPORT >> 8
        s8i     a2, a8, 0
        movi    a2, DNSPORT & 255
        s8i     a2, a8, 1
        movi    a2, 0
        s8i     a2, a8, 2
        movi    a2, 53
        s8i     a2, a8, 3
        movi    a2, 0
        s8i     a2, a8, 6
        s8i     a2, a8, 7
        movi    a3, S_TCP               # DNS: id, 0100, 1 pytanie
        l32i    a2, a3, N_DNSID
        s8i     a2, a8, 9
        srli    a2, a2, 8
        s8i     a2, a8, 8
        movi    a2, 1
        s8i     a2, a8, 10
        s8i     a2, a8, 13
        movi    a2, 0
        s8i     a2, a8, 11
        s8i     a2, a8, 12
        s8i     a2, a8, 14
        s8i     a2, a8, 15
        s8i     a2, a8, 16
        s8i     a2, a8, 17
        s8i     a2, a8, 18
        s8i     a2, a8, 19
        addi    a9, a8, 20              # nazwa: etykiety
        movi    a3, nq_host
1:      mov     a4, a9                  # miejsce na długość etykiety
        addi    a9, a9, 1
        movi    a5, 0
2:      l8ui    a6, a3, 0
        beqz    a6, 3f
        addi    a3, a3, 1
        movi    a7, '.'
        beq     a6, a7, 3f
        s8i     a6, a9, 0
        addi    a9, a9, 1
        addi    a5, a5, 1
        j       2b
3:      s8i     a5, a4, 0
        bnez    a6, 1b
        movi    a2, 0                   # koniec nazwy, typ A, klasa IN
        s8i     a2, a9, 0
        s8i     a2, a9, 1
        s8i     a2, a9, 3
        movi    a2, 1
        s8i     a2, a9, 2
        s8i     a2, a9, 4
        addi    a9, a9, 5
        sub     a9, a9, a8              # długość UDP
        s8i     a9, a8, 5
        srli    a2, a9, 8
        s8i     a2, a8, 4
        movi    a2, 17
        mov     a3, a9
        movi    a4, S_TCP+N_DNSIP
        call0   net_iph
        addi    a3, a9, 28
        movi    a4, S_TCP+N_MAC
        call0   ip_nadaj
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
dns_nazwa:                              # a2 = pakiet, a3 = pozycja, a4 = długość -> a3 = za nazwą
1:      bgeu    a3, a4, 9f
        add     a5, a2, a3
        l8ui    a5, a5, 0
        beqz    a5, 2f
        extui   a6, a5, 6, 2
        beqi    a6, 3, 3f
        add     a3, a3, a5
        addi    a3, a3, 1
        j       1b
2:      addi    a3, a3, 1
        ret
3:      addi    a3, a3, 2
        ret
9:      mov     a3, a4
        ret

        .align  4
dns_odb:                                # a2 = nagłówek UDP, a3 = długość UDP (zadanie sieci)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        movi    a5, nq_stan
        l32i    a5, a5, 0
        bnei    a5, 2, 99f
        movi    a5, S_TCP
        l32i    a5, a5, N_ETAP
        bnei    a5, E_DNS, 99f
        addi    a8, a2, 8               # DNS
        addi    a9, a3, -8              # długość
        movi    a4, 12
        bltu    a9, a4, 99f
        l8ui    a4, a8, 0               # nasz id?
        l8ui    a5, a8, 1
        slli    a4, a4, 8
        or      a4, a4, a5
        movi    a5, S_TCP
        l32i    a5, a5, N_DNSID
        extui   a5, a5, 0, 16
        bne     a4, a5, 99f
        l8ui    a4, a8, 3               # rcode
        extui   a4, a4, 0, 4
        bnez    a4, 90f
        l8ui    a10, a8, 7              # odpowiedzi (do 255)
        mov     a2, a8
        movi    a3, 12
        mov     a4, a9
        call0   dns_nazwa               # pytanie
        addi    a3, a3, 4
1:      beqz    a10, 90f
        addi    a10, a10, -1
        mov     a2, a8
        mov     a4, a9
        call0   dns_nazwa
        addi    a4, a3, 10
        bltu    a9, a4, 90f
        add     a5, a8, a3
        l8ui    a6, a5, 0               # typ
        l8ui    a7, a5, 1
        slli    a6, a6, 8
        or      a6, a6, a7
        l8ui    a11, a5, 8              # długość danych
        l8ui    a7, a5, 9
        slli    a11, a11, 8
        or      a11, a11, a7
        addi    a3, a3, 10
        bnei    a6, 1, 2f
        bnei    a11, 4, 2f
        movi    a2, S_TCP+N_RIP         # adres!
        add     a3, a8, a3
        movi    a4, 4
        call0   wpa_cpy
        call0   dns_zapamietaj
        movi    a2, S_TCP
        movi    a3, E_ARP
        s32i    a3, a2, N_ETAP
        movi    a3, 0
        s32i    a3, a2, N_AP
        j       99f
2:      add     a3, a3, a11
        j       1b
90:     movi    a2, -2
        call0   net_wynik
99:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

# ─── pamięć DNS: ostatnia nazwa i jej adres (router czasem nie odpowiada) ───
        .align  4
dns_zapamietaj:                         # nq_host + adres z N_RIP -> pamięć (niszczy a2-a5)
        movi    a2, nq_dch
        movi    a3, nq_host
        movi    a4, 63
1:      l8ui    a5, a3, 0
        s8i     a5, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        beqz    a5, 2f
        bnez    a4, 1b
        movi    a5, 0
        s8i     a5, a2, 0
2:      movi    a2, S_TCP
        l32i    a3, a2, N_RIP
        movi    a2, nq_dip
        s32i    a3, a2, 0
        l32i    a3, a12, V_TICKS
        s32i    a3, a2, 4
        ret

        .align  4
dns_pam:                                # a2 = 1: tylko świeży (< 10 min) -> a2 = 1 i adres w N_RIP, 0 brak (niszczy a2-a7)
        movi    a3, nq_dip
        l32i    a4, a3, 0
        beqz    a4, 8f
        beqz    a2, 2f
        l32i    a5, a12, V_TICKS
        l32i    a6, a3, 4
        sub     a5, a5, a6
        movi    a6, 600000
        bgeu    a5, a6, 8f
2:      movi    a5, nq_host
        movi    a6, nq_dch
3:      l8ui    a2, a5, 0
        l8ui    a7, a6, 0
        bne     a2, a7, 8f
        addi    a5, a5, 1
        addi    a6, a6, 1
        bnez    a2, 3b
        movi    a5, S_TCP
        s32i    a4, a5, N_RIP
        movi    a2, 1
        ret
8:      movi    a2, 0
        ret

# ─── HTTP ───
        .align  4
scpy0:                                  # a2 = cel, a3 = napis z zerem -> a2 = za skopiowanym
1:      l8ui    a4, a3, 0
        beqz    a4, 2f
        s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        j       1b
2:      ret

        .align  4
http_zad:                               # a2 = bufor -> a2 = długość żądania GET
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        movi    a3, s_hget
        call0   scpy0
        movi    a3, nq_path
        call0   scpy0
        movi    a3, s_hhost
        call0   scpy0
        movi    a3, nq_host
        call0   scpy0
        movi    a3, s_hreszta
        call0   scpy0
        l32i    a3, a1, 4
        sub     a2, a2, a3
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
http_wej:                               # a2 = dane, a3 = n: nagłówki (kod), potem treść do NBODY
        movi    a7, S_TCP
1:      beqz    a3, 9f
        l8ui    a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        l32i    a5, a7, H_ST
        bnez    a5, 5f
        l32i    a5, a7, H_POS           # "HTTP/1.1 200": cyfry na 9..11
        addi    a6, a5, 1
        s32i    a6, a7, H_POS
        addi    a5, a5, -9
        bgeui   a5, 3, 2f
        l32i    a5, a7, H_KOD
        movi    a6, 10
        mull    a5, a5, a6
        add     a5, a5, a4
        addi    a5, a5, -'0'
        s32i    a5, a7, H_KOD
2:      l32i    a5, a7, H_LAST          # koniec nagłówków: \r\n\r\n
        slli    a5, a5, 8
        or      a5, a5, a4
        s32i    a5, a7, H_LAST
        movi    a6, 0x0D0A0D0A
        bne     a5, a6, 1b
        movi    a5, 1
        s32i    a5, a7, H_ST
        j       1b
5:      l32i    a5, a7, H_ALL
        addi    a5, a5, 1
        s32i    a5, a7, H_ALL
        l32i    a5, a7, H_N
        movi    a6, NBODYMAX
        bgeu    a5, a6, 1b
        movi    a6, NBODY
        add     a6, a6, a5
        s8i     a4, a6, 0
        addi    a5, a5, 1
        s32i    a5, a7, H_N
        j       1b
9:      ret

# ─── TLS: uzgadnianie ───
        .align  4
tls_hello:                              # po połączeniu TCP: ClientHello (ECDHE/RSA + AES-128-GCM, SNI, X25519)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        movi    a2, S_REC
        movi    a3, 64
        call0   mzero
        movi    a2, S_SHA
        call0   sha_init
        movi    a2, S_CR
        movi    a3, 32
        call0   losowe
        movi    a2, S_TCP
        movi    a3, 1
        s32i    a3, a2, T_ST
        movi    a3, 0
        s32i    a3, a2, T_HSN
        s32i    a3, a2, T_HSP
        movi    a2, nq_host
        call0   strlen
        mov     a9, a2                  # h
        movi    a8, NOUT
        movi    a2, 0x16
        s8i     a2, a8, 0
        movi    a2, 3
        s8i     a2, a8, 1
        s8i     a2, a8, 2
        addi    a2, a9, 80              # rekord = 4 + (h + 76)
        s8i     a2, a8, 4
        srli    a2, a2, 8
        s8i     a2, a8, 3
        movi    a2, 1                   # ClientHello, długość h + 76
        s8i     a2, a8, 5
        movi    a2, 0
        s8i     a2, a8, 6
        addi    a2, a9, 76
        s8i     a2, a8, 8
        srli    a2, a2, 8
        s8i     a2, a8, 7
        movi    a2, 3
        s8i     a2, a8, 9
        s8i     a2, a8, 10
        addi    a2, a8, 11
        movi    a3, S_CR
        movi    a4, 32
        call0   wpa_cpy
        movi    a3, tls_chs             # 00 | 00 04 C0 2F 00 9C | 01 00
        movi    a4, 9
        call0   wpa_cpy
        addi    a3, a9, 31              # rozszerzenia: SNI h + 9, grupy, formaty, podpisy 22
        srli    a4, a3, 8
        s8i     a4, a2, 0
        s8i     a3, a2, 1
        movi    a4, 0                   # SNI
        s8i     a4, a2, 2
        s8i     a4, a2, 3
        addi    a3, a9, 5
        srli    a4, a3, 8
        s8i     a4, a2, 4
        s8i     a3, a2, 5
        addi    a3, a9, 3
        srli    a4, a3, 8
        s8i     a4, a2, 6
        s8i     a3, a2, 7
        movi    a4, 0
        s8i     a4, a2, 8
        srli    a4, a9, 8
        s8i     a4, a2, 9
        s8i     a9, a2, 10
        addi    a2, a2, 11
        movi    a3, nq_host
        mov     a4, a9
        call0   wpa_cpy
        movi    a3, tls_ext
        movi    a4, 22
        call0   wpa_cpy
        movi    a2, S_SHA               # transkrypcja: wiadomość bez nagłówka rekordu
        addi    a3, a8, 5
        addi    a4, a9, 80
        call0   sha_upd
        mov     a2, a8
        addi    a3, a9, 85
        call0   tcp_wyslij
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
tls_jawne:                              # a2 = typ, a3 = dane, a4 = n (jawny tekst rekordu)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        mov     a8, a3
        mov     a9, a4
        movi    a10, S_REC
        l32i    a5, a10, R_ENC
        bnez    a5, 20f
        movi    a5, 22
        bne     a2, a5, 10f
        movi    a5, S_TCP               # uzgadnianie: do NHS + transkrypcja
        l32i    a6, a5, T_HSN
        add     a7, a6, a9
        movi    a2, NOUT-NHS
        bgeu    a2, a7, 1f
        movi    a2, -4
        call0   net_blad
        j       99f
1:      s32i    a7, a5, T_HSN
        movi    a2, NHS
        add     a2, a2, a6
        mov     a3, a8
        mov     a4, a9
        call0   wpa_cpy
        movi    a2, S_SHA
        mov     a3, a8
        mov     a4, a9
        call0   sha_upd
        call0   tls_hs
        j       99f
10:     movi    a5, 21                  # alert jawny: błąd
        bne     a2, a5, 99f
        movi    a2, -4
        call0   net_blad
        j       99f
20:     movi    a5, 23                  # zaszyfrowane
        bne     a2, a5, 21f
        movi    a5, S_TCP
        l32i    a5, a5, T_ST
        bnei    a5, 3, 99f
        mov     a2, a8
        mov     a3, a9
        call0   http_wej
        j       99f
21:     l32i    a5, a10, R_FN           # Finished / alert: do S_FIN (16 B)
        beqz    a9, 99f
        bgeui   a5, 16, 22f
        l8ui    a6, a8, 0
        movi    a7, S_FIN
        add     a7, a7, a5
        s8i     a6, a7, 0
22:     addi    a5, a5, 1
        s32i    a5, a10, R_FN
        addi    a8, a8, 1
        addi    a9, a9, -1
        j       21b
99:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 32
        ret

        .align  4
tls_hs:                                 # przetwórz pełne wiadomości uzgadniania w NHS
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
1:      movi    a2, S_TCP
        l32i    a3, a2, T_HSN
        l32i    a4, a2, T_HSP
        sub     a5, a3, a4              # dostępne
        bltui   a5, 4, 9f
        movi    a8, NHS
        add     a8, a8, a4              # wiadomość
        l8ui    a9, a8, 1
        slli    a9, a9, 8
        l8ui    a6, a8, 2
        or      a9, a9, a6
        slli    a9, a9, 8
        l8ui    a6, a8, 3
        or      a9, a9, a6
        addi    a9, a9, 4               # długość z nagłówkiem
        bltu    a5, a9, 9f
        add     a4, a4, a9
        s32i    a4, a2, T_HSP
        l8ui    a6, a8, 0
        bnei    a6, 2, 2f
        addi    a2, a8, 6               # ServerHello: losowe, szyfr C02F (ECDHE) lub 009C (RSA)
        l8ui    a3, a8, 38
        add     a3, a3, a2
        l8ui    a4, a3, 33
        l8ui    a5, a3, 34
        slli    a4, a4, 8
        or      a4, a4, a5
        movi    a6, 0
        movi    a5, 0x9C
        beq     a4, a5, 21f
        movi    a6, 1
        movi    a5, 0xC02F
        bne     a4, a5, 8f
21:     movi    a5, S_TCP
        s32i    a6, a5, T_ECD
        mov     a3, a2
        movi    a2, S_SR
        movi    a4, 32
        call0   wpa_cpy
        j       1b
2:      movi    a7, 11
        bne     a6, a7, 3f
        mov     a2, a8                  # Certificate
        call0   tls_cert
        beqz    a2, 8f
        call0   tls_pin                 # przypięty klucz (tlspin) się zgadza?
        bnez    a2, 1b
        movi    a2, -9
        call0   net_blad
        j       9f
3:      movi    a7, 12
        bne     a6, a7, 4f
        l8ui    a2, a8, 4               # ServerKeyExchange: 03 001D 20 klucz, podpis RSA
        bnei    a2, 3, 8f               #   (sprawdzany: serwer ma klucz z certyfikatu)
        l8ui    a2, a8, 5
        bnez    a2, 8f
        l8ui    a2, a8, 6
        movi    a3, 0x1D
        bne     a2, a3, 8f
        l8ui    a2, a8, 7
        bnei    a2, 32, 8f
        mov     a2, a8
        call0   tls_ske
        beqz    a2, 8f
        movi    a2, X_SP
        addi    a3, a8, 8
        movi    a4, 32
        call0   wpa_cpy
        j       1b
4:      movi    a7, 14
        bne     a6, a7, 1b
        call0   tls_lot                 # ServerHelloDone -> nasza odpowiedź
        j       1b
8:      movi    a2, -4
        call0   net_blad
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
tls_cert:                               # a2 = wiadomość Certificate -> moduł RSA pierwszego certyfikatu; a2 = 1 ok
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        l8ui    a3, a2, 7               # długość pierwszego certyfikatu
        slli    a3, a3, 8
        l8ui    a4, a2, 8
        or      a3, a3, a4
        slli    a3, a3, 8
        l8ui    a4, a2, 9
        or      a3, a3, a4
        addi    a8, a2, 10              # początek
        add     a9, a8, a3              # koniec
1:      addi    a4, a8, 9               # OID rsaEncryption
        bltu    a9, a4, 8f
        mov     a2, a8
        movi    a3, tls_oid
        movi    a4, 9
2:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 3f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 2b
        j       4f
3:      addi    a8, a8, 1
        j       1b
4:      addi    a4, a8, 4               # INTEGER 02 82 LL LL
        bltu    a9, a4, 8f
        l8ui    a5, a8, 0
        l8ui    a6, a8, 1
        addi    a8, a8, 1
        bnei    a5, 2, 4b
        movi    a7, 0x82
        bne     a6, a7, 4b
        l8ui    a10, a8, 1
        slli    a10, a10, 8
        l8ui    a5, a8, 2
        or      a10, a10, a5            # długość
        addi    a8, a8, 3               # bajty modułu
        add     a7, a8, a10             # za modułem: 02 len e
        bltu    a9, a7, 8f
5:      l8ui    a5, a8, 0               # bez zer z przodu
        bnez    a5, 6f
        addi    a8, a8, 1
        addi    a10, a10, -1
        bnez    a10, 5b
6:      movi    a5, 64
        bltu    a10, a5, 8f
        movi    a5, 512
        bltu    a5, a10, 8f
        l8ui    a5, a7, 0
        bnei    a5, 2, 8f
        l8ui    a5, a7, 1               # e: 1..4 B
        beqz    a5, 8f
        bgeui   a5, 5, 8f
        movi    a6, 0
7:      l8ui    a4, a7, 2
        slli    a6, a6, 8
        or      a6, a6, a4
        addi    a7, a7, 1
        addi    a5, a5, -1
        bnez    a5, 7b
        movi    a2, NBIG
        s32i    a6, a2, 8
        addi    a3, a10, 3
        srli    a3, a3, 2
        s32i    a3, a2, 0
        movi    a2, S_TCP
        s32i    a10, a2, T_K
        movi    a2, S_HC2               # skrót klucza dla tlskey / tlspin
        call0   sha_init
        movi    a2, S_HC2
        mov     a3, a8
        mov     a4, a10
        call0   sha_upd
        movi    a2, S_HC2
        movi    a3, TLSP_K
        call0   sha_fin
        movi    a2, BN_N
        mov     a3, a8
        mov     a4, a10
        call0   bn_z_bajtow
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 16
        ret

        .align  4
w_tlspin:                               # tlspin ( adres | 0 -- ) skrót klucza dla następnego HTTPS
        ENT
        call0   pd_pop
        movi    a3, TLSP
        movi    a4, 0
        s32i    a4, a3, 0
        beqz    a2, 9f
        mov     a3, a2
        movi    a2, TLSP+4
        movi    a4, 32
        call0   wpa_cpy
        movi    a2, TLSP
        movi    a3, 1
        s32i    a3, a2, 0
9:      LEAVE
        .align  4
w_tlskey:                               # tlskey ( -- adres ) SHA-256 klucza ostatniego serwera (32 B)
        ENT
        movi    a2, TLSP_K
        j       wpush

        .align  4
tls_pin:                                # -> a2 = 1 gdy brak pinu albo skrót klucza (TLSP_K) = pin
        movi    a2, TLSP
        l32i    a3, a2, 0
        movi    a4, 0
        s32i    a4, a2, 0               # pin obowiązuje jedno połączenie
        movi    a2, 1
        beqz    a3, 9f
        movi    a3, TLSP+4
        movi    a4, TLSP_K
        movi    a5, 32
1:      l8ui    a6, a3, 0
        l8ui    a7, a4, 0
        bne     a6, a7, 8f
        addi    a3, a3, 1
        addi    a4, a4, 1
        addi    a5, a5, -1
        bnez    a5, 1b
        j       9f
8:      movi    a2, 0
9:      ret

        .align  4
tls_ske:                                # a2 = ServerKeyExchange: podpis PKCS#1 v1.5 SHA-256 kluczem z
        addi    a1, a1, -16             #   certyfikatu nad CR || SR || parametry (36 B) -> a2 = 1 ok
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        mov     a8, a2
        l8ui    a3, a8, 40              # algorytm 04 01
        bnei    a3, 4, 8f
        l8ui    a3, a8, 41
        bnei    a3, 1, 8f
        movi    a2, S_TCP
        l32i    a9, a2, T_K             # k
        l8ui    a3, a8, 42
        l8ui    a4, a8, 43
        slli    a3, a3, 8
        or      a3, a3, a4
        bne     a3, a9, 8f
        movi    a2, S_HC2
        call0   sha_init
        movi    a2, S_HC2
        movi    a3, S_CR
        movi    a4, 64                  # S_CR i S_SR leżą obok siebie
        call0   sha_upd
        movi    a2, S_HC2
        addi    a3, a8, 4
        movi    a4, 36
        call0   sha_upd
        movi    a2, S_HC2
        movi    a3, S_H32
        call0   sha_fin
        movi    a2, BN_X                # s^e mod n
        addi    a3, a8, 44
        mov     a4, a9
        call0   bn_z_bajtow
        call0   rsa_pot
        movi    a2, NOUT+0x800
        movi    a3, BN_O
        mov     a4, a9
        call0   bn_do_bajtow
        movi    a2, NOUT+0xC00          # oczekiwane: 00 01 FF.. 00 DigestInfo(SHA-256) skrót
        movi    a3, 0
        s8i     a3, a2, 0
        movi    a3, 1
        s8i     a3, a2, 1
        addi    a2, a2, 2
        addi    a4, a9, -54
        movi    a3, 0xFF
1:      s8i     a3, a2, 0
        addi    a2, a2, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a3, 0
        s8i     a3, a2, 0
        addi    a2, a2, 1
        movi    a3, tls_di
        movi    a4, 19
        call0   wpa_cpy
        movi    a3, S_H32
        movi    a4, 32
        call0   wpa_cpy
        movi    a2, NOUT+0x800
        movi    a3, NOUT+0xC00
2:      l8ui    a4, a2, 0
        l8ui    a5, a3, 0
        bne     a4, a5, 8f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a9, a9, -1
        bnez    a9, 2b
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
tls_seed:                               # a2 = etykieta, a3 = długość, a4 = część 1, a5 = część 2 (po 32 B; 0 = brak)
        addi    a1, a1, -16              #  -> S_SEED
        s32i    a0, a1, 0
        s32i    a4, a1, 4
        s32i    a5, a1, 8
        mov     a4, a3
        mov     a3, a2
        movi    a2, S_SEED
        call0   wpa_cpy
        l32i    a3, a1, 4
        movi    a4, 32
        call0   wpa_cpy
        l32i    a3, a1, 8
        beqz    a3, 1f
        movi    a4, 32
        call0   wpa_cpy
1:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
tls_vd:                                 # a2 = etykieta (15 znaków), a3 = wynik 12: PRF(MS, etykieta, SHA(transkrypcja))
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a2, S_HC2
        movi    a3, S_SHA
        movi    a4, 104
        call0   wpa_cpy
        movi    a2, S_HC2
        movi    a3, S_H32
        call0   sha_fin
        l32i    a2, a1, 4
        movi    a3, 15
        movi    a4, S_H32
        movi    a5, 0
        call0   tls_seed
        movi    a2, S_MS
        movi    a3, 48
        movi    a4, S_SEED
        movi    a5, 47
        l32i    a6, a1, 8
        movi    a7, 12
        call0   prf
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
tls_lot:                                # ClientKeyExchange (ECDHE lub RSA), ChangeCipherSpec, Finished
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        movi    a2, S_TCP
        l32i    a9, a2, T_K             # k = bajtów modułu
        beqz    a9, 90f
        l32i    a3, a2, T_ST
        bnei    a3, 1, 99f
        l32i    a3, a2, T_ECD
        bnez    a3, 50f
        movi    a2, S_PMS               # PMS = 03 03 + 46 losowych
        movi    a3, 3
        s8i     a3, a2, 0
        s8i     a3, a2, 1
        addi    a2, a2, 2
        movi    a3, 46
        call0   losowe
        movi    a8, NOUT+0x800          # EM = 00 02 PS(niezerowe) 00 PMS
        movi    a2, 0
        s8i     a2, a8, 0
        movi    a2, 2
        s8i     a2, a8, 1
        addi    a2, a8, 2
        addi    a3, a9, -51
        mov     a10, a3
        call0   losowe
        addi    a2, a8, 2
1:      l8ui    a3, a2, 0
        bnez    a3, 2f
        movi    a3, 0x5A
        s8i     a3, a2, 0
2:      addi    a2, a2, 1
        addi    a10, a10, -1
        bnez    a10, 1b
        movi    a3, 0
        s8i     a3, a2, 0
        addi    a2, a2, 1
        movi    a3, S_PMS
        movi    a4, 48
        call0   wpa_cpy
        movi    a2, BN_X
        mov     a3, a8
        mov     a4, a9
        call0   bn_z_bajtow
        call0   rsa_pot
        movi    a8, NOUT                # rekord 1: ClientKeyExchange
        movi    a2, 0x16
        s8i     a2, a8, 0
        movi    a2, 3
        s8i     a2, a8, 1
        s8i     a2, a8, 2
        addi    a2, a9, 6
        s8i     a2, a8, 4
        srli    a2, a2, 8
        s8i     a2, a8, 3
        movi    a2, 16
        s8i     a2, a8, 5
        movi    a2, 0
        s8i     a2, a8, 6
        addi    a2, a9, 2
        s8i     a2, a8, 8
        srli    a2, a2, 8
        s8i     a2, a8, 7
        s8i     a9, a8, 10
        srli    a2, a9, 8
        s8i     a2, a8, 9
        addi    a2, a8, 11
        movi    a3, BN_O
        mov     a4, a9
        call0   bn_do_bajtow
        movi    a2, S_SHA
        addi    a3, a8, 5
        addi    a4, a9, 6
        call0   sha_upd
        addi    a10, a9, 11             # a10 = przesunięcie w NOUT
        movi    a9, 48                  # długość PMS
51:     add     a2, a8, a10             # rekord 2: ChangeCipherSpec
        movi    a3, tls_ccs
        movi    a4, 6
        call0   wpa_cpy
        addi    a10, a10, 6
        movi    a2, s_tlms              # klucze
        movi    a3, 13
        movi    a4, S_CR
        movi    a5, S_SR
        call0   tls_seed
        movi    a2, S_PMS
        mov     a3, a9
        movi    a4, S_SEED
        movi    a5, 77
        movi    a6, S_MS
        movi    a7, 48
        call0   prf
        movi    a2, s_tlke
        movi    a3, 13
        movi    a4, S_SR
        movi    a5, S_CR
        call0   tls_seed
        movi    a2, S_MS
        movi    a3, 48
        movi    a4, S_SEED
        movi    a5, 77
        movi    a6, S_KB
        movi    a7, 40
        call0   prf
        movi    a2, S_GC
        movi    a3, S_KB
        movi    a4, S_KB+32
        call0   gcm_init
        movi    a2, S_GS
        movi    a3, S_KB+16
        movi    a4, S_KB+36
        call0   gcm_init
        movi    a2, NOUT+0x900          # Finished: 14 00 00 0C + verify_data
        movi    a3, 0x0C000014
        s32i    a3, a2, 0
        movi    a2, s_tlcf
        movi    a3, NOUT+0x904
        call0   tls_vd
        movi    a2, S_SHA
        movi    a3, NOUT+0x900
        movi    a4, 16
        call0   sha_upd
        add     a8, a8, a10             # rekord 3: zaszyfrowany Finished
        movi    a2, 0x16
        s8i     a2, a8, 0
        movi    a2, 3
        s8i     a2, a8, 1
        s8i     a2, a8, 2
        movi    a2, 0
        s8i     a2, a8, 3
        movi    a2, 40
        s8i     a2, a8, 4
        addi    a2, a8, 5               # nonce = seq (0)
        movi    a3, 8
        call0   mzero
        movi    a2, S_GC
        addi    a3, a8, 5
        movi    a4, 22
        movi    a5, 16
        call0   gcm_start
        addi    a2, a8, 13
        movi    a3, NOUT+0x900
        movi    a4, 16
        call0   wpa_cpy
        movi    a2, S_GC
        addi    a3, a8, 13
        movi    a4, 16
        movi    a5, 1
        call0   gcm_blk
        movi    a2, S_GC
        addi    a3, a8, 29
        call0   gcm_tag
        addi    a10, a10, 45
        movi    a2, s_tlsf              # oczekiwany Finished serwera
        movi    a3, S_EXP
        call0   tls_vd
        movi    a2, S_TCP
        movi    a3, 2
        s32i    a3, a2, T_ST
        movi    a2, NOUT
        mov     a3, a10
        call0   tcp_wyslij
        j       99f
50:     movi    a2, X_PRIV              # ECDHE: klucz jednorazowy, publiczny = X25519(k, 9)
        movi    a3, 32
        call0   losowe
        movi    a2, NOUT+0x800
        movi    a3, 32
        call0   mzero
        movi    a2, NOUT+0x800
        movi    a3, 9
        s8i     a3, a2, 0
        movi    a2, X_PUB
        movi    a3, X_PRIV
        movi    a4, NOUT+0x800
        call0   x25519
        movi    a2, S_PMS               # PMS = X25519(k, klucz serwera), 32 B
        movi    a3, X_PRIV
        movi    a4, X_SP
        call0   x25519
        movi    a8, NOUT                # rekord 1: 16 03 03 00 25 | 10 00 00 21 | 20 klucz
        movi    a2, 0x16
        s8i     a2, a8, 0
        movi    a2, 3
        s8i     a2, a8, 1
        s8i     a2, a8, 2
        movi    a2, 0
        s8i     a2, a8, 3
        s8i     a2, a8, 6
        s8i     a2, a8, 7
        movi    a2, 0x25
        s8i     a2, a8, 4
        movi    a2, 0x10
        s8i     a2, a8, 5
        movi    a2, 0x21
        s8i     a2, a8, 8
        movi    a2, 0x20
        s8i     a2, a8, 9
        addi    a2, a8, 10
        movi    a3, X_PUB
        movi    a4, 32
        call0   wpa_cpy
        movi    a2, S_SHA
        addi    a3, a8, 5
        movi    a4, 37
        call0   sha_upd
        movi    a10, 42
        movi    a9, 32
        j       51b
90:     movi    a2, -4                  # brak certyfikatu RSA
        call0   net_blad
99:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 32
        ret

        .align  4
tls_zapisz:                             # a2 = dane, a3 = n: rekord danych aplikacji (zaszyfrowany) -> TCP
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        mov     a9, a3
        mov     a3, a2
        movi    a2, NOUT+13
        mov     a4, a9
        call0   wpa_cpy
        movi    a8, NOUT
        movi    a2, 0x17
        s8i     a2, a8, 0
        movi    a2, 3
        s8i     a2, a8, 1
        s8i     a2, a8, 2
        addi    a2, a9, 24
        s8i     a2, a8, 4
        srli    a2, a2, 8
        s8i     a2, a8, 3
        addi    a2, a8, 5               # nonce = seq
        movi    a3, 4
        call0   mzero
        movi    a2, S_GC
        l32i    a2, a2, G_SEQ
        addi    a3, a8, 9
        call0   st_be
        movi    a2, S_GC
        addi    a3, a8, 5
        movi    a4, 23
        mov     a5, a9
        call0   gcm_start
        movi    a10, 0
1:      sub     a4, a9, a10
        beqz    a4, 2f
        movi    a5, 16
        minu    a4, a4, a5
        addi    a3, a8, 13
        add     a3, a3, a10
        add     a10, a10, a4
        movi    a2, S_GC
        movi    a5, 1
        call0   gcm_blk
        j       1b
2:      movi    a2, S_GC
        addi    a3, a8, 13
        add     a3, a3, a9
        call0   gcm_tag
        mov     a2, a8
        addi    a3, a9, 29
        call0   tcp_wyslij
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 32
        ret

        .align  4
tls_rek_koniec:                         # koniec rekordu: CCS, Finished serwera, alert
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a3, S_REC
        movi    a4, 0
        s32i    a4, a3, R_ST
        s32i    a4, a3, R_HN
        l32i    a2, a3, R_TYP
        l32i    a4, a3, R_ENC
        bnez    a4, 2f
        movi    a5, 20                  # ChangeCipherSpec: serwer szyfruje
        bne     a2, a5, 9f
        movi    a4, 1
        s32i    a4, a3, R_ENC
        j       9f
2:      movi    a5, 22
        bne     a2, a5, 5f
        movi    a5, S_TCP               # Finished serwera
        l32i    a5, a5, T_ST
        bnei    a5, 2, 9f
        l32i    a5, a3, R_FN
        bnei    a5, 16, 8f
        movi    a2, S_FIN+4
        movi    a3, S_EXP
        movi    a4, 12
3:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 8f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 3b
        movi    a2, S_TCP               # uzgodnione: żądanie HTTP
        movi    a3, 3
        s32i    a3, a2, T_ST
        movi    a2, NOUT+0x100
        call0   http_zad
        mov     a3, a2
        movi    a2, NOUT+0x100
        call0   tls_zapisz
        j       9f
5:      movi    a5, 21                  # alert: close_notify = koniec
        bne     a2, a5, 9f
        movi    a2, S_FIN+1
        l8ui    a2, a2, 0
        bnez    a2, 8f
        call0   net_koniec
        j       9f
8:      movi    a2, -4
        call0   net_blad
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
tls_wej:                                # a2 = dane z TCP, a3 = n: rekordy TLS (strumieniowo)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        mov     a8, a2
        mov     a9, a3
        movi    a10, S_REC
1:      beqz    a9, 99f
        movi    a2, S_TCP
        l32i    a2, a2, N_ETAP
        bnei    a2, E_POL, 99f          # przerwane
        l32i    a2, a10, R_ST
        bnez    a2, 10f
        l32i    a3, a10, R_HN           # nagłówek rekordu
        l8ui    a4, a8, 0
        add     a5, a10, a3
        s8i     a4, a5, R_HDR
        addi    a3, a3, 1
        s32i    a3, a10, R_HN
        addi    a8, a8, 1
        addi    a9, a9, -1
        bnei    a3, 5, 1b
        l8ui    a4, a10, R_HDR
        s32i    a4, a10, R_TYP
        l8ui    a5, a10, R_HDR+3
        l8ui    a6, a10, R_HDR+4
        slli    a5, a5, 8
        or      a5, a5, a6
        s32i    a5, a10, R_REM
        movi    a3, 0
        s32i    a3, a10, R_PH
        s32i    a3, a10, R_CNT
        s32i    a3, a10, R_FN
        movi    a3, 1
        s32i    a3, a10, R_ST
        l32i    a3, a10, R_ENC
        beqz    a3, 2f
        movi    a6, 24
        bgeu    a5, a6, 3f
        movi    a2, -4
        call0   net_blad
        j       99f
3:      addi    a6, a5, -24
        s32i    a6, a10, R_DLEN
2:      bnez    a5, 1b
        call0   tls_rek_koniec
        j       1b
10:     l32i    a3, a10, R_ENC
        bnez    a3, 20f
        l32i    a4, a10, R_REM          # jawny: kawałek
        minu    a11, a4, a9
        l32i    a2, a10, R_TYP
        mov     a3, a8
        mov     a4, a11
        call0   tls_jawne
        add     a8, a8, a11
        sub     a9, a9, a11
        l32i    a4, a10, R_REM
        sub     a4, a4, a11
        s32i    a4, a10, R_REM
        bnez    a4, 1b
        call0   tls_rek_koniec
        j       1b
20:     l8ui    a11, a8, 0              # zaszyfrowany: bajt po bajcie (bloki po 16)
        addi    a8, a8, 1
        addi    a9, a9, -1
        l32i    a4, a10, R_REM
        addi    a4, a4, -1
        s32i    a4, a10, R_REM
        l32i    a3, a10, R_CNT
        add     a5, a10, a3
        s8i     a11, a5, R_BLK
        addi    a3, a3, 1
        s32i    a3, a10, R_CNT
        l32i    a2, a10, R_PH
        beqz    a2, 21f
        beqi    a2, 1, 22f
        bnei    a3, 16, 1b              # znacznik
        movi    a2, S_GS
        movi    a3, S_H32
        call0   gcm_tag
        movi    a2, S_H32
        addi    a3, a10, R_BLK
        movi    a4, 16
24:     l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 25f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 24b
        call0   tls_rek_koniec
        j       1b
25:     movi    a2, -4                  # zły znacznik
        call0   net_blad
        j       99f
21:     bnei    a3, 8, 1b               # nonce
        movi    a2, S_GS
        addi    a3, a10, R_BLK
        l32i    a4, a10, R_TYP
        l32i    a5, a10, R_DLEN
        call0   gcm_start
        movi    a3, 0
        s32i    a3, a10, R_CNT
        movi    a3, 1
        l32i    a4, a10, R_DLEN
        bnez    a4, 23f
        movi    a3, 2
23:     s32i    a3, a10, R_PH
        j       1b
22:     l32i    a4, a10, R_DLEN         # dane
        addi    a4, a4, -1
        s32i    a4, a10, R_DLEN
        beqi    a3, 16, 26f
        bnez    a4, 1b
26:     movi    a2, S_GS
        addi    a3, a10, R_BLK
        l32i    a4, a10, R_CNT
        movi    a5, 0
        call0   gcm_blk
        l32i    a2, a10, R_TYP
        addi    a3, a10, R_BLK
        l32i    a4, a10, R_CNT
        call0   tls_jawne
        movi    a3, 0
        s32i    a3, a10, R_CNT
        l32i    a4, a10, R_DLEN
        bnez    a4, 1b
        movi    a3, 2
        s32i    a3, a10, R_PH
        j       1b
99:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

# ─── maszyna stanów (wołana w każdym obiegu zadania sieci) ───
        .align  4
net_krok:
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        movi    a8, S_TCP
        movi    a2, nq_stan
        l32i    a2, a2, 0
        bnei    a2, 1, 1f
        movi    a2, S_TCP               # nowe żądanie
        movi    a3, 256
        call0   mzero
        call0   net_teraz
        s32i    a2, a8, N_START
        movi    a2, wifi_kz
        l32i    a2, a2, 16
        s32i    a2, a8, N_KZG
        movi    a2, nq_tls
        l32i    a2, a2, 0
        s32i    a2, a8, N_TLS
        movi    a2, nq_port
        l32i    a2, a2, 0
        s32i    a2, a8, N_RPORT
        movi    a2, 0x3FF75144
        l32i    a2, a2, 0
        s32i    a2, a8, N_DNSID
        extui   a2, a2, 16, 14
        movi    a3, 49152
        add     a2, a2, a3
        s32i    a2, a8, N_LPORT
        movi    a2, E_START
        s32i    a2, a8, N_ETAP
        movi    a2, nq_stan
        movi    a3, 2
        s32i    a3, a2, 0
1:      movi    a2, nq_stan
        l32i    a2, a2, 0
        bnei    a2, 2, 99f
        movi    a2, wifi_kz             # pliki (KZ) zamazały obszar?
        l32i    a2, a2, 16
        l32i    a3, a8, N_KZG
        beq     a2, a3, 2f
        movi    a2, -7
        call0   net_wynik
        j       99f
2:      call0   net_teraz
        l32i    a3, a8, N_START
        sub     a2, a2, a3
        movi    a3, 30000
        bltu    a2, a3, 3f
        movi    a2, -5
        call0   net_blad
        j       99f
3:      l32i    a2, a8, N_ETAP
        bnei    a2, E_START, 10f
        movi    a2, nq_host             # adres liczbowy?
        movi    a3, S_TCP+N_RIP
        call0   net_numer
        bnez    a2, 6f
        movi    a2, 1                   # ta sama nazwa niedawno? bez pytania DNS
        call0   dns_pam
6:      movi    a3, E_ARP
        bnez    a2, 4f
        movi    a2, ip_dns
        l32i    a2, a2, 0
        bnez    a2, 5f
        movi    a2, ip_brama
        l32i    a2, a2, 0
5:      s32i    a2, a8, N_DNSIP
        movi    a3, E_DNSARP
4:      s32i    a3, a8, N_ETAP
        movi    a3, 0
        s32i    a3, a8, N_AP
        j       99f
10:     bnei    a2, E_DNSARP, 20f
        movi    a2, S_TCP+N_DNSIP
        call0   net_mac
        beqz    a2, 99f
        bltz    a2, 19f
        movi    a2, E_DNS
        s32i    a2, a8, N_ETAP
        movi    a2, 0
        s32i    a2, a8, N_PROB
        j       21f
19:     movi    a2, 0                   # DNS milczy: ostatni znany adres tej nazwy
        call0   dns_pam
        beqz    a2, 18f
        movi    a2, E_ARP
        s32i    a2, a8, N_ETAP
        movi    a2, 0
        s32i    a2, a8, N_AP
        j       99f
18:     movi    a2, -2
        call0   net_blad
        j       99f
20:     bnei    a2, E_DNS, 30f
        call0   net_teraz
        l32i    a3, a8, N_T0
        sub     a2, a2, a3
        movi    a3, 1500
        bltu    a2, a3, 99f
21:     l32i    a2, a8, N_PROB
        addi    a2, a2, 1
        s32i    a2, a8, N_PROB
        bgeui   a2, 5, 19b
        call0   net_teraz
        s32i    a2, a8, N_T0
        call0   dns_wyslij
        j       99f
30:     bnei    a2, E_ARP, 40f
        movi    a2, S_TCP+N_RIP
        call0   net_mac
        beqz    a2, 99f
        bltz    a2, 39f
        movi    a2, E_SYN
        s32i    a2, a8, N_ETAP
        movi    a2, 0
        s32i    a2, a8, N_PROB
        movi    a2, 0x3FF75144
        l32i    a2, a2, 0
        s32i    a2, a8, N_ISS
        j       41f
39:     movi    a2, -3
        call0   net_blad
        j       99f
40:     bnei    a2, E_SYN, 50f
        call0   net_teraz
        l32i    a3, a8, N_T0
        sub     a2, a2, a3
        l32i    a3, a8, N_PROB          # 300, 600, 1200, 2000.. ms (zgubiony SYN nie czeka 1 s)
        addi    a3, a3, -1
        call0   net_rto
        bltu    a2, a3, 99f
41:     l32i    a2, a8, N_PROB
        addi    a2, a2, 1
        s32i    a2, a8, N_PROB
        bgeui   a2, 7, 39b
        call0   net_teraz
        s32i    a2, a8, N_T0
        movi    a2, 0x02                # SYN
        movi    a3, 0
        movi    a4, 0
        l32i    a5, a8, N_ISS
        call0   tcp_seg
        j       99f
50:     bnei    a2, E_POL, 99f          # powtórka niepotwierdzonych: 300, 600, 1200, 2000.. ms
        l32i    a2, a8, N_TXN
        beqz    a2, 99f
        call0   net_teraz
        l32i    a3, a8, N_TXT
        sub     a2, a2, a3
        l32i    a3, a8, N_TXP
        call0   net_rto
        bltu    a2, a3, 99f
        l32i    a2, a8, N_TXP
        addi    a2, a2, 1
        s32i    a2, a8, N_TXP
        bltui   a2, 7, 51f
        movi    a2, -5
        call0   net_blad
        j       99f
51:     call0   net_teraz
        s32i    a2, a8, N_TXT
        movi    a2, 0x18
        movi    a3, NTX
        l32i    a4, a8, N_TXN
        movi    a5, TMSS
        minu    a4, a4, a5
        l32i    a5, a8, N_UNA
        call0   tcp_seg
99:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
net_rto:                                # a3 = numer powtórki (0..) -> a3 = czas oczekiwania ms
        movi    a4, 300
        bgeui   a3, 3, 1f
        ssl     a3
        sll     a3, a4
        ret
1:      movi    a3, 2000
        ret

        .align  4
net_numer:                              # a2 = napis "a.b.c.d", a3 = wynik 4 B -> a2 = 1 gdy liczbowy
        movi    a6, 0                   # bajt
1:      movi    a4, 0
        movi    a7, 0                   # cyfr
2:      l8ui    a5, a2, 0
        addi    a5, a5, -'0'
        bgeui   a5, 10, 3f
        movi    a8, 10                  # (a8 wolny: wołający net_krok zachował go)
        mull    a4, a4, a8
        add     a4, a4, a5
        addi    a2, a2, 1
        addi    a7, a7, 1
        j       2b
3:      beqz    a7, 8f
        movi    a5, 256
        bgeu    a4, a5, 8f
        add     a5, a3, a6
        s8i     a4, a5, 0
        addi    a6, a6, 1
        l8ui    a5, a2, 0
        beqi    a6, 4, 4f
        movi    a7, '.'
        bne     a5, a7, 8f
        addi    a2, a2, 1
        j       1b
4:      bnez    a5, 8f
        movi    a2, 1
        movi    a8, S_TCP
        ret
8:      movi    a2, 0
        movi    a8, S_TCP
        ret

# ─── wywołujący: adres URL, oczekiwanie ───
        .align  4
net_url:                                # a2 = URL (do znaku <= ' ') -> nq_tls, nq_port, nq_host, nq_path; a2 = 1 ok
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        mov     a8, a2
        movi    a2, s_https
        call0   net_pref
        beqz    a2, 1f
        addi    a8, a8, 8
        movi    a3, 1
        movi    a4, 443
        j       2f
1:      movi    a2, s_http
        call0   net_pref
        movi    a3, 1
        movi    a4, 443
        beqz    a2, 2f
        addi    a8, a8, 7
        movi    a3, 0
        movi    a4, 80
2:      movi    a5, nq_tls
        s32i    a3, a5, 0
        movi    a5, nq_port
        s32i    a4, a5, 0
        movi    a2, nq_host             # host: do '/', ':' albo końca
        movi    a6, 0
3:      l8ui    a3, a8, 0
        movi    a4, 33
        bltu    a3, a4, 5f
        movi    a4, '/'
        beq     a3, a4, 5f
        movi    a4, ':'
        beq     a3, a4, 4f
        movi    a4, 63
        bgeu    a6, a4, 8f
        add     a4, a2, a6
        s8i     a3, a4, 0
        addi    a6, a6, 1
        addi    a8, a8, 1
        j       3b
4:      addi    a8, a8, 1               # :port
        movi    a4, 0
41:     l8ui    a3, a8, 0
        addi    a3, a3, -'0'
        bgeui   a3, 10, 42f
        movi    a5, 10
        mull    a4, a4, a5
        add     a4, a4, a3
        addi    a8, a8, 1
        j       41b
42:     beqz    a4, 8f
        movi    a5, nq_port
        s32i    a4, a5, 0
5:      beqz    a6, 8f
        add     a4, a2, a6
        movi    a3, 0
        s8i     a3, a4, 0
        movi    a2, nq_path             # ścieżka (domyślnie /)
        movi    a6, 0
        l8ui    a3, a8, 0
        movi    a4, '/'
        beq     a3, a4, 6f
        movi    a3, '/'
        s8i     a3, a2, 0
        movi    a6, 1
        j       7f
6:      l8ui    a3, a8, 0
        movi    a4, 33
        bltu    a3, a4, 7f
        movi    a4, 383                 # ścieżka do 383 znaków (np. zapytania pogody)
        bgeu    a6, a4, 8f
        add     a4, a2, a6
        s8i     a3, a4, 0
        addi    a6, a6, 1
        addi    a8, a8, 1
        j       6b
7:      add     a4, a2, a6
        movi    a3, 0
        s8i     a3, a4, 0
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret
net_pref:                               # a8 = tekst, a2 = przedrostek -> a2 = 1 gdy zaczyna się od niego
        mov     a3, a8
1:      l8ui    a4, a2, 0
        beqz    a4, 2f
        l8ui    a5, a3, 0
        bne     a4, a5, 3f
        addi    a2, a2, 1
        addi    a3, a3, 1
        j       1b
2:      movi    a2, 1
        ret
3:      movi    a2, 0
        ret

        .align  4
net_pobierz:                            # a2 = URL -> a2 = bajtów treści w NBODY / kod błędu < 0
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        mov     a3, a2
        movi    a2, -1
        movi    a4, ip_stan
        l32i    a4, a4, 0
        bnei    a4, 1, 9f
        movi    a2, -6
        movi    a4, nq_stan
        l32i    a4, a4, 0
        beqi    a4, 1, 9f
        beqi    a4, 2, 9f
        mov     a2, a3
        call0   net_url
        mov     a3, a2
        movi    a2, -8
        beqz    a3, 9f
        movi    a2, nq_stan
        movi    a3, 1
        memw
        s32i    a3, a2, 0
        movi    a8, 4000                # do 40 s
1:      movi    a2, 10
        call0   sleep
        movi    a2, nq_stan
        l32i    a2, a2, 0
        beqi    a2, 3, 2f
        movi    a2, ip_stan
        l32i    a2, a2, 0
        bnei    a2, 1, 3f
        addi    a8, a8, -1
        bnez    a8, 1b
        movi    a2, -5
        j       4f
3:      movi    a2, -1
4:      movi    a3, nq_stan
        movi    a4, 0
        s32i    a4, a3, 0
        j       9f
2:      movi    a2, nq_wyn
        l32i    a2, a2, 0
        movi    a3, nq_stan
        movi    a4, 0
        s32i    a4, a3, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

# ─── polecenie powłoki i słowo PĘD ───
        .align  4
cmd_wget:                               # wget URL | wget t (samosprawdzenie kryptografii)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        call0   skipsp
        l8ui    a2, a9, 0
        movi    a3, 33
        bltu    a2, a3, 20f
        movi    a3, 't'
        bne     a2, a3, 1f
        l8ui    a2, a9, 1
        movi    a3, 33
        bgeu    a2, a3, 1f
        call0   tls_test
        j       90f
1:      mov     a2, a9
        call0   net_pobierz
        bgez    a2, 10f
        call0   net_bladtxt
        j       90f
10:     mov     a8, a2                  # HTTP 200, N B
        movi    a2, s_w200
        call0   puts
        mov     a2, a8
        call0   pdec
        movi    a2, s_wbaj
        call0   puts
        movi    a2, S_TCP
        l32i    a2, a2, H_ALL
        beq     a2, a8, 11f
        movi    a2, s_wobc
        call0   puts
11:     call0   crlf
        movi    a10, NBODY
12:     beqz    a8, 15f
        l8ui    a2, a10, 0
        addi    a10, a10, 1
        addi    a8, a8, -1
        beqi    a2, 10, 14f
        movi    a3, 32
        bltu    a2, a3, 12b
        movi    a3, 127
        bltu    a2, a3, 14f
        movi    a2, '.'
14:     call0   putc
        j       12b
15:     call0   crlf
        j       90f
20:     movi    a2, s_wuzy
        call0   puts
90:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 32
        ret

        .align  4
net_bladtxt:                            # a2 = kod < 0: opis błędu
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        movi    a3, -10
        bge     a3, a2, 2f              # -kod HTTP
        neg     a2, a2
        addi    a2, a2, -1
        slli    a2, a2, 2
        movi    a3, net_bt
        add     a3, a3, a2
        l32i    a2, a3, 0
        call0   puts
        j       9f
2:      movi    a2, s_whttp
        call0   puts
        l32i    a2, a1, 4
        neg     a2, a2
        call0   pdec
        call0   crlf
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
w_wget: ENT                             # ( url -- adres n ) n < 0: błąd (-1 brak sieci, -2 DNS, -3 TCP,
        call0   pd_pop                  #  -4 TLS, -5 czas, -6 zajęte, -7 pliki, -8 adres, -kod HTTP)
        call0   net_pobierz
        s32i    a2, a1, 4
        movi    a2, NBODY
        call0   pd_push
        l32i    a2, a1, 4
        j       wpush

        .align  4
w_sh:   ENT                             # ( napis -- ) polecenie powłoki (z tabeli poleceń), np. s" wifi j" sh
        call0   pd_pop
        s32i    a9, a1, 4
        s32i    a10, a1, 8
        movi    a3, cmdtab
1:      l8ui    a4, a3, 0
        beqz    a4, 8f
        mov     a5, a2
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
7:      mov     a9, a5
        l32i    a4, a3, 8
        callx0  a4
        j       9f
8:      movi    a2, s_shnie
        call0   puts
9:      l32i    a9, a1, 4
        l32i    a10, a1, 8
        LEAVE

        .section .rodata
        .align  4
s_shnie:  .asciz "sh: nie ma takiego polecenia\n"
net_bt:   .word s_we1, s_we2, s_we3, s_we4, s_we5, s_we6, s_we7, s_we8, s_we9
tls_oid:  .byte 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01
tls_chs:  .byte 0, 0, 4, 0xC0, 0x2F, 0, 0x9C, 1, 0
tls_di:   .byte 0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01, 0x05, 0x00, 0x04, 0x20
tls_ext:  .byte 0, 0x0A, 0, 4, 0, 2, 0, 0x1D               # grupy: x25519
          .byte 0, 0x0B, 0, 2, 1, 0                     # formaty punktów: nieskompresowany
          .byte 0, 0x0D, 0, 4, 0, 2, 4, 1                # podpisy: rsa_pkcs1_sha256 (sprawdzamy go)
tls_ccs:  .byte 0x14, 3, 3, 0, 1, 1
s_https:  .asciz "https://"
s_http:   .asciz "http://"
s_hget:   .asciz "GET "
s_hhost:  .asciz " HTTP/1.0\r\nHost: "
s_hreszta: .asciz "\r\nUser-Agent: ZIARNO/0.14\r\nAccept: */*\r\nConnection: close\r\n\r\n"
s_w200:   .asciz "HTTP 200, "
s_wbaj:   .asciz " B"
s_wobc:   .asciz " (obcieto: za malo pamieci)"
s_whttp:  .asciz "HTTP "
s_wuzy:   .asciz "wget https://host/sciezka | http://... | wget t (test kryptografii)\n"
s_we1:    .asciz "brak polaczenia (wifi j)\n"
s_we2:    .asciz "DNS: nie znaleziono adresu\n"
s_we3:    .asciz "TCP: serwer nie odpowiada\n"
s_we4:    .asciz "TLS: blad uzgadniania\n"
s_we5:    .asciz "przekroczony czas\n"
s_we6:    .asciz "trwa inne pobieranie\n"
s_we7:    .asciz "przerwane (operacja na plikach)\n"
s_we8:    .asciz "zly adres URL\n"
s_we9:    .asciz "klucz serwera inny niz przypiety (tlspin)\n"

        .section .data
        .align  4
nq_stan:  .word 0                       # 0 wolne, 1 zlecone, 2 w toku, 3 gotowe
nq_wyn:   .word 0
nq_tls:   .word 0
nq_port:  .word 0
nq_dip:   .word 0, 0                    # pamięć DNS: adres, czas (ms)
        .section .bss
        .align  4
nq_host:  .space 64
nq_path:  .space 384
nq_dch:   .space 64                     # pamięć DNS: nazwa
        .text
