# ZIARNO — changelog

Newest first. Description of the current state: `README.md`.

## v0.16 — safer, and easier for others
- **TLS certificate verification** (`src/x509.S`): RSA-SHA256 chain to 8 built-in roots, CA flag on issuers, host name
  from subjectAltName; errors -10 / -11; `tlsca 0` turns it off. Model and generator: `tools/mkca.py`. Open-Meteo,
  adsb.fi, IMGW, met.no and GitHub pass; badssl.com wrong host, self-signed and untrusted root are rejected.
  No validity dates (no clock). Tests: `run.py siec`.
- **Compiler warning** when a name shadows a built-in word; `tools/kolizje.py` in `make test` and CI.
- **Radio on another board:** `WIFI.md` — the method and the procedure; `make wifi-tab`, `make wifi-sek`, the probe
  in two environments (`pio run -e zrzut` / `-e sonda`; both build, the procedure has not been repeated on a second board yet).
- Radar fix: hang after the first download (`var ms`). `put.py` strips only `.ped`.

## v0.15 — faster, more memory, ECDHE
- **KZ model in flash** (0x330000): the learned compression tables are saved once and then loaded in ~1 ms instead of
  185 ms of learning — reading a small file 221 → 44 ms. Header with checksum, dictionary version and image addresses.
- **Nibble bytecode ~20% faster:** threaded dispatch, a 256-entry jump table for `ESC` opcodes (in IRAM), the most common
  operations handled directly. popcount 2264 → 1828 ms, snake 812 → 642 ms.
- **More room for PĘD:** 512-word dictionary (was 256) in free SRAM at 0x3FFE0800, 52 KB of code (was 36), 28 KB of data (was 20).
- **TLS: ECDHE with X25519** (`src/x25519.S`) — forward secrecy; accepted by Open-Meteo, IMGW, met.no, GitHub; the server's
  RSA signature over the key parameters is verified. `wget t` also checks the RFC 7748 vectors. Games fetch Open-Meteo over HTTPS.
- **Server key pinning:** `tlskey`, `tlspin` (error -9 on a different key).
- **TCP:** retransmissions after 0.3 / 0.6 / 1.2 / 2 s instead of every 1 s — seconds saved when a packet is lost.
- **Downloading files from the board:** shell command `tx`, tool `tools/get.py`.
- **Radar:** the map origin lives in the first line of `radar.map`, not in the code — any map works unchanged.
  `nnpog` without `radar.cfg` asks you to run the radar first.
- `make test-szybki` (~3 min), per-group test timing; GitHub Actions build (`.github/workflows/build.yml`, Espressif Xtensa GCC 15.2).

## v0.14 (in progress) — Wi-Fi without libraries: from reception to HTTPS
- **Network in the background:** `wifi j` returns to the prompt and the connection stays up — the `siec` task
  handles all radio traffic (ARP with a 4-entry table, ping, UDP); `wifi` shows the IP,
  `wifi 0` stops the task and the radio. Deauth/disassoc from the router ends the connection.
- **HTTPS without libraries** (`src/tls.S`, `src/net.S`): DNS (server from DHCP), TCP, TLS 1.2
  (RSA + AES-128-GCM + SHA-256, no certificate verification), HTTP/1.0; the `wget` command and word,
  self-test `wget t`; the word `sh` (run a shell command from a program). Fetching
  JSON from opendata.adsb.fi ~0.6 s, 15/15; 26.6 KB in 3 s. Receive mailbox 1600 B.
- **Radar** (`games/radar.ped`): live aircraft around a point, no computer needed —
  the board joins Wi-Fi by itself and downloads ADS-B data over HTTPS every 10 s (the first version,
  bridged through a laptop over UDP, was removed). Then: a radar scope with a map (the Vistula and towns),
  trails, sweep echo, approaching/leaving and time until overhead, alarm below 5 km, range 10–100 km,
  aircraft selection, daily statistics, night mode, settings in `radar.cfg` (coordinates kept out of the code),
  retry after a download error.
- **Radar: weather screen** (key `p`, Open-Meteo over HTTP every 10 min); the radar is split into
  `radar` + `radlib`. `wget`: URL path up to 383 characters (was 127).
- **`nnpog`** (menu 9): a neural network learns a 12-hour temperature forecast on the board, with an honest
  comparison against the "no change" forecast (without a local sensor it does not win — see README).
- **DNS cache** (`wget`): the last name and its address; for 10 min no DNS query, and when the
  DNS server is silent (some ISPs' servers drop queries now and then) — the last known address.
- **Nibble bytecode fix:** literals right before `loc{` in an `n:` word (e.g. `0 loc{ a b }`) were lost
  in the optimizer — locals got wrong values. Test in `t_nib`.
- `cls` in `gfx` mode no longer clears the program's screen.
- **PĘD words:** `ip` `ip.` `myip` `udp>` `udp<` `udpod` — e.g. a UDP echo in one line
  (`: ech begin b udp< dup 0 > { b swap udpod udp> drop | drop } 5 ms key? until ;`, 10/10).
- **GTK renewal:** group EAPOL 1/2 (encrypted) → MIC, GTK unwrap, reply 2/2;
  counter in `wifi`. 70-minute test: the connection holds, ping 91%.
- **UDP:** `udp a.b.c.d PORT text` (source port 4000, next hop via ARP — directly on the local network,
  otherwise via the gateway), `udp` = received datagrams (3 slots of 200 B).
- The receive ring moved from the editor buffer to SRAM1 (vi, `ls` and writes work while connected);
  KZ (file read/write, `help`) pauses reception while it runs, then the ring is rebuilt.
  Transmit buffers and mailboxes in the gap at 0x3FFCD200 (`.bss` was full).
- **IP** (`src/ip.S`): transmitting data through CCMP, DHCP (discover/offer/request/ack) —
  the router assigns an address; then `wifi j` answers ARP and ping from a laptop.
- Reception: frame length from the RX header's `sig_len` (the descriptor length is rounded up —
  hence the earlier "2 B after the frame" that only fitted short frames); clearing bit 16
  in 0x3FF73800/04 (otherwise the MAC drops encrypted unicast); after joining, `wifi_poll` no longer
  eats further frames when the mailbox is full (the DHCP offer was lost behind a forwarded discover).
- A repeated EAPOL 3/4 during DHCP → 4/4 is sent again.
- After association a BSSID filter (0x3FF73000/04/24) = router, as in esp32-open-mac's client mode;
  statistics after `wifi j`: frames addressed to us and how many had the Retry bit.
- **Receive ring:** the MAC does not fill descriptors in order (reloading starts from
  WRXBASE) — `wifi_poll` looks for a ready frame in the whole ring. Before, a frame waited
  for a full lap: ping 70–80% and RTT up to 400 ms; now 95–100%, RTT ~4 ms.
- Rates up to 24 Mb/s in association (fewer retries); a 300 ms pause after 4/4 before DHCP
  (the first discover was lost before the router installed the keys); DHCP 4 attempts, 2.5 s apart.
  Join + DHCP: 5/5 attempts.
- Transmission (`wifi_tx`, queue 0) decoded from a trace of `esp_wifi_80211_tx`; `wifi p`:
  20 probe requests, routers answer the board's MAC (e.g. 20/20 sent, 30 responses).
- `wifi j SSID`: scan, open-system authentication, association with RSN (WPA2-PSK/CCMP),
  waiting for EAPOL 1/4 — works with a real router.
- WPA2 (`src/wpa.S`, pure assembly): SHA-1, HMAC-SHA1, PBKDF2 (PMK matches the
  802.11i test vector), PRF-384 → PTK, 4-way handshake (2/4 with MIC, verifying the MIC of 3/4, 4/4).
  `wifi j` without a name takes the SSID and password from `wifi.cfg` on the board.
- AES-128 on the ESP32 hardware accelerator (`wifi e`: FIPS-197 vector), CCMP (AES-CCM)
  and GTK unwrap (RFC 3394): after joining, router frames decrypt with a correct MIC.
- Old digital-state tables removed from the image (−8.5 KB; channel tables kept).
- RSSI = header byte 0 − 96 (the earlier formula was wrong).
- `wifi skan` sees networks on channels 1–13; `wifi r` — 3 s of listening on channel 6.
- Radio start: a sequence from a single-step trace of Espressif's libraries (`sonda`, `slad.S`),
  replayed by `wifi_play`; image 151 KB (the 82 KB sequence goes to SRAM1, read from flash on `wifi`).
- Earlier replaying only the final register state (`wifi_tab.inc`) was not enough:
  analog blocks 0x68/0x6A need the order used during initialisation.

## v0.13 — reliability
- **Garbage collection fix (bug since v0.9):** `fs_gc` lost the part number (`fs_ent` clobbers `a3`), so it moved
  no live records at all — a file sitting in the victim sector vanished when the sector was erased (found via `tetris.hi`).
  The `gc` test now checks small files written between large ones and untouched other files, also after a restart.
  Before the slow tests `run.py` backs up the file area (`backup/fs3_przed_testem.bin`).
- Second IRAM region 0x40078000 (core 1's cache, disabled): vi, assembler, KZ, disassembler, NN.
  Kernel in main IRAM 37.0 → 25 KB. `tools/wyrownaj.py` aligns `call0` targets between sections.
- TIMG0 watchdog: 2 s without a core 0 tick = chip reset. Reset reason at boot; the `wdt` command.
- Skipping autostart: a key or BOOT within 0.5 s.
- FS journal (0x3BF000): format version, per-sector erase counters (`df`), newer format = read-only;
  GC and allocation prefer less-erased sectors.
- `nnxor` test with a fixed seed (it used to get stuck in a local minimum at random).
- Tests: 126 (+14 slow).

## v0.12 — neural networks in the language
- NN engine in assembly (`src/nn.S`, 2.6 KB): 31 PĘD words — tensors on their own 30 KB heap, element-wise operations,
  `mxv`/`mtxv`/`outer+` (unrolled loops: 17 M MAC/s), `relu sigmoid tanh softmax` (exp from a 2^-x table
  with interpolation) and derivatives, dimension and pointer checks.
- Decimal literals: `0.25`, `-3.5` directly in 16.16.
- A name longer than 7 characters is now an error (the word used to be created but could not be called).
- The `nnlib` library and examples `nnxor`, `nnsin` (live training on the OLED), `nncyfry` (classification, saving weights).
- IRAM split: kernel 44 KB, PĘD code 36 KB.
- Tests: group `nn` (28 checks); 120 in total.

## v0.11 (cont.) — a smaller image: 59.7 → 49.2 KB (−17.5%)
- KZ dictionary stored packed in the image (10137 → 3629 B). Unpacking with an empty model = the same model training as before
  (bit-exact: old files read unchanged, read time unchanged). Dictionary text in a `.bss` buffer (outside the image).
- `help` texts packed with the dictionary (5513 → 2556 B), unpacked on `help word` (~0.4 s).
- Copies of the nibble bytecode operations (1 KB) in an IRAM `.ibss` section filled at boot, not in the image.
- Packing the whole image with unpacking at boot would gain only ~25% — rejected.

## v0.11 — PĘD without the squeeze
- Dictionary of 256 words (was 128); the nibble bytecode calls words 128+ with a new extension `ED n16`.
- `forget word`: removes the word and newer ones, reclaims code and data (every word remembers the state before it).
- `load`, `run`, `^R` in `vi`: a hidden file marker; reloading removes the previous version (MIASTKO 3 times in a row:
  constant data 9044 B; before, the second time gave "out of memory"). `new`, `forget` and reloading do not touch code
  run by a background task or by core 1.
- `see`: a full Xtensa disassembler (the assembler table in reverse + `.n` instructions, `l32r` with the value/variable name,
  constants in code skipped), nibble bytecode listing with word and variable names and jump targets.
- `help word`: a description of every word and command with its stack effect (`src/pomoc.txt`).
- Tests: group `slownik` (92 tests). Image 59.7 KB (+6 KB of descriptions, +3 KB of disassembler).

## v0.10 — tests and tidying up
- `tests/`: 79 tests (+9 slow) on the board (image from RAM, the flashed system untouched, only `_t*` files):
  core, PĘD, `:` = `n:`, assembler, files, KZ (compatibility with `tools/kz.py`), games (snake and MIASTKO with AI), performance;
  `--wolne`: 60 overwrites of a 12 KB file (garbage collection) and resets during writes. `make test`, `make test-pelny`.
- Performance baseline `tests/wydajnosc.json`; the test warns about a slowdown > 10%.
- Git repository; README rewritten as a description of the current state, history moved here.
- The MIASTKO game with AI (`games/miastlib.ped`), menu entry "Miastko - AI".

## v0.9 (cont.) — smaller files: FS v3 + KZ compression

**File system v3** (`src/fs.S`, area 0x3C0000–0x400000, 64 sectors): files are records packed into sectors
(32-byte header + data aligned to 4) instead of a sector per file — in v0.8 every file took at least 4 KB.
- Writing: parts from the last one, in each data before the header; the header of part 0 written last = file committed;
  the old version is erased (status word = 0) only afterwards. Best fit of free space.
- Full disk: garbage collection moves the live records of the sector with the most garbage to a spare empty sector.
- Boot: an index in RAM from two passes over the headers; the highest generation with all parts wins; orphans are erased.
  A sector with foreign content (left over from old firmware) is recognised and never touched.
- Tests: 40 overwrites of a 12 KB file (repeated GC), 16 resets during writes (with and without compression) —
  always the whole old or the whole new version, other files untouched.
- The old system (v1/v2, 0x360000) is only **read**: on the first boot (empty v3 area) its files are copied.

**KZ compression** (`src/kz.S`, bit-exact reference: `tools/kz.py`) — transparent: `cat`, `vi`, `load`, `uses`, `fread`
see plain text, while the packed form goes to flash (only when smaller). Lossless — comments and
formatting stay, programs compile to native code as before (full speed).
- Model: order 1–3 contexts and the current word (4 x 8192 cells), a match model (the longest earlier
  occurrence in the dictionary and the file), a logistic mixer, a 32-bit arithmetic coder.
- Shared model: before every operation the model learns the dictionary `src/slownik.txt` (games, 10 KB) — which is why
  small files compress well. **The dictionary must not be changed** (old files would become unreadable; a file stores its checksum).
- Memory: SRAM1 0x3FFE4400–0x3FFFDB00 (~100 KB; verified that the ROM and core 1 do not use it).
- Cost: reading ~0.2 s, writing ~0.25 s (mostly learning the dictionary), independent of the size of small files.

Result (files outside the dictionary, each packed with a model trained on the others): **10137 B of text → 3335 B (32.9%)**,
`wazlib` 1901 → 627 B. On the board: 10 files (11.8 KB) take **660 B** of flash (v0.8: 10 sectors = 40 KB).

Comparison (the same files): zlib 47.7%, zlib with the dictionary 38.2%, lzma 48.5%, KZ **32.9%**.

## v0.9 — nibble bytecode and assembler
**Nibble bytecode `n: word ... ;`** and **the Xtensa assembler `code word ... end-code`** (two passes, labels forward and
backward, code straight to IRAM) — described in README.

Measured on the snake (`wazlib`, 15 words converted from `:` to `n:`; 300 AI steps with drawing, the same game result):

| | code | time |
|---|---|---|
| native (`:`) | 5151 B IRAM | 88.7 ms |
| nibble bytecode (`n:`) | 219 B IRAM + 1136 B bytecode = **1355 B** (3.8× less) | 992 ms (11× slower) |

**Nibble bytecode optimizer:** literals wait until it is known what they are for — `2 3 +` is computed at compile time,
`x 5 +`, `x 31 and`, `x 2 >>`, `x 4 *`, `x 3 =`, `x 9 <` = one extension with a byte; a variable/array address as a
16-bit offset (`E9`), and `v @`, `v !`, `n v +!` fused into one operation; a comparison before `{ until while` becomes
a conditional jump without a flag on the stack; `0 +`, `1 *`, `dup drop`, `swap swap` disappear. After optimisation the
snake is **944 B** of bytecode (−17%) and **849 ms** (−14%). The rest of the gap to native code (~9.6×) is the cost of
decoding nibbles and dispatching through a table.

Conclusion: `n:` for rarely called code (initialisation, menus, turn-based game logic), `:` for hot loops; both modes
mix freely in one program.

Popcount 0..99999 (`games/popcnt.ped`): assembler **51 ms**, native PĘD 344 ms, nibble bytecode 2250 ms.

## v0.8 — a home computer
- **The `vi file` editor** — full screen in the terminal (ANSI, 80x24) and on the OLED at the same time.
- **File system v2**: files up to **16,256 B** (up to 4 sectors), safe writes (new version first, old erased last,
  generation numbers, cleanup at boot — verified by resetting the board during writes), an index in RAM,
  new commands `cp`, `mv`, `df`, `rx` (raw bytes — used by `tools/put.py`, 12 KB in ~1.7 s).
- **PĘD:** `fread`, `fwrite`, `fsize`, `fname`, `chain` (run another file after this program), `sys` (8 cells that
  survive `new`/`chain`), `hold`/`show` (frame sync with the OLED), arrow keys in `key?`/`key`.
- **Games and demos:** menu, tetris, pong, a 3D cube, snake.
- **Kernel:** fixed a v0.6 bug where `eco` slowed the clock of the **whole chip** even while core 1 was sending the
  picture (a full screen took 211 ms, now 41 ms). I2C to the OLED at ~800 kHz: a full screen in **23 ms**.
  The cube: 45 frames/s synchronised with the display.

## v0.7 — performance

| Test (`prof ...`) | v0.6 | v0.7 |
|---|---|---|
| `100000 [ 1 2 + drop ]` | 20.1 ms | 16.8 ms |
| `100000 [ x @ 1+ x ! ]` | 96.6 ms | 22.6 ms |
| `100000 [ i 3 * 7 + drop ]` | 24.7 ms | 19.7 ms |
| `100000 [ 5 f drop ]` (word with a local) | 44.5 ms | 29.7 ms |
| `1000 [ 1000 [ 0 i s + c! ] ]` | 591 ms | 218 ms |
| `100 [ 100 [ i j + i ta + ! ] ]` | 6.7 ms | 2.9 ms |
| `10000 [ 123456 drop ]` | 2.9 ms | 1.6 ms |
| `bench` (asm) | 385 ms | 228 ms |

- Core 1 sleeps (`waiti` + its own timer) when the OLED has no changes — less current and IRAM free for core 0.
- Compiler: variables/arrays/constants and large numbers embedded in code (`l32r`), a literal + operation fused
  into one (`x @`, `5 +`, `100 <`, `s c!` ...), `n [` with a constant without the stack and without the "forever" test.
- One vector table for both cores — image 22.8 → 20.9 KB.
- `eco` clock calibrated: 1 ms drift per 60 s.

## v0.6
- **Command line:** 120 characters, cursor movement, editing in the middle, 16-line history, Tab completion,
  a 16-character type-ahead buffer.
- **PĘD:** error messages with line numbers, `const`, byte arrays `buf`, `case`, indirect calls (`'`, `exec`),
  `seed`, `us`.
- **Commands:** `prof code` (time in µs), `top` (CPU per task, stack high-water marks, PĘD memory), `eco 0|1`.
- **Power saving:** when core 0 has nothing to do, the CPU switches from the 240 MHz PLL to the 40 MHz crystal until
  the next tick; UART runs from REF_TICK, so it works at any clock; the system clock is corrected on return (0.02% error).

## v0.5 — PĘD 3
The optimizer inlines simple words as machine code. Loop `100000 [ 1 2 + drop ]`: v0.3 interpreter 860 ms,
v0.4 99 ms, v0.5 20 ms. New: if/else, `begin … until/while … repeat`, `exit`, locals, `j`, strings, 16.16
arithmetic, libraries (`uses`); debugger: `.s`, `.h`, `see` (disassembler), `dbg 1` tracing / `dbg 2` single-step.
Snake with AI: `games/wazlib.ped`.

## v0.1–v0.4
Kernel in Xtensa assembly without ESP-IDF: 240 MHz clock, UART, preemptive multitasking, panic with a reason,
core 1 for the OLED, file system v1 (a sector per file), PĘD from an interpreter (v0.3) to a compiler to Xtensa code (v0.4).
