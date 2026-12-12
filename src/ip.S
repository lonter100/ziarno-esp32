# ═══ IP nad Wi-Fi (WPA2/CCMP): ramki danych, IPv4, UDP, DHCP ═══
#  Konwencja: call0, a2..a7 niszczone, a8..a11 zachowane.
        .section .t2, "ax"
        .equ IP_UN,     3               # skrzynka odbiorcza UDP: miejsca
        .equ IP_UDMAX,  200             #  danych w miejscu
        .equ IP_USZ,    12+IP_UDMAX     #  [0] długość+1 / 0, [4] IP nadawcy, [8] port źr., [10] port cel., [12] dane

        .align  4
ip_nadaj:                               # treść (LLC...) w wifi_txb+32, a3 = długość, a4 = DA (6 B) -> CCMP, nadaj
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a3, a1, 8
        s32i    a4, a1, 12
        movi    a2, 0x08                # dane do AP: ToDS | Protected
        movi    a3, wifi_grp
        l32i    a3, a3, 0               # BSSID
        call0   wifi_hdr
        movi    a8, wifi_txb
        movi    a3, 0x41
        s8i     a3, a8, 1
        addi    a2, a8, 16              # A3 = adresat
        l32i    a3, a1, 12
        movi    a4, 6
        call0   wpa_cpy
        movi    a2, ip_pn               # PN + 1 (48 b; starsze 16 b pomijamy)
        l32i    a3, a2, 0
        addi    a3, a3, 1
        s32i    a3, a2, 0
        s8i     a3, a8, 24              # nagłówek CCMP: PN0 PN1 0 0x20 PN2 PN3 PN4 PN5
        srli    a4, a3, 8
        s8i     a4, a8, 25
        movi    a4, 0
        s8i     a4, a8, 26
        movi    a4, 0x20
        s8i     a4, a8, 27
        srli    a4, a3, 16
        s8i     a4, a8, 28
        srli    a4, a3, 24
        s8i     a4, a8, 29
        movi    a4, 0
        s8i     a4, a8, 30
        s8i     a4, a8, 31
        movi    a2, wpa_ptk+32
        movi    a3, 0
        call0   aes_klucz
        mov     a2, a8
        movi    a3, 24
        l32i    a4, a1, 8
        call0   ccm_przyg
        addi    a2, a8, 32
        l32i    a3, a1, 8
        movi    a4, 1
        call0   ccm_run
        l32i    a3, a1, 8               # MIC za danymi
        addi    a2, a8, 32
        add     a2, a2, a3
        movi    a3, ccm_t
        movi    a4, 8
        call0   wpa_cpy
        call0   wifi_txa
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 32
        ret

        .align  4
ip_odbierz:                             # a2 = ms -> a2 = treść (LLC...) odszyfrowana / 0, a3 = długość
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        s32i    a2, a1, 12
        l32i    a10, a12, V_TICKS
1:      movi    a2, 0x0C08
        movi    a3, 50
        call0   wifi_czekaj
        beqz    a2, 5f
        mov     a8, a2
        l8ui    a4, a8, 0               # nagłówek 24 / 26 (QoS)
        movi    a5, 24
        bbci    a4, 7, 2f
        movi    a5, 26
2:      s32i    a5, a1, 16
        sub     a4, a3, a5              # długość z sig_len (bez FCS)
        l8ui    a6, a8, 1
        bbci    a6, 6, 4f               # niezaszyfrowana: tylko powtórzone EAPOL 3/4
        movi    a6, 16
        bltu    a4, a6, 5f
        s32i    a4, a1, 20
        mov     a2, a8
        mov     a3, a5
        l8ui    a6, a8, 4
        movi    a5, wpa_ptk+32
        bbci    a6, 0, 3f
        movi    a5, wpa_gtk
3:      call0   ccmp_odszyfruj
        beqz    a2, 5f
        l32i    a5, a1, 16
        add     a2, a8, a5
        addi    a2, a2, 8
        l32i    a3, a1, 20
        addi    a3, a3, -16
        j       9f
4:      add     a3, a8, a5              # EAPOL 3/4 jeszcze raz (zgubione 4/4) -> znów 4/4
        l8ui    a4, a3, 6
        movi    a6, 0x88
        bne     a4, a6, 5f
        l8ui    a4, a3, 14
        bbci    a4, 6, 5f
        addi    a2, a3, 8
        movi    a3, wifi_grp
        l32i    a3, a3, 0
        call0   wpa_msg3
5:      l32i    a2, a12, V_TICKS
        sub     a2, a2, a10
        l32i    a3, a1, 12
        bltu    a2, a3, 1b
        movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 32
        ret

        .align  4
ip_suma:                                # a2 = dane, a3 = bajtów (parzyście) -> a2 = suma kontrolna IP
        movi    a4, 0
        j       ip_suma_od
        .align  4                       # cel call0 z innej sekcji
ip_suma_od:                             # (a4 = suma początkowa, np. pseudo-nagłówek)
1:      beqz    a3, 2f
        l8ui    a5, a2, 0
        l8ui    a6, a2, 1
        slli    a5, a5, 8
        or      a5, a5, a6
        add     a4, a4, a5
        addi    a2, a2, 2
        addi    a3, a3, -2
        j       1b
2:      extui   a5, a4, 16, 16
        extui   a4, a4, 0, 16
        add     a4, a4, a5
        extui   a5, a4, 16, 16
        add     a4, a4, a5
        movi    a5, 0xFFFF
        xor     a2, a4, a5
        extui   a2, a2, 0, 16
        ret

        .align  4
dhcp_wyslij:                            # a2 = typ (1 discover, 3 request)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        movi    a8, wifi_txb+32
        mov     a2, a8                  # zera: LLC 8 + IP 20 + UDP 8 + BOOTP 300
        movi    a3, 336
        movi    a4, 0
1:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
        mov     a2, a8
        movi    a3, ip_llc
        movi    a4, 8
        call0   wpa_cpy
        movi    a3, 0x45                # IP: 0.0.0.0 -> 255.255.255.255, UDP, 328 B
        s8i     a3, a8, 8
        movi    a3, 328 >> 8
        s8i     a3, a8, 10
        movi    a3, 328 & 255
        s8i     a3, a8, 11
        movi    a3, 64
        s8i     a3, a8, 16
        movi    a3, 17
        s8i     a3, a8, 17
        movi    a3, 255
        s8i     a3, a8, 24
        s8i     a3, a8, 25
        s8i     a3, a8, 26
        s8i     a3, a8, 27
        addi    a2, a8, 8
        movi    a3, 20
        call0   ip_suma
        s8i     a2, a8, 19
        srli    a2, a2, 8
        s8i     a2, a8, 18
        movi    a3, 68                  # UDP 68 -> 67, 308 B, bez sumy
        s8i     a3, a8, 29
        movi    a3, 67
        s8i     a3, a8, 31
        movi    a3, 308 >> 8
        s8i     a3, a8, 32
        movi    a3, 308 & 255
        s8i     a3, a8, 33
        movi    a3, 1                   # BOOTP od a8+36: op, htype, hlen, xid, chaddr
        s8i     a3, a8, 36
        s8i     a3, a8, 37
        movi    a3, 6
        s8i     a3, a8, 38
        addi    a2, a8, 40
        movi    a3, ip_xid
        movi    a4, 4
        call0   wpa_cpy
        movi    a3, 0x80                # flaga: odpowiedź rozgłoszeniowo
        s8i     a3, a8, 36+10
        addi    a2, a8, 36+28
        call0   wpa_mymac
        addi    a2, a8, 36+236          # magia + opcje
        movi    a3, ip_mag
        movi    a4, 4
        call0   wpa_cpy
        movi    a3, 53
        s8i     a3, a2, 0
        movi    a3, 1
        s8i     a3, a2, 1
        l32i    a3, a1, 8
        s8i     a3, a2, 2
        addi    a2, a2, 3
        movi    a3, ip_prq              # 55 (prośba o parametry), 12 (nazwa), 61 (id klienta: 01 + MAC)
        movi    a4, 5+8+3
        call0   wpa_cpy
        call0   wpa_mymac
        addi    a2, a2, 6
        l32i    a3, a1, 8
        bnei    a3, 3, 2f
        movi    a3, 50                  # request: żądany adres, serwer
        s8i     a3, a2, 0
        movi    a3, 4
        s8i     a3, a2, 1
        addi    a2, a2, 2
        movi    a3, ip_ja
        movi    a4, 4
        call0   wpa_cpy
        movi    a3, 54
        s8i     a3, a2, 0
        movi    a3, 4
        s8i     a3, a2, 1
        addi    a2, a2, 2
        movi    a3, ip_serw
        movi    a4, 4
        call0   wpa_cpy
2:      movi    a3, 255
        s8i     a3, a2, 0
        addi    a2, a8, 28              # suma UDP: pseudo-nagłówek (0.0.0.0, 255.255.255.255, 17, 308) + segment
        movi    a3, 308
        movi    a4, 0xFFFF+0xFFFF+17+308
        call0   ip_suma_od
        bnez    a2, 3f
        movi    a2, 0xFFFF
3:      s8i     a2, a8, 35
        srli    a2, a2, 8
        s8i     a2, a8, 34
        movi    a3, 336
        movi    a4, ip_bcast
        call0   ip_nadaj
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
dhcp_odp:                               # a2 = treść (LLC), a3 = długość -> a2 = typ DHCP (2 offer, 5 ack, 6 nak) / 0
        addi    a1, a1, -16              #  zapisuje ip_ja, ip_serw, ip_maska, ip_brama
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        mov     a8, a2
        add     a9, a2, a3              # koniec
        l8ui    a4, a8, 6               # LLC: 08 00 (IPv4)
        l8ui    a5, a8, 7
        bnei    a4, 8, 8f
        bnez    a5, 8f
        l8ui    a4, a8, 17              # UDP
        movi    a5, 17
        bne     a4, a5, 8f
        l8ui    a4, a8, 8
        extui   a4, a4, 0, 4
        slli    a4, a4, 2
        addi    a2, a8, 8
        add     a2, a2, a4              # UDP
        l8ui    a4, a2, 3
        movi    a5, 68
        bne     a4, a5, 8f
        addi    a8, a2, 8               # BOOTP
        l8ui    a4, a8, 0
        bnei    a4, 2, 8f
        movi    a3, ip_xid              # xid nasz?
        movi    a6, 0
21:     add     a4, a8, a6
        l8ui    a4, a4, 4
        add     a5, a3, a6
        l8ui    a5, a5, 0
        bne     a4, a5, 8f
        addi    a6, a6, 1
        bnei    a6, 4, 21b
        movi    a2, ip_ja               # yiaddr
        addi    a3, a8, 16
        movi    a4, 4
        call0   wpa_cpy
        addi    a8, a8, 240             # opcje
        movi    a7, 0                   # typ
1:      addi    a4, a8, 2
        bgeu    a4, a9, 7f
        l8ui    a4, a8, 0
        movi    a5, 255
        beq     a4, a5, 7f
        bnez    a4, 2f
        addi    a8, a8, 1               # wypełnienie
        j       1b
2:      l8ui    a5, a8, 1
        addi    a3, a8, 2
        movi    a6, 53
        bne     a4, a6, 3f
        l8ui    a7, a3, 0
3:      movi    a2, ip_serw
        movi    a6, 54
        beq     a4, a6, 4f
        movi    a2, ip_maska
        beqi    a4, 1, 4f
        movi    a2, ip_brama
        beqi    a4, 3, 4f
        movi    a2, ip_dns              # pierwszy serwer DNS
        beqi    a4, 6, 4f
        j       5f
4:      movi    a4, 4
        s32i    a5, a1, 12
        call0   wpa_cpy
        l32i    a5, a1, 12
5:      addi    a8, a8, 2
        add     a8, a8, a5
        j       1b
7:      mov     a2, a7
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
arp_pytaj:                              # a2 = adres IPv4 (4 B), nasz adres z ip_ja (0 = sonda)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        movi    a8, wifi_txb+32
        mov     a2, a8
        movi    a3, ip_llc
        movi    a4, 6
        call0   wpa_cpy
        movi    a3, ip_arph             # 08 06, sprzęt 1, IPv4, 6, 4, zapytanie
        movi    a4, 10
        call0   wpa_cpy
        call0   wpa_mymac
        addi    a2, a2, 6
        movi    a3, ip_ja
        movi    a4, 4
        call0   wpa_cpy
        movi    a3, 0
        movi    a4, 6
1:      s8i     a3, a2, 0
        addi    a2, a2, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        l32i    a3, a1, 8
        movi    a4, 4
        call0   wpa_cpy
        movi    a3, 8+28
        movi    a4, ip_bcast
        call0   ip_nadaj
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
ip_r4:                                  # a2, a3 = 4 B -> a2 = 1 gdy równe (niszczy a4..a6)
        movi    a4, 4
1:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 2f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a2, 1
        ret
2:      movi    a2, 0
        ret

        .align  4
ip_obsluz:                              # a2 = treść (LLC...), a3 = długość: ARP, ping, UDP (zadanie sieci)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        mov     a8, a2
        mov     a9, a3
        movi    a2, ip_da               # adresat odpowiedzi = SA (A3 ramki od AP)
        movi    a3, wifi_mbx+4+16
        movi    a4, 6
        call0   wpa_cpy
        l8ui    a4, a8, 6
        movi    a5, 0x88                # EAPOL (odnowienie klucza grupowego)
        bne     a4, a5, 60f
        l8ui    a4, a8, 7
        movi    a5, 0x8E
        bne     a4, a5, 1f
        addi    a2, a8, 8
        call0   wpa_grupa
        j       1f
60:     bnei    a4, 8, 1f
        l8ui    a4, a8, 7
        beqz    a4, 20f
        bnei    a4, 6, 1f
# ARP: zapytanie o nasz adres?
        movi    a3, 36
        bltu    a9, a3, 1f
        l8ui    a4, a8, 15
        beqi    a4, 2, 45f              # odpowiedź: do tablicy ARP
        bnei    a4, 1, 1f
        addi    a2, a8, 32
        movi    a3, ip_ja
        call0   ip_r4
        beqz    a2, 1f
        movi    a2, ip_da
        addi    a3, a8, 16              # sha
        movi    a4, 6
        call0   wpa_cpy
        movi    a10, wifi_txb+32
        mov     a2, a10
        movi    a3, ip_llc
        movi    a4, 6
        call0   wpa_cpy
        movi    a3, ip_arph
        movi    a4, 10
        call0   wpa_cpy
        movi    a4, 2                   # odpowiedź
        s8i     a4, a10, 15
        call0   wpa_mymac
        addi    a2, a2, 6
        movi    a3, ip_ja
        movi    a4, 4
        call0   wpa_cpy
        addi    a3, a8, 16              # tha, tpa = pytający
        movi    a4, 10
        call0   wpa_cpy
        movi    a3, 36
        j       30f
# IPv4: ICMP echo do nas?
20:     l8ui    a4, a8, 8
        extui   a5, a4, 4, 4
        bnei    a5, 4, 1f
        extui   a10, a4, 0, 4
        slli    a10, a10, 2             # a10 = długość nagłówka IP
        l8ui    a4, a8, 10              # długość całkowita
        l8ui    a5, a8, 11
        slli    a4, a4, 8
        or      a7, a4, a5
        addi    a4, a7, 8
        bltu    a9, a4, 1f
        movi    a4, 1500
        bltu    a4, a7, 1f
        addi    a4, a10, 8
        bltu    a7, a4, 1f
        l8ui    a4, a8, 17
        movi    a5, 17
        beq     a4, a5, 50f             # UDP
        bnei    a4, 6, 61f              # TCP -> net.S
        mov     a2, a8
        mov     a3, a10
        mov     a4, a7
        call0   tcp_odb
        j       1f
61:     l8ui    a4, a8, 17
        bnei    a4, 1, 1f               # ICMP
        add     a4, a8, a10
        l8ui    a4, a4, 8
        bnei    a4, 8, 1f               # echo request
        s32i    a7, a1, 20
        addi    a2, a8, 24
        movi    a3, ip_ja
        call0   ip_r4
        beqz    a2, 1f
        movi    a2, wifi_txb+32         # kopia, zamiana adresów, typ 0, sumy od nowa
        mov     a3, a8
        l32i    a4, a1, 20
        addi    a4, a4, 8
        call0   wpa_cpy
        movi    a4, 0                   # wypełnienie do parzystej długości
        s8i     a4, a2, 0
        movi    a8, wifi_txb+32
        addi    a2, a8, 24              # dst = dawny src
        addi    a3, a8, 20
        movi    a4, 4
        call0   wpa_cpy
        addi    a2, a8, 20              # src = my
        movi    a3, ip_ja
        movi    a4, 4
        call0   wpa_cpy
        movi    a4, 64
        s8i     a4, a8, 16              # TTL
        movi    a4, 0
        s8i     a4, a8, 18
        s8i     a4, a8, 19
        add     a6, a8, a10
        s8i     a4, a6, 8               # typ 0
        s8i     a4, a6, 10
        s8i     a4, a6, 11
        addi    a2, a8, 8
        mov     a3, a10
        call0   ip_suma
        s8i     a2, a8, 19
        srli    a2, a2, 8
        s8i     a2, a8, 18
        add     a2, a8, a10
        addi    a2, a2, 8
        l32i    a3, a1, 20
        sub     a3, a3, a10
        addi    a3, a3, 1
        srli    a3, a3, 1
        slli    a3, a3, 1
        call0   ip_suma
        add     a6, a8, a10
        s8i     a2, a6, 11
        srli    a2, a2, 8
        s8i     a2, a6, 10
        l32i    a3, a1, 20
        addi    a3, a3, 8
30:     movi    a4, ip_da
        call0   ip_nadaj
        j       1f
45:     addi    a2, a8, 22              # spa, sha
        addi    a3, a8, 16
        call0   ip_arp_dodaj
        j       1f
50:     s32i    a7, a1, 20              # UDP: do nas (albo rozgłoszeniowy) -> skrzynka odbiorcza
        add     a2, a8, a10             # odpowiedź DNS (port 4053) -> net.S
        l8ui    a3, a2, 8+2
        l8ui    a4, a2, 8+3
        slli    a3, a3, 8
        or      a3, a3, a4
        movi    a4, DNSPORT
        bne     a3, a4, 55f
        addi    a2, a2, 8
        sub     a3, a7, a10
        call0   dns_odb
        j       1f
55:     addi    a2, a8, 24
        movi    a3, ip_ja
        call0   ip_r4
        bnez    a2, 51f
        addi    a2, a8, 24
        movi    a3, ip_bcast
        call0   ip_r4
        beqz    a2, 1f
51:     movi    a11, ip_uin             # wolne miejsce?
        movi    a4, IP_UN
52:     l32i    a5, a11, 0
        beqz    a5, 53f
        movi    a5, IP_USZ
        add     a11, a11, a5
        addi    a4, a4, -1
        bnez    a4, 52b
        movi    a2, ip_ugin             # pełno: zgubiony
        l32i    a3, a2, 0
        addi    a3, a3, 1
        s32i    a3, a2, 0
        j       1f
53:     l32i    a7, a1, 20              # dane UDP = długość IP - nagłówek IP - 8
        sub     a7, a7, a10
        addi    a7, a7, -8
        add     a10, a8, a10
        addi    a10, a10, 8             # a10 = nagłówek UDP
        bgez    a7, 54f
        movi    a7, 0
54:     movi    a4, IP_UDMAX
        minu    a7, a7, a4
        addi    a2, a11, 4              # nadawca IP
        addi    a3, a8, 20
        movi    a4, 4
        call0   wpa_cpy
        mov     a3, a10                 # porty: źródło, cel
        movi    a4, 4
        call0   wpa_cpy
        addi    a2, a11, 12
        addi    a3, a10, 8
        mov     a4, a7
        call0   wpa_cpy
        addi    a7, a7, 1
        memw
        s32i    a7, a11, 0              # na końcu: zajęte (długość + 1)
1:
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret


        .align  4
ip_arp_dodaj:                           # a2 = IP (4 B), a3 = MAC (6 B) -> tablica ARP (4 wpisy po 12 B)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        mov     a8, a2
        mov     a9, a3
        call0   ip_arp_szukaj           # jest? nadpisz MAC
        bnez    a2, 1f
        movi    a3, ip_arpi             # nie: następny po kolei
        l32i    a4, a3, 0
        addi    a5, a4, 1
        extui   a5, a5, 0, 2
        s32i    a5, a3, 0
        movi    a2, 12
        mull    a2, a2, a4
        movi    a3, ip_arpt
        add     a2, a2, a3
        mov     a3, a8
        movi    a4, 4
        call0   wpa_cpy                 # a2 = miejsce na MAC
1:      mov     a3, a9
        movi    a4, 6
        call0   wpa_cpy
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
ip_arp_szukaj:                          # a2 = IP (4 B) -> a2 = MAC (6 B) / 0 gdy brak
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a2, a1, 12
        movi    a8, ip_arpt
        movi    a9, 4
1:      l32i    a2, a1, 12
        mov     a3, a8
        call0   ip_r4
        bnez    a2, 2f
        addi    a8, a8, 12
        addi    a9, a9, -1
        bnez    a9, 1b
        movi    a2, 0
        j       3f
2:      addi    a2, a8, 4
3:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
ip_start:                               # po DHCP: zadanie sieci w tle -> a2 = 1 / 0 (brak zadania)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a2, ip_uout
        movi    a3, 0
        s32i    a3, a2, 0
        movi    a2, ip_uin              # skrzynka odbiorcza pusta (.bss nie jest zerowane)
        movi    a4, IP_UN
        movi    a5, IP_USZ
0:      s32i    a3, a2, 0
        add     a2, a2, a5
        addi    a4, a4, -1
        bnez    a4, 0b
        movi    a2, ip_ugin
        s32i    a3, a2, 0
        movi    a2, wpa_gnum
        s32i    a3, a2, 0
        movi    a2, ip_arpt             # tablica ARP pusta (0.0.0.0)
        movi    a4, 48
1:      addi    a4, a4, -4
        add     a5, a2, a4
        s32i    a3, a5, 0
        bnez    a4, 1b
        movi    a2, ip_stan
        movi    a3, 1
        s32i    a3, a2, 0
        movi    a2, ip_zadanie
        movi    a3, s_ipzad
        movi    a4, 0
        call0   spawn
        addi    a3, a2, 1
        movi    a2, 1
        bnez    a3, 2f
        movi    a2, ip_stan
        movi    a3, 0
        s32i    a3, a2, 0
        movi    a2, 0
2:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
ip_stop:                                # zatrzymaj zadanie sieci (do 2 s)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        movi    a2, ip_stan
        l32i    a3, a2, 0
        beqz    a3, 9f
        bnei    a3, 3, 1f               # już stoi (AP rozłączył)
        movi    a3, 0
        s32i    a3, a2, 0
        j       9f
1:      movi    a3, 2
        s32i    a3, a2, 0
        memw
        movi    a8, 200
2:      movi    a2, 10
        call0   sleep
        movi    a2, ip_stan
        l32i    a3, a2, 0
        beqz    a3, 9f
        addi    a8, a8, -1
        bnez    a8, 2b
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
ip_zadanie:                             # zadanie "siec": cały ruch radia po dołączeniu
        movi    a2, ip_stan
        l32i    a2, a2, 0
        bnei    a2, 1, 8f               # wifi 0
        movi    a2, wifi_rozl
        l32i    a2, a2, 0
        bnez    a2, 8f
        call0   ip_wyjdz
        call0   net_krok
        movi    a2, 20
        call0   ip_odbierz
        beqz    a2, ip_zadanie
        call0   ip_obsluz
        j       ip_zadanie
8:      call0   wifi_rxoff
        movi    a2, wifi_grp
        movi    a3, 0
        s32i    a3, a2, 0
        movi    a2, wifi_rozl
        l32i    a3, a2, 0
        movi    a4, 0
        beqz    a3, 9f
        movi    a4, 3                   # rozłączeni przez AP: stan zostaje do wifi 0
9:      movi    a2, ip_stan
        l32i    a3, a2, 0
        bnei    a3, 2, 10f
        movi    a4, 0
10:     s32i    a4, a2, 0
        memw
        j       task_exit               # (a0 zadania i tak wskazuje task_exit)

        .align  4
ip_wyjdz:                               # skrzynka nadawcza UDP (z powłoki) -> ARP -> nadaj
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        movi    a8, ip_uout
        l32i    a2, a8, 0
        bnei    a2, 1, 9f
        movi    a9, ip_bcast            # następny skok: rozgłoszenie / ta sama sieć / brama
        l32i    a2, a8, 4
        addi    a3, a2, 1
        beqz    a3, 3f
        movi    a3, ip_ja
        l32i    a3, a3, 0
        xor     a3, a3, a2
        movi    a4, ip_maska
        l32i    a4, a4, 0
        and     a3, a3, a4
        addi    a2, a8, 4
        beqz    a3, 1f
        movi    a2, ip_brama
1:      s32i    a2, a1, 12
        call0   ip_arp_szukaj
        mov     a9, a2
        bnez    a9, 3f
        l32i    a2, a12, V_TICKS        # brak MAC: zapytanie ARP co 0,5 s, do 6 razy
        l32i    a3, a8, 16
        sub     a3, a2, a3
        movi    a4, 500
        bltu    a3, a4, 9f
        s32i    a2, a8, 16
        l32i    a3, a8, 20
        addi    a3, a3, 1
        s32i    a3, a8, 20
        bltui   a3, 7, 2f
        movi    a3, 3                   # błąd: nikt nie odpowiada
        s32i    a3, a8, 0
        j       9f
2:      l32i    a2, a1, 12
        call0   arp_pytaj
        j       9f
3:      movi    a2, wifi_txb+32         # LLC, IP, UDP, dane
        movi    a3, ip_llc
        movi    a4, 8
        call0   wpa_cpy
        movi    a3, 0x45
        s8i     a3, a2, 0
        movi    a3, 0
        s8i     a3, a2, 1
        l32i    a4, a8, 12
        addi    a4, a4, 28
        srli    a5, a4, 8
        s8i     a5, a2, 2
        s8i     a4, a2, 3
        movi    a5, ip_idn
        l32i    a4, a5, 0
        addi    a4, a4, 1
        s32i    a4, a5, 0
        srli    a5, a4, 8
        s8i     a5, a2, 4
        s8i     a4, a2, 5
        s8i     a3, a2, 6
        s8i     a3, a2, 7
        movi    a4, 64
        s8i     a4, a2, 8
        movi    a4, 17
        s8i     a4, a2, 9
        s8i     a3, a2, 10
        s8i     a3, a2, 11
        addi    a2, a2, 12
        movi    a3, ip_ja
        movi    a4, 4
        call0   wpa_cpy
        addi    a3, a8, 4
        movi    a4, 4
        call0   wpa_cpy
        addi    a3, a8, 8               # porty: źródło, cel (gotowe w ip_uout)
        movi    a4, 4
        call0   wpa_cpy
        l32i    a4, a8, 12
        addi    a4, a4, 8
        srli    a5, a4, 8
        s8i     a5, a2, 0
        s8i     a4, a2, 1
        movi    a3, 0                   # suma UDP 0 = brak (IPv4 pozwala)
        s8i     a3, a2, 2
        s8i     a3, a2, 3
        addi    a2, a2, 4
        addi    a3, a8, 24
        l32i    a4, a8, 12
        call0   wpa_cpy
        movi    a2, wifi_txb+32+8       # suma nagłówka IP
        movi    a3, 20
        call0   ip_suma
        movi    a3, wifi_txb+32+8
        s8i     a2, a3, 11
        srli    a2, a2, 8
        s8i     a2, a3, 10
        l32i    a3, a8, 12
        addi    a3, a3, 8+20+8
        mov     a4, a9
        call0   ip_nadaj
        movi    a2, 2
        s32i    a2, a8, 0               # wysłane
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
ip_liczba:                              # a9 = tekst -> a2 = liczba dziesiętna (0..65535), a3 = cyfr
        movi    a2, 0
        movi    a3, 0
1:      l8ui    a4, a9, 0
        addi    a4, a4, -'0'
        bgeui   a4, 10, 2f
        movi    a5, 10
        mull    a2, a2, a5
        add     a2, a2, a4
        addi    a9, a9, 1
        addi    a3, a3, 1
        j       1b
2:      ret

        .align  4
udp_slij:                               # ip_uout gotowe ([4] IP, [8] porty, [12] długość, [24] dane):
        addi    a1, a1, -16              #  zadanie sieci wysyła -> a2 = 0 ok, 1 brak połączenia, 2 ARP, 3 zajęte
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a8, ip_uout
        movi    a2, ip_stan
        l32i    a2, a2, 0
        bnei    a2, 1, 7f
        movi    a2, 0
        s32i    a2, a8, 16              # czas ostatniego ARP
        s32i    a2, a8, 20
        movi    a2, 1
        memw
        s32i    a2, a8, 0               # zadanie sieci wyśle
        movi    a10, 300                # czekaj do 3 s
5:      movi    a2, 10
        call0   sleep
        l32i    a2, a8, 0
        bnei    a2, 1, 6f
        addi    a10, a10, -1
        bnez    a10, 5b
6:      movi    a3, 0
        s32i    a3, a8, 0               # skrzynka wolna
        movi    a3, 2
        beqi    a2, 2, 8f
        mov     a2, a3
        j       9f
7:      movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
udp_wez:                                # a2 = bufor -> a2 = długość / -1; nadawca w ip_uod (IP, port)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        mov     a3, a2
        movi    a8, ip_uin
        movi    a10, IP_UN
1:      l32i    a4, a8, 0
        bnez    a4, 2f
        movi    a2, IP_USZ
        add     a8, a8, a2
        addi    a10, a10, -1
        bnez    a10, 1b
        movi    a2, -1
        j       9f
2:      addi    a10, a4, -1             # długość
        mov     a2, a3
        addi    a3, a8, 12
        mov     a4, a10
        call0   wpa_cpy
        movi    a2, ip_uod
        addi    a3, a8, 4
        movi    a4, 4
        call0   wpa_cpy
        l8ui    a3, a8, 8
        l8ui    a4, a8, 9
        slli    a3, a3, 8
        or      a3, a3, a4
        movi    a2, ip_uod
        s32i    a3, a2, 4
        movi    a2, 0
        memw
        s32i    a2, a8, 0               # miejsce wolne
        mov     a2, a10
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 16
        ret

# ─── słowa PĘD ───
        .align  4
w_ip:   ENT                             # ( a b c d -- adres ) a.b.c.d jako liczba (bajty w kolejności pamięci)
        call0   pd_pop2
        slli    a3, a3, 24
        slli    a2, a2, 16
        or      a3, a3, a2
        s32i    a3, a1, 4
        call0   pd_pop2
        slli    a3, a3, 8
        or      a2, a2, a3
        l32i    a3, a1, 4
        or      a2, a2, a3
        j       wpush
        .align  4
w_ipdot: ENT                            # ( adres -- ) a.b.c.d
        call0   pd_pop
        s32i    a2, a1, 4
        addi    a2, a1, 4
        call0   ip_pisz
        LEAVE
        .align  4
w_myip: ENT                             # ( -- adres ) 0 = brak połączenia
        movi    a2, ip_stan
        l32i    a2, a2, 0
        beqz    a2, 1f
        movi    a2, ip_ja
        l32i    a2, a2, 0
1:      j       wpush
        .align  4
w_udps: ENT                             # ( bufor n adres port -- wynik ) 0 ok, 1 brak połączenia, 2 ARP, 3 zajęte
        s32i    a8, a1, 4
        movi    a8, ip_uout
        l32i    a2, a8, 0
        movi    a3, 3
        beqi    a2, 1, 8f
        call0   pd_pop2                 # a2 = adres, a3 = port
        s32i    a2, a8, 4
        s8i     a3, a8, 11
        srli    a3, a3, 8
        s8i     a3, a8, 10
        movi    a3, ip_uport
        l8ui    a4, a3, 0
        s8i     a4, a8, 8
        l8ui    a4, a3, 1
        s8i     a4, a8, 9
        call0   pd_pop2                 # a2 = bufor, a3 = n
        movi    a4, IP_UDMAX
        minu    a4, a3, a4
        s32i    a4, a8, 12
        mov     a3, a2
        addi    a2, a8, 24
        call0   wpa_cpy
        call0   udp_slij
        mov     a3, a2
8:      mov     a2, a3
        l32i    a8, a1, 4
        j       wpush
        .align  4
w_udpr: ENT                             # ( bufor -- n ) -1 = nic nie przyszło
        call0   pd_pop
        call0   udp_wez
        j       wpush
        .align  4
w_udpod: ENT                            # ( -- adres port ) nadawca ostatniego z udp<
        movi    a2, ip_uod
        l32i    a2, a2, 0
        call0   pd_push
        movi    a2, ip_uod
        l32i    a2, a2, 4
        j       wpush

        .align  4
cmd_udp:                                # udp — odebrane; udp a.b.c.d PORT tekst — wyślij
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        call0   skipsp
        movi    a3, 33
        bltu    a2, a3, 20f
        movi    a8, ip_uout
        l32i    a3, a8, 0
        beqi    a3, 1, 18f              # poprzedni jeszcze nie wyszedł
        movi    a10, 0                  # adres: 4 liczby z kropkami
1:      call0   ip_liczba
        beqz    a3, 19f
        movi    a3, 256
        bgeu    a2, a3, 19f
        add     a3, a8, a10
        s8i     a2, a3, 4
        addi    a10, a10, 1
        beqi    a10, 4, 2f
        l8ui    a2, a9, 0
        movi    a3, '.'
        bne     a2, a3, 19f
        addi    a9, a9, 1
        j       1b
2:      call0   skipsp
        call0   ip_liczba               # port
        beqz    a3, 19f
        movi    a3, ip_uport            # port źródłowy (odpowiedzi tu trafiają)
        l8ui    a4, a3, 0
        s8i     a4, a8, 8
        l8ui    a4, a3, 1
        s8i     a4, a8, 9
        s8i     a2, a8, 11
        srli    a2, a2, 8
        s8i     a2, a8, 10
        call0   skipsp
        movi    a10, 0                  # tekst do końca linii
3:      l8ui    a2, a9, 0
        movi    a3, 32
        bltu    a2, a3, 4f
        movi    a3, IP_UDMAX
        bgeu    a10, a3, 4f
        add     a3, a8, a10
        s8i     a2, a3, 24
        addi    a9, a9, 1
        addi    a10, a10, 1
        j       3b
4:      s32i    a10, a8, 12
        call0   udp_slij
        movi    a3, s_uok
        beqz    a2, 17f
        movi    a3, s_ubrak
        beqi    a2, 1, 17f
        movi    a3, s_uarp
        beqi    a2, 2, 17f
        movi    a3, s_uzaj
17:     mov     a2, a3
        call0   puts
        j       90f
18:     movi    a2, s_uzaj
        call0   puts
        j       90f
19:     movi    a2, s_uuzy
        call0   puts
        j       90f
20:     movi    a8, ip_uin              # odebrane: a.b.c.d:port>port tekst
        movi    a10, IP_UN
        movi    a2, 0
        s32i    a2, a1, 16
21:     l32i    a2, a8, 0
        beqz    a2, 25f
        s32i    a2, a1, 16
        addi    a2, a8, 4
        call0   ip_pisz
        movi    a2, ':'
        call0   putc
        l8ui    a2, a8, 8
        l8ui    a3, a8, 9
        slli    a2, a2, 8
        or      a2, a2, a3
        call0   pdec
        movi    a2, '>'
        call0   putc
        l8ui    a2, a8, 10
        l8ui    a3, a8, 11
        slli    a2, a2, 8
        or      a2, a2, a3
        call0   pdec
        movi    a2, ' '
        call0   putc
        movi    a3, 0
22:     l32i    a2, a8, 0
        addi    a2, a2, -1
        bgeu    a3, a2, 24f
        add     a2, a8, a3
        l8ui    a2, a2, 12
        s32i    a3, a1, 20
        movi    a3, 32                  # niedrukowalne -> .
        bltu    a2, a3, 23f
        movi    a3, 127
        bltu    a2, a3, 26f
23:     movi    a2, '.'
26:     call0   putc
        l32i    a3, a1, 20
        addi    a3, a3, 1
        j       22b
24:     call0   crlf
        movi    a2, 0
        memw
        s32i    a2, a8, 0               # miejsce wolne
25:     movi    a2, IP_USZ
        add     a8, a8, a2
        addi    a10, a10, -1
        bnez    a10, 21b
        l32i    a2, a1, 16
        bnez    a2, 90f
        movi    a2, s_unic
        call0   puts
90:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 32
        ret

        .align  4
ip_pisz:                                # a2 = adres IPv4 (4 B): a.b.c.d
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        mov     a8, a2
        movi    a10, 0
1:      add     a2, a8, a10
        l8ui    a2, a2, 0
        call0   pdec
        addi    a10, a10, 1
        beqi    a10, 4, 2f
        movi    a2, '.'
        call0   putc
        j       1b
2:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
dhcp:                                   # (po WPA2) discover/offer/request/ack -> a2 = 1 adres jest
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        movi    a2, ip_xid              # xid z generatora
        movi    a3, 0x3FF75144
        l32i    a3, a3, 0
        s32i    a3, a2, 0
        movi    a2, 300                 # router instaluje klucze po 4/4: pierwszy discover
        call0   sleep                   #  wysłany od razu ginie
        movi    a8, 4                   # do 4 prób całości
1:      movi    a2, 1
        call0   dhcp_wyslij
        l32i    a10, a12, V_TICKS
2:      movi    a2, 300
        call0   ip_odbierz
        beqz    a2, 3f
        call0   dhcp_odp
        bnei    a2, 2, 3f
        movi    a2, 3                   # offer -> request
        call0   dhcp_wyslij
4:      movi    a2, 1000
        call0   ip_odbierz
        beqz    a2, 6f
        call0   dhcp_odp
        beqi    a2, 5, 7f
        bnei    a2, 6, 4b               # nak: od nowa
        j       6f
3:      l32i    a2, a12, V_TICKS
        sub     a2, a2, a10
        movi    a3, 2500
        bltu    a2, a3, 2b
6:      addi    a8, a8, -1
        bnez    a8, 1b
        movi    a2, 0
        j       9f
7:      movi    a2, 1
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 16
        ret

        .section .rodata
ip_llc:   .byte 0xAA, 0xAA, 3, 0, 0, 0, 0x08, 0x00
ip_mag:   .byte 99, 130, 83, 99
ip_prq:   .byte 55, 3, 1, 3, 6          # prośba: maska, brama, DNS
          .byte 12, 6, 'z', 'i', 'a', 'r', 'n', 'o'
          .byte 61, 7, 1
ip_bcast: .byte 255, 255, 255, 255, 255, 255
ip_arph:  .byte 0x08, 0x06, 0, 1, 0x08, 0, 6, 4, 0, 1
ip_uport: .byte 0x0F, 0xA0              # port źródłowy 4000
s_ipzad:  .asciz "siec"
s_ubrak:  .asciz "brak polaczenia (wifi j)\n"
s_uok:    .asciz "wyslano\n"
s_uarp:   .asciz "adresat nie odpowiada (ARP)\n"
s_uzaj:   .asciz "poprzedni pakiet jeszcze czeka\n"
s_uuzy:   .asciz "udp a.b.c.d PORT tekst\n"
s_unic:   .asciz "brak danych\n"

        .section .data
        .align  4
ip_pn:    .word 0
ip_xid:   .word 0
ip_ja:    .word 0
ip_serw:  .word 0
ip_maska: .word 0
ip_brama: .word 0
ip_dns:   .word 0
ip_da:    .byte 0, 0, 0, 0, 0, 0, 0, 0
ip_stan:  .word 0                       # 0 brak, 1 zadanie sieci działa, 2 zatrzymaj, 3 AP rozłączył
ip_idn:   .word 0
ip_arpi:  .word 0
ip_ugin:  .word 0                       # zgubione UDP (pełna skrzynka)
ip_uod:   .word 0, 0                    # nadawca ostatniego udp<: IP, port
        .section .t2, "ax"
        .section .bss
        .align  4
ip_arpt:  .space  48                    # tablica ARP: 4 x (IP 4, MAC 6, 2)
ip_uout:  .space  24+IP_UDMAX           # do wysłania: [0] stan (1 czeka, 2 wysłane, 3 błąd), [4] IP,
                                        #  [8] port źr., [10] port cel., [12] długość, [16] czas ARP, [20] prób, [24] dane
ip_uin:   .space  IP_UN*IP_USZ
        .section .t2, "ax"
