# ═══ X.509: sprawdzanie łańcucha certyfikatów serwera TLS ═════════════
#  x5_lan: od certyfikatu serwera w górę. Certyfikat z kluczem zaufanego korzenia (src/ca.inc,
#  tools/mkca.py) kończy łańcuch. Inaczej wystawca = następny certyfikat z łańcucha (subject ==
#  issuer, musi mieć basicConstraints cA) albo korzeń o tym samym skrócie nazwy wystawcy.
#  Podpis: sha256WithRSAEncryption (PKCS#1 v1.5). Nazwa hosta: subjectAltName dNSName, '*.' tylko
#  skrajna lewa etykieta. Dat ważności nie sprawdzamy (brak pewnego zegara). Model: tools/mkca.py.
#  Wyłączenie: słowo `tlsca` ( 0 -- ). Konwencja: call0, a2..a7 niszczone, a8..a11 zachowane.

        .section .t2, "ax"

        .equ XC,     NOUT+0x1000        # rozbiór bieżącego certyfikatu (64 B)
        .equ XN,     NOUT+0x1040        # następnego
        .equ X_TBS,  0                  # tbsCertificate: początek TLV, długość TLV
        .equ X_TBSL, 4
        .equ X_ALG,  8                  # 1 = sha256WithRSAEncryption
        .equ X_SIG,  12
        .equ X_SIGL, 16
        .equ X_ISS,  20                 # issuer: TLV
        .equ X_ISSL, 24
        .equ X_SUB,  28                 # subject: TLV
        .equ X_SUBL, 32
        .equ X_N,    36                 # moduł RSA (bez zer z przodu)
        .equ X_NL,   40
        .equ X_E,    44
        .equ X_CA,   48                 # basicConstraints cA
        .equ X_SAN,  52                 # treść subjectAltName (SEQUENCE)
        .equ X_SANL, 56
        .equ TLSP_W, TLSP+68            # 1 = sprawdzanie wyłączone (tlsca)

        .align  4
x5_tlv:                                 # a2 = TLV -> a2 = treść, a3 = długość, a4 = znacznik, a5 = koniec
        l8ui    a4, a2, 0
        l8ui    a3, a2, 1
        addi    a2, a2, 2
        bltui   a3, 128, 3f
        extui   a6, a3, 0, 7            # 0x81 / 0x82: długość w 1-2 bajtach
        movi    a3, 0
        bgeui   a6, 3, 4f
1:      beqz    a6, 3f
        l8ui    a5, a2, 0
        slli    a3, a3, 8
        or      a3, a3, a5
        addi    a2, a2, 1
        addi    a6, a6, -1
        j       1b
4:      movi    a3, 0                   # dłuższe: błąd (długość 0)
        movi    a4, 0
3:      add     a5, a2, a3
        ret

        .align  4
x5_rown:                                # a2 = bajty (DRAM), a3 = wzór w IRAM (wyrównany), a4 = n -> a2 = 1 równe
        beqz    a4, 8f
1:      l32i    a5, a3, 0
        movi    a6, 4
2:      l8ui    a7, a2, 0
        xor     a7, a7, a5
        extui   a7, a7, 0, 8
        bnez    a7, 9f
        srli    a5, a5, 8
        addi    a2, a2, 1
        addi    a4, a4, -1
        beqz    a4, 8f
        addi    a6, a6, -1
        bnez    a6, 2b
        addi    a3, a3, 4
        j       1b
8:      movi    a2, 1
        ret
9:      movi    a2, 0
        ret

        .align  4
x5_roz:                                 # a2 = certyfikat (TLV), a3 = struktura -> a2 = 1 ok (klucz RSA)
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        mov     a8, a3
        s32i    a2, a1, 20
        mov     a2, a3
        movi    a3, 64
        call0   mzero
        l32i    a2, a1, 20
        call0   x5_tlv                  # Certificate SEQUENCE
        movi    a6, 0x30
        bne     a4, a6, 8f
        s32i    a2, a8, X_TBS
        mov     a9, a2
        call0   x5_tlv                  # tbsCertificate
        movi    a6, 0x30
        bne     a4, a6, 8f
        sub     a6, a5, a9
        s32i    a6, a8, X_TBSL
        mov     a9, a2                  # a9 = pola tbs
        mov     a10, a5                 # a10 = koniec tbs
        mov     a2, a5                  # signatureAlgorithm
        call0   x5_tlv
        mov     a11, a5
        call0   x5_tlv                  # OID
        movi    a6, 9
        bne     a3, a6, 1f
        movi    a3, x5_osha
        movi    a4, 9
        call0   x5_rown
        s32i    a2, a8, X_ALG
1:      mov     a2, a11                 # signatureValue BIT STRING (00 + podpis)
        call0   x5_tlv
        bnei    a4, 3, 8f
        beqz    a3, 8f
        addi    a2, a2, 1
        addi    a3, a3, -1
        s32i    a2, a8, X_SIG
        s32i    a3, a8, X_SIGL
        mov     a2, a9                  # pola tbs: [0] wersja?, numer, algorytm, issuer, ważność, subject, klucz
        call0   x5_tlv
        movi    a6, 0xA0
        bne     a4, a6, 2f
        mov     a2, a5
        call0   x5_tlv                  # numer
2:      mov     a2, a5
        call0   x5_tlv                  # algorytm
        s32i    a5, a8, X_ISS
        mov     a2, a5
        call0   x5_tlv                  # issuer
        l32i    a6, a8, X_ISS
        sub     a7, a5, a6
        s32i    a7, a8, X_ISSL
        mov     a2, a5
        call0   x5_tlv                  # ważność
        s32i    a5, a8, X_SUB
        mov     a2, a5
        call0   x5_tlv                  # subject
        l32i    a6, a8, X_SUB
        sub     a7, a5, a6
        s32i    a7, a8, X_SUBL
        mov     a2, a5
        call0   x5_tlv                  # SubjectPublicKeyInfo
        movi    a6, 0x30
        bne     a4, a6, 8f
        mov     a9, a5                  # a9 = za kluczem (rozszerzenia)
        call0   x5_tlv                  # AlgorithmIdentifier
        mov     a11, a5
        call0   x5_tlv                  # OID rsaEncryption?
        movi    a6, 9
        bne     a3, a6, 8f
        movi    a3, x5_orsa
        movi    a4, 9
        call0   x5_rown
        beqz    a2, 8f
        mov     a2, a11
        call0   x5_tlv                  # BIT STRING
        bnei    a4, 3, 8f
        addi    a2, a2, 1
        call0   x5_tlv                  # SEQUENCE { n, e }
        call0   x5_tlv                  # n
        bnei    a4, 2, 8f
        mov     a11, a5
3:      beqz    a3, 8f                  # bez zer z przodu
        l8ui    a6, a2, 0
        bnez    a6, 4f
        addi    a2, a2, 1
        addi    a3, a3, -1
        j       3b
4:      s32i    a2, a8, X_N
        s32i    a3, a8, X_NL
        movi    a6, 64
        bltu    a3, a6, 8f
        movi    a6, 512
        bltu    a6, a3, 8f
        mov     a2, a11
        call0   x5_tlv                  # e (1..4 B)
        bnei    a4, 2, 8f
        beqz    a3, 8f
        bgeui   a3, 5, 8f
        movi    a6, 0
5:      l8ui    a7, a2, 0
        slli    a6, a6, 8
        or      a6, a6, a7
        addi    a2, a2, 1
        addi    a3, a3, -1
        bnez    a3, 5b
        s32i    a6, a8, X_E
6:      bgeu    a9, a10, 7f             # pozostałe pola tbs: [3] rozszerzenia
        mov     a2, a9
        call0   x5_tlv
        mov     a9, a5
        movi    a6, 0xA3
        bne     a4, a6, 6b
        call0   x5_tlv                  # SEQUENCE rozszerzeń
        mov     a11, a5                 # koniec listy
        mov     a10, a2                 # a10 = bieżące rozszerzenie
61:     bgeu    a10, a11, 7f
        mov     a2, a10
        call0   x5_tlv                  # Extension SEQUENCE
        mov     a10, a5
        call0   x5_tlv                  # OID
        s32i    a2, a1, 24              # treść OID, długość
        s32i    a3, a1, 28
        mov     a2, a5
        call0   x5_tlv                  # critical? albo OCTET STRING
        bnei    a4, 1, 62f
        mov     a2, a5
        call0   x5_tlv
62:     bnei    a4, 4, 61b              # a2 = wartość rozszerzenia
        s32i    a2, a1, 20
        l32i    a3, a1, 28
        bnei    a3, 3, 61b
        l32i    a2, a1, 24
        movi    a3, x5_obc
        movi    a4, 3
        call0   x5_rown
        beqz    a2, 63f
        l32i    a2, a1, 20              # basicConstraints: SEQUENCE { BOOLEAN cA? ... }
        call0   x5_tlv
        beqz    a3, 61b
        call0   x5_tlv
        bnei    a4, 1, 61b
        l8ui    a6, a2, 0
        beqz    a6, 61b
        movi    a6, 1
        s32i    a6, a8, X_CA
        j       61b
63:     l32i    a2, a1, 24
        movi    a3, x5_osan
        movi    a4, 3
        call0   x5_rown
        beqz    a2, 61b
        l32i    a2, a1, 20              # subjectAltName: SEQUENCE nazw
        call0   x5_tlv
        s32i    a2, a8, X_SAN
        s32i    a3, a8, X_SANL
        j       61b
7:      movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
x5_skrot:                               # a2 = dane, a3 = długość -> S_H32 = SHA-256
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a2, a1, 4
        s32i    a3, a1, 8
        movi    a2, S_HC2
        call0   sha_init
        movi    a2, S_HC2
        l32i    a3, a1, 4
        l32i    a4, a1, 8
        call0   sha_upd
        movi    a2, S_HC2
        movi    a3, S_H32
        call0   sha_fin
        l32i    a0, a1, 0
        addi    a1, a1, 16
        ret

        .align  4
x5_kor:                                 # a2 = przesunięcie skrótu w rekordzie (8 nazwa, 40 klucz) -> a2 = rekord / 0
        movi    a3, ca_tab
1:      l32i    a4, a3, 0               # n słów (0 = koniec)
        beqz    a4, 8f
        add     a5, a3, a2
        movi    a6, S_H32
2:      l32i    a4, a5, 0
        l32i    a7, a6, 0
        bne     a4, a7, 3f
        addi    a5, a5, 4
        addi    a6, a6, 4
        movi    a7, S_H32+32
        bltu    a6, a7, 2b
        mov     a2, a3
        ret
3:      l32i    a4, a3, 0
        addx4   a3, a4, a3
        addi    a3, a3, 72
        j       1b
8:      movi    a2, 0
        ret

        .align  4
x5_klc:                                 # a2 = struktura: klucz z certyfikatu -> NBIG, BN_N; a2 = k bajtów
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        mov     a8, a2
        l32i    a3, a8, X_NL
        addi    a3, a3, 3
        srli    a3, a3, 2
        movi    a2, NBIG
        s32i    a3, a2, 0
        l32i    a3, a8, X_E
        s32i    a3, a2, 8
        movi    a2, BN_N
        l32i    a3, a8, X_N
        l32i    a4, a8, X_NL
        call0   bn_z_bajtow
        l32i    a2, a8, X_NL
        l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
x5_klr:                                 # a2 = rekord korzenia (IRAM) -> NBIG, BN_N; a2 = k bajtów
        l32i    a3, a2, 0
        movi    a4, NBIG
        s32i    a3, a4, 0
        l32i    a5, a2, 4
        s32i    a5, a4, 8
        addi    a5, a2, 72
        movi    a6, BN_N
        mov     a7, a3
1:      l32i    a4, a5, 0
        s32i    a4, a6, 0
        addi    a5, a5, 4
        addi    a6, a6, 4
        addi    a7, a7, -1
        bnez    a7, 1b
        slli    a2, a3, 2
        ret

        .align  4
rsa_ver:                                # a2 = podpis (k B), a3 = k; klucz w NBIG/BN_N, skrót w S_H32
        addi    a1, a1, -16             #   -> a2 = 1: PKCS#1 v1.5 z DigestInfo SHA-256
        s32i    a0, a1, 0
        s32i    a9, a1, 4
        mov     a9, a3
        movi    a4, 64
        bltu    a9, a4, 8f
        mov     a3, a2
        movi    a2, BN_X                # s^e mod n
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
        l32i    a9, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
x5_wer:                                 # a2 = struktura, a3 = k (klucz wystawcy już w BN_N) -> a2 = 1 podpis dobry
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a3, a1, 8
        mov     a8, a2
        l32i    a4, a8, X_ALG
        beqz    a4, 8f
        l32i    a4, a8, X_SIGL
        bne     a4, a3, 8f
        l32i    a2, a8, X_TBS
        l32i    a3, a8, X_TBSL
        call0   x5_skrot
        l32i    a2, a8, X_SIG
        l32i    a3, a1, 8
        call0   rsa_ver
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        addi    a1, a1, 16
        ret

        .align  4
x5_mala:                                # a2 = znak -> mała litera
        movi    a3, 'A'
        bltu    a2, a3, 1f
        movi    a3, 'Z'+1
        bgeu    a2, a3, 1f
        addi    a2, a2, 32
1:      ret

        .align  4
x5_nazwa:                               # a2 = nazwa z certyfikatu, a3 = długość, a4 = host (0 na końcu) -> a2 = 1 pasuje
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        mov     a8, a2
        mov     a9, a3
        mov     a10, a4
        bltui   a9, 3, 2f               # "*.x": host bez pierwszej etykiety
        l8ui    a5, a8, 0
        movi    a6, '*'
        bne     a5, a6, 2f
        l8ui    a5, a8, 1
        movi    a6, '.'
        bne     a5, a6, 2f
        addi    a8, a8, 1               # porównaj ".reszta" z hostem od pierwszej kropki
        addi    a9, a9, -1
        mov     a5, a10
1:      l8ui    a6, a5, 0
        beqz    a6, 8f
        movi    a7, '.'
        beq     a6, a7, 11f
        addi    a5, a5, 1
        j       1b
11:     beq     a5, a10, 8f             # pusta pierwsza etykieta
        mov     a10, a5
2:      beqz    a9, 3f                  # porównanie bez wielkości liter, cała długość
        l8ui    a2, a10, 0
        beqz    a2, 8f
        call0   x5_mala
        s32i    a2, a1, 16
        l8ui    a2, a8, 0
        call0   x5_mala
        l32i    a3, a1, 16
        bne     a2, a3, 8f
        addi    a8, a8, 1
        addi    a9, a9, -1
        addi    a10, a10, 1
        j       2b
3:      l8ui    a2, a10, 0
        bnez    a2, 8f
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        addi    a1, a1, 32
        ret

        .align  4
x5_host:                                # XC: subjectAltName zawiera nq_host? -> a2 = 1
        addi    a1, a1, -16
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        movi    a2, XC
        l32i    a8, a2, X_SAN
        l32i    a9, a2, X_SANL
        add     a9, a8, a9
1:      bgeu    a8, a9, 8f
        mov     a2, a8
        call0   x5_tlv
        mov     a8, a5
        movi    a6, 0x82                # dNSName
        bne     a4, a6, 1b
        movi    a4, nq_host
        call0   x5_nazwa
        beqz    a2, 1b
        movi    a2, 1
        j       9f
8:      movi    a2, 0
9:      l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        addi    a1, a1, 16
        ret

        .align  4
x5_dl3:                                 # a2 = 3 bajty długości (BE) -> a2 = wartość
        l8ui    a3, a2, 0
        l8ui    a4, a2, 1
        l8ui    a5, a2, 2
        slli    a3, a3, 16
        slli    a4, a4, 8
        or      a3, a3, a4
        or      a2, a3, a5
        ret

        .align  4
x5_lan:                                 # a2 = wiadomość Certificate -> a2 = 0 ok, -10 łańcuch, -11 nazwa hosta
        addi    a1, a1, -32
        s32i    a0, a1, 0
        s32i    a8, a1, 4
        s32i    a9, a1, 8
        s32i    a10, a1, 12
        s32i    a11, a1, 16
        movi    a3, TLSP_W
        l32i    a3, a3, 0
        bnez    a3, 70f                 # tlsca 0: bez sprawdzania
        mov     a8, a2
        addi    a2, a8, 4
        call0   x5_dl3
        addi    a9, a8, 7               # a9 = długość następnego certyfikatu (3 B)
        add     a10, a9, a2             # a10 = koniec listy
        movi    a11, 6                  # najwyżej 6 kroków
        bgeu    a9, a10, 80f
        addi    a2, a9, 3               # certyfikat serwera
        movi    a3, XC
        call0   x5_roz
        beqz    a2, 80f
        mov     a2, a9
        call0   x5_dl3
        add     a9, a9, a2
        addi    a9, a9, 3
        call0   x5_host
        beqz    a2, 81f
1:      movi    a2, XC                  # klucz bieżącego = klucz korzenia? -> zaufany
        l32i    a3, a2, X_NL
        l32i    a2, a2, X_N
        call0   x5_skrot
        movi    a2, 40
        call0   x5_kor
        bnez    a2, 70f
        addi    a11, a11, -1
        beqz    a11, 80f
        bgeu    a9, a10, 3f             # następny certyfikat jako wystawca?
        addi    a2, a9, 3
        movi    a3, XN
        call0   x5_roz
        beqz    a2, 3f
        movi    a2, XN
        movi    a3, XC
        l32i    a4, a2, X_SUBL
        l32i    a5, a3, X_ISSL
        bne     a4, a5, 3f
        l32i    a2, a2, X_SUB
        l32i    a3, a3, X_ISS
2:      beqz    a4, 21f
        l8ui    a5, a2, 0
        l8ui    a6, a3, 0
        bne     a5, a6, 3f
        addi    a2, a2, 1
        addi    a3, a3, 1
        addi    a4, a4, -1
        j       2b
21:     movi    a2, XN                  # wystawca z łańcucha: musi być CA
        l32i    a3, a2, X_CA
        beqz    a3, 80f
        call0   x5_klc
        mov     a3, a2
        movi    a2, XC
        call0   x5_wer
        beqz    a2, 80f
        movi    a2, XC                  # XN -> XC
        movi    a3, XN
        movi    a4, 64
        call0   wpa_cpy
        mov     a2, a9
        call0   x5_dl3
        add     a9, a9, a2
        addi    a9, a9, 3
        j       1b
3:      movi    a2, XC                  # wystawca = korzeń o tej nazwie
        l32i    a3, a2, X_ISSL
        l32i    a2, a2, X_ISS
        call0   x5_skrot
        movi    a2, 8
        call0   x5_kor
        beqz    a2, 80f
        call0   x5_klr
        mov     a3, a2
        movi    a2, XC
        call0   x5_wer
        beqz    a2, 80f
70:     movi    a2, 0
        j       90f
80:     movi    a2, -10
        j       90f
81:     movi    a2, -11
90:     l32i    a0, a1, 0
        l32i    a8, a1, 4
        l32i    a9, a1, 8
        l32i    a10, a1, 12
        l32i    a11, a1, 16
        addi    a1, a1, 32
        ret

        .align  4
w_tlsca:                                # tlsca ( 0|1 -- ) sprawdzanie certyfikatów: 1 tak (domyślnie), 0 nie
        ENT
        call0   pd_pop
        movi    a3, TLSP_W
        movi    a4, 1
        beqz    a2, 1f
        movi    a4, 0
1:      s32i    a4, a3, 0
        LEAVE

        .align  4
x5_osha: .byte 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0b, 0, 0, 0
x5_orsa: .byte 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0, 0, 0
x5_obc:  .byte 0x55, 0x1d, 0x13, 0
x5_osan: .byte 0x55, 0x1d, 0x11, 0
        .align  4
s_we10:  .asciz "TLS: certyfikat nie prowadzi do zaufanego korzenia (tlsca 0 = bez sprawdzania)\n"
        .align  4
s_we11:  .asciz "TLS: certyfikat wystawiony dla innej nazwy\n"
        .align  4
s_wuzy:  .asciz "wget https://host/sciezka | http://... | wget t (test kryptografii)\n"
        .align  4
        .include "ca.inc"
        .align  4
