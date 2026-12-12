#!/usr/bin/env python3
"""Zaufane korzenie RSA dla weryfikacji certyfikatów TLS (src/x509.S) + model odniesienia.

  mkca.py                      -> src/ca.inc z korzeni z listy KORZENIE (/etc/ssl/certs)
  mkca.py --sprawdz host a.pem b.pem ...   -> wynik weryfikacji łańcucha tym samym algorytmem co płytka

Rekord korzenia w ca.inc (słowa): n słów modułu, e, SHA-256(subject DER) 8 słów,
SHA-256(bajtów modułu) 8 słów, moduł n słów (LE, najmłodsze słowo pierwsze). Koniec: słowo 0.

Algorytm (jak w x509.S): certyfikaty od serwera w górę; certyfikat, którego klucz jest kluczem
korzenia, kończy łańcuch (zaufany). Inaczej wystawca = następny certyfikat, jeśli jego subject
== issuer (musi mieć basicConstraints cA), albo korzeń o tym samym skrócie nazwy.
Podpis: sha256WithRSAEncryption, PKCS#1 v1.5. Nazwa hosta: subjectAltName dNSName, '*.' tylko
skrajna lewa etykieta. Daty ważności NIE są sprawdzane (płytka nie ma pewnego zegara)."""
import sys, os, hashlib, base64, re

KORZENIE = ["ISRG_Root_X1", "GTS_Root_R1", "DigiCert_Global_Root_G2", "HARICA_TLS_RSA_Root_CA_2021",
            "GlobalSign_Root_CA_-_R3", "USERTrust_RSA_Certification_Authority", "Amazon_Root_CA_1",
            "Microsoft_RSA_Root_Certificate_Authority_2017"]
OID_RSA = bytes.fromhex("2a864886f70d010101")
OID_SHA256RSA = bytes.fromhex("2a864886f70d01010b")
OID_BC = bytes.fromhex("551d13")
OID_SAN = bytes.fromhex("551d11")
DI = bytes.fromhex("3031300d060960864801650304020105000420")


def tlv(b, p):
    """-> (tag, początek treści, długość treści, koniec)"""
    tag = b[p]; n = b[p + 1]; p += 2
    if n & 0x80:
        k = n & 0x7F; n = int.from_bytes(b[p:p + k], "big"); p += k
    return tag, p, n, p + n


def dzieci(b, p, kon):
    while p < kon:
        t = tlv(b, p); yield (p,) + t; p = t[3]


def rozbierz(der):
    _, p, _, _ = tlv(der, 0)
    tbs0 = p; _, tp, _, tbs1 = tlv(der, p)
    _, sa, sl, se = tlv(der, tbs1)
    _, op, on, _ = tlv(der, sa)
    _, sp, sn, _ = tlv(der, se)                         # BIT STRING
    pola = list(dzieci(der, tp, tbs1))
    i = 1 if pola[0][1] == 0xA0 else 0                  # [0] wersja
    issuer, subject, spki = pola[i + 2], pola[i + 4], pola[i + 5]
    c = {"tbs": der[tbs0:tbs1], "alg": der[op:op + on], "sig": der[sp + 1:sp + sn],
         "issuer": der[issuer[0]:issuer[4]], "subject": der[subject[0]:subject[4]], "ca": False, "dns": []}
    _, ap, _, ae = tlv(der, spki[2])                    # AlgorithmIdentifier, za nim BIT STRING
    _, oidp, oidn, _ = tlv(der, ap)
    c["rsa"] = der[oidp:oidp + oidn] == OID_RSA
    if c["rsa"]:
        _, bp, bn, _ = tlv(der, ae)
        _, qp, _, _ = tlv(der, bp + 1)
        _, np_, nn, ne = tlv(der, qp)
        _, ep, en, _ = tlv(der, ne)
        m = der[np_:np_ + nn].lstrip(b"\0")
        c["n"], c["e"] = m, int.from_bytes(der[ep:ep + en], "big")
    for pole in pola[i + 6:]:
        if pole[1] != 0xA3:
            continue
        _, xp, _, xe = tlv(der, pole[2])
        for e in dzieci(der, xp, xe):
            el = list(dzieci(der, e[2], e[4]))
            oid = der[el[0][2]:el[0][4]]
            wart = el[-1]                                # OCTET STRING
            if oid == OID_BC:
                _, sq, _, sqe = tlv(der, wart[2])
                for x in dzieci(der, sq, sqe):
                    if x[1] == 1 and der[x[2]] != 0:
                        c["ca"] = True
            if oid == OID_SAN:
                _, sq, _, sqe = tlv(der, wart[2])
                for x in dzieci(der, sq, sqe):
                    if x[1] == 0x82:
                        c["dns"].append(der[x[2]:x[4]].decode().lower())
    return c


def podpis_ok(c, n, e):
    if c["alg"] != OID_SHA256RSA:
        return False
    k = len(n); s = int.from_bytes(c["sig"], "big")
    m = pow(s, e, int.from_bytes(n, "big")).to_bytes(k, "big")
    return m == b"\0\1" + b"\xff" * (k - 3 - len(DI) - 32) + b"\0" + DI + hashlib.sha256(c["tbs"]).digest()


def host_ok(dns, host):
    host = host.lower()
    for d in dns:
        if d == host:
            return True
        if d.startswith("*.") and "." in host and host.split(".", 1)[1] == d[2:]:
            return True
    return False


def wczytaj_pem(f):
    t = open(f).read()
    return [base64.b64decode("".join(m.split())) for m in
            re.findall(r"-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----", t, re.S)]


def korzenie():
    w = []
    for k in KORZENIE:
        c = rozbierz(wczytaj_pem(f"/etc/ssl/certs/{k}.pem")[0])
        assert c["rsa"], k
        w.append((k, c))
    return w


def sprawdz(host, lancuch, kor):
    """-> 0 ok, kod błędu jak na płytce (-10 łańcuch, -11 nazwa hosta)"""
    cs = [rozbierz(d) for d in lancuch]
    if not cs[0]["rsa"] or not host_ok(cs[0]["dns"], host):
        return -11
    klucze = {hashlib.sha256(c["n"]).digest(): c for _, c in kor}
    nazwy = {hashlib.sha256(c["subject"]).digest(): c for _, c in kor}
    for i, c in enumerate(cs):
        if not c["rsa"]:
            return -10
        if hashlib.sha256(c["n"]).digest() in klucze:
            return 0
        nast = cs[i + 1] if i + 1 < len(cs) else None
        if nast is not None and nast["subject"] == c["issuer"]:
            if not nast["rsa"] or not nast["ca"] or not podpis_ok(c, nast["n"], nast["e"]):
                return -10
            continue
        r = nazwy.get(hashlib.sha256(c["issuer"]).digest())
        return 0 if r is not None and podpis_ok(c, r["n"], r["e"]) else -10
    return -10


def generuj(wy):
    kor = korzenie()
    with open(wy, "w") as f:
        f.write("# Wygenerowane: tools/mkca.py — nie edytować. Zaufane korzenie RSA (x509.S).\n")
        f.write("        .align 4\nca_tab:\n")
        for k, c in kor:
            n = c["n"]; nw = (len(n) + 3) // 4
            le = n[::-1] + b"\0" * (nw * 4 - len(n))
            sl = [int.from_bytes(le[i:i + 4], "little") for i in range(0, len(le), 4)]
            def slowa(b):
                return ", ".join(f"0x{int.from_bytes(b[i:i+4], 'little'):08X}" for i in range(0, len(b), 4))
            f.write(f"        # {k}: {len(n) * 8} b, e = {c['e']}\n")
            f.write(f"        .word {nw}, {c['e']}\n")
            f.write(f"        .word {slowa(hashlib.sha256(c['subject']).digest())}\n")
            f.write(f"        .word {slowa(hashlib.sha256(n).digest())}\n")
            for i in range(0, nw, 8):
                f.write("        .word " + ", ".join(f"0x{x:08X}" for x in sl[i:i + 8]) + "\n")
        f.write("        .word 0\n")
    print(f"{wy}: {len(kor)} korzeni, {os.path.getsize(wy)} B tekstu")


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--sprawdz":
        lan = [d for f in sys.argv[3:] for d in wczytaj_pem(f)]
        print(sys.argv[2], sprawdz(sys.argv[2], lan, korzenie()))
    else:
        os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
        generuj("src/ca.inc")
