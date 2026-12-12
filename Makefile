# ZIARNO — budowanie: make | make run (RAM, bez zapisu flasha) | make test | make size
TC    ?= $(HOME)/.platformio/packages/toolchain-xtensa-esp-elf/bin/xtensa-esp32-elf-
PORT  ?= /dev/ttyUSB0
B     := build

all: $(B)/ziarno.bin size

$(B)/%.o: src/%.S src/ped.S src/ed.S src/pedx.S src/fs.S src/vi.S src/nib.S src/asm.S src/kz.S src/dis.S src/nn.S src/wifi.S src/wpa.S src/ip.S src/tls.S src/net.S src/x25519.S src/x509.S src/ca.inc src/wifi_tab.inc src/wifi_sek.bin $(B)/kz.inc | $(B)
	$(TC)as --text-section-literals -I src -I $(B) -o $@ $<

# słownik KZ i opisy help spakowane (tools/mkkz.py, wzorzec tools/kz.py)
$(B)/kz.inc: src/slownik.txt src/pomoc.txt tools/kz.py tools/mkkz.py | $(B)
	python3 tools/mkkz.py src $(B)

$(B)/ziarno.elf: $(B)/ziarno.o $(B)/font.o ziarno.ld
	$(TC)ld -T ziarno.ld -o $@ $(B)/ziarno.o $(B)/font.o || { echo "  (misaligned call target? -> python3 tools/wyrownaj.py)"; false; }

$(B)/ziarno.bin: $(B)/ziarno.elf
	esptool --chip esp32 elf2image --dont-append-digest -o $@ $< >/dev/null

size: $(B)/ziarno.elf
	@$(TC)size -A $< | awk '/^\.(text|t2|rodata)/{print "  " $$1 ": " $$2 " B"; s+=$$2} END{print "  razem: " s " B"}'
	@echo "  obraz: $$(stat -c %s $(B)/ziarno.bin) B"

# zapis do flasha w miejsce bootloadera (0x1000) — nadpisuje dotychczasowy firmware!
flash: $(B)/ziarno.bin
	esptool --chip esp32 --port $(PORT) write-flash --flash-mode dio 0x1000 $<

# przywrócenie oryginalnego firmware z kopii (esptool read-flash 0 0x400000 backup/flash_4MB.bin)
BACKUP ?= $(firstword $(wildcard backup/*flash_4MB.bin) backup/flash_4MB.bin)
restore:
	esptool --chip esp32 --port $(PORT) write-flash 0 $(BACKUP)

# testy na płytce z RAM (flash z systemem nietknięty; pliki testowe _t* są usuwane)
test: $(B)/ziarno.bin
	python3 tools/kolizje.py
	python3 tests/run.py

# kalibracja radia z TEJ płytki — patrz WIFI.md. Najpierw: cd sonda && pio run -e zrzut -t upload
wifi-tab:
	python3 tools/sonda_zbierz.py sonda/zrzut.txt --port $(PORT)
	python3 tools/wifi_tab.py sonda/zrzut.txt src/wifi_tab.inc

# najpierw: cd sonda && pio run -e sonda -t upload
wifi-sek:
	python3 tools/slad_zbierz.py sonda/slad.bin --port $(PORT)
	python3 tools/wifi_sek.py sonda/slad.bin src/wifi_sek.bin

test-szybki: $(B)/ziarno.bin
	python3 tools/kolizje.py
	python3 tests/run.py --szybkie

test-pelny: $(B)/ziarno.bin
	python3 tests/run.py --wolne

run: $(B)/ziarno.bin
	python3 tools/term.py --load $< --port $(PORT)

$(B):
	mkdir -p $@

clean:
	rm -rf $(B)
.PHONY: all size run flash restore clean test test-szybki test-pelny wifi-sek wifi-tab
