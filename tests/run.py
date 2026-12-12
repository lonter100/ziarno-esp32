#!/usr/bin/env python3
"""Testy ZIARNA na płytce (obraz z RAM, flash z systemem nietknięty).

  python3 tests/run.py                 # grupy podstawowe (~3 min)
  python3 tests/run.py ped nib         # wybrane grupy
  python3 tests/run.py --wolne         # + odśmiecanie i zanik zasilania (~10 min)
  python3 tests/run.py siec           # Wi-Fi, HTTPS, certyfikaty (badssl.com)
  python3 tests/run.py --szybkie       # najważniejsze sprawdzenia (~3 min zamiast ~10) po każdej zmianie
  python3 tests/run.py --zapisz-wzorzec   # zapamiętaj bieżącą wydajność jako wzorzec

Testy zapisują wyłącznie pliki `_t*` i usuwają je na końcu."""
import subprocess
import json, os, random, re, sys, time, traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))
from plytka import Plytka, KORZEN
import kz

GRY = os.path.join(KORZEN, "games")
WZORZEC = os.path.join(KORZEN, "tests", "wydajnosc.json")
SLOWNIK = open(os.path.join(KORZEN, "src", "slownik.txt"), "rb").read()

wyniki = []            # (grupa, nazwa, ok, szczegóły)
pomiary = {}           # nazwa -> liczba (mniej = lepiej)
grupa = "?"


def spr(nazwa, ok, szczeg=""):
    wyniki.append((grupa, nazwa, bool(ok), szczeg))
    print(f"  {'OK ' if ok else 'ZLE'} {nazwa}" + ("" if ok else f"   -> {szczeg}"), flush=True)


def rowne(nazwa, dostal, chce):
    if dostal == chce:
        return spr(nazwa, True)
    if isinstance(chce, str) and isinstance(dostal, str) and max(len(chce), len(dostal)) > 60:
        i = next((k for k in range(min(len(chce), len(dostal))) if chce[k] != dostal[k]), min(len(chce), len(dostal)))
        return spr(nazwa, False, f"{len(dostal)} B zamiast {len(chce)} B, rozne od bajtu {i}: "
                                 f"{dostal[i:i + 20]!r} vs {chce[i:i + 20]!r}")
    spr(nazwa, False, f"jest {dostal!r}, ma byc {chce!r}")


def bez_bledu(nazwa, wyj):
    zle = [l for l in wyj.splitlines() if l.startswith("?") or "? " in l or "PANIKA" in l
           or "linia " in l or "brak miejsca" in l or "stos pusty" in l]
    spr(nazwa, not zle, "; ".join(zle[:3]))


def zn(t):
    """cat dopisuje brakujący koniec linii"""
    return t if t.endswith("\n") else t + "\n"


def liczba_us(wyj):
    m = re.search(r"(\d+) us", wyj)
    return int(m.group(1)) if m else None


def tekst_losowy(ziarno, n, znaki="ABC DEF\n"):
    r = random.Random(ziarno)
    return "".join(r.choice(znaki) for _ in range(n))


# ---------------------------------------------------------------------------
def t_rdzen(p, start):
    o = p.cmd("help")
    spr("help: komplet polecen", all(c in o.split() for c in "ls cat vi run load top pakuj df".split()), o)
    rowne("arytmetyka", p.cmd("2 3 + 4 * . 7 2 - . -9 3 / . 17 5 mod ."), "20 5 -3 2")
    spr("nieznane slowo -> blad", "?" in p.cmd("niematakiegoslowa"))
    o = p.cmd("boom")
    spr("panika zglaszana", "PANIKA" in o, o)
    rowne("shell zyje po panice", p.cmd("1 2 + ."), "3")
    o = p.cmd("top")
    spr("top", "kod" in o and "shell" in o, o)
    spr("ps", "shell" in p.cmd("ps"))
    o = p.cmd("ls")
    spr("ls", "plikow" in o, o[-100:])
    o = p.cmd("wdt")
    spr("wdt: wlaczony po starcie", "2 s" in o, o)
    spr("wdt 0 / wdt 1", "wylaczony" in p.cmd("wdt 0") and "2 s" in p.cmd("wdt 1"))
    p.s.write(b"wdt t\r")                     # zawieszenie bez przerwan -> restart ukladu po ~2 s
    o = p.czytaj(1.0)
    spr("wdt t: brak restartu przed czasem", "zawieszam" in o and "ZIARNO" not in o, o)
    o = p.czytaj(4.0)                         # start z flasha (komunikaty ROM, potem system z flasha)
    spr("wdt t: restart po ~2 s", len(o.strip()) > 20, o[:200])
    p.uruchom()
    rowne("po restarcie z watchdoga", p.cmd("1 2 + ."), "3")
    o = p.uruchom(klawisz=b"\r")              # klawisz zaraz po starcie: bez pliku start
    spr("autostart pominiety klawiszem", "autostart pominiety" in o and "Witaj" not in o, o[-200:])
    p.uruchom()


def t_ped(p, start):
    p.cmd("new")
    rowne("petla [ ]", p.cmd("0 10 [ i + ] ."), "45")
    rowne("petle zagniezdzone j", p.cmd("0 3 [ 4 [ j 10 * i + + ] ] ."), "138")
    rowne("begin until", p.cmd("0 begin 1+ dup 7 = until ."), "7")
    rowne("begin while repeat", p.cmd("0 begin dup 5 < while 1+ repeat ."), "5")
    p.cmd(": fa loc{ n } n 1 > { n n 1- fa * | 1 } ;")
    rowne("rekurencja + lokalne", p.cmd("10 fa ."), "3628800")
    p.cmd(": zn dup 0 < { drop -1 exit } 0 > { 1 | 0 } ;")
    rowne("exit i else", p.cmd("-5 zn . 0 zn . 9 zn ."), "-1 0 1")
    p.cmd("var v arr ta 5 buf bb 8 const K 7")
    rowne("var arr buf const", p.cmd("3 v ! 4 v +! 11 ta 8 + ! 200 bb 3 + c! v @ . ta 8 + @ . bb 3 + c@ . K ."),
          "7 11 200 7")
    rowne("napisy", p.cmd('s" abc" slen . s" abc" s" abc" s= . s" ab" s" abc" s= .'), "3 1 0")
    rowne("case", p.cmd("3 case 1 of 10 endof 3 of 30 endof endcase ."), "30")
    rowne("16.16", p.cmd("3.25 2.0 f* f. 1.0 4.0 f/ f."), "6.5000 0.2500")
    rowne("min max abs negate << >>", p.cmd("3 9 min . 3 9 max . -4 abs . 5 negate . 1 10 << . 1024 3 >> ."),
          "3 9 4 -5 1024 128")
    rowne("' i exec", p.cmd("5 ' fa exec ."), "120")
    rowne("seed + rnd powtarzalne", p.cmd("7 seed 1000 rnd 1000 rnd 7 seed 1000 rnd 1000 rnd rot = rot rot = and ."), "1")
    rowne("stos pusty -> blad", "stos pusty" in p.cmd("drop drop drop"), True)
    o = p.cmd(": zly 1 2 nieznane ;")
    spr("blad w definicji", "?" in o, o)
    rowne("definicja wycofana po bledzie", "?" in p.cmd("zly"), True)
    p.cmd("new")
    p.cmd("new")
    rowne("ostrzezenie: nazwa przykrywa wbudowane", p.cmd("var ms").strip(), "uwaga: ms przykrywa slowo wbudowane")
    rowne("bez ostrzezenia dla nowej nazwy", p.cmd("var mojx").strip(), "")
    p.cmd("new")


def dane_top(p):
    m = re.search(r"dane (\d+)/", p.cmd("top"))
    return int(m.group(1)) if m else -1


def t_slownik(p, start):
    """v0.11: 256 słów, forget, ponowne load bez wycieku, see, help."""
    p.cmd("new")
    p.cmd(": a1 1 ; var v1 : a2 2 ; buf b1 100 : a3 3 ;")
    rowne("forget: liczba usunietych", p.cmd("forget a2"), "3 slow usunieto")
    rowne("forget: starsze zostaja, nowsze znikaja", p.cmd("a1 . v1 0 > ."), "1 1")
    spr("forget: a3 nie istnieje", "?" in p.cmd("a3"))
    rowne("forget: pamiec odzyskana", dane_top(p), 4)
    p.wyslij("_tw", "".join(f": w{i} {i} ;\n" for i in range(250)) + "n: nn w200 w10 + ;\n")
    p.cmd("new")
    bez_bledu("250 slow", p.cmd("load _tw", limit=30))
    rowne("n: wola slowo nr 128+ (ED)", p.cmd("nn . w249 ."), "210 249")
    p.wyslij("_tw", "".join(f": w{i} {i} ;\n" for i in range(480)) + "n: nn w400 w10 + ;\n")
    p.cmd("new")
    bez_bledu("480 slow (slownik 512)", p.cmd("load _tw", limit=30))
    rowne("slowo nr 400+", p.cmd("nn . w479 ."), "410 479")
    p.cmd("new")
    p.wyslij("_tl", "buf duzy 6000\n: tt 42 ;\ntt .\n")
    p.cmd("new")
    p.cmd("load _tl")
    d1 = dane_top(p)
    for _ in range(3):
        p.cmd("load _tl")
    rowne("ponowne load: dane nie rosna", dane_top(p), d1)
    spr("words bez znacznikow plikow", "\x01" not in p.cmd("words"))
    p.cmd("new")
    p.cmd("var v n: q loc{ x } x 5 + v ! 3 [ i . ] x 0 = { .\" zero\" } ;")
    o = p.cmd("see q")
    spr("see n: listing", "nibblekod" in o and "v !" in o and "exit" in o and "??" not in o, o)
    p.cmd("code pc pop a2 movi a3, 0 p1: beqz a2, p2 addi a4, a2, -1 and a2, a2, a4 "
          "addi a3, a3, 1 j p1 p2: push a3 ret end-code")
    o = p.cmd("see pc")
    spr("see code: bez ??", "and a2, a2, a4" in o and "??" not in o, o)
    p.cmd(": nat v @ 1000000 + ;")
    o = p.cmd("see nat")
    spr("see: l32r ze zmienna i stala", "l32r a3, v" in o and "$000F4240" in o and "??" not in o, o)
    rowne("help slowo", p.cmd("help rot"), "rot  ( a b c -- b c a )")
    spr("help slowo uzytkownika", "uzytkownika" in p.cmd("help nat"))
    p.cmd("new")


# porównanie kodu natywnego (:) z nibblekodem (n:) — te same wyniki
NIB = [
    ("a", "2 3 + 4 * . 7 1+ . 3 negate . 5 2* . 1 4 << . -64 2 >> . 6 3 - ."),
    ("b", "loc{ x } x 5 + . x 300 + . x -3 - . x 0 + . x 1 * . x 7 * . x 0 << . x 2 >> . x 3 << ."),
    ("c", "loc{ x } x 255 and . x 31 and . x 1000 and . x 0 = . x 4 = . x 9 < . x -200 < ."),
    ("d", "5 v ! v @ . 3 v +! v @ . 7 ar 4 + ! ar 4 + @ . ar 8 + v ! v @ ar - ."),
    ("e", "loc{ x } x 3 = { 1 . | 2 . } x 3 <> { 3 . | 4 . } x 0 = { 5 . | 6 . } x not { 7 . } x 5 < { 8 . }"),
    ("f", "0 begin 1+ dup 5 = until . 0 begin dup 4 < while 1+ repeat . 10 begin 1- dup 0 = until ."),
    ("g", "loc{ x } x dup drop . 1 2 swap swap . . x 1 + 2 + . s\" ab\" type 100000 1 + . -100000 3 * ."),
    ("h", "5 [ i 2 = { i . } i 3 > { i 100 + . } ] 3 [ 2 [ j 10 * i + 3 and . ] ]"),
    ("i", "7 -1 loc{ x y z } x . y . z ."),        # liczby przed loc{ (blad do v0.14)
]


def t_nib(p, start):
    p.cmd("new")
    p.cmd("var v arr ar 4")
    for n, tresc in NIB:
        bez_bledu(f"kompilacja :{n} i n:{n}", p.cmd(f": p{n} {tresc} ;") + p.cmd(f"n: q{n} {tresc} ;"))
    for n, _ in NIB:
        zle = []
        for arg in ("0", "3", "4", "9"):
            a, b = p.cmd(f"{arg} p{n} cr"), p.cmd(f"{arg} q{n} cr")
            if a != b:
                zle.append(f"{arg}: {a!r} != {b!r}")
        spr(f": = n: ({n})", not zle, "; ".join(zle))
    p.cmd("n: fn loc{ n } n 1 > { n n 1- fn * | 1 } ;")
    rowne("n: rekurencja", p.cmd("10 fn ."), "3628800")
    p.cmd("new")


def t_asm(p, start):
    p.cmd("new")
    rowne("code dbl", p.cmd("code dbl pop a2 add a2, a2, a2 push a2 ret end-code 21 dbl ."), "42")
    src = ("code pc pop a2 movi a3, 0 p1: beqz a2, p2 addi a4, a2, -1 and a2, a2, a4 "
           "addi a3, a3, 1 j p1 p2: push a3 ret end-code")
    bez_bledu("code z etykietami", p.cmd(src))
    rowne("etykiety w przod i wstecz", p.cmd("255 pc . $F0F0F0F0 pc . 0 pc ."), "8 16 0")
    p.cmd(": tr 3 * ;")
    p.cmd("code x3 addi a1, a1, -16 s32i a0, a1, 0 call0 tr l32i a0, a1, 0 addi a1, a1, 16 ret end-code")
    rowne("call0 do slowa PED (z ramka)", p.cmd("7 x3 ."), "21")
    p.cmd("code li7 li a2, 123456789 push a2 ret end-code")
    rowne("li: stala 32 b", p.cmd("li7 ."), "123456789")
    o = p.cmd("code zz foo a2 end-code")
    spr("blad asemblera", "asm" in o, o)
    spr("slowo wycofane po bledzie", "?" in p.cmd("zz"))
    p.cmd("new")


def t_pliki(p, start):
    maly = "( test )\n: hej .\" czesc\" cr ;\nhej\n"
    duzy = tekst_losowy(1, 12000)
    p.wyslij("_t1", maly)
    p.wyslij("_t2", duzy)
    rowne("maly plik", p.cat("_t1"), maly)
    rowne("plik 12000 B (3 czesci)", p.cat("_t2"), zn(duzy))
    l = p.ls()
    rowne("ls: rozmiar", l.get("_t2", (0,))[0], 12000)
    p.cmd("cp _t1 _t3")
    rowne("cp", p.cat("_t3"), maly)
    p.cmd("mv _t3 _t4")
    spr("mv: stara nazwa znika", "brak" in p.cmd("cat _t3"))
    rowne("mv: nowa nazwa", p.cat("_t4"), maly)
    p.cmd("rm _t4")
    spr("rm", "_t4" not in p.ls())
    rowne("load", p.cmd("load _t1"), "czesc")
    p.cmd('s" ala ma kota" 11 s" _t5" fwrite')
    rowne("fwrite/fread", p.cmd('buf fb 32 fb s" _t5" fread . fb type'), "11 ala ma kota")
    rowne("fsize", p.cmd('s" _t2" fsize . s" _tbrak" fsize .'), "12000 -1")
    p.wyslij("_t6", "5 [ i . 50 ms ]\n")
    o = p.cmd("run _t6") + p.czytaj(1.0)
    spr("run (zadanie w tle)", "0 1 2 3 4" in o, o)
    # nadpisanie i ponowny start: indeks odbudowany z flasha
    duzy2 = tekst_losowy(2, 7000)
    p.wyslij("_t2", duzy2)
    p.uruchom()
    rowne("po restarcie: nadpisany plik", p.cat("_t2"), zn(duzy2))
    rowne("po restarcie: maly plik", p.cat("_t1"), maly)
    rowne("po restarcie: fwrite", p.cat("_t5"), "ala ma kota\n")


def t_kz(p, start):
    """Rozmiar na flashu = wynik kz.py (ten sam koder bit w bit), treść wraca bez zmian."""
    probki = {
        "_tk1": open(os.path.join(GRY, "wazlib.ped")).read(),
        "_tk2": ": nowe 1 2 + . ;\n( zupelnie nowy tekst spoza slownika )\n" * 20,
        "_tk3": tekst_losowy(3, 3000, "abcdefghijklmnopqrstuvwxyz ;:.\n0123456789"),
    }
    for n, t in probki.items():
        p.wyslij(n, t)
    l = p.ls()
    for n, t in probki.items():
        wz = len(kz.compress(t.encode(), SLOWNIK))
        rowne(f"{n}: rozmiar spakowany = kz.py", l.get(n, (0, 0))[1], min(wz, len(t)) if wz < len(t) else len(t))
        rowne(f"{n}: odczyt", p.cat(n), t if t.endswith("\n") else t + "\n")
    a = time.time(); p.cat("_tk1"); pomiary["kz odczyt [ms]"] = int((time.time() - a) * 1000)


def t_gry(p, start):
    # kompilacja i działanie gier z repozytorium (wgranych jako _t*)
    p.wyslij("_twl", open(os.path.join(GRY, "wazlib.ped")).read())
    p.cmd("new")
    bez_bledu("waz: kompilacja", p.cmd("uses _twl", limit=20))
    p.cmd("n: bn 1 seed start 300 [ think step go @ not { start } ] ;")
    us = liczba_us(p.cmd("prof bn", limit=30))
    rowne("waz AI: wynik deterministyczny", p.cmd("ln @ ."), "29")
    p.cmd("txt")
    if us:
        pomiary["waz 300 krokow [us]"] = us
    p.uruchom()
    p.wyslij("_tml", open(os.path.join(GRY, "miastlib.ped")).read())
    bez_bledu("miastko: kompilacja", p.cmd("uses _tml", limit=30))
    p.cmd("1 ai ! gfx nowe")
    p.cmd("n: sim 24 [ act act month ] ;")
    p.cmd("sim sim", limit=60)
    o = p.cmd("pop @ . 5 nt@ . 1 nt@ .")
    try:
        pop, el, dr = map(int, o.split())
        spr("miastko AI: miasto rosnie (2 lata)", pop > 200 and el >= 1 and dr > 10, o)
    except ValueError:
        spr("miastko AI: miasto rosnie (2 lata)", False, o)
    us = liczba_us(p.cmd("prof month"))
    if us:
        pomiary["miastko miesiac [us]"] = us
    p.cmd("txt")
    for g in ("tetris", "pong", "kostka"):
        p.uruchom()
        p.wyslij("_tg", open(os.path.join(GRY, g + ".ped")).read())
        p.s.write(b"load _tg\r")
        p.czytaj(3)
        o = ""
        for _ in range(3):                   # q kończy grę; tetris pyta jeszcze "r/q"
            p.klawisze("q", 0.1)
            o += p.czytaj(1.5)
            if o.endswith("> "):
                break
        bez_bledu(f"{g}: start i wyjscie", o)
        rowne(f"{g}: shell po wyjsciu", p.cmd("txt 1 ."), "1")


def t_nn(p, start):
    """v0.12: literały 16.16, silnik NN (tensory), biblioteka nnlib i przykłady."""
    rowne("literal 0.5", p.cmd("0.5 ."), "32768")
    rowne("literal ujemny", p.cmd("-2.25 f. 3.14159 f."), "-2.2500 3.1415")
    spr("1. to nie liczba", "?" in p.cmd("1. ."))
    rowne("nazwa > 7 znakow: blad", p.cmd(": abcdefgh 1 ;"), "nazwa dluzsza niz 7 znakow")
    p.cmd("new")
    rowne("nnreset: pusta sterta", p.cmd("nnreset nnfree ."), "30704")
    p.cmd("2 3 tensor var A A ! 6 [ i 1+ 65536 * A @ i t! ]")
    p.cmd("1 3 tensor var u u ! 1 2 tensor var v v ! 1.0 u @ 0 t! 0.5 u @ 1 t! -1.0 u @ 2 t!")
    rowne("tdim", p.cmd("A @ tdim . ."), "3 2")
    rowne("mxv", p.cmd("A @ u @ v @ mxv v @ t."), "-1.0000 0.5000")
    rowne("mtxv", p.cmd("A @ v @ u @ mtxv u @ t."), "1.0000 0.5000 0.0000")
    rowne("outer+", p.cmd("v @ u @ 1.0 A @ outer+ A @ t."), "0.0000 1.5000 3.0000 \n4.5000 5.2500 6.0000")
    p.cmd("2 4 tensor var B B ! 8 [ i 65536 * B @ i t! ] 1 4 tensor var z z ! 4 [ i 1+ 65536 * z @ i t! ]")
    rowne("mxv parzyste", p.cmd("B @ z @ v @ mxv v @ t."), "20.0000 60.0000")
    rowne("mtxv parzyste", p.cmd("B @ v @ z @ mtxv z @ t."), "240.0000 320.0000 400.0000 480.0000")
    p.cmd("1 5 tensor var g g ! : gg 5 [ i 2 - 65536 * g @ i t! ] ;")
    rowne("sigmoid", p.cmd("gg g @ sigmoid g @ t."), "0.1192 0.2689 0.5000 0.7310 0.8807")
    rowne("tanh", p.cmd("gg g @ tanh g @ t."), "-0.9640 -0.7615 0.0000 0.7615 0.9640")
    rowne("relu", p.cmd("gg g @ relu g @ t."), "0.0000 0.0000 0.0000 1.0000 2.0000")
    rowne("softmax", p.cmd("gg g @ softmax g @ t. g @ argmax ."), "0.0116 0.0316 0.0861 0.2341 0.6363 \n4")
    rowne("dsigm", p.cmd("gg g @ dup dup dsigm g @ t."), "12.0000 2.0000 0.0000 0.0000 -4.0000")
    rowne("dot mse", p.cmd("gg g @ g @ dot f. g @ g @ mse f."), "10.0000 0.0000")
    rowne("taxpy tclip", p.cmd("gg g @ 2.0 g @ taxpy g @ 3.0 tclip g @ t."), "-3.0000 -3.0000 0.0000 3.0000 3.0000")
    spr("zle wymiary", "NN: zle wymiary" in p.cmd("u @ v @ dot"))
    spr("to nie tensor", "NN: to nie tensor" in p.cmd("1234 tlen"))
    spr("brak pamieci", "brak pamieci" in p.cmd("200 200 tensor"))
    p.cmd("64 64 tensor var W W ! 1 64 tensor var x x ! 1 64 tensor var y y ! W @ 1.0 trand x @ 1.0 trand")
    us = liczba_us(p.cmd("prof W @ x @ y @ mxv"))
    if us:
        pomiary["nn mxv 64x64 [us]"] = us
    bez_bledu("shell dziala po bledach NN", p.cmd("1 2 + ."))
    # biblioteka i przykłady
    lib = open(os.path.join(GRY, "nnlib.ped")).read()
    p.uruchom()
    p.wyslij("_tnl", lib)
    p.wyslij("_tx", open(os.path.join(GRY, "nnxor.ped")).read().replace("uses nnlib", "uses _tnl 42 seed"))
    o = p.cmd("load _tx", limit=60)
    bez_bledu("nnxor", o)
    w = [float(l.split("->")[1]) for l in o.splitlines() if "->" in l]
    spr("nnxor: XOR nauczony", len(w) == 4 and w[0] < 0.1 and w[1] > 0.9 and w[2] > 0.9 and w[3] < 0.1, o[-200:])
    p.uruchom()
    cy = open(os.path.join(GRY, "nncyfry.ped")).read().replace("uses nnlib", "uses _tnl 42 seed").replace("cyfry.nn", "_tcy")
    p.wyslij("_tc", cy)
    o = p.cmd("load _tc", limit=60)
    bez_bledu("nncyfry", o)
    spr("nncyfry: czyste 100%", "czyste 100 %" in o, o[-300:])
    p.uruchom()
    p.wyslij("_tc", cy[:cy.index(": main")])
    p.cmd("load _tc", limit=30)
    rowne("nnwczyt: wagi z pliku", p.cmd('s" _tcy" nnwczyt . 0 traf .'), "1 100")
    p.uruchom()
    p.wyslij("_ts", open(os.path.join(GRY, "nnsin.ped")).read().replace("uses nnlib", "uses _tnl 42 seed"))
    p.s.write(b"load _ts\r")
    p.czytaj(5)
    p.klawisze("q", 0.1)
    o = p.czytaj(3)
    spr("nnsin: uczy sie i konczy na q", "epoki" in o and "> " in o, o)


def t_wydajnosc(p, start):
    o = p.cmd("bench", limit=20)
    m = re.search(r"(\d+) ms", o)
    if m:
        pomiary["bench [ms]"] = int(m.group(1))
    us = liczba_us(p.cmd("prof 100000 [ 1 2 + drop ]"))
    if us:
        pomiary["petla 100000 [us]"] = us
    pomiary["obraz [B]"] = os.path.getsize(os.path.join(KORZEN, "build", "ziarno.bin"))
    spr("pomiary zebrane", len(pomiary) >= 3, str(pomiary))


# --- wolne ----------------------------------------------------------------
def t_gc(p, start):
    """60 nadpisań pliku 12 KB: wymusza odśmiecanie sektorów."""
    przed = p.cmd("df")
    pliki = p.ls()
    male = {}
    for k in range(60):
        t = tekst_losowy(100 + k, 12000)
        p.wyslij("_tgc", t)
        if k % 6 == 0:                        # małe pliki między dużymi: leżą w sektorach ze śmieciami
            male[f"_tm{k}"] = tekst_losowy(900 + k, 4 + 37 * k)
            p.wyslij(f"_tm{k}", male[f"_tm{k}"])
    rowne("po 60 nadpisaniach: tresc", p.cat("_tgc"), zn(t))
    zle_male = [n for n, t2 in male.items() if p.cat(n) != zn(t2)]
    rowne("male pliki przezyly odsmiecanie", zle_male, [])
    p.uruchom()
    rowne("po restarcie: tresc", p.cat("_tgc"), zn(t))
    zle_male = [n for n, t2 in male.items() if p.cat(n) != zn(t2)]
    rowne("po restarcie: male pliki", zle_male, [])
    rowne("pozostale pliki nietkniete", {n: v for n, v in p.ls().items() if not n.startswith("_t")},
          {n: v for n, v in pliki.items() if not n.startswith("_t")})
    p.cmd("rm _tgc")
    for n in male:
        p.cmd(f"rm {n}")
    po = p.cmd("df")
    rowne("df jak przed", re.sub(r"\d+ KB", "", po.splitlines()[0]), re.sub(r"\d+ KB", "", przed.splitlines()[0]))
    kas = lambda o: [int(x) for x in re.findall(r"max (\d+), razem (\d+)", o)[0]]
    spr("liczniki kasowan rosna", kas(po)[1] > kas(przed)[1], przed + po)
    p.uruchom()
    rowne("liczniki kasowan po restarcie", kas(p.cmd("df")), kas(po))


def t_zasilanie(p, start):
    """Reset w trakcie zapisu: zawsze cała stara albo cała nowa wersja."""
    stara = tekst_losowy(500, 12000)
    p.wyslij("_tpl", stara)
    for proba, opozn in enumerate([0.05, 0.2, 0.35, 0.45, 0.55, 0.8]):
        nowa = tekst_losowy(600 + proba, 12000)
        p.s.write(f"rx _tpl {len(nowa)}\r".encode())
        time.sleep(0.15)
        for i in range(0, len(nowa), 64):
            p.s.write(nowa[i:i + 64].encode())
            time.sleep(0.004)
        p.s.flush()
        time.sleep(opozn)
        p.reset_sprzetowy()
        time.sleep(1)
        p.uruchom()
        jest = p.cat("_tpl")
        stan = "nowa" if jest == zn(nowa) else ("stara" if jest == zn(stara) else f"USZKODZONA ({len(jest)} B)")
        spr(f"reset po {int(opozn * 1000)} ms: {stan}", jest in (zn(nowa), zn(stara)), stan)
        if jest == zn(nowa):
            stara = nowa


def t_siec(p, start):                       # tylko na żądanie: run.py siec (Wi-Fi z wifi.cfg, internet)
    spr("wifi j", "IP " in p.cmd("wifi j", limit=25))
    rowne("wget t", "X25519 klucz OK" in p.cmd("wget t", limit=20), True)
    for nazwa, url, ok in [("certyfikat dobry", "https://badssl.com/", None),
                           ("zla nazwa hosta", "https://wrong.host.badssl.com/", "-11"),
                           ("samopodpisany", "https://self-signed.badssl.com/", "-10"),
                           ("nieznany korzen", "https://untrusted-root.badssl.com/", "-10")]:
        w = p.cmd(f's" {url}" wget nip .', limit=40).strip().split()[-1]
        if ok is None:
            spr(nazwa, w.isdigit() and int(w) > 0, w)
        else:
            rowne(nazwa, w, ok)
    p.cmd("0 tlsca")
    w = p.cmd('s" https://self-signed.badssl.com/" wget nip .', limit=40).strip().split()[-1]
    spr("tlsca 0: bez sprawdzania", w.isdigit() and int(w) > 0, w)
    p.cmd("1 tlsca")
    p.cmd("wifi 0", limit=8)


GRUPY = [("rdzen", t_rdzen), ("ped", t_ped), ("slownik", t_slownik), ("nib", t_nib), ("asm", t_asm), ("pliki", t_pliki),
         ("kz", t_kz), ("gry", t_gry), ("nn", t_nn), ("wydajnosc", t_wydajnosc)]
WOLNE = [("gc", t_gc), ("zasilanie", t_zasilanie)]
NA_ZADANIE = [("siec", t_siec)]
SZYBKIE = ["rdzen", "nib", "kz"]         # po każdej zmianie; pełny zestaw przed make flash


def sprzatnij(p):
    try:
        p.uruchom()
        for n in list(p.ls()):
            if n.startswith("_t"):
                p.cmd(f"rm {n}")
    except Exception as e:
        print("sprzatanie nieudane:", e)


def main():
    global grupa
    arg = [a for a in sys.argv[1:] if not a.startswith("--")]
    wszystkie = GRUPY + WOLNE + NA_ZADANIE
    if "--szybkie" in sys.argv:
        arg = arg or SZYBKIE
    if arg:
        wybrane = [g for g in wszystkie if g[0] in arg]
    else:
        wybrane = GRUPY + (WOLNE if "--wolne" in sys.argv else [])
    p = Plytka(os.environ.get("PORT", "/dev/ttyUSB0"))
    t0 = time.time()
    if any(g in WOLNE for g in wybrane):      # testy kasujące sektory: najpierw kopia plików z flasha
        kopia = os.path.join(os.path.dirname(__file__), "..", "backup", "fs3_przed_testem.bin")
        r = subprocess.run(["esptool", "--chip", "esp32", "--port", p.port, "read-flash",
                            "0x3B0000", "0x50000", kopia], capture_output=True, text=True)
        print("kopia FS (0x3B0000..0x400000):", "backup/fs3_przed_testem.bin" if r.returncode == 0 else "NIEUDANA")
        if r.returncode:
            sys.exit(r.stdout[-300:] + r.stderr[-300:])
    for nazwa, f in wybrane:
        grupa = nazwa
        print(f"[{nazwa}]", flush=True)
        tg = time.time()
        try:
            start = p.uruchom()
            f(p, start)
        except Exception:
            spr("wyjatek w tescie", False, traceback.format_exc(limit=2).strip().splitlines()[-1])
        print(f"  ({time.time() - tg:.0f} s)", flush=True)
    sprzatnij(p)

    if pomiary:
        print("\n[pomiary]")
        wz = json.load(open(WZORZEC)) if os.path.exists(WZORZEC) else {}
        for k, v in pomiary.items():
            stare = wz.get(k)
            uwaga = ""
            if stare:
                zm = (v - stare) / stare * 100
                uwaga = f"  (wzorzec {stare}, {zm:+.1f}%)" + ("  <-- WOLNIEJ/WIECEJ" if zm > 10 else "")
            print(f"  {k}: {v}{uwaga}")
        if "--zapisz-wzorzec" in sys.argv:
            wz.update(pomiary)
            json.dump(wz, open(WZORZEC, "w"), indent=1, ensure_ascii=False)
            print("  zapisano wzorzec:", WZORZEC)

    zle = [w for w in wyniki if not w[2]]
    print(f"\n{len(wyniki) - len(zle)}/{len(wyniki)} OK, {time.time() - t0:.0f} s")
    for g, n, _, s in zle:
        print(f"  ZLE [{g}] {n}: {s}")
    sys.exit(1 if zle else 0)


if __name__ == "__main__":
    main()
