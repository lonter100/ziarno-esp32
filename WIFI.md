# Wi-Fi without libraries — how it works and how to port it to your board

ZIARNO drives the ESP32 radio with no Espressif code at all. The radio is undocumented, so the start-up
sequence was **recorded** once from a normal ESP-IDF program and is **replayed** by ZIARNO. This file explains
the method and how to redo the recording for another ESP32 board.

> **Important:** `src/wifi_sek.bin` contains calibration values measured on *one particular chip*. On another
> board the replayed values may be slightly off (weak reception, packet loss) or the radio may not start at all.
> Redo the recording below for your own board. The procedure has only been run on the author's board so far.

## The method

1. **Probe** (`sonda/`): a small ESP-IDF program that starts Wi-Fi the normal way (`esp_wifi_init`,
   `esp_wifi_start`, channel 6, promiscuous receive). PHY calibration data storage is disabled
   (`sdkconfig.defaults`), so the full calibration runs and gets recorded.
2. **Single-step trace** (`sonda/src/slad.S`): during `esp_wifi_init/start` the probe enables the Xtensa
   debug exception with `ICOUNT = -2`, so a handler runs **before every instruction**. It decodes the
   instruction at `EPC6`; for every store (and selected loads) that targets radio register blocks it sends
   a binary frame over UART at 921600 baud: size, address, value, number of instructions since the previous
   frame. Markers (`slad_znak`) separate the stages. About 17,600 writes and 3,600 busy-bit polls are recorded.
3. **Sequence** (`tools/wifi_sek.py`): turns the trace into a compact replay program, `src/wifi_sek.bin` (~84 KB):
   register writes as XOR deltas against the last value written, pauses proportional to the instruction gaps,
   and waits on the 4 kinds of busy bits seen in the trace. Cache, interrupt and DMA-pointer registers are skipped.
4. **Replay** (`wifi_play` in `src/wifi.S`): executes the sequence when you type `wifi`. Because the sequence
   is 82 KB it is read again from flash each time (it overlaps the RAM used by KZ compression).
5. **Own code from there on**: channel switching (the synthesiser in analog block 0x63 regs 3–5, AGC/MAC
   settings as libphy does them), the RX DMA ring, beacon parsing, WPA2 (`src/wpa.S`), DHCP/ARP/ICMP/UDP
   (`src/ip.S`), DNS/TCP/TLS/HTTP (`src/net.S`, `src/tls.S`).

What did **not** work: replaying only the *final* register state. Analog blocks 0x68/0x6A need the exact
sequence (calibration loops read back results and adjust).

Receive pitfalls worth knowing: the real frame length is `sig_len` from the RX header (word 6) minus 4, not the
DMA descriptor length; bit 16 in 0x3FF73800/04 makes the MAC drop encrypted unicast; the MAC does not fill the
descriptor ring in order, so the whole ring is scanned for finished frames.

## Recording your own board

Two things come from the chip itself, so both must be recorded on your board:

| file | what | recorded with |
|---|---|---|
| `src/wifi_tab.inc` | analog register values and per-channel synthesiser/front-end tables (`wifi_ana`, `wifi_kan`) | probe in dump mode (`pio run -e zrzut`), `make wifi-tab` |
| `src/wifi_sek.bin` | the full start-up write sequence incl. calibration | probe in trace mode (`pio run -e sonda`), `make wifi-sek` |

You need PlatformIO (with the `espidf` framework) and `esptool`. **Flashing the probe overwrites the system**;
ZIARNO's file system (0x3C0000) and KZ model (0x330000) lie outside the probe's partitions.

    esptool --chip esp32 read-flash 0 0x400000 backup/flash_4MB.bin   # once: full backup
    (cd sonda && pio run -e zrzut -t upload) && make wifi-tab         # register dump -> src/wifi_tab.inc
    (cd sonda && pio run -e sonda -t upload) && make wifi-sek         # trace -> src/wifi_sek.bin
    make && make run                                                  # test from RAM: wifi skan, wifi j
    make flash                                                        # then ZIARNO for good

Each `make wifi-…` resets the board, records over UART at 921600 baud until the probe prints `#SONDA koniec`
(about 10 s for the trace on the author's board; the tools give up after 3 min for the dump, 20 min for the trace) and converts the result.
**Status:** both probe variants build, but this two-step procedure has not yet been repeated on a second board.
Keep the board at room temperature and in its usual place while recording: the calibration is taken then.

Check after `make run`: `wifi skan` should list networks with plausible signal levels; `wifi j` then
`ping` from a PC (`ping <board IP>`) shows the packet loss. On the author's board losses of 15–60 % are
common, which is the main reason HTTPS downloads sometimes take several seconds.
