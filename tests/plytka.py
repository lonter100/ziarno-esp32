"""Obsługa płytki w testach: uruchomienie obrazu z RAM, polecenia shella, pliki.

Flash z systemem nie jest zapisywany (load-ram). System plików na flashu jest
prawdziwy — testy używają wyłącznie plików z przedrostkiem `_t`."""
import os, subprocess, time
import serial

KORZEN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OBRAZ = os.path.join(KORZEN, "build", "ziarno.bin")


class Plytka:
    def __init__(self, port="/dev/ttyUSB0", obraz=OBRAZ):
        self.port, self.obraz, self.s = port, obraz, None

    # --- połączenie ---------------------------------------------------------
    def otworz(self):
        if self.s:
            self.s.close()
        s = serial.Serial()
        s.port, s.baudrate, s.timeout = self.port, 115200, 0.05
        s.dtr = s.rts = True                 # obie linie razem = bez resetu
        s.open()
        self.s = s

    def czytaj(self, t):
        """Wszystko, co przyjdzie w ciągu t s."""
        koniec, o = time.time() + t, b""
        while time.time() < koniec:
            o += self.s.read(4096)
        return o.decode("utf-8", "replace").replace("\r", "")

    def do_znaku_zachety(self, limit=15.0, cisza=0.25):
        """Czyta, aż wyjście kończy się znakiem zachęty `> ` i przez chwilę nic nie przychodzi."""
        o, start, ostatnio = b"", time.time(), time.time()
        while time.time() - start < limit:
            c = self.s.read(4096)
            if c:
                o += c
                ostatnio = time.time()
            elif o.endswith(b"> ") and time.time() - ostatnio > cisza:
                break
        return o.decode("utf-8", "replace").replace("\r", "")

    def uruchom(self, klawisz=None):
        """Obraz do RAM i start; wyjście z menu autostartu. Zwraca tekst startowy.
        klawisz: wysłany od razu po starcie (pomija autostart)."""
        if self.s:
            self.s.close()
            self.s = None
        r = subprocess.run(["esptool", "--chip", "esp32", "--port", self.port, "--no-stub",
                            "--after", "no-reset", "load-ram", self.obraz],
                           capture_output=True, text=True)
        if r.returncode:
            raise RuntimeError("load-ram: " + r.stdout[-300:] + r.stderr[-300:])
        self.otworz()
        if klawisz:
            self.s.write(klawisz)
        start = self.czytaj(2.5)
        self.s.write(b"q")                   # menu autostartu -> shell
        self.czytaj(1.0)
        self.s.write(b"\x03\r")
        self.do_znaku_zachety(3)
        return start

    def reset_sprzetowy(self):
        """Reset linią EN (płytka wystartuje z flasha)."""
        self.s.dtr = False
        time.sleep(0.1)
        self.s.dtr = True

    # --- shell --------------------------------------------------------------
    def cmd(self, linia, limit=15.0):
        """Wykonuje linię; zwraca wyjście bez echa i bez końcowego `> `."""
        assert len(linia) < 118, "linia shella ma limit ~120 znaków"
        self.s.reset_input_buffer()
        self.s.write(linia.encode() + b"\r")
        o = self.do_znaku_zachety(limit)
        if "\n" in o:
            o = o.split("\n", 1)[1]          # bez echa linii
        else:
            o = ""
        if o.endswith("> "):
            o = o[:-2]
        return o.strip("\n").rstrip(" ")

    def klawisze(self, tekst, odstep=0.15):
        for z in tekst:
            self.s.write(z.encode())
            time.sleep(odstep)

    # --- pliki --------------------------------------------------------------
    def wyslij(self, nazwa, dane):
        if isinstance(dane, str):
            dane = dane.encode()
        assert len(dane) <= 16256
        self.s.write(b"\x03\r")
        time.sleep(0.3)
        self.s.reset_input_buffer()
        self.s.write(f"rx {nazwa} {len(dane)}\r".encode())
        time.sleep(0.15)
        for i in range(0, len(dane), 64):
            self.s.write(dane[i:i + 64])
            self.s.flush()
            time.sleep(0.006)
        o = self.do_znaku_zachety(10 + len(dane) / 2000)
        return o

    def cat(self, nazwa):
        """Treść pliku dokładnie (cat dopisuje brakujący koniec linii)."""
        self.s.reset_input_buffer()
        self.s.write(f"cat {nazwa}\r".encode())
        o = self.do_znaku_zachety(20)
        o = o.split("\n", 1)[1] if "\n" in o else ""
        return o[:-2] if o.endswith("> ") else o

    def ls(self):
        """{nazwa: (rozmiar, bajty_na_flashu)}"""
        wynik = {}
        for l in self.cmd("ls").splitlines():
            cz = l.split()
            if len(cz) >= 2 and cz[1].isdigit():
                naflash = int(cz[2].strip("()")) if len(cz) > 2 and cz[2].startswith("(") else int(cz[1])
                wynik[cz[0]] = (int(cz[1]), naflash)
        return wynik
