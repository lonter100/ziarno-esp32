# ═══ WPA2: SHA-1, HMAC-SHA1, PBKDF2, PRF (802.11i) — czysty asembler ═══
#  Konwencja: call0, a2..a7 niszczone, a8..a11 zachowane. a12..a15 (globalne) nietknięte.
        .section .t2, "ax"

        .align  4
sha1_init:                              # a2 = stan (5 słów)
        movi    a3, sha_iv
        movi    a4, 5
1:      l32i    a5, a3, 0
        s32i    a5, a2, 0
        addi    a3, a3, 4
        addi    a2, a2, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        ret

        .align  4
sha1_blk:                               # a2 = stan, a3 = blok 64 B
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        s32i    a2, a1, 20
        movi    a9, sha_w               # W[0..15] = słowa big-endian
        movi    a10, 16
1:      l8ui    a4, a3, 0
        l8ui    a5, a3, 1
        l8ui    a6, a3, 2
        l8ui    a7, a3, 3
        slli    a4, a4, 24
        slli    a5, a5, 16
        slli    a6, a6, 8
        or      a4, a4, a5
        or      a4, a4, a6
        or      a4, a4, a7
        s32i    a4, a9, 0
        addi    a9, a9, 4
        addi    a3, a3, 4
        addi    a10, a10, -1
        bnez    a10, 1b
        movi    a9, sha_w               # W[i] = rol1(W[i-3]^W[i-8]^W[i-14]^W[i-16]); a9 = &W[i-16]
        movi    a10, 64
        ssai    31
2:      l32i    a4, a9, 52
        l32i    a5, a9, 32
        xor     a4, a4, a5
        l32i    a5, a9, 8
        xor     a4, a4, a5
        l32i    a5, a9, 0
        xor     a4, a4, a5
        src     a4, a4, a4
        s32i    a4, a9, 64
        addi    a9, a9, 4
        addi    a10, a10, -1
        bnez    a10, 2b
        l32i    a8, a1, 20
        l32i    a2, a8, 0               # A..E = a2..a6
        l32i    a3, a8, 4
        l32i    a4, a8, 8
        l32i    a5, a8, 12
        l32i    a6, a8, 16
        movi    a9, sha_w
        movi    a10, 0
3:      movi    a11, 20
        bltu    a10, a11, 4f
        movi    a11, 40
        bltu    a10, a11, 5f
        movi    a11, 60
        bltu    a10, a11, 6f
        xor     a7, a3, a4              # 60..79
        xor     a7, a7, a5
        movi    a8, 0xCA62C1D6
        j       7f
4:      xor     a7, a4, a5              # 0..19: D ^ (B & (C ^ D))
        and     a7, a7, a3
        xor     a7, a7, a5
        movi    a8, 0x5A827999
        j       7f
5:      xor     a7, a3, a4              # 20..39
        xor     a7, a7, a5
        movi    a8, 0x6ED9EBA1
        j       7f
6:      or      a7, a3, a4              # 40..59: (B & C) | (D & (B | C))
        and     a7, a7, a5
        and     a11, a3, a4
        or      a7, a7, a11
        movi    a8, 0x8F1BBCDC
7:      add     a7, a7, a8
        add     a7, a7, a6
        l32i    a8, a9, 0
        add     a7, a7, a8
        ssai    27
        src     a8, a2, a2              # rol5(A)
        add     a7, a7, a8
        mov     a6, a5
        mov     a5, a4
        ssai    2
        src     a4, a3, a3              # rol30(B)
        mov     a3, a2
        mov     a2, a7
        addi    a9, a9, 4
        addi    a10, a10, 1
        movi    a11, 80
        bltu    a10, a11, 3b
        l32i    a8, a1, 20
        l32i    a7, a8, 0
        add     a7, a7, a2
        s32i    a7, a8, 0
        l32i    a7, a8, 4
        add     a7, a7, a3
        s32i    a7, a8, 4
        l32i    a7, a8, 8
        add     a7, a7, a4
        s32i    a7, a8, 8
        l32i    a7, a8, 12
        add     a7, a7, a5
        s32i    a7, a8, 12
        l32i    a7, a8, 16
        add     a7, a7, a6
        s32i    a7, a8, 16
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
sha1_end:                               # a2 = stan, a3 = dane, a4 = długość, a5 = bajtów wcześniej (bloki)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        mov     a8, a2
        mov     a9, a3
        mov     a10, a4
        add     a11, a5, a4
        slli    a11, a11, 3             # długość w bitach
1:      movi    a2, 64
        bltu    a10, a2, 2f
        mov     a2, a8
        mov     a3, a9
        call0   sha1_blk
        addi    a9, a9, 64
        addi    a10, a10, -64
        j       1b
2:      movi    a2, sha_pad             # reszta + 0x80 + zera + długość
        movi    a3, 128
        movi    a4, 0
3:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 3b
        movi    a2, sha_pad
        mov     a3, a9
        mov     a4, a10
        call0   wpa_cpy
        movi    a3, 0x80
        s8i     a3, a2, 0
        movi    a2, sha_pad+60
        movi    a3, 56
        bltu    a10, a3, 4f
        movi    a2, sha_pad+124
4:      srli    a3, a11, 24
        s8i     a3, a2, 0
        srli    a3, a11, 16
        s8i     a3, a2, 1
        srli    a3, a11, 8
        s8i     a3, a2, 2
        s8i     a11, a2, 3
        mov     a2, a8
        movi    a3, sha_pad
        call0   sha1_blk
        movi    a3, 56
        bltu    a10, a3, 5f
        mov     a2, a8
        movi    a3, sha_pad+64
        call0   sha1_blk
5:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
sha1_out:                               # a2 = stan, a3 = wynik 20 B (big-endian)
        movi    a4, 5
1:      l32i    a5, a2, 0
        srli    a6, a5, 24
        s8i     a6, a3, 0
        srli    a6, a5, 16
        s8i     a6, a3, 1
        srli    a6, a5, 8
        s8i     a6, a3, 2
        s8i     a5, a3, 3
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        ret

        .align  4
wpa_cpy:                                # a2 = cel, a3 = źródło, a4 = n -> a2 = cel + n (niszczy a5)
        beqz    a4, 2f
1:      l8ui    a5, a3, 0
        s8i     a5, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
2:      ret

        .align  4
hmac_pad:                               # a2 = bajt XOR -> sha_blk = sha_k ^ a2; nowy stan po tym bloku
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a3, sha_k
        movi    a4, sha_blk
        movi    a5, 64
1:      l8ui    a6, a3, 0
        xor     a6, a6, a2
        s8i     a6, a4, 0
        addi    a3, a3, 1
        addi    a4, a4, 1
        addi    a5, a5, -1
        bnez    a5, 1b
        movi    a2, sha_st
        call0   sha1_init
        movi    a2, sha_st
        movi    a3, sha_blk
        call0   sha1_blk
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
hmac_sha1:                              # a2 = klucz, a3 = długość (<= 64), a4 = wiadomość, a5 = długość, a6 = wynik 20 B
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a4, a1, 4
        s32i    a5, a1, 8
        s32i    a6, a1, 12
        mov     a7, a2                  # sha_k = klucz + zera
        mov     a6, a3
        movi    a2, sha_k
        movi    a3, 64
        movi    a4, 0
1:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
        movi    a2, sha_k
        mov     a3, a7
        mov     a4, a6
        call0   wpa_cpy
        movi    a2, 0x36
        call0   hmac_pad
        movi    a2, sha_st
        l32i    a3, a1, 4
        l32i    a4, a1, 8
        movi    a5, 64
        call0   sha1_end
        movi    a2, sha_st
        movi    a3, sha_in
        call0   sha1_out
        movi    a2, 0x5C
        call0   hmac_pad
        movi    a2, sha_st
        movi    a3, sha_in
        movi    a4, 20
        movi    a5, 64
        call0   sha1_end
        movi    a2, sha_st
        l32i    a3, a1, 12
        call0   sha1_out
        l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

        .align  4
pbkdf2:                                 # a2 = hasło, a3 = długość, a4 = SSID, a5 = długość -> wpa_pmk (32 B)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a2, a1, 16
        s32i    a3, a1, 20
        s32i    a5, a1, 24
        s32i    a11, a1, 28
        movi    a2, wpa_s               # SSID || INT(j)
        mov     a3, a4
        mov     a4, a5
        call0   wpa_cpy
        mov     a11, a2                 # a11 -> miejsce na INT(j)
        movi    a8, 1                   # blok j
1:      movi    a3, 0
        s8i     a3, a11, 0
        s8i     a3, a11, 1
        s8i     a3, a11, 2
        s8i     a8, a11, 3
        l32i    a2, a1, 16
        l32i    a3, a1, 20
        movi    a4, wpa_s
        l32i    a5, a1, 24
        addi    a5, a5, 4
        movi    a6, wpa_u
        call0   hmac_sha1
        movi    a2, wpa_t               # T = U1
        movi    a3, wpa_u
        movi    a4, 20
        call0   wpa_cpy
        movi    a9, 4095
2:      l32i    a2, a1, 16
        l32i    a3, a1, 20
        movi    a4, wpa_u
        movi    a5, 20
        movi    a6, wpa_u
        call0   hmac_sha1
        movi    a2, wpa_t
        movi    a3, wpa_u
        movi    a4, 20
3:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        xor     a5, a5, a6
        s8i     a5, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 3b
        addi    a9, a9, -1
        bnez    a9, 2b
        movi    a2, wpa_pmk             # blok 1 -> PMK[0..19], blok 2 -> PMK[20..31]
        movi    a4, 20
        beqi    a8, 1, 4f
        movi    a2, wpa_pmk+20
        movi    a4, 12
4:      movi    a3, wpa_t
        call0   wpa_cpy
        addi    a8, a8, 1
        beqi    a8, 2, 1b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 28
        addi    a1, a1, 32
        ret

        .align  4
wpa_hex:                                # a2 = dane, a3 = bajtów: wypisz szesnastkowo + nowa linia
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a10, a1, 8
        mov     a8, a2
        mov     a10, a3
1:      l8ui    a2, a8, 0
        call0   phex2
        addi    a8, a8, 1
        addi    a10, a10, -1
        bnez    a10, 1b
        call0   crlf
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a10, a1, 8
        addi    a1, a1, 16
        ret

# ─── 4-way handshake (802.11i), szyfr CCMP, klucze HMAC-SHA1 (wersja 2) ───
        .align  4
wpa_cmp:                                # a2, a3 = bufory, a4 = n -> a2 = 1 gdy [a2] > [a3]
1:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 2f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a2, 0
        ret
2:      movi    a2, 0
        bgeu    a6, a5, 3f
        movi    a2, 1
3:      ret

        .align  4
wpa_minmax:                             # a2 = x, a3 = y, a4 = n, a5 = cel -> cel = min || max, a2 = cel + 2n
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        s32i    a4, a1, 12
        s32i    a5, a1, 16
        call0   wpa_cmp
        l32i    a3, a1, 4               # x > y: zamień
        l32i    a4, a1, 8
        beqz    a2, 1f
        mov     a5, a3
        mov     a3, a4
        mov     a4, a5
1:      s32i    a4, a1, 20
        l32i    a2, a1, 16
        l32i    a4, a1, 12
        call0   wpa_cpy
        l32i    a3, a1, 20
        l32i    a4, a1, 12
        call0   wpa_cpy
        l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

        .align  4
wpa_mymac:                              # a2 = cel 6 B: MAC płytki
        movi    a3, 0x3FF73040
        l32i    a4, a3, 0
        s8i     a4, a2, 0
        srli    a4, a4, 8
        s8i     a4, a2, 1
        srli    a4, a4, 8
        s8i     a4, a2, 2
        srli    a4, a4, 8
        s8i     a4, a2, 3
        l32i    a4, a3, 4
        s8i     a4, a2, 4
        srli    a4, a4, 8
        s8i     a4, a2, 5
        ret

        .align  4
wpa_prf:                                # a2 = AA (BSSID) -> wpa_ptk = PRF-384(PMK, "Pairwise key expansion", ...)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        movi    a2, wpa_spa
        call0   wpa_mymac
        movi    a2, wpa_pm
        movi    a3, wpa_pke
        movi    a4, 22
        call0   wpa_cpy
        movi    a3, 0
        s8i     a3, a2, 0
        addi    a5, a2, 1
        l32i    a2, a1, 8
        movi    a3, wpa_spa
        movi    a4, 6
        call0   wpa_minmax
        mov     a5, a2
        movi    a2, wpa_an
        movi    a3, wpa_sn
        movi    a4, 32
        call0   wpa_minmax
        movi    a8, 0                   # i = 0..2
1:      movi    a2, wpa_pm+99
        s8i     a8, a2, 0
        movi    a2, wpa_pmk
        movi    a3, 32
        movi    a4, wpa_pm
        movi    a5, 100
        movi    a6, 20
        mull    a6, a6, a8
        movi    a7, wpa_ptk
        add     a6, a6, a7
        call0   hmac_sha1
        addi    a8, a8, 1
        bnei    a8, 3, 1b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
wpa_eapol:                              # a2 = informacja o kluczu, a3 = nonce / 0, a4 = 1: dołącz RSN IE; a5 = BSSID -> nadaj
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a2, a1, 8
        s32i    a3, a1, 12
        s32i    a4, a1, 16
        movi    a2, 0x08                # dane do AP (ToDS)
        mov     a3, a5
        call0   wifi_hdr
        movi    a3, 0x01
        movi    a4, wifi_txb
        s8i     a3, a4, 1
        movi    a3, wpa_llc
        movi    a4, 8
        call0   wpa_cpy
        mov     a8, a2                  # a8 = EAPOL
        movi    a3, 121
        movi    a4, 0
1:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
        movi    a2, wpa_ver
        l8ui    a2, a2, 0
        s8i     a2, a8, 0
        movi    a2, 3
        s8i     a2, a8, 1
        movi    a2, 2
        s8i     a2, a8, 4
        l32i    a2, a1, 8
        s8i     a2, a8, 6
        srli    a2, a2, 8
        s8i     a2, a8, 5
        addi    a2, a8, 9               # licznik powtórzeń jak od AP
        movi    a3, wpa_rc
        movi    a4, 8
        call0   wpa_cpy
        l32i    a3, a1, 12
        beqz    a3, 2f
        addi    a2, a8, 17
        movi    a4, 32
        call0   wpa_cpy
2:      movi    a5, 95
        l32i    a3, a1, 16
        beqz    a3, 3f
        movi    a2, 22
        s8i     a2, a8, 98
        addi    a2, a8, 99
        movi    a3, wifi_rsn
        movi    a4, 22
        call0   wpa_cpy
        movi    a5, 117
3:      s8i     a5, a8, 3               # długość ciała
        s32i    a5, a1, 20
        movi    a2, wpa_ptk             # MIC = HMAC-SHA1(KCK, EAPOL)[0..15]
        movi    a3, 16
        mov     a4, a8
        addi    a5, a5, 4
        movi    a6, wpa_mic
        call0   hmac_sha1
        addi    a2, a8, 81
        movi    a3, wpa_mic
        movi    a4, 16
        call0   wpa_cpy
        l32i    a5, a1, 20
        add     a2, a8, a5
        addi    a2, a2, 4
        call0   wifi_txa
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 32
        ret

        .align  4
wpa_msg1:                               # a2 = EAPOL od AP (1/4), a3 = BSSID: PTK, nadaj 2/4
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a3, a1, 8
        mov     a8, a2
        l8ui    a3, a8, 0
        movi    a2, wpa_ver
        s8i     a3, a2, 0
        movi    a2, wpa_rc
        addi    a3, a8, 9
        movi    a4, 8
        call0   wpa_cpy
        movi    a2, wpa_an
        addi    a3, a8, 17
        movi    a4, 32
        call0   wpa_cpy
        movi    a2, wpa_sn              # SNonce: generator sprzętowy (radio wł.), raz na dołączenie
        l32i    a3, a2, 0
        bnez    a3, 2f
        movi    a3, 8
        movi    a4, 0x3FF75144
1:      l32i    a5, a4, 0
        s32i    a5, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 1b
2:      l32i    a2, a1, 8
        call0   wpa_prf
        movi    a2, 0x010A              # MIC | parami | wersja 2
        movi    a3, wpa_sn
        movi    a4, 1
        l32i    a5, a1, 8
        call0   wpa_eapol
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
wpa_msg3:                               # a2 = EAPOL 3/4, a3 = BSSID -> sprawdź MIC, nadaj 4/4; a2 = 1 ok, 0 zły MIC
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a3, a1, 8
        mov     a8, a2
        movi    a2, wpa_rc
        addi    a3, a8, 9
        movi    a4, 8
        call0   wpa_cpy
        movi    a2, wpa_mic2            # MIC od AP, w ramce zera
        addi    a3, a8, 81
        movi    a4, 16
        call0   wpa_cpy
        addi    a2, a8, 81
        movi    a3, 16
        movi    a4, 0
1:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
        l8ui    a5, a8, 2               # długość EAPOL
        l8ui    a6, a8, 3
        slli    a5, a5, 8
        or      a5, a5, a6
        addi    a5, a5, 4
        movi    a2, wpa_ptk
        movi    a3, 16
        mov     a4, a8
        movi    a6, wpa_mic
        call0   hmac_sha1
        movi    a2, wpa_mic
        movi    a3, wpa_mic2
        movi    a4, 16
2:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 8f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 2b
        mov     a2, a8                  # GTK z danych klucza (RFC 3394, KEK)
        call0   wpa_gtk_z
        movi    a3, wpa_gtkid
        s8i     a2, a3, 1               # [1] = 1: GTK jest
        movi    a2, 0x030A              # MIC | bezpieczne | parami | wersja 2
        movi    a3, 0
        movi    a4, 0
        l32i    a5, a1, 8
        call0   wpa_eapol
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
wpa_grupa:                              # a2 = EAPOL-Key od AP po dołączeniu (odnowienie GTK 1/2):
        addi    a1, a1, -16              #  MIC, nowy GTK, 2/2 przez CCMP -> a2 = 1 / 0
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        mov     a8, a2
        l8ui    a3, a8, 1               # typ 3 = klucz
        bnei    a3, 3, 8f
        l8ui    a3, a8, 6               # informacja o kluczu: Ack, nie parami
        bbsi    a3, 3, 8f
        bbci    a3, 7, 8f
        movi    a2, wpa_rc
        addi    a3, a8, 9
        movi    a4, 8
        call0   wpa_cpy
        movi    a2, wpa_mic2            # MIC od AP, w ramce zera
        addi    a3, a8, 81
        movi    a4, 16
        call0   wpa_cpy
        addi    a2, a8, 81
        movi    a3, 16
        movi    a4, 0
1:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
        l8ui    a5, a8, 2
        l8ui    a6, a8, 3
        slli    a5, a5, 8
        or      a5, a5, a6
        addi    a5, a5, 4
        movi    a3, 300
        bltu    a3, a5, 8f
        movi    a2, wpa_ptk
        movi    a3, 16
        mov     a4, a8
        movi    a6, wpa_mic
        call0   hmac_sha1
        movi    a2, wpa_mic
        movi    a3, wpa_mic2
        movi    a4, 16
2:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 8f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 2b
        l8ui    a3, a8, 6               # wersja opisu klucza (do odpowiedzi)
        extui   a3, a3, 0, 3
        s32i    a3, a1, 8
        mov     a2, a8
        call0   wpa_gtk_z
        beqz    a2, 8f
        movi    a2, wifi_txb+32         # 2/2: LLC + EAPOL (99 B), MIC z KCK
        movi    a3, wpa_llc
        movi    a4, 8
        call0   wpa_cpy
        mov     a8, a2
        movi    a3, 99
        movi    a4, 0
3:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 3b
        movi    a2, wpa_ver
        l8ui    a2, a2, 0
        s8i     a2, a8, 0
        movi    a2, 3
        s8i     a2, a8, 1
        movi    a2, 95
        s8i     a2, a8, 3
        movi    a2, 2
        s8i     a2, a8, 4
        movi    a2, 0x03                # MIC | bezpieczne
        s8i     a2, a8, 5
        l32i    a2, a1, 8
        s8i     a2, a8, 6
        addi    a2, a8, 9
        movi    a3, wpa_rc
        movi    a4, 8
        call0   wpa_cpy
        movi    a2, wpa_ptk
        movi    a3, 16
        mov     a4, a8
        movi    a5, 99
        movi    a6, wpa_mic
        call0   hmac_sha1
        addi    a2, a8, 81
        movi    a3, wpa_mic
        movi    a4, 16
        call0   wpa_cpy
        movi    a3, 8+99
        movi    a4, ip_da               # do AP (nadawca 1/2)
        call0   ip_nadaj
        movi    a2, wpa_gnum
        l32i    a3, a2, 0
        addi    a3, a3, 1
        s32i    a3, a2, 0
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
wpa_cfg_wczytaj:                        # plik wifi.cfg: "SIEĆ\nHASŁO" -> wifi_jn, wpa_pw; a2 = 1 ok / 0 brak
        addi    a1, a1, -16
        s32i    a0, a1, 0
        movi    a2, s_wcfg
        addi    a3, a2, 8
        call0   fs_find
        bltz    a2, 8f
        movi    a3, LIBBUF
        call0   fs_read
        movi    a3, LIBBUF
        l32i    a4, a3, 4
        movi    a5, 95
        minu    a4, a4, a5
        addi    a3, a3, 32
        movi    a2, wpa_cfg
        call0   wpa_cpy
        movi    a3, 10
        s8i     a3, a2, 0               # znacznik końca
        movi    a2, wpa_cfg             # nazwa do \n
        mov     a3, a2
1:      l8ui    a4, a3, 0
        beqi    a4, 10, 2f
        addi    a3, a3, 1
        j       1b
2:      movi    a5, wifi_jn
        s32i    a2, a5, 0
        sub     a4, a3, a2
        s32i    a4, a5, 4
        addi    a2, a3, 1               # hasło do \n / \r
        mov     a3, a2
3:      l8ui    a4, a3, 0
        beqi    a4, 10, 4f
        movi    a5, 13
        beq     a4, a5, 4f
        addi    a3, a3, 1
        j       3b
4:      movi    a5, wpa_pw
        s32i    a2, a5, 0
        sub     a4, a3, a2
        s32i    a4, a5, 4
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

# ─── AES-128 sprzętowy (akcelerator ESP32 pod 0x3FF01000; bajty w kolejności pamięci) ───
        .equ AES_B,     0x3FF01000      # +0 START, +4 IDLE, +8 MODE, +0x10 klucz, +0x30 tekst, +0x40 ENDIAN

        .align  4
wpa_ldw:                                # a2 = adres (dowolny) -> a3 = słowo LE; niszczy a4
        l8ui    a3, a2, 3
        slli    a3, a3, 8
        l8ui    a4, a2, 2
        or      a3, a3, a4
        slli    a3, a3, 8
        l8ui    a4, a2, 1
        or      a3, a3, a4
        slli    a3, a3, 8
        l8ui    a4, a2, 0
        or      a3, a3, a4
        ret

        .align  4
aes_klucz:                              # a2 = klucz 16 B, a3 = tryb (0 szyfrowanie, 4 deszyfrowanie)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        mov     a8, a2
        movi    a9, 0x3FF0001C          # zegar AES wł., zdejmij reset (AES, secure boot, podpis)
        l32i    a4, a9, 0
        movi    a5, 1
        or      a4, a4, a5
        s32i    a4, a9, 0
        l32i    a4, a9, 4
        movi    a5, ~0x19
        and     a4, a4, a5
        s32i    a4, a9, 4
        memw
        movi    a9, AES_B
        s32i    a3, a9, 8
        movi    a4, 0x3F
        s32i    a4, a9, 0x40
        movi    a5, 0
1:      add     a2, a8, a5
        call0   wpa_ldw
        add     a4, a9, a5
        s32i    a3, a4, 0x10
        addi    a5, a5, 4
        bnei    a5, 16, 1b
        memw
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
aes_blok:                               # a2 = wejście 16 B, a3 = wyjście 16 B (może być to samo)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a3, a1, 12
        mov     a8, a2
        movi    a9, AES_B
        movi    a5, 0
1:      add     a2, a8, a5
        call0   wpa_ldw
        add     a4, a9, a5
        s32i    a3, a4, 0x30
        addi    a5, a5, 4
        bnei    a5, 16, 1b
        memw
        movi    a4, 1
        s32i    a4, a9, 0
        memw
2:      l32i    a4, a9, 4
        beqz    a4, 2b
        l32i    a3, a1, 12
        movi    a5, 0
3:      add     a4, a9, a5
        l32i    a4, a4, 0x30
        add     a6, a3, a5
        s8i     a4, a6, 0
        srli    a4, a4, 8
        s8i     a4, a6, 1
        srli    a4, a4, 8
        s8i     a4, a6, 2
        srli    a4, a4, 8
        s8i     a4, a6, 3
        addi    a5, a5, 4
        bnei    a5, 16, 3b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

# ─── CCMP (802.11i): AES-CCM, M = 8, L = 2 ───
        .align  4
wpa_xor:                                # a2 ^= a3, a4 bajtów
        beqz    a4, 2f
1:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        xor     a5, a5, a6
        s8i     a5, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
2:      ret

        .align  4
ccm_przyg:                              # a2 = ramka, a3 = nagłówek (24/26), a4 = długość danych: B0, A, AAD
        movi    a5, ccm_aad             # zera
        movi    a6, 32
        movi    a7, 0
1:      s8i     a7, a5, 0
        addi    a5, a5, 1
        addi    a6, a6, -1
        bnez    a6, 1b
        movi    a5, ccm_b0
        movi    a6, 0x59
        s8i     a6, a5, 0
        srli    a6, a4, 8
        s8i     a6, a5, 14
        s8i     a4, a5, 15
        movi    a6, 0                   # priorytet: TID z QoS
        movi    a7, 26
        bne     a3, a7, 2f
        l8ui    a6, a2, 24
        extui   a6, a6, 0, 4
2:      s8i     a6, a5, 1
        movi    a7, 0                   # A2
3:      add     a6, a2, a7
        l8ui    a6, a6, 10
        add     a4, a5, a7
        s8i     a6, a4, 2
        addi    a7, a7, 1
        bnei    a7, 6, 3b
        add     a7, a2, a3              # PN5..PN0 z nagłówka CCMP
        l8ui    a6, a7, 7
        s8i     a6, a5, 8
        l8ui    a6, a7, 6
        s8i     a6, a5, 9
        l8ui    a6, a7, 5
        s8i     a6, a5, 10
        l8ui    a6, a7, 4
        s8i     a6, a5, 11
        l8ui    a6, a7, 1
        s8i     a6, a5, 12
        l8ui    a6, a7, 0
        s8i     a6, a5, 13
        movi    a4, ccm_a               # A = 01 | nonce | licznik (ccm_a = ccm_b0 + 16)
        movi    a6, 1
        s8i     a6, a4, 0
        movi    a7, 13
4:      add     a4, a5, a7
        l8ui    a6, a4, 0
        s8i     a6, a4, 16
        addi    a7, a7, -1
        bnez    a7, 4b
        movi    a5, ccm_aad             # AAD: długość, FC (maski), A1-A3, SC (fragment), QC (TID)
        movi    a6, 22
        movi    a7, 26
        bne     a3, a7, 5f
        movi    a6, 24
        l8ui    a7, a2, 24
        extui   a7, a7, 0, 4
        s8i     a7, a5, 26
5:      s8i     a6, a5, 1
        l8ui    a7, a2, 0
        movi    a6, 0x8F
        and     a7, a7, a6
        s8i     a7, a5, 2
        l8ui    a7, a2, 1
        movi    a6, 0xC7
        and     a7, a7, a6
        movi    a6, 0x40
        or      a7, a7, a6
        s8i     a7, a5, 3
        movi    a3, 18
        movi    a7, 0
6:      add     a6, a2, a7
        l8ui    a6, a6, 4
        add     a4, a5, a7
        s8i     a6, a4, 4
        addi    a7, a7, 1
        bne     a7, a3, 6b
        l8ui    a7, a2, 22
        extui   a7, a7, 0, 4
        s8i     a7, a5, 22
        ret

        .align  4
ccm_run:                                # a2 = dane, a3 = długość, a4 = 1 szyfruj / 0 deszyfruj -> ccm_t (MIC)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        mov     a8, a2
        mov     a9, a3
        mov     a11, a4
        movi    a2, ccm_b0              # X = E(B0); X = E(X ^ AAD0); X = E(X ^ AAD1)
        movi    a3, ccm_x
        call0   aes_blok
        movi    a10, 0
1:      movi    a2, ccm_x
        movi    a3, ccm_aad
        add     a3, a3, a10
        movi    a4, 16
        call0   wpa_xor
        movi    a2, ccm_x
        mov     a3, a2
        call0   aes_blok
        addi    a10, a10, 16
        bnei    a10, 32, 1b
        movi    a10, 1                  # licznik bloków
2:      beqz    a9, 5f
        movi    a2, ccm_a
        srli    a3, a10, 8
        s8i     a3, a2, 14
        s8i     a10, a2, 15
        movi    a3, ccm_s
        call0   aes_blok
        movi    a4, 16
        minu    a4, a4, a9
        s32i    a4, a1, 20
        bnez    a11, 3f
        mov     a2, a8                  # deszyfruj: P = C ^ S
        movi    a3, ccm_s
        call0   wpa_xor
3:      movi    a2, ccm_x               # X = E(X ^ P)
        mov     a3, a8
        l32i    a4, a1, 20
        call0   wpa_xor
        movi    a2, ccm_x
        mov     a3, a2
        call0   aes_blok
        beqz    a11, 4f
        mov     a2, a8                  # szyfruj: C = P ^ S
        movi    a3, ccm_s
        l32i    a4, a1, 20
        call0   wpa_xor
4:      l32i    a4, a1, 20
        add     a8, a8, a4
        sub     a9, a9, a4
        addi    a10, a10, 1
        j       2b
5:      movi    a2, ccm_a               # T = X[0..7] ^ E(A0)
        movi    a3, 0
        s8i     a3, a2, 14
        s8i     a3, a2, 15
        movi    a3, ccm_s
        call0   aes_blok
        movi    a2, ccm_t
        movi    a3, ccm_x
        movi    a4, 8
        call0   wpa_cpy
        movi    a2, ccm_t
        movi    a3, ccm_s
        movi    a4, 8
        call0   wpa_xor
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
ccmp_odszyfruj:                         # a2 = ramka, a3 = nagłówek, a4 = treść (CCMP 8 + dane + MIC 8), a5 = klucz
        addi    a1, a1, -32             #  -> a2 = 1 MIC zgodny (dane jawne w miejscu, od ramka+nagł.+8)
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        addi    a4, a4, -16
        s32i    a4, a1, 12
        mov     a2, a5
        movi    a3, 0
        call0   aes_klucz
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        l32i    a4, a1, 12
        call0   ccm_przyg
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        add     a2, a2, a3
        addi    a2, a2, 8
        s32i    a2, a1, 16
        l32i    a3, a1, 12
        movi    a4, 0
        call0   ccm_run
        l32i    a2, a1, 16              # MIC za danymi
        l32i    a3, a1, 12
        add     a2, a2, a3
        movi    a3, ccm_t
        movi    a4, 8
        movi    a6, 1
1:      l8ui    a5, a2, 0
        l8ui    a7, a3, 0
        beq     a5, a7, 2f
        movi    a6, 0
2:      addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        mov     a2, a6
        l32i    a0, a1, 0
        addi    a1, a1, 32
        ret

        .align  4
wpa_unwrap:                             # a2 = dane (n+1) x 8 B, a3 = n -> w miejscu: P od a2+8; a2 = 1 ok (IV A6..)
        addi    a1, a1, -32             #  (RFC 3394, klucz KEK)
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        mov     a8, a2
        mov     a9, a3
        movi    a2, wpa_ptk+16
        movi    a3, 4
        call0   aes_klucz
        movi    a2, ccm_x               # A
        mov     a3, a8
        movi    a4, 8
        call0   wpa_cpy
        movi    a10, 5                  # j = 5..0
1:      mov     a11, a9                 # i = n..1
2:      mull    a2, a9, a10             # t = n*j + i (w ostatnich bajtach A)
        add     a2, a2, a11
        movi    a3, ccm_x
        l8ui    a4, a3, 7
        xor     a4, a4, a2
        s8i     a4, a3, 7
        srli    a2, a2, 8
        l8ui    a4, a3, 6
        xor     a4, a4, a2
        s8i     a4, a3, 6
        movi    a2, ccm_x+8             # B = D(A | R[i])
        slli    a3, a11, 3
        add     a3, a3, a8
        movi    a4, 8
        call0   wpa_cpy
        movi    a2, ccm_x
        mov     a3, a2
        call0   aes_blok
        slli    a2, a11, 3              # R[i] = B[8..15], A = B[0..7]
        add     a2, a2, a8
        movi    a3, ccm_x+8
        movi    a4, 8
        call0   wpa_cpy
        addi    a11, a11, -1
        bnez    a11, 2b
        addi    a10, a10, -1
        bgez    a10, 1b
        movi    a2, ccm_x
        movi    a3, 8
        movi    a4, 1
3:      l8ui    a5, a2, 0
        movi    a6, 0xA6
        beq     a5, a6, 4f
        movi    a4, 0
4:      addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 3b
        mov     a2, a4
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
wpa_gtk_z:                              # a2 = EAPOL 3/4 (MIC sprawdzony) -> wpa_gtk; a2 = 1 ok
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        addi    a8, a2, 99              # dane klucza
        l8ui    a3, a2, 97
        l8ui    a4, a2, 98
        slli    a3, a3, 8
        or      a9, a3, a4              # długość
        mov     a2, a8
        srli    a3, a9, 3
        addi    a3, a3, -1
        call0   wpa_unwrap
        beqz    a2, 8f
        addi    a2, a8, 8               # jawne elementy: szukaj KDE GTK: DD len 00 0F AC 01
        add     a9, a8, a9
1:      addi    a3, a2, 2
        bgeu    a3, a9, 8f
        l8ui    a3, a2, 0
        l8ui    a4, a2, 1
        movi    a5, 0xDD
        bne     a3, a5, 2f
        movi    a5, 22
        bltu    a4, a5, 2f
        l8ui    a5, a2, 5
        bnei    a5, 1, 2f
        l8ui    a5, a2, 6               # id klucza
        extui   a5, a5, 0, 2
        movi    a6, wpa_gtkid
        s8i     a5, a6, 0
        addi    a3, a2, 8
        movi    a2, wpa_gtk
        movi    a4, 16
        call0   wpa_cpy
        movi    a2, 1
        j       9f
2:      addi    a2, a2, 2
        add     a2, a2, a4
        j       1b
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .section .rodata
        .align  4
sha_iv: .word   0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0
wpa_pke: .ascii "Pairwise key expansion"
wpa_llc: .byte  0xAA, 0xAA, 3, 0, 0, 0, 0x88, 0x8E
s_wcfg:  .ascii "wifi.cfg"

        .section .bss
        .align  4
sha_w:   .space 320
sha_st:  .space 20
sha_in:  .space 20
sha_k:   .space 64
sha_blk: .space 64
sha_pad: .space 128
wpa_s:   .space 40
wpa_u:   .space 20
wpa_t:   .space 20
wpa_pmk: .space 32
wpa_ptk: .space 60                      # KCK [0..15], KEK [16..31], TK [32..47]
wpa_pm:  .space 100
wpa_spa: .space 8
wpa_an:  .space 32
wpa_sn:  .space 32
wpa_rc:  .space 8
wpa_mic: .space 20
wpa_mic2: .space 16
wpa_ver: .space 4
wpa_pw:  .space 8                       # hasło: wskaźnik, długość (0 = brak)
wpa_cfg: .space 100
aes_t:   .space 32
ccm_b0:  .space 16
ccm_a:   .space 16
ccm_aad: .space 32
ccm_x:   .space 16
ccm_s:   .space 16
ccm_t:   .space 8
wpa_gtk: .space 16
wpa_gtkid: .space 4
wpa_gnum: .space 4                      # odnowienia GTK (od dołączenia)
        .section .t2, "ax"
