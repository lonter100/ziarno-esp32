# ZIARNO — an ultralight operating system for the ESP32 in pure Xtensa assembly

A standalone operating system: no ESP-IDF, no FreeRTOS, no libraries. The ROM bootloader loads it straight from flash (0x1000).
About 13,600 lines of assembly (`src/*.S`), a **53 KB** image: 37.6 KB of code (25 KB + 12 KB in a second IRAM region) + 15 KB of data
(including packed data: the compression dictionary, 3.6 KB from 10 KB, and the `help` texts, 3.1 KB from 6.7 KB).

- preemptive multitasking (1 ms timer, round-robin, 8 tasks, queues); a panic kills only the offending task;
- the second core drives the OLED; power saving (`waiti`, 40 MHz clock when idle);
- **PĘD** — a stack language compiled to Xtensa machine code, plus a nibble bytecode (`n:`) and an inline assembler (`code`);
- a power-loss-safe file system with transparent compression (~33% of text size);
- **neural networks in the language**: 16.16 fixed-point tensors, matrix multiply (17 M MAC/s), activations, backpropagation
  on the board; the `nnlib` library (layers, saving weights) and examples;
- **Wi-Fi without Espressif's libraries**: WPA2, DHCP, ARP, UDP, DNS, TCP, TLS 1.2 and HTTPS — all in assembly;
- a shell with history and completion, a `vi` editor (terminal + OLED), games with AI, a live flight radar;
- a watchdog (restart after core 0 hangs for 2 s), reset reason at boot, flash sector erase counters.

> **Language note:** the project was written in Polish. This README and `CHANGELOG.md` are in English, but source
> comments, system messages, the on-board `help` texts and most identifiers (PĘD words, labels) are Polish.
> A few words that help: *plik* file, *słowo* word, *zadanie* task, *sieć* network, *błąd* error, *brak* missing/none,
> *zapis/odczyt* write/read, *wyjście* exit, *pogoda* weather, *mapa* map, *zasięg* range, *szerokość/długość* latitude/longitude.

Version history: `CHANGELOG.md`. Status: **v0.14** (Wi-Fi without libraries, HTTPS, radar).

## Hardware
ESP32-D0WD-V3, 240 MHz, 4 MB flash; SH1106 128x64 OLED (DST-013) on bit-banged I2C, SDA=21 SCL=22 (~800 kHz,
full screen in 23 ms); console on UART0 at 115200. Toolchain: `~/.platformio/packages/toolchain-xtensa-esp-elf`
(PlatformIO's `toolchain-xtensa-esp-elf`; only `as`, `ld` and `objcopy` are used), `esptool`, Python 3.

**The Wi-Fi start sequence `src/wifi_sek.bin` contains radio calibration values recorded on one particular board** (see
[Wi-Fi without libraries](#wi-fi-without-libraries)). It may work on another ESP32, but if the radio does not come up,
record your own calibration and trace: step by step in [`WIFI.md`](WIFI.md).

## Building, running, testing
    make              # build/ziarno.bin + section sizes
    make run          # run from RAM (load-ram) + terminal; flash untouched
    make test         # 130 tests on the board, run from RAM (~10 min), performance report
    make test-szybki  # core + nibble bytecode + KZ (39 tests, ~3 min) — after every change
    make test-pelny   # + garbage collection and resets during writes (+14 tests; backs up the FS to backup/ first)
    make flash        # write the system permanently (replaces the second-stage bootloader at 0x1000)
    make restore      # restore the original firmware from backup/ (untested)

**`make flash` overwrites your existing firmware.** Before the first flash, back up the whole chip:
`esptool --chip esp32 read-flash 0 0x400000 backup/flash_4MB.bin` (the file `make restore` writes back).
Default serial port: `/dev/ttyUSB0` (`make PORT=...`).

Tools (`tools/`): `term.py` terminal (Ctrl+] quits), `put.py file…` uploads files to the board,
`get.py file [--do local]` downloads a file from the board (shell command `tx`),
`kolizje.py` finds names in `games/` that shadow built-in words (e.g. `var ms` breaks `30 ms`; run by `make test`;
the on-board compiler warns too: "uwaga: ms przykrywa slowo wbudowane"), `mkca.py` trusted TLS roots + reference verifier,
`kz.py c|d in out` compression bit-exact with the board, `wyrownaj.py` aligns `call0` targets between `.text` and `.t2`
(run it when the linker reports "misaligned call target"), `mkkz.py` (called by `make`) packs the dictionary and `help` texts
into the image, `mkfont.py` font converter.
Tests (`tests/`): `run.py [groups] [--szybkie] [--wolne] [--zapisz-wzorzec]`; `run.py siec` — Wi-Fi, HTTPS and certificates (badssl.com), groups: `rdzen ped slownik nib asm pliki kz gry wydajnosc gc zasilanie`.
They write only `_t*` files and delete them at the end. Performance baseline: `tests/wydajnosc.json`.

## Shell
120-character line; ←/→, Home/End (^A/^E), Delete (^D), history ↑/↓ (16 lines), Tab completes. A line that is not a
command is executed as PĘD (unknown word → `? word`). Numbers: `500`, `$3ffb0000`, `0x3ffb0000`.
At boot the file `start` runs (by default: the game menu; `q` in the menu = shell). Any key or the BOOT button
within 0.5 s of boot: `autostart pominiety` (autostart skipped — the escape hatch when `start` crashes).
After a reset other than power-on the system prints the reason (`restart: watchdog (TG0)` etc.).

| command | action |
|---|---|
| `ls`, `cat f`, `rm f`, `cp a b`, `mv a b`, `df` | files (`ls`: size, bytes on flash in parentheses, `[n]` parts) |
| `vi f`, `ed f`, `save f` | editors; `save`: lines until a lone dot |
| `load f`, `run f`, `run1 f` / `kill1` | PĘD in the foreground / in the background (task) / on core 1 |
| `rx name n`, `pakuj` | receive raw bytes (used by `put.py`) / compress files stored uncompressed |
| `ps`, `kill n`, `top` | tasks; `top`: CPU, stacks, PĘD memory (code / data / words) |
| `help word` | description of a word or command with its stack effect (`src/pomoc.txt`, Polish) |
| `words`, `see w`, `dbg 0/1/2`, `prof code` | words; Xtensa disassembler / nibble bytecode listing; tracing/single-step; time in µs |
| `new`, `forget w` | delete everything / word `w` and newer ones (code and data memory is reclaimed) |
| `mem a [n]`, `poke a v`, `go a`, `fmem a` | memory, call code, 32 B from flash |
| `led [pin [ms]]`, `pin n v`, `get n`, `i2c`, `oled`, `cls` | hardware |
| `up`, `mhz`, `bench`, `eco 0/1`, `core`, `boom`, `reset` | uptime, clock, speed test, power saving, core 1 counter, panic test, restart |
| `wdt`, `wdt 0/1`, `wdt t` | watchdog: state and last reset reason / off, on / test (hang → restart after ~2 s) |
| `wifi …`, `wget url`, `udp …` | Wi-Fi, HTTP(S) download, UDP — see [Wi-Fi](#wi-fi-without-libraries) |

## The `vi` editor
Full screen in the terminal (ANSI 80x24) and at the same time on the OLED (7 lines of 16 characters).

| key | action |
|---|---|
| arrows, Home/End (^A/^E), PgUp/PgDn | cursor movement |
| Backspace, Delete (^D), Enter (keeps the current indent), Tab (2 spaces) | editing |
| ^S | save |
| ^Q | quit (with unsaved changes a second ^Q quits without saving) |
| ^R | save + compile + run; on an error the cursor jumps to the offending line |
| ^K / ^U | cut line / paste before the current one |
| ^F / ^G | find next (wrapping) / go to line |
| ^L | redraw |

## PĘD
Reverse Polish notation: `2 3 + .` → `5`. True = `1`, false = `0`. Dictionary: up to 512 words (variables and constants are words too).
`load`, `run` and `^R` in `vi` first remove the previous version of the file being reloaded (and everything defined
after it), so memory does not grow; if that code is running in the background, the old version stays.
Compiled to Xtensa code in IRAM (52 KB); the optimizer inlines simple words and fuses constants with operations
(`100000 [ 1 2 + drop ]` = 16.8 ms).

| construct | example |
|---|---|
| definition | `: sq dup * ;` (names up to 7 characters; longer = error) |
| conditional | `x 0 < { ." negative" \| ." non-negative" }` |
| loops | `10 [ i . ]` (`i`, `j`; `0 [ … ]` loops forever, Ctrl+C), `begin … until`, `begin … while … repeat` |
| case | `k case 119 of … endof 115 of … endof endcase` |
| locals | `: f loc{ a b } a b + to a a ;` (zeros before `loc{` initialise locals not taken from the stack) |
| data | `var x`, `arr t 10` (4-byte cells), `buf b 100` (bytes), `const N 32` |
| strings | `s" text" type`, `." text"`, `slen s= scpy scat num accept` |
| 16.16 | `3.25 2.0 f* f.` → `6.5000` (a literal with a dot is 16.16); `f/ sin cos sqrt >f f>` |
| indirect | `' word exec` |
| libraries | `uses file` (loaded once), `chain string` (run the next program), `sys` (8 cells survive `chain`) |
| comment | `( … )` — no nested parentheses |

Words: `+ - * / mod and or xor min max << >> = <> < > f* ! c! +! 1+ 1- 2* 2/ negate abs not 0< @ c@ >f f> dup over swap nip rot i j drop`
`. emit cr .s .h type ms t us rnd seed key? key pin get pwm tone send recv bye exit`
Graphics: `gfx` (whole OLED), `plot ( x y c )`, `line ( x0 y0 x1 y1 )`, `box ( x y w h c )`, `chr ( col row char )`,
`clr`, `txt` (back to the console), `hold`/`show` (frame synchronised with the display). `key`: arrows = 128–131.
Files: `fread ( buffer name -- n or -1 )`, `fwrite ( buffer n name -- )`, `fsize ( name -- n )`, `fname ( n -- name or 0 )`.
Network: `wget ( url -- n )` (body in a buffer, negative = error), `sh ( string -- )` runs a shell command,
`myip ip ip. udp> udp< udpod`.

Limits worth knowing: 52 KB of PĘD code, 28 KB of data, 512 words, 16,256-byte files (split larger programs into a
library loaded with `uses`).

### Nibble bytecode `n:`
**`n: word ... ;`** — a second compilation mode next to native code. The body of the word is a stream of nibbles
(2 operations per byte) in the data area; only a 12-byte stub stays in IRAM (`mov a3,a0 ; call0 nb_run ; .word`).
Nibbles 0–14: `nop dup drop swap over + - @ ! c@ = < i` literal-0..15 `c!`; 15 = extension (a full byte):
user word (0x00–0x7F), operation from `inltab` (0x80–0xA7), built-in (0xB0–0xDF), locals `E0/E1`,
8/16/32-bit literals, rel16 jumps, loop `[ ]`, `."`, `loc{`, `exit`. Everything that works in ordinary words works here:
`[ ] i j { | } begin until while repeat exit loc{ } to ." s"` and calls in both directions (recursion too).
A few built-ins (`fread`, `fwrite`) cannot be called from `n:` words.

Snake (300 AI steps): native 5151 B of IRAM / 88 ms, nibble bytecode 944 B / 849 ms. Use `n:` for rarely called code, `:` for hot loops.

### Assembler `code … end-code`
```
code pcnt  ( n -- number of set bits )
  pop a2
  movi a3, 0
p1: beqz a2, p2
  addi a4, a2, -1
  and a2, a2, a4
  addi a3, a3, 1
  j p1
p2: push a3
  ret
end-code
```
- Instructions: `add sub and or xor addx2/4/8 subx2/4/8 mull quou quos remu rems min max minu maxu moveqz movnez movltz
  movgez mov neg abs sll srl sra ssl ssr slli srli srai extui l8ui l16ui l16si l32i s8i s16i s32i addi addmi movi
  beq bne blt bge bltu bgeu bany bnone ball bnall bbc bbs bbci bbsi beqz bnez bltz bgez beqi bnei blti bgei bltui
  bgeui j call0 callx0 jx ret nop memw rsr wsr` (`sar ps ccount prid` or a number).
- Pseudo-instructions: `push aN` / `pop aN` (the PĘD stack, a10), `li aN, constant` (any 32 bits: `movi` or `l32r` with a literal),
  `.align`, labels `name:`, comments `( )`, commas optional.
- `call0` takes a label, a PĘD word, a built-in word or an address. Free registers: a2–a7; preserve a8, a9, a11–a15;
  a word ends with `ret` (no prologue — build a frame on a1 if you call further).
- Errors: `asm: ? foo`, `asm: zasieg 300` (out of range), `brak end-code` (missing end-code); the definition is rolled back.

Popcount 0..99999: assembler 51 ms, `:` 344 ms, `n:` 2250 ms.

## File system v3 + KZ compression
Flash area 0x3C0000–0x400000 (64 sectors of 4 KB). Files up to 16 KB, names up to 15 characters, no directories.
- Records packed into sectors (32-byte header + data). Write order: data before headers, the header of part 0 is written
  last and commits the file, the old version is erased afterwards; generations; cleanup of interrupted writes at boot.
  Tested with resets during writes — always the whole old or the whole new version.
- Garbage collection on a full disk: live records of the most wasted sector → a spare empty sector.
  Sectors are erased only during GC. The target is the empty sector erased least often, and with equal free space
  a write goes to the less-erased sector (wear levelling).
- **FS journal** in sector 0x3BF000 (outside the file area): format version (3) and per-sector erase counters
  (`df`: max and total). Every erase appends a word; a full journal is rewritten. Power loss between an erase and
  its entry loses at most one count. A journal with a newer version than known: files are read-only.
- **KZ** (`src/kz.S`, reference `tools/kz.py`): transparent lossless compression (order 1–3 and word contexts,
  match model, mixer, arithmetic coder), pre-trained on the dictionary `src/slownik.txt`.
  The dictionary is stored packed in the image: unpacking it with an empty model trains the model exactly as feeding
  the text would, so it costs nothing (10 KB buffer in `.bss`, outside the image).
  New programs compress to ~33%; reading ~0.2 s, writing ~0.25 s. **Do not change `src/slownik.txt`** —
  files packed with another dictionary cannot be read (the system detects this by a checksum).

### Neural networks (engine in assembly, `src/nn.S`)
Tensors live on a separate 30 KB heap (0x3FFB8800); numbers are 16.16. All words check dimensions
(`NN: zle wymiary` — bad dimensions, `NN: to nie tensor` — not a tensor) — an error stops the program, not the system.
- allocation: `tensor ( r c -- t )`, `nnreset`, `nnfree`, `tdim`, `tlen`, `t@ ( t i -- f )`, `t! ( f t i -- )`, `t.`
- element-wise: `tfill trand tcopy t+ t- t* tscale taxpy tclip`; reductions: `dot tsum argmax mse`
- algebra: `mxv ( W x y -- )` y = Wx, `mtxv ( W d e -- )` e = Wᵀd, `outer+ ( d x f W -- )` W += f·dxᵀ
- in-place activations: `relu sigmoid tanh softmax`; derivatives for training: `drelu dsigm dtanh ( y d -- )`
- speed: 64x64 matrix · vector 237 µs (17 M multiplies/s), sigmoid 0.4 µs/element

The **`nnlib`** library (PĘD): `2 nn 4 TANH dense 1 SIGM dense` builds a network (up to 8 layers; `LIN RELU SIGM TANH SOFT`),
`wej` / `wyj` are the input and output tensors, `naprzod` (forward), `cel krok ucz` (backpropagation; cross-entropy for
SIGM/SOFT, squared error for LIN), `strata` (loss), `klasa` (class), `nnopis`, `name nnzapis` / `name nnwczyt` (save/load weights).

## Games and programs (`games/`, upload with `python3 tools/put.py games/*.ped`)
| file | |
|---|---|
| `start` → `menu` | OLED menu: w/s/arrows, Enter/space, 1–9 (8 = radar, 9 = weather network; the list scrolls), `q` = shell |
| `waz` / `wazai` | snake (`x` = AI) / the AI plays by itself; library `wazlib` |
| `tetris` | a/d/arrows, w rotate, s down, space drop; high score in `tetris.hi` |
| `pong` | w/s/arrows, AI opponent, `x` = AI plays for you |
| `kostka` | 3D cube (16.16), 45 fps |
| `miastko` / `miastai` | city builder / the AI plays by itself; library `miastlib` (see below) |
| `nnxor` | a 2-4-1 network learns XOR (1000 epochs in 0.14 s) |
| `nnsin` | a 1-16-16-1 network learns a sine live on the OLED (target as dots, network as a line), `q` quits |
| `nncyfry` | a 15-24-10 network recognises noisy 3x5 digits: trains in 0.8 s, accuracy 100% / 84% with 1 wrong pixel; saves weights |
| `radar` | live aircraft around a chosen point, **no computer needed** — see below |
| `nnpog` | experiment: a 26-16-12 network (`nnlib`) learns on the board to forecast temperature 12 h ahead — see below |
| `popcnt`, `blink` | the three compilation modes compared, LED blinking |

### Radar
The board joins Wi-Fi by itself (`wifi j`) and every 10 s downloads ADS-B data over HTTPS from opendata.adsb.fi (`wget`).
- OLED: a radar scope with a rotating sweep, a map (the Vistula and towns), aircraft drawn as silhouettes along their
  heading with an 80-second trail, brightened after the sweep passes; approaching/leaving arrow, "!BLISKO" (close) and
  a blinking LED below 5 km (optionally a buzzer). 23:00–6:00 the screen is off (any key wakes it).
- Keys: `+`/`-` range 10/25/50/100 km, `w`/`s` select an aircraft (type, km/h, climb rate, "nad 1:00" = passes overhead
  in one minute), `i` daily statistics, space list, `p` weather screen, `q` quit.
- Weather screen (`p`): current conditions for the point from Open-Meteo, every 10 min over HTTPS:
  big temperature, icon (sun/clouds/rain/snow/fog/storm), description, feels-like,
  humidity, pressure, wind, alternating with tomorrow's forecast.
- Files: `radar.cfg` (latitude, longitude, range, buzzer pin — created on first run; **put your own location here**,
  the default is central Warsaw), `radar.map` (upload from `games/`), `radar.sta` (daily statistics).
  The program is split into `radar` + the library `radlib` (16 KB file limit).
- `radar.map` covers ~100 km around Warsaw: the Vistula from [Natural Earth](https://www.naturalearthdata.com/)
  (public domain) and towns from OpenStreetMap (© OpenStreetMap contributors, ODbL). Format: the first line is `O` + the map
  origin in hex (5 chars latitude, 5 chars longitude, both in 1/10000 degree, 4 chars metres per 1/10000 degree of
  longitude × 1000), then 6 hex characters per point = x, y in units of 100 m + 2048 relative to the origin; river points, a line `T`, then towns. For another area
  regenerate the file with its own origin line — the code needs no change.

### Weather network (`nnpog`)
Downloads 14 days of hourly temperature for the point in `radar.cfg` from Open-Meteo (HTTPS) and trains a network
(24 h of temperature differences + time of day → the next 12 h) live. The OLED shows the last 24 h, the network's
forecast (line) and Open-Meteo's forecast (dots); the bottom line alternates between the network's error and the error of
the "no change" forecast, both measured on the last 48 h, which the network never trains on. Weights are kept in
`nnpog.w`, new data is fetched every hour.

An honest result: **without a local measurement the network does not beat "no change"** (December 2026: 1.3–1.5 °C vs
1.1 °C). On a PC I also tried pressure, cloud cover, wind, linear regression and correcting Open-Meteo's own forecast
against its later analysis — no gain. A real improvement needs real observations, e.g. a DS18B20 thermometer outside the window.

### MIASTKO
An original city-building game. The code is in the `miastlib` library; `miastko` and `miastai` are two-line launchers
(`uses miastlib` + `0`/`1 ai !`). A 48x28 map of 4x4-pixel tiles (river, lakes, forests), a 32x14 view follows the cursor.
- Keys: arrows/wasd cursor, `1` road $10 (on water a bridge $50), `2` houses $20, `3` shops $40, `4` factories $40,
  `5` power plant $400, `6` park $30, `7` fire station $200, `8` bulldozer, space/Enter build, `+`/`-` tax 0–20%,
  `p` speed (pause / x1 / x4), `x` AI on/off during the game, `z` save, `o` load, `n` new map, `q` quit.
- A month (0.8 s, x4: 0.2 s): power from all plants (150 tiles each) flows along roads and buildings; a zone with a road
  and power grows up to 3 levels when there is demand. Houses want jobs (1 job per 2 people), shops want customers,
  factories want workers; tax above 7% lowers demand. Factories next to houses slow growth, a park next to them speeds it up.
  Fires — a fire station within 6 tiles puts them out. Income = (people + jobs) x tax, minus upkeep of roads, power plants,
  parks and fire stations.
- The status bar alternates: $ and population / date and R C I demand / tax, speed, AI. Cursor: tile type, level, `*` = powered.

**AI** (words `plan fit find goal act`): an urban plan — streets every 3 rows and every 6 columns, every third block
industrial (away from houses), parks in the middle of blocks. One move every 0.25 s: a power plant when buildings exceed
~140 tiles per plant; a fire station per 600 residents; the zone with the highest demand (only once previous ones are built up);
when there is no room along roads it extends streets (bridges over the river) as close to the centre as possible; tax 3–10% depending on cash.
Headless test (30 years): 8200 residents, 4500 jobs, all buildings (720 tiles) powered. AI move 32 ms, month 20 ms.

## Memory map
| region | contents |
|---|---|
| IRAM 0x40078000–0x40080000 | kernel code, part 2 (`.t2`: vi, assembler, KZ, disassembler, NN); formerly core 1's cache |
| IRAM 0x40080000–0x4008B000 | kernel code (44 KB, 25 KB used) |
| IRAM 0x4008B000–0x40098000 | PĘD code (52 KB) + temporary area at 0x40098000 (4 KB); `.text` also holds the nibble dispatch table and X25519 test vectors (DRAM is full) |
| DRAM 0x3FFB0000 | kernel data (+ `.bss`: unpacked KZ dictionary), system variables at 0x3FFB8000 |
| 0x3FFB8800–0x3FFC0000 | NN tensor heap (30 KB) |
| 0x3FFC0000 | task stacks |
| 0x3FFCD200–0x3FFCDE84 | Wi-Fi: 1600 B transmit buffer, 4+1600 B receive mailbox (gap after the editor buffer) |
| 0x3FFC9100 / 0x3FFCE000 / 0x3FFD0000 | editor buffer (16 KB) / sector buffer / library buffer |
| 0x3FFD4000–0x3FFD8000 | sector tables, vi state, nibble bytecode (0x3FFD5400), assembler (0x3FFD6400), file index (0x3FFD6800) |
| 0x3FFD8000–0x3FFDF000 | PĘD program data (28 KB) |
| 0x3FFE0800–0x3FFE3F20 | PĘD dictionary (512 words), marks, local names, buffers; TLSP 0x3FFE3C00 (pinned key), KZ model header 0x3FFE3C80 — unused by ROM after boot |
| SRAM1 0x3FFE4400–0x3FFFDB00 | KZ tables (~100 KB); from 0x3FFE8000 the Wi-Fi start sequence (82 KB, re-read from flash on `wifi`), after the radio starts the receive ring (KZ pauses reception while it works: `wifi_kzwej/wyj`); 0x3FFEC000–0x3FFF4400: TCP/TLS (state, RSA, handshake) and the `wget` response body (up to 29 KB) — KZ overwrites it, a KZ entry counter aborts the download |
| flash 0x1000 / 0x330000 / 0x360000 / 0x3BF000 / 0x3C0000 | system / learned KZ model (~89 KB, with checksum and image addresses) / old FS (read-only) / FS journal / FS v3 |

## Limitations
- no task priorities; no memory protection (like home computers of old);
- the watchdog guards only core 0 (core 1 is stopped with `kill1`);
- Wi-Fi: scan, joining WPA2-PSK (CCMP) networks, DHCP; after `wifi j` the connection stays up
  in the background (task `siec`: ARP, ping 95–100% / ~4 ms, UDP with `udp` and the PĘD words
  `udp>` `udp<` `udpod` `ip` `ip.` `myip`; group key renewal);
- `wget`: one download at a time, HTTP/1.0, and HTTPS with TLS 1.2: `ECDHE-RSA-AES128-GCM-SHA256`
  (X25519, forward secrecy; the server's signature over the key is checked) or `RSA-AES128-GCM-SHA256`;
  body up to 29 KB, URL path up to 383 characters. **The certificate is verified** (`src/x509.S`): an RSA-SHA256
  signature chain to one of 8 built-in roots (`tools/mkca.py` → `src/ca.inc`: ISRG X1, GTS R1, DigiCert G2,
  HARICA 2021, GlobalSign R3, USERTrust, Amazon 1, Microsoft 2017), the CA flag on issuers, and the host name in
  subjectAltName (`*.` = one label). Errors: -10 chain, -11 name. **Validity dates are not checked** (the board has
  no trusted clock) and ECDSA certificates are not supported (the server must have an RSA certificate).
  `0 tlsca` turns verification off. You can also pin a key: after a download `tlskey ( -- addr )` gives the
  SHA-256 of the RSA modulus, `addr tlspin` requires it on the next `wget` (another key → -9). No TCP server. No Bluetooth.

## Wi-Fi without libraries
The ESP32 radio is undocumented; Espressif brings it up with closed-source libraries.
ZIARNO does not contain that code — it only reproduces its **effects**:
1. `sonda/` ("probe") — a one-off ESP-IDF program with a single-step tracer (`src/slad.S`,
   an ICOUNT debug exception after every instruction): every read and write of radio registers
   during `esp_wifi_init/start` is streamed in binary over UART (`tools/slad_zbierz.py`).
2. `tools/wifi_sek.py` turns the trace (~17,600 writes, 3,600 busy-bit polls)
   into a compact sequence `src/wifi_sek.bin`; `wifi_play` in `src/wifi.S` replays it.
3. Channel switching (synthesizer in analog block 0x63 r3–5, AGC/MAC as in libphy), the receive DMA
   ring and beacon parsing — own code (MAC register names after [esp32-open-mac](https://github.com/esp32-open-mac), MIT).
4. WPA2 and IP — own code (`src/wpa.S`, `src/ip.S`): SHA-1/HMAC/PBKDF2/PRF, the 4-way handshake,
   AES on the hardware accelerator, CCMP, GTK unwrap, DHCP, ARP, ICMP echo.
   The network password is stored only in the file `wifi.cfg` on the board (line 1 SSID, line 2 password).

Receive pitfalls: the exact frame length is `sig_len` (RX header, word 6) − 4, not the length
from the DMA descriptor; bit 16 in 0x3FF73800/04 makes the MAC drop encrypted unicast.
The MAC does not fill the descriptor ring in order — ready frames have to be searched for in the whole ring.
The sequence contains calibration values of **one specific** board; on another board record your own:
see [`WIFI.md`](WIFI.md) (`make wifi-tab`, `make wifi-sek`).

| command | |
|---|---|
| `wifi skan` | scan channels 1–13 |
| `wifi j [SSID]` | join (without a name: SSID and password from `wifi.cfg`), DHCP, then the network runs in the background |
| `wifi`, `wifi 0` | status / disconnect |
| `udp a.b.c.d PORT text`, `udp` | send a datagram / show received ones |
| `wget url`, `wget t` | download (prints the body) / self-test with test vectors (incl. RFC 7748 X25519) |

### DNS, TCP, TLS, HTTP (`src/net.S`, `src/tls.S`)
Everything runs in the `siec` task (it shares the hardware AES with CCMP): `net_krok` drives the stages
(numeric address or DNS to the DHCP-provided server → ARP of the next hop → SYN → connection),
`tcp_odb` and `dns_odb` receive segments from `ip_obsluz`. DNS cache: the last name and its address are reused for
10 minutes, and when the DNS server does not answer, the last known address is used. TCP: MSS 1400, window 5600 B
(the receive ring has 9 slots), out-of-order segments dropped (duplicate ACKs),
retransmission of SYN and own data after 0.3 / 0.6 / 1.2 / 2 s. TLS 1.2: ClientHello with SNI, RSA modulus from the first
certificate (searching for the rsaEncryption OID), X25519 (Montgomery ladder, 8×32-bit limbs, ~29 ms), PKCS#1 v1.5 via Montgomery exponentiation
(32-bit words, `mull`/`muluh`), PRF/HMAC/SHA-256 in software, AES-GCM (bitwise GHASH);
records decrypted on the fly in 16-byte blocks with tag verification, the server's Finished
checked before the request is sent.
`wget` error codes: -1 no network, -2 DNS, -3 TCP, -4 TLS, -5 timeout, -6 busy, -7 KZ running, -8 bad URL, -9 pinned key mismatch, -10 untrusted certificate chain, -11 certificate for another name, -NNN HTTP status.
Example: `wget https://opendata.adsb.fi/api/v2/lat/52.2297/lon/21.0122/dist/25` — ~0.6 s.

## License
MIT — see `LICENSE`. Map data in `games/radar.map`: Natural Earth (public domain) and © OpenStreetMap contributors (ODbL).
