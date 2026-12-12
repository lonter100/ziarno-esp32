# ═══ TLS 1.2 (TLS_RSA_WITH_AES_128_GCM_SHA256): SHA-256, HMAC, PRF, RSA, GCM, rekordy ═══
#  Konwencja: call0, a2..a7 niszczone, a8..a11 zachowane. Całość działa w zadaniu "siec"
#  (sprzętowe AES dzielone z CCMP — klucz ładowany przed każdym blokiem).
#  Certyfikat serwera NIE jest sprawdzany (brak magazynu CA) — szyfrowanie bez uwierzytelnienia.
        .text
        .equ NB,      0x3FFEC000        # SRAM1 za pierścieniem Wi-Fi (dzielone z KZ: wifi_kzgen)
        .equ NKON,    0x3FFF4400        #  koniec (dalej KZ_MT)
        .equ NS,      NB                # stan (2 KB)
        .equ NTX,     NB+0x800          # niepotwierdzone dane TCP (2 KB)
        .equ NTXMAX,  0x800
        .equ NBIG,    NB+0x1000         # liczby RSA: [0] słów, [4] n', [8] e
        .equ NHS,     NB+0x2000         # wiadomości uzgadniania serwera
        .equ NOUT,    NB+0x7000         # budowa wysyłanych rekordów (tylko przy uzgadnianiu)
        .equ NBODY,   NB+0x1000         # treść odpowiedzi HTTP (po uzgodnieniu)
        .equ NBODYMAX, NKON-NBODY
        .equ BN_N,    NBIG+0x010        # 130 słów każda
        .equ BN_X,    NBIG+0x218
        .equ BN_A,    NBIG+0x420
        .equ BN_R,    NBIG+0x628
        .equ BN_T,    NBIG+0x830
        .equ BN_O,    NBIG+0xA40
        .equ S_SHA,   NS+0x080          # transkrypcja uzgadniania (kontekst SHA-256, 104 B)
        .equ S_HC,    NS+0x100          # HMAC
        .equ S_HC2,   NS+0x180          # kopia transkrypcji
        .equ S_W,     NS+0x200          # SHA-256 W[64]
        .equ S_V,     NS+0x300          # SHA-256 a..h
        .equ S_CR,    NS+0x320          # losowe klienta
        .equ S_SR,    NS+0x340          # losowe serwera
        .equ S_PMS,   NS+0x360          # 48
        .equ S_MS,    NS+0x390          # 48
        .equ S_KB,    NS+0x3C0          # 40: klucz kl., klucz serw., IV kl., IV serw.
        .equ S_GC,    NS+0x400          # GCM klient -> serwer
        .equ S_GS,    NS+0x480          # GCM serwer -> klient
        .equ S_SCR,   NS+0x500          # PRF: A(i) || etykieta || ziarno
        .equ S_KP,    NS+0x5A0          # HMAC: klucz 64
        .equ S_T32,   NS+0x5E0
        .equ S_SEED,  NS+0x600          # etykieta + ziarno (do 128)
        .equ S_H32,   NS+0x680
        .equ S_GZ,    NS+0x6A0          # GHASH Z
        .equ S_FIN,   NS+0x6B0          # Finished serwera (16)
        .equ S_REC,   NS+0x6C0          # parser rekordów
        .equ S_TCP,   NS+0x700          # stan TCP/DNS/HTTP
        .equ S_EXP,   NS+0x7C0          # oczekiwane verify_data serwera (12)
        .equ S_PT,    NS+0x7E0          # PRF: blok wyjścia 32
# kontekst SHA-256: [0] h[8], [32] blok 64, [96] długość, [100] w bloku
# kontekst GCM
        .equ G_KEY, 0
        .equ G_H,   16                  # H jako 4 słowa BE
        .equ G_SALT, 32
        .equ G_SEQ, 36
        .equ G_J0,  40
        .equ G_CTR, 56
        .equ G_Y,   72                  # 4 słowa BE
        .equ G_KS,  88
        .equ G_LEN, 104
        .equ G_TMP, 108
# parser rekordów (S_REC)
        .equ R_ST,  0                   # 0 nagłówek, 1 treść
        .equ R_HN,  4
        .equ R_HDR, 8                   # 5 B
        .equ R_REM, 16
        .equ R_ENC, 20                  # serwer szyfruje (po CCS)
        .equ R_PH,  24                  # 0 nonce, 1 dane, 2 znacznik
        .equ R_CNT, 28
        .equ R_DLEN, 32
        .equ R_BLK, 36                  # 16 B
        .equ R_TYP, 52
        .equ R_AL,  56                  # alert: 2 B
        .equ R_FN,  60                  # bajtów Finished
# stan sieci (S_TCP)
        .equ N_ETAP, 0
        .equ N_T0,   4
        .equ N_PROB, 8
        .equ N_START, 12
        .equ N_RIP,  16
        .equ N_MAC,  20                 # 8
        .equ N_LPORT, 28
        .equ N_RPORT, 32
        .equ N_ISS,  36
        .equ N_UNA,  40
        .equ N_NXT,  44
        .equ N_RCV,  48
        .equ N_TXN,  52
        .equ N_TXT,  56
        .equ N_TXP,  60
        .equ N_TLS,  64
        .equ T_ST,   68
        .equ T_HSN,  72
        .equ T_HSP,  76
        .equ H_ST,   80
        .equ H_POS,  84
        .equ H_KOD,  88
        .equ H_N,    92
        .equ H_ALL,  96
        .equ N_DNSID, 100
        .equ N_KZG,  104
        .equ N_FIN,  108
        .equ N_AT,   112                # ARP: czas, próby
        .equ N_AP,   116
        .equ T_E,    120
        .equ T_K,    124
        .equ N_DNSIP, 128
        .equ H_LAST, 132
        .equ T_ECD,  136                # 1 = ECDHE (X25519), 0 = RSA
        .equ TLSP,   0x3FFE3C00         # [0] pin włączony (na jedno połączenie), [4] oczekiwany
        .equ TLSP_K, TLSP+36            #   SHA-256 modułu RSA, [36] skrót klucza ostatniego serwera

# ─── pomocnicze ───
        .align  4
ld_be:                                  # a2 = adres (dowolny) -> a2 = słowo BE (niszczy a3)
        l8ui    a3, a2, 0
        slli    a3, a3, 24
        l8ui    a4, a2, 1
        slli    a4, a4, 16
        or      a3, a3, a4
        l8ui    a4, a2, 2
        slli    a4, a4, 8
        or      a3, a3, a4
        l8ui    a4, a2, 3
        or      a2, a3, a4
        ret
        .align  4
st_be:                                  # a2 = słowo, a3 = adres -> BE (niszczy a4)
        srli    a4, a2, 24
        s8i     a4, a3, 0
        srli    a4, a2, 16
        s8i     a4, a3, 1
        srli    a4, a2, 8
        s8i     a4, a3, 2
        s8i     a2, a3, 3
        ret
        .align  4
mzero:                                  # a2 = adres, a3 = bajtów
        beqz    a3, 2f
        movi    a4, 0
1:      s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
2:      ret
        .align  4
losowe:                                 # a2 = adres, a3 = bajtów (generator sprzętowy, radio wł.)
        beqz    a3, 2f
        movi    a5, 0x3FF75144
1:      l32i    a4, a5, 0
        rsr     a6, ccount
        xor     a4, a4, a6
        extui   a6, a4, 16, 8
        xor     a4, a4, a6
        s8i     a4, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 1b
2:      ret

# ─── SHA-256 ───
        .align  4
sha_init:                               # a2 = kontekst
        movi    a3, s256_iv
        movi    a4, 0
1:      add     a5, a3, a4
        l32i    a5, a5, 0
        add     a6, a2, a4
        s32i    a5, a6, 0
        addi    a4, a4, 4
        bnei    a4, 32, 1b
        movi    a4, 0
        s32i    a4, a2, 96
        s32i    a4, a2, 100
        ret

        .align  4
sha_comp:                               # a2 = kontekst: przetwórz blok
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        s32i    a2, a1, 20
        movi    a3, S_W                 # W[0..15] = blok BE
        addi    a4, a2, 32
        movi    a5, 16
1:      l8ui    a6, a4, 0
        slli    a6, a6, 24
        l8ui    a7, a4, 1
        slli    a7, a7, 16
        or      a6, a6, a7
        l8ui    a7, a4, 2
        slli    a7, a7, 8
        or      a6, a6, a7
        l8ui    a7, a4, 3
        or      a6, a6, a7
        s32i    a6, a3, 0
        addi    a3, a3, 4
        addi    a4, a4, 4
        addi    a5, a5, -1
        bnez    a5, 1b
        movi    a3, S_W                 # W[16..63]; a3 = &W[t-16]
        movi    a5, 48
2:      l32i    a6, a3, 56              # σ1(W[t-2])
        ssai    17
        src     a7, a6, a6
        ssai    19
        src     a8, a6, a6
        xor     a7, a7, a8
        srli    a8, a6, 10
        xor     a7, a7, a8
        l32i    a8, a3, 36              # W[t-7]
        add     a7, a7, a8
        l32i    a6, a3, 4               # σ0(W[t-15])
        ssai    7
        src     a8, a6, a6
        ssai    18
        src     a9, a6, a6
        xor     a8, a8, a9
        srli    a9, a6, 3
        xor     a8, a8, a9
        add     a7, a7, a8
        l32i    a8, a3, 0               # W[t-16]
        add     a7, a7, a8
        s32i    a7, a3, 64
        addi    a3, a3, 4
        addi    a5, a5, -1
        bnez    a5, 2b
        movi    a3, S_V                 # a..h = h
        movi    a4, 0
3:      add     a5, a2, a4
        l32i    a5, a5, 0
        add     a6, a3, a4
        s32i    a5, a6, 0
        addi    a4, a4, 4
        bnei    a4, 32, 3b
        movi    a2, S_V
        movi    a3, S_W
        movi    a4, s256_k
        movi    a11, 64
4:      l32i    a5, a2, 16              # e
        ssai    6
        src     a6, a5, a5
        ssai    11
        src     a7, a5, a5
        xor     a6, a6, a7
        ssai    25
        src     a7, a5, a5
        xor     a6, a6, a7              # Σ1
        l32i    a7, a2, 20
        l32i    a8, a2, 24
        xor     a7, a7, a8
        and     a7, a7, a5
        xor     a7, a7, a8              # Ch
        add     a6, a6, a7
        l32i    a7, a2, 28
        add     a6, a6, a7
        l32i    a7, a4, 0
        add     a6, a6, a7
        l32i    a7, a3, 0
        add     a6, a6, a7              # T1
        s32i    a8, a2, 28              # h = g
        l32i    a7, a2, 20
        s32i    a7, a2, 24              # g = f
        s32i    a5, a2, 20              # f = e
        l32i    a7, a2, 12
        add     a7, a7, a6
        s32i    a7, a2, 16              # e = d + T1
        l32i    a5, a2, 0               # a
        ssai    2
        src     a7, a5, a5
        ssai    13
        src     a8, a5, a5
        xor     a7, a7, a8
        ssai    22
        src     a8, a5, a5
        xor     a7, a7, a8              # Σ0
        l32i    a8, a2, 4
        l32i    a9, a2, 8
        or      a10, a8, a9
        and     a10, a10, a5
        and     a9, a8, a9
        or      a10, a10, a9            # Maj
        add     a7, a7, a10
        add     a6, a6, a7              # nowe a
        l32i    a9, a2, 8
        s32i    a9, a2, 12              # d = c
        s32i    a8, a2, 8               # c = b
        s32i    a5, a2, 4               # b = a
        s32i    a6, a2, 0
        addi    a3, a3, 4
        addi    a4, a4, 4
        addi    a11, a11, -1
        bnez    a11, 4b
        l32i    a2, a1, 20              # h += a..h
        movi    a3, S_V
        movi    a4, 0
5:      add     a5, a2, a4
        l32i    a6, a5, 0
        add     a7, a3, a4
        l32i    a7, a7, 0
        add     a6, a6, a7
        s32i    a6, a5, 0
        addi    a4, a4, 4
        bnei    a4, 32, 5b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
sha_upd:                                # a2 = kontekst, a3 = dane, a4 = bajtów
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        mov     a8, a2
        mov     a9, a3
        mov     a10, a4
        l32i    a5, a8, 96
        add     a5, a5, a10
        s32i    a5, a8, 96
1:      beqz    a10, 9f
        l32i    a5, a8, 100
        l8ui    a6, a9, 0
        add     a7, a8, a5
        s8i     a6, a7, 32
        addi    a5, a5, 1
        addi    a9, a9, 1
        addi    a10, a10, -1
        s32i    a5, a8, 100
        bnei    a5, 64, 1b
        mov     a2, a8
        call0   sha_comp
        movi    a5, 0
        s32i    a5, a8, 100
        j       1b
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 16
        ret

        .align  4
sha_fin:                                # a2 = kontekst, a3 = wynik 32 B
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        mov     a8, a2
        mov     a9, a3
        l32i    a4, a8, 96              # długość w bitach (BE, 8 B) na stosie
        extui   a2, a4, 29, 3
        addi    a3, a1, 16
        call0   st_be
        l32i    a4, a8, 96
        slli    a2, a4, 3
        addi    a3, a1, 20
        call0   st_be
        mov     a2, a8
        movi    a3, sha_80
        movi    a4, 1
        call0   sha_upd
1:      l32i    a5, a8, 100
        movi    a6, 56
        beq     a5, a6, 2f
        mov     a2, a8
        movi    a3, sha_80+1            # zero
        movi    a4, 1
        call0   sha_upd
        j       1b
2:      mov     a2, a8
        addi    a3, a1, 16
        movi    a4, 8
        call0   sha_upd
        movi    a5, 0
3:      add     a2, a8, a5
        l32i    a2, a2, 0
        add     a3, a9, a5
        call0   st_be
        addi    a5, a5, 4
        bnei    a5, 32, 3b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 32
        ret

# ─── HMAC-SHA256 i PRF TLS 1.2 ───
        .align  4
hmac256:                                # a2 = klucz, a3 = długość (<= 64), a4 = dane, a5 = długość, a6 = wynik 32
        addi    a1, a1, -32              #  (wynik może pokrywać dane)
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a4, a1, 8
        s32i    a5, a1, 12
        s32i    a6, a1, 16
        mov     a8, a3
        mov     a3, a2
        movi    a2, S_KP
        mov     a4, a8
        call0   wpa_cpy
        movi    a3, 64
        sub     a3, a3, a8
        call0   mzero
        movi    a2, 0x36
        call0   hm_pad
        movi    a2, S_HC
        call0   sha_init
        movi    a2, S_HC
        movi    a3, S_KP
        movi    a4, 64
        call0   sha_upd
        movi    a2, S_HC
        l32i    a3, a1, 8
        l32i    a4, a1, 12
        call0   sha_upd
        movi    a2, S_HC
        movi    a3, S_T32
        call0   sha_fin
        movi    a2, 0x36^0x5C
        call0   hm_pad
        movi    a2, S_HC
        call0   sha_init
        movi    a2, S_HC
        movi    a3, S_KP
        movi    a4, 64
        call0   sha_upd
        movi    a2, S_HC
        movi    a3, S_T32
        movi    a4, 32
        call0   sha_upd
        movi    a2, S_HC
        l32i    a3, a1, 16
        call0   sha_fin
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 32
        ret
hm_pad: movi    a3, S_KP                # S_KP ^= a2 (64 B)
        movi    a4, 64
1:      l8ui    a5, a3, 0
        xor     a5, a5, a2
        s8i     a5, a3, 0
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        ret

        .align  4
prf:                                    # a2 = sekret, a3 = długość, a4 = etykieta+ziarno, a5 = długość (<= 128),
        addi    a1, a1, -32              #  a6 = wynik, a7 = bajtów
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        s32i    a5, a1, 20
        mov     a8, a2
        mov     a9, a3
        mov     a10, a6
        mov     a11, a7
        movi    a2, S_SCR+32
        mov     a3, a4
        mov     a4, a5
        call0   wpa_cpy
        mov     a2, a8                  # A(1)
        mov     a3, a9
        movi    a4, S_SCR+32
        l32i    a5, a1, 20
        movi    a6, S_SCR
        call0   hmac256
1:      mov     a2, a8
        mov     a3, a9
        movi    a4, S_SCR
        l32i    a5, a1, 20
        addi    a5, a5, 32
        movi    a6, S_PT
        call0   hmac256
        movi    a4, 32
        minu    a4, a4, a11
        sub     a11, a11, a4
        mov     a2, a10
        movi    a3, S_PT
        call0   wpa_cpy
        mov     a10, a2
        beqz    a11, 9f
        mov     a2, a8                  # A(i+1)
        mov     a3, a9
        movi    a4, S_SCR
        movi    a5, 32
        movi    a6, S_SCR
        call0   hmac256
        j       1b
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

# ─── RSA: potęgowanie Montgomery'ego (słowa LE, do 128 słów) ───
        .align  4
mont:                                   # a2 = a, a3 = b, a4 = wynik (może być a lub b): a*b/R mod N
        addi    a1, a1, -48
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        s32i    a2, a1, 20
        s32i    a3, a1, 24
        s32i    a4, a1, 28
        movi    a2, BN_T                # T = 0 (n+2 słów)
        movi    a3, NBIG
        l32i    a3, a3, 0
        addi    a3, a3, 2
        slli    a3, a3, 2
        call0   mzero
        movi    a3, NBIG
        l32i    a3, a3, 0
        s32i    a3, a1, 32              # licznik i
10:     l32i    a3, a1, 24              # bi = b[i]
        l32i    a10, a3, 0
        addi    a3, a3, 4
        s32i    a3, a1, 24
        l32i    a8, a1, 20              # a
        movi    a9, BN_T
        movi    a11, 0                  # C
        movi    a5, NBIG
        l32i    a5, a5, 0
11:     l32i    a6, a8, 0
        mull    a2, a6, a10
        muluh   a3, a6, a10
        l32i    a4, a9, 0
        add     a2, a2, a4
        bgeu    a2, a4, 1f
        addi    a3, a3, 1
1:      add     a2, a2, a11
        bgeu    a2, a11, 2f
        addi    a3, a3, 1
2:      s32i    a2, a9, 0
        mov     a11, a3
        addi    a8, a8, 4
        addi    a9, a9, 4
        addi    a5, a5, -1
        bnez    a5, 11b
        l32i    a4, a9, 0               # t[n] += C -> t[n+1] = przeniesienie
        add     a2, a4, a11
        movi    a3, 0
        bgeu    a2, a4, 3f
        movi    a3, 1
3:      s32i    a2, a9, 0
        s32i    a3, a9, 4
        movi    a9, BN_T                # m = t0 * n'
        l32i    a4, a9, 0
        movi    a5, NBIG
        l32i    a5, a5, 4
        mull    a10, a4, a5
        movi    a8, BN_N
        l32i    a6, a8, 0
        mull    a2, a6, a10
        muluh   a3, a6, a10
        add     a2, a2, a4
        bgeu    a2, a4, 4f
        addi    a3, a3, 1
4:      mov     a11, a3
        movi    a5, NBIG
        l32i    a5, a5, 0
        addi    a5, a5, -1
12:     l32i    a6, a8, 4               # N[j]
        mull    a2, a6, a10
        muluh   a3, a6, a10
        l32i    a4, a9, 4               # t[j]
        add     a2, a2, a4
        bgeu    a2, a4, 5f
        addi    a3, a3, 1
5:      add     a2, a2, a11
        bgeu    a2, a11, 6f
        addi    a3, a3, 1
6:      s32i    a2, a9, 0               # t[j-1]
        mov     a11, a3
        addi    a8, a8, 4
        addi    a9, a9, 4
        addi    a5, a5, -1
        bnez    a5, 12b
        l32i    a4, a9, 4               # t[n-1] = t[n] + C, t[n] = t[n+1] + przeniesienie
        add     a2, a4, a11
        movi    a3, 0
        bgeu    a2, a4, 7f
        movi    a3, 1
7:      s32i    a2, a9, 0
        l32i    a4, a9, 8
        add     a4, a4, a3
        s32i    a4, a9, 4
        l32i    a3, a1, 32
        addi    a3, a3, -1
        s32i    a3, a1, 32
        bnez    a3, 10b
        movi    a2, BN_T                # T >= N -> T -= N
        call0   bn_ge
        beqz    a2, 8f
        movi    a2, BN_T
        call0   bn_sub
8:      l32i    a2, a1, 28
        movi    a3, BN_T
        movi    a4, NBIG
        l32i    a4, a4, 0
        slli    a4, a4, 2
        call0   wpa_cpy
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 48
        ret

        .align  4
bn_ge:                                  # a2 = x (n słów + słowo n) -> a2 = 1 gdy x >= N
        movi    a3, NBIG
        l32i    a3, a3, 0
        slli    a4, a3, 2
        add     a5, a2, a4
        l32i    a5, a5, 0               # słowo n (przeniesienie)
        bnez    a5, 3f
        movi    a6, BN_N
1:      beqz    a4, 3f                  # od najstarszego
        addi    a4, a4, -4
        add     a5, a2, a4
        l32i    a5, a5, 0
        add     a7, a6, a4
        l32i    a7, a7, 0
        bltu    a5, a7, 2f
        bltu    a7, a5, 3f
        j       1b
2:      movi    a2, 0
        ret
3:      movi    a2, 1
        ret

        .align  4
bn_sub:                                 # a2 = x (n+1 słów) -= N
        addi    a1, a1, -16
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        movi    a3, NBIG
        l32i    a3, a3, 0
        movi    a4, BN_N
        movi    a5, 0                   # pożyczka
1:      l32i    a6, a2, 0
        l32i    a7, a4, 0
        sub     a8, a6, a7
        movi    a9, 0
        bgeu    a6, a7, 2f
        movi    a9, 1
2:      bgeu    a8, a5, 3f
        movi    a9, 1
3:      sub     a8, a8, a5
        s32i    a8, a2, 0
        mov     a5, a9
        addi    a2, a2, 4
        addi    a4, a4, 4
        addi    a3, a3, -1
        bnez    a3, 1b
        l32i    a6, a2, 0
        sub     a6, a6, a5
        s32i    a6, a2, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
rsa_pot:                                # BN_X = wiadomość, NBIG: [0] n słów, [8] e; BN_N = moduł -> BN_O = X^e mod N
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        movi    a8, NBIG
        movi    a2, BN_N                # n' = -N0^-1 mod 2^32 (Newton)
        l32i    a2, a2, 0
        mov     a3, a2
        movi    a5, 5
1:      mull    a4, a2, a3              # x = x*(2 - N0*x)
        movi    a6, 2
        sub     a4, a6, a4
        mull    a3, a3, a4
        addi    a5, a5, -1
        bnez    a5, 1b
        neg     a3, a3
        s32i    a3, a8, 4
        movi    a2, BN_R                # R^2 mod N: 1, potem 64n podwojeń
        l32i    a3, a8, 0
        addi    a3, a3, 1
        slli    a3, a3, 2
        call0   mzero
        movi    a2, BN_R
        movi    a3, 1
        s32i    a3, a2, 0
        l32i    a9, a8, 0
        slli    a9, a9, 6
2:      movi    a2, BN_R                # x <<= 1 (słowo n = przeniesienie)
        l32i    a3, a8, 0
        movi    a4, 0
3:      l32i    a5, a2, 0
        slli    a6, a5, 1
        or      a6, a6, a4
        s32i    a6, a2, 0
        srli    a4, a5, 31
        addi    a2, a2, 4
        addi    a3, a3, -1
        bnez    a3, 3b
        s32i    a4, a2, 0
        movi    a2, BN_R
        call0   bn_ge
        beqz    a2, 4f
        movi    a2, BN_R
        call0   bn_sub
4:      addi    a9, a9, -1
        bnez    a9, 2b
        movi    a2, BN_X                # A = X*R mod N
        movi    a3, BN_R
        movi    a4, BN_A
        call0   mont
        movi    a2, BN_O
        movi    a3, BN_A
        l32i    a4, a8, 0
        slli    a4, a4, 2
        call0   wpa_cpy
        l32i    a10, a8, 8              # e: od bitu pod najstarszym
        nsau    a11, a10                # zer z przodu
        movi    a3, 31
        sub     a11, a3, a11            # pozycja najstarszego
5:      beqz    a11, 7f
        addi    a11, a11, -1
        movi    a2, BN_O
        movi    a3, BN_O
        movi    a4, BN_O
        call0   mont
        ssr     a11
        srl     a3, a10
        bbci    a3, 0, 5b
        movi    a2, BN_O
        movi    a3, BN_A
        movi    a4, BN_O
        call0   mont
        j       5b
7:      movi    a2, BN_X                # z postaci Montgomery'ego: * 1
        l32i    a3, a8, 0
        slli    a3, a3, 2
        call0   mzero
        movi    a2, BN_X
        movi    a3, 1
        s32i    a3, a2, 0
        movi    a2, BN_O
        movi    a3, BN_X
        movi    a4, BN_O
        call0   mont
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
bn_z_bajtow:                            # a2 = słowa (n), a3 = bajty BE, a4 = k bajtów
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        s32i    a4, a1, 12
        movi    a3, NBIG
        l32i    a3, a3, 0
        slli    a3, a3, 2
        call0   mzero
        l32i    a2, a1, 4
        l32i    a3, a1, 8
        l32i    a4, a1, 12
        add     a3, a3, a4              # od końca: najmłodszy bajt
        movi    a5, 0
1:      beqz    a4, 2f
        addi    a3, a3, -1
        l8ui    a6, a3, 0
        add     a7, a2, a5              # liczba LE w słowach LE = bajty od najmłodszego
        s8i     a6, a7, 0
        addi    a5, a5, 1
        addi    a4, a4, -1
        j       1b
2:      l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
bn_do_bajtow:                           # a2 = bajty BE (k), a3 = słowa, a4 = k
        add     a2, a2, a4
1:      beqz    a4, 2f
        addi    a2, a2, -1
        l8ui    a5, a3, 0
        s8i     a5, a2, 0
        addi    a3, a3, 1
        addi    a4, a4, -1
        j       1b
2:      ret

# ─── AES-GCM (H, J0, GHASH bit po bicie) ───
        .align  4
gf_mul:                                 # a2 = Y (4 słowa BE) *= H (a3, 4 słowa BE)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        s32i    a2, a1, 20
        l32i    a4, a3, 0               # V = H
        l32i    a5, a3, 4
        l32i    a6, a3, 8
        l32i    a7, a3, 12
        movi    a11, S_GZ               # Z = 0
        movi    a3, 0
        s32i    a3, a11, 0
        s32i    a3, a11, 4
        s32i    a3, a11, 8
        s32i    a3, a11, 12
        mov     a10, a2
        movi    a9, 4
        s32i    a9, a1, 24
1:      l32i    a8, a10, 0
        movi    a9, 32
2:      bgez    a8, 3f                  # bit Y = 1 -> Z ^= V
        l32i    a3, a11, 0
        xor     a3, a3, a4
        s32i    a3, a11, 0
        l32i    a3, a11, 4
        xor     a3, a3, a5
        s32i    a3, a11, 4
        l32i    a3, a11, 8
        xor     a3, a3, a6
        s32i    a3, a11, 8
        l32i    a3, a11, 12
        xor     a3, a3, a7
        s32i    a3, a11, 12
3:      extui   a3, a7, 0, 1            # V >>= 1, redukcja R = E1 || 0^120
        ssai    1
        src     a7, a6, a7
        src     a6, a5, a6
        src     a5, a4, a5
        srli    a4, a4, 1
        beqz    a3, 4f
        movi    a3, 0xE1000000
        xor     a4, a4, a3
4:      slli    a8, a8, 1
        addi    a9, a9, -1
        bnez    a9, 2b
        addi    a10, a10, 4
        l32i    a9, a1, 24
        addi    a9, a9, -1
        s32i    a9, a1, 24
        bnez    a9, 1b
        l32i    a2, a1, 20              # Y = Z
        l32i    a3, a11, 0
        s32i    a3, a2, 0
        l32i    a3, a11, 4
        s32i    a3, a2, 4
        l32i    a3, a11, 8
        s32i    a3, a2, 8
        l32i    a3, a11, 12
        s32i    a3, a2, 12
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
gcm_wch:                                # a2 = kontekst, a3 = dane, a4 = n (<= 16): Y = (Y ^ blok) * H
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        mov     a8, a2
        mov     a9, a4
        addi    a2, a8, G_TMP
        call0   wpa_cpy
        movi    a3, 16
        sub     a3, a3, a9
        call0   mzero
        movi    a9, 0
1:      addi    a2, a8, G_TMP
        add     a2, a2, a9
        call0   ld_be
        addi    a3, a8, G_Y
        add     a3, a3, a9
        l32i    a4, a3, 0
        xor     a4, a4, a2
        s32i    a4, a3, 0
        addi    a9, a9, 4
        bnei    a9, 16, 1b
        addi    a2, a8, G_Y
        addi    a3, a8, G_H
        call0   gf_mul
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
gcm_init:                               # a2 = kontekst, a3 = klucz 16, a4 = sól 4
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a4, a1, 8
        mov     a8, a2
        addi    a2, a8, G_KEY
        movi    a4, 16
        call0   wpa_cpy
        addi    a2, a8, G_SALT
        l32i    a3, a1, 8
        movi    a4, 4
        call0   wpa_cpy
        movi    a2, 0
        s32i    a2, a8, G_SEQ
        addi    a2, a8, G_TMP           # H = E(K, 0)
        movi    a3, 16
        call0   mzero
        addi    a2, a8, G_KEY
        movi    a3, 0
        call0   aes_klucz
        addi    a2, a8, G_TMP
        mov     a3, a2
        call0   aes_blok
        movi    a5, 0
1:      addi    a2, a8, G_TMP
        add     a2, a2, a5
        call0   ld_be
        addi    a3, a8, G_H
        add     a3, a3, a5
        s32i    a2, a3, 0
        addi    a5, a5, 4
        bnei    a5, 16, 1b
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
gcm_start:                              # a2 = kontekst, a3 = nonce 8, a4 = typ, a5 = długość jawnego tekstu
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a4, a1, 8
        s32i    a5, a1, 12
        s32i    a3, a1, 16
        mov     a8, a2
        addi    a2, a8, G_J0            # J0 = sól || nonce || 00000001
        addi    a3, a8, G_SALT
        movi    a4, 4
        call0   wpa_cpy
        l32i    a3, a1, 16
        movi    a4, 8
        call0   wpa_cpy
        movi    a3, 0
        s8i     a3, a2, 0
        s8i     a3, a2, 1
        s8i     a3, a2, 2
        movi    a3, 1
        s8i     a3, a2, 3
        addi    a2, a8, G_CTR           # licznik danych od 2
        addi    a3, a8, G_J0
        movi    a4, 16
        call0   wpa_cpy
        movi    a3, 2
        s8i     a3, a8, G_CTR+15
        movi    a3, 0
        s32i    a3, a8, G_Y
        s32i    a3, a8, G_Y+4
        s32i    a3, a8, G_Y+8
        s32i    a3, a8, G_Y+12
        s32i    a3, a8, G_LEN
        addi    a2, a1, 16              # AAD: seq (8 BE) typ 03 03 długość (2)
        movi    a3, 16
        call0   mzero                   # (16..31 na stosie: wolne po odczycie nonce)
        l32i    a2, a8, G_SEQ
        addi    a3, a1, 20
        call0   st_be
        l32i    a2, a1, 8
        s8i     a2, a1, 24
        movi    a2, 3
        s8i     a2, a1, 25
        s8i     a2, a1, 26
        l32i    a2, a1, 12
        s8i     a2, a1, 28
        srli    a2, a2, 8
        s8i     a2, a1, 27
        mov     a2, a8
        addi    a3, a1, 16
        movi    a4, 13
        call0   gcm_wch
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 32
        ret

        .align  4
gcm_blk:                                # a2 = kontekst, a3 = dane (w miejscu), a4 = n (1..16), a5 = 1 szyfruj / 0 deszyfruj
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a5, a1, 16
        mov     a8, a2
        mov     a9, a3
        mov     a10, a4
        addi    a2, a8, G_KEY           # KS = E(K, CTR), CTR++
        movi    a3, 0
        call0   aes_klucz
        addi    a2, a8, G_CTR
        addi    a3, a8, G_KS
        call0   aes_blok
        addi    a2, a8, G_CTR+12
        call0   ld_be
        addi    a2, a2, 1
        addi    a3, a8, G_CTR+12
        call0   st_be
        l32i    a5, a1, 16
        bnez    a5, 1f
        mov     a2, a8                  # deszyfrowanie: GHASH z szyfrogramu
        mov     a3, a9
        mov     a4, a10
        call0   gcm_wch
1:      mov     a2, a9
        addi    a3, a8, G_KS
        mov     a4, a10
        call0   wpa_xor
        l32i    a5, a1, 16
        beqz    a5, 2f
        mov     a2, a8
        mov     a3, a9
        mov     a4, a10
        call0   gcm_wch
2:      l32i    a2, a8, G_LEN
        add     a2, a2, a10
        s32i    a2, a8, G_LEN
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 32
        ret

        .align  4
gcm_tag:                                # a2 = kontekst, a3 = znacznik 16 B; seq++
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a3, a1, 8
        s32i    a9, a1, 12
        mov     a8, a2
        l32i    a2, a8, G_Y+4           # długości: AAD 13 B, dane
        movi    a3, 13*8
        xor     a2, a2, a3
        s32i    a2, a8, G_Y+4
        l32i    a2, a8, G_LEN
        slli    a2, a2, 3
        l32i    a3, a8, G_Y+12
        xor     a2, a2, a3
        s32i    a2, a8, G_Y+12
        addi    a2, a8, G_Y
        addi    a3, a8, G_H
        call0   gf_mul
        addi    a2, a8, G_KEY
        movi    a3, 0
        call0   aes_klucz
        addi    a2, a8, G_J0
        addi    a3, a8, G_KS
        call0   aes_blok
        movi    a9, 0                   # znacznik = E(K, J0) ^ Y
1:      addi    a3, a8, G_Y
        add     a3, a3, a9
        l32i    a2, a3, 0
        l32i    a3, a1, 8
        add     a3, a3, a9
        call0   st_be
        addi    a9, a9, 4
        bnei    a9, 16, 1b
        l32i    a2, a1, 8
        addi    a3, a8, G_KS
        movi    a4, 16
        call0   wpa_xor
        l32i    a2, a8, G_SEQ
        addi    a2, a2, 1
        s32i    a2, a8, G_SEQ
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 12
        addi    a1, a1, 16
        ret

# ─── samosprawdzenie: wget t ───
        .align  4
tls_test:                               # -> wypisuje OK/BLAD dla SHA-256, HMAC, PRF, GCM, RSA
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        movi    a2, S_HC2               # SHA-256("abc")
        call0   sha_init
        movi    a2, S_HC2
        movi    a3, tv_abc
        movi    a4, 3
        call0   sha_upd
        movi    a2, S_HC2
        movi    a3, S_H32
        call0   sha_fin
        movi    a2, s_tsha
        movi    a3, tv_sha
        movi    a4, 32
        call0   tt_wynik
        movi    a2, tv_jefe             # HMAC (RFC 4231, przypadek 2)
        movi    a3, 4
        movi    a4, tv_jefe+4
        movi    a5, 28
        movi    a6, S_H32
        call0   hmac256
        movi    a2, s_thm
        movi    a3, tv_hmac
        movi    a4, 32
        call0   tt_wynik
        movi    a2, S_SEED              # PRF: sekret 00..2F, "master secret" + 00..3F
        movi    a3, s_tlms
        movi    a4, 13
        call0   wpa_cpy
        movi    a3, 0
1:      s8i     a3, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        bnei    a3, 64, 1b
        movi    a2, S_PMS
        movi    a3, 0
2:      add     a4, a2, a3
        s8i     a3, a4, 0
        addi    a3, a3, 1
        movi    a4, 48
        bne     a3, a4, 2b
        movi    a2, S_PMS
        movi    a3, 48
        movi    a4, S_SEED
        movi    a5, 77
        movi    a6, S_MS
        movi    a7, 48
        call0   prf
        movi    a2, s_tprf
        movi    a3, tv_prf
        movi    a4, 48
        movi    a8, S_MS
        call0   tt_wynik8
        movi    a2, S_GC                # GCM: klucz 00..0F, sól A0..A3, seq 5, typ 23
        movi    a3, S_SEED+13
        movi    a4, tv_salt
        call0   gcm_init
        movi    a2, 5
        movi    a3, S_GC
        s32i    a2, a3, G_SEQ
        movi    a2, S_H32               # nonce = seq BE
        movi    a3, 8
        call0   mzero
        movi    a2, 5
        movi    a3, S_H32+4
        call0   st_be
        movi    a2, S_GC
        movi    a3, S_H32
        movi    a4, 23
        movi    a5, 33
        call0   gcm_start
        movi    a2, NOUT
        movi    a3, tv_gpt
        movi    a4, 33
        call0   wpa_cpy
        movi    a8, 0
3:      movi    a2, S_GC
        movi    a3, NOUT
        add     a3, a3, a8
        movi    a4, 33
        sub     a4, a4, a8
        movi    a5, 16
        minu    a4, a4, a5
        add     a8, a8, a4
        movi    a5, 1
        call0   gcm_blk
        movi    a2, 33
        bltu    a8, a2, 3b
        movi    a2, S_GC
        movi    a3, NOUT+33
        call0   gcm_tag
        movi    a2, s_tgcm
        movi    a3, tv_gcm
        movi    a4, 49
        movi    a8, NOUT
        call0   tt_wynik8
        movi    a2, NBIG                # RSA 512 b
        movi    a3, 16
        s32i    a3, a2, 0
        movi    a3, 65537
        s32i    a3, a2, 8
        movi    a2, BN_N
        movi    a3, tv_n
        movi    a4, 64
        call0   bn_z_bajtow
        movi    a2, NOUT                # x = 01 02 .. 40
        movi    a3, 1
4:      s8i     a3, a2, 0
        addi    a2, a2, 1
        addi    a3, a3, 1
        movi    a4, 65
        bne     a3, a4, 4b
        movi    a2, BN_X
        movi    a3, NOUT
        movi    a4, 64
        call0   bn_z_bajtow
        call0   rsa_pot
        movi    a2, NOUT
        movi    a3, BN_O
        movi    a4, 64
        call0   bn_do_bajtow
        movi    a2, s_trsa
        movi    a3, tv_y
        movi    a4, 64
        movi    a8, NOUT
        call0   tt_wynik8
        movi    a2, NOUT+0x200          # X25519 (RFC 7748 5.2 i 6.1): wektory z IRAM
        movi    a3, tv_x
        movi    a4, 40
1:      l32i    a5, a3, 0
        s32i    a5, a2, 0
        addi    a2, a2, 4
        addi    a3, a3, 4
        addi    a4, a4, -1
        bnez    a4, 1b
        call0   us_now
        s32i    a2, a1, 8
        movi    a2, NOUT
        movi    a3, NOUT+0x200
        movi    a4, NOUT+0x220
        call0   x25519
        call0   us_now
        l32i    a3, a1, 8
        sub     a2, a2, a3
        s32i    a2, a1, 8
        movi    a2, s_tx1
        movi    a3, NOUT+0x240
        movi    a4, 32
        movi    a8, NOUT
        call0   tt_wynik8
        movi    a2, NOUT+64             # klucz publiczny Alicji = X25519(a, 9)
        movi    a3, 9
        s8i     a3, a2, 0
        addi    a2, a2, 1
        movi    a3, 31
        call0   mzero
        movi    a2, NOUT
        movi    a3, NOUT+0x260
        movi    a4, NOUT+64
        call0   x25519
        movi    a2, s_tx2
        movi    a3, NOUT+0x280
        movi    a4, 32
        movi    a8, NOUT
        call0   tt_wynik8
        l32i    a2, a1, 8
        call0   pdec
        movi    a2, s_txus
        call0   puts
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret
tt_wynik:                               # a2 = nazwa, a3 = wzorzec, a4 = n; porównaj z S_H32
        movi    a8, S_H32
tt_wynik8:                              # ... z a8 (a8 zachowane przez wywołującego tls_test)
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a3, a1, 4
        s32i    a4, a1, 8
        call0   puts
        l32i    a3, a1, 4
        l32i    a4, a1, 8
        mov     a2, a8
1:      l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 2f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        bnez    a4, 1b
        movi    a2, s_tok
        j       3f
2:      movi    a2, s_tbl
3:      call0   puts
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .section .rodata
        .align  4
s256_iv:   .word 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
s256_k:    .word 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5
          .word 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174
          .word 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da
          .word 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967
          .word 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85
          .word 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070
          .word 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3
          .word 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
sha_80:   .byte 0x80, 0
tv_abc:   .ascii "abc"
tv_sha:   .byte 0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23
          .byte 0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad
tv_jefe:  .ascii "Jefewhat do ya want for nothing?"
tv_hmac:  .byte 0x5b,0xdc,0xc1,0x46,0xbf,0x60,0x75,0x4e,0x6a,0x04,0x24,0x26,0x08,0x95,0x75,0xc7
          .byte 0x5a,0x00,0x3f,0x08,0x9d,0x27,0x39,0x83,0x9d,0xec,0x58,0xb9,0x64,0xec,0x38,0x43
tv_prf:   .byte 0x2b,0x7c,0xcc,0xb6,0xd4,0x8a,0xdb,0x86,0x92,0xdf,0x64,0x0b,0x92,0x52,0x50,0x2f
          .byte 0xb0,0x00,0xfd,0x68,0xfb,0x2d,0xc4,0xb6,0xa8,0xcd,0x67,0xd8,0x70,0x49,0x2f,0x38
          .byte 0xe4,0xc5,0xdd,0x50,0x9b,0xa7,0xc4,0x86,0x3c,0x00,0x3c,0x07,0xd2,0x3f,0x9a,0x3b
tv_salt:  .byte 0xA0,0xA1,0xA2,0xA3
tv_gpt:   .ascii "ZIARNO GCM test, 33 bajty danych!"
tv_gcm:   .byte 0x8b,0x57,0xd2,0xec,0x68,0x90,0x65,0xa1,0xc9,0x1b,0xce,0xb0,0x57,0x3d,0xe8,0xe6
          .byte 0xfb,0x9e,0x03,0x83,0x69,0xd4,0x05,0x31,0x1b,0x3f,0x2a,0x62,0xe8,0xdf,0xce,0x60
          .byte 0x01,0xe6,0x3b,0x7d,0x00,0x70,0x28,0x88,0xb9,0x5b,0xea,0x38,0xd5,0x8f,0xff,0x52,0x77
tv_n:     .byte 0x7d,0x2b,0xe5,0x74,0x25,0x69,0xab,0xe2,0x35,0xb6,0xd2,0xbd,0xab,0x82,0xb6,0x10
          .byte 0xf5,0x86,0x22,0x82,0xb9,0xa1,0xa7,0x5a,0xac,0x22,0xf6,0x72,0xcb,0xf9,0x7c,0x33
          .byte 0x9a,0x4a,0xf3,0x47,0x18,0xbe,0xb8,0x0c,0x25,0x95,0x3e,0x35,0x2f,0xe1,0xe2,0xdb
          .byte 0x92,0x83,0xde,0x56,0xdf,0x4a,0x1a,0x72,0x90,0xc7,0xf4,0xe8,0x27,0x61,0xd4,0x5b
tv_y:     .byte 0x18,0x66,0x3a,0x15,0xce,0xf6,0xf4,0x2c,0xde,0x2b,0x9a,0x18,0xb1,0xae,0xa9,0x48
          .byte 0x46,0x89,0x8a,0x31,0xf1,0x4e,0x01,0xf1,0x5f,0xb9,0xca,0xed,0x53,0xfd,0xfe,0xed
          .byte 0xaa,0x22,0xe0,0x06,0xd0,0xc1,0x26,0x92,0xfa,0x86,0xa7,0xce,0xa9,0x0d,0xa6,0xd6
          .byte 0x28,0xdf,0xd7,0xdd,0x4b,0xee,0xd0,0xd6,0x51,0xfc,0x90,0x9c,0xbb,0x35,0x9a,0xce
s_tlms:   .ascii "master secret"
s_tlke:   .ascii "key expansion"
s_tlcf:   .ascii "client finished"
s_tlsf:   .ascii "server finished"
s_tsha:   .asciz "SHA-256 "
s_thm:    .asciz "HMAC "
s_tprf:   .asciz "PRF "
s_tgcm:   .asciz "AES-GCM "
s_trsa:   .asciz "RSA "
s_tx1:    .asciz "X25519 "
s_tx2:    .asciz "X25519 klucz "
s_txus:   .asciz " us (X25519)\n"
s_tok:    .asciz "OK\n"
s_tbl:    .asciz "BLAD\n"
        .text
        .text                           # wektory X25519 w IRAM (DRAM pełny): kopiowane słowami
        .align  4
tv_x:                                   # X25519: k, u, wynik, klucz Alicji, jej publiczny
        .byte   0xa5, 0x46, 0xe3, 0x6b, 0xf0, 0x52, 0x7c, 0x9d, 0x3b, 0x16, 0x15, 0x4b, 0x82, 0x46, 0x5e, 0xdd
        .byte   0x62, 0x14, 0x4c, 0x0a, 0xc1, 0xfc, 0x5a, 0x18, 0x50, 0x6a, 0x22, 0x44, 0xba, 0x44, 0x9a, 0xc4
        .byte   0xe6, 0xdb, 0x68, 0x67, 0x58, 0x30, 0x30, 0xdb, 0x35, 0x94, 0xc1, 0xa4, 0x24, 0xb1, 0x5f, 0x7c
        .byte   0x72, 0x66, 0x24, 0xec, 0x26, 0xb3, 0x35, 0x3b, 0x10, 0xa9, 0x03, 0xa6, 0xd0, 0xab, 0x1c, 0x4c
        .byte   0xc3, 0xda, 0x55, 0x37, 0x9d, 0xe9, 0xc6, 0x90, 0x8e, 0x94, 0xea, 0x4d, 0xf2, 0x8d, 0x08, 0x4f
        .byte   0x32, 0xec, 0xcf, 0x03, 0x49, 0x1c, 0x71, 0xf7, 0x54, 0xb4, 0x07, 0x55, 0x77, 0xa2, 0x85, 0x52
        .byte   0x77, 0x07, 0x6d, 0x0a, 0x73, 0x18, 0xa5, 0x7d, 0x3c, 0x16, 0xc1, 0x72, 0x51, 0xb2, 0x66, 0x45
        .byte   0xdf, 0x4c, 0x2f, 0x87, 0xeb, 0xc0, 0x99, 0x2a, 0xb1, 0x77, 0xfb, 0xa5, 0x1d, 0xb9, 0x2c, 0x2a
        .byte   0x85, 0x20, 0xf0, 0x09, 0x89, 0x30, 0xa7, 0x54, 0x74, 0x8b, 0x7d, 0xdc, 0xb4, 0x3e, 0xf7, 0x5a
        .byte   0x0d, 0xbf, 0x3a, 0x0d, 0x26, 0x38, 0x1a, 0xf4, 0xeb, 0xa4, 0xa9, 0x8e, 0xaa, 0x9b, 0x4e, 0x6a
