/* SONDA Wi-Fi dla ZIARNA — jednorazowy pomiar, nie część systemu.
 *
 * Uruchamia radio zwykłą drogą (biblioteki Espressif), a po drodze zapisuje:
 *  - zrzut rejestrów cyfrowych przed i po inicjalizacji (różnica = co ustawiła biblioteka),
 *  - kolejne zapisy do analogowych rejestrów radia (I2C wewnątrz układu),
 *  - stan końcowy tych rejestrów analogowych,
 *  - listę sieci ze skanu (sprawdzian dla ZIARNA).
 * Wynik idzie tekstem przez UART; zbiera go tools/sonda_zbierz.py.
 * Hasła sieci nie są tu potrzebne: sonda tylko skanuje i słucha.
 */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_wifi.h"
#include "esp_event.h"
#include "esp_netif.h"
#include "nvs_flash.h"

/* ── dziennik zapisów analogowych ─────────────────────────────────── */
typedef struct { uint8_t typ, blk, host, reg, msb, lsb, dane, x; } wpis_t;
#define NMAX 14000
static wpis_t dz[NMAX];
static volatile int ndz, nutr;

static void loguj(uint8_t typ, uint32_t blk, uint32_t host, uint32_t reg,
                  uint32_t msb, uint32_t lsb, uint32_t dane)
{
    if (ndz < NMAX) {
        wpis_t *w = &dz[ndz++];
        w->typ = typ; w->blk = blk; w->host = host; w->reg = reg;
        w->msb = msb; w->lsb = lsb; w->dane = dane;
    } else nutr++;
}

typedef uint32_t (*f6_t)(uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t);
#define ROM_I2C_W      0x400041A4u   /* rom_i2c_writeReg(blk, host, reg, dane) */
#define ROM_I2C_WM     0x400041FCu   /* rom_i2c_writeReg_Mask(blk, host, reg, msb, lsb, dane) */
#define ROM_CHIP_I2C_W 0x40004168u   /* rom_chip_i2c_writeReg(blk, host, reg, dane) */
#define ROM_I2C_R      0x40004148u   /* rom_i2c_readReg(blk, host, reg) */

static uint32_t h_w(uint32_t a, uint32_t b, uint32_t c, uint32_t d, uint32_t e, uint32_t f)
{ loguj('W', a, b, c, 0, 0, d); return ((f6_t)ROM_I2C_W)(a, b, c, d, e, f); }
static uint32_t h_wm(uint32_t a, uint32_t b, uint32_t c, uint32_t d, uint32_t e, uint32_t f)
{ loguj('M', a, b, c, d, e, f); return ((f6_t)ROM_I2C_WM)(a, b, c, d, e, f); }
static uint32_t h_cw(uint32_t a, uint32_t b, uint32_t c, uint32_t d, uint32_t e, uint32_t f)
{ loguj('C', a, b, c, 0, 0, d); return ((f6_t)ROM_CHIP_I2C_W)(a, b, c, d, e, f); }

/* libphy pobiera tablicę funkcji radia z ROM: podmieniamy w niej zapisy I2C */
extern void *__real_phy_get_romfuncs(void);
static uint32_t *tab; static int npodm;
void *__wrap_phy_get_romfuncs(void)
{
    uint32_t *t = __real_phy_get_romfuncs();
    if (!tab) {
        tab = t;
        if ((uint32_t)t >= 0x3FFAE000u && (uint32_t)t < 0x40000000u)   /* w RAM: da się podmienić */
            for (int i = 0; i < 400; i++) {
                if (t[i] == ROM_I2C_W)      { t[i] = (uint32_t)h_w;  npodm++; }
                else if (t[i] == ROM_I2C_WM){ t[i] = (uint32_t)h_wm; npodm++; }
                else if (t[i] == ROM_CHIP_I2C_W) { t[i] = (uint32_t)h_cw; npodm++; }
            }
    }
    return t;
}
extern uint32_t __real_ram_chip_i2c_writeReg(uint32_t, uint32_t, uint32_t, uint32_t);
uint32_t __wrap_ram_chip_i2c_writeReg(uint32_t a, uint32_t b, uint32_t c, uint32_t d)
{ loguj('w', a, b, c, 0, 0, d); return __real_ram_chip_i2c_writeReg(a, b, c, d); }
extern uint32_t __real_ram_chip_i2c_readReg(uint32_t, uint32_t, uint32_t);
uint32_t __wrap_ram_chip_i2c_readReg(uint32_t a, uint32_t b, uint32_t c)
{ uint32_t r = __real_ram_chip_i2c_readReg(a, b, c); loguj('r', a, b, c, 0, 0, r); return r; }

/* ── zrzuty rejestrów ─────────────────────────────────────────────── */
typedef struct { uint32_t od, dlug; } zakres_t;
static const zakres_t przed_i_po[] = {      /* znane bloki (bezpieczne do czytania zawsze) */
    {0x3FF00000, 0x1000},   /* DPORT: zegary, macierz przerwań */
    {0x3FF45000, 0x1000},   /* FE2 */
    {0x3FF46000, 0x1000},   /* FE */
    {0x3FF48000, 0x1000},   /* RTC (+ RTC_I2C) */
    {0x3FF5C000, 0x2000},   /* (AGC?) + NRX + BB */
    {0x3FF66000, 0x1000},   /* APB_CTRL / SYSCON */
};
static const zakres_t tylko_po[] = {        /* nieopisane: czytane dopiero przy włączonym Wi-Fi */
    {0x3FF4A000, 0x1000}, {0x3FF4D000, 0x2000}, {0x3FF52000, 0x1000},
    {0x3FF6A000, 0x1000}, {0x3FF6F000, 0x11000},
};

static void zrzut(char znak, const zakres_t *z, int n)
{
    for (int k = 0; k < n; k++) {
        printf("Z%c %08lx %08lx\n", znak, (unsigned long)z[k].od, (unsigned long)z[k].dlug);
        for (uint32_t a = z[k].od; a < z[k].od + z[k].dlug; a += 32) {
            uint32_t v[8]; int nz = 0;
            for (int i = 0; i < 8; i++) { v[i] = *(volatile uint32_t *)(a + 4 * i); nz |= v[i] != 0; }
            if (!nz) continue;                      /* same zera: pomijamy */
            printf("%08lx", (unsigned long)a);
            for (int i = 0; i < 8; i++) printf(" %08lx", (unsigned long)v[i]);
            printf("\n");
        }
        fflush(stdout);
    }
}

/* ---- tryb ŚLAD (slad.S): każdy zapis/odczyt rejestrów radia, krok po kroku, binarnie przez UART ---- */
#ifndef SLAD                            /* pio run -e zrzut: SLAD=0 (zrzut rejestrów -> wifi_tab.inc) */
#define SLAD 1
#endif
void slad_start(void), slad_stop(void), slad_znak(uint32_t k);
static volatile int nramek, nodp;
static uint8_t mojmac[6];
static void rx_cb(void *b, wifi_promiscuous_pkt_type_t t)
{
    wifi_promiscuous_pkt_t *p = b; nramek++;
    if (p->payload[0] == 0x50 && !memcmp(p->payload + 4, mojmac, 6)) nodp++;   /* probe response do nas */
}
static uint8_t probe[] = { 0x40, 0, 0, 0, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0, 0, 0,
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0, 1, 8, 0x82, 0x84, 0x8b, 0x96, 0x0c, 0x12, 0x18, 0x24,
    0x32, 4, 0x30, 0x48, 0x60, 0x6c };
static void pokaz(const char *n, uint32_t a, int slow)
{
    printf("\n#%s %08lx:", n, (unsigned long)a);
    if (a >= 0x3FFAE000 && a < 0x40000000)
        for (int i = 0; i < slow; i++) printf(" %08lx", (unsigned long)((volatile uint32_t *)a)[i]);
    printf("\n");
}

static void slad_main(void)
{
    printf("\n#RESET %lu %lu\n", (unsigned long)(*(volatile uint32_t *)0x3FF48034 & 0x3F),
           (unsigned long)((*(volatile uint32_t *)0x3FF48034 >> 6) & 0x3F));
    vTaskDelay(pdMS_TO_TICKS(1500));
    printf("\n#SLAD start\n"); fflush(stdout); vTaskDelay(pdMS_TO_TICKS(100));
    volatile uint32_t *st = (volatile uint32_t *)0x3FF480B0;   /* RTC_CNTL_STORE0..3: test kroków */
    slad_znak(0xEE);
    slad_start();
    st[0] = 0x11; st[1] = 0x22; st[2] = 0x33; st[3] = st[0] + st[2];
    slad_stop();
    slad_znak(0xEF);

    nvs_flash_init();
    esp_netif_init();
    esp_event_loop_create_default();
    esp_netif_create_default_wifi_sta();
    wifi_init_config_t cfg = WIFI_INIT_CONFIG_DEFAULT();
    slad_znak(1);
    slad_start();
    esp_wifi_init(&cfg);
    slad_znak(2);
    esp_wifi_set_mode(WIFI_MODE_STA);
    esp_wifi_start();
    slad_znak(3);
    vTaskDelay(pdMS_TO_TICKS(300));          /* zadanie Wi-Fi kończy start (też śledzone: jeden rdzeń) */
    slad_znak(4);
    esp_wifi_set_promiscuous_rx_cb(rx_cb);
    esp_wifi_set_promiscuous(true);
    slad_znak(5);
    esp_wifi_set_channel(6, WIFI_SECOND_CHAN_NONE);
    slad_znak(6);
    vTaskDelay(pdMS_TO_TICKS(50));
    slad_stop();
    slad_znak(7);
    vTaskDelay(pdMS_TO_TICKS(2000));
    printf("\n#ramek %d w 2 s (kanal 6)\n", nramek);
    /* nadawanie: dwa razy ta sama ramka (probe request), śledzone */
    esp_wifi_get_mac(WIFI_IF_STA, mojmac);
    memcpy(probe + 10, mojmac, 6);
    for (int k = 0; k < 2; k++) {
        slad_znak(8 + 2 * k);
        slad_start();
        esp_wifi_80211_tx(WIFI_IF_STA, probe, sizeof probe, true);
        vTaskDelay(pdMS_TO_TICKS(30));
        slad_stop();
        slad_znak(9 + 2 * k);
        uint32_t pl = *(volatile uint32_t *)0x3FF73D20;
        pokaz("plcp0", 0x3FF73D20, 0);
        uint32_t d = 0x3FF00000 | (pl & 0xFFFFF);
        pokaz("desk", d, 3);
        pokaz("bufor", ((volatile uint32_t *)d)[1], 24);
    }
    nodp = 0;
    for (int k = 0; k < 20; k++) { esp_wifi_80211_tx(WIFI_IF_STA, probe, sizeof probe, true); vTaskDelay(pdMS_TO_TICKS(50)); }
    printf("\n#mac %02x:%02x:%02x:%02x:%02x:%02x probe response do nas: %d\n#SONDA koniec\n",
           mojmac[0], mojmac[1], mojmac[2], mojmac[3], mojmac[4], mojmac[5], nodp);
    fflush(stdout);
    for (;;) vTaskDelay(1000);
}

void app_main(void)
{
    if (SLAD) slad_main();
    vTaskDelay(pdMS_TO_TICKS(1500));
    printf("\n#SONDA start\n");
    zrzut('A', przed_i_po, sizeof przed_i_po / sizeof *przed_i_po);

    nvs_flash_init();
    esp_netif_init();
    esp_event_loop_create_default();
    esp_netif_create_default_wifi_sta();
    wifi_init_config_t cfg = WIFI_INIT_CONFIG_DEFAULT();
    esp_wifi_init(&cfg);
    esp_wifi_set_mode(WIFI_MODE_STA);
    esp_wifi_start();
    printf("#tablica %p podmienione %d, wpisow I2C po starcie %d\n", tab, npodm, ndz);

    wifi_scan_config_t sc = { .show_hidden = true };
    esp_wifi_scan_start(&sc, true);
    static wifi_ap_record_t ap[30]; uint16_t n = 30;
    esp_wifi_scan_get_ap_records(&n, ap);
    for (int i = 0; i < n; i++)
        printf("S %02x:%02x:%02x:%02x:%02x:%02x %2d %4d %s\n", ap[i].bssid[0], ap[i].bssid[1], ap[i].bssid[2],
               ap[i].bssid[3], ap[i].bssid[4], ap[i].bssid[5], ap[i].primary, ap[i].rssi, ap[i].ssid);

    /* stan do odtworzenia: kanał 1, odbiór wszystkich ramek */
    esp_wifi_set_promiscuous(true);
    esp_wifi_set_channel(1, WIFI_SECOND_CHAN_NONE);
    vTaskDelay(pdMS_TO_TICKS(500));
    uint8_t mac[6]; esp_wifi_get_mac(WIFI_IF_STA, mac);
    printf("#mac %02x:%02x:%02x:%02x:%02x:%02x\n", mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);

    printf("#dziennik %d utracone %d\n", ndz, nutr);
    for (int i = 0; i < ndz; i++)
        printf("I %c %02x %x %02x %d %d %02x\n", dz[i].typ, dz[i].blk, dz[i].host, dz[i].reg,
               dz[i].msb, dz[i].lsb, dz[i].dane);
    fflush(stdout);

    /* stan końcowy bloków analogowych, których dotykała biblioteka */
    static uint8_t byl[256][8];
    for (int i = 0; i < ndz; i++) if (dz[i].host < 8) byl[dz[i].blk][dz[i].host] = 1;
    for (int b = 0; b < 256; b++) for (int h = 0; h < 8; h++) if (byl[b][h]) {
        printf("R %02x %x", b, h);
        for (int r = 0; r < 64; r++) printf(" %02x", (uint8_t)((f6_t)ROM_I2C_R)(b, h, r, 0, 0, 0));
        printf("\n");
    }
    zrzut('B', przed_i_po, sizeof przed_i_po / sizeof *przed_i_po);
    zrzut('C', tylko_po, sizeof tylko_po / sizeof *tylko_po);

    /* łańcuch deskryptorów odbioru (rejestr bazy 0x3ff73088) i początki buforów z ramkami */
    vTaskDelay(pdMS_TO_TICKS(300));
    uint32_t d = *(volatile uint32_t *)0x3ff73088;
    printf("#rx baza %08lx nast %08lx ost %08lx\n", (unsigned long)d,
           (unsigned long)*(volatile uint32_t *)0x3ff7308c, (unsigned long)*(volatile uint32_t *)0x3ff73090);
    for (int i = 0; i < 40 && d >= 0x3FFAE000u && d < 0x40000000u; i++) {
        uint32_t *q = (uint32_t *)d;
        printf("D %08lx %08lx %08lx %08lx :", (unsigned long)d, (unsigned long)q[0], (unsigned long)q[1], (unsigned long)q[2]);
        uint8_t *b = (uint8_t *)q[1];
        if ((uint32_t)b >= 0x3FFAE000u && (uint32_t)b < 0x40000000u)
            for (int k = 0; k < 96; k++) printf(" %02x", b[k]);
        printf("\n");
        d = q[2];
        if (d == *(volatile uint32_t *)0x3ff73088) break;
    }

    /* zmiana kanału: zapisy analogowe i stan bloków radia osobno dla każdego kanału */
    static const zakres_t radio[] = { {0x3FF45000, 0x1000}, {0x3FF46000, 0x1000}, {0x3FF5C000, 0x2000} };
    for (int ch = 1; ch <= 13; ch++) {
        int od = ndz;
        esp_wifi_set_channel(ch, WIFI_SECOND_CHAN_NONE);
        vTaskDelay(pdMS_TO_TICKS(100));
        printf("K %d %d\n", ch, ndz - od);
        for (int i = od; i < ndz; i++)
            printf("I %c %02x %x %02x %d %d %02x\n", dz[i].typ, dz[i].blk, dz[i].host, dz[i].reg,
                   dz[i].msb, dz[i].lsb, dz[i].dane);
        zrzut('0' + (ch % 10), radio, 3);           /* ZK.. = stan po przełączeniu */
        for (int bb = 0; bb < 256; bb++) for (int h = 0; h < 8; h++) if (byl[bb][h]) {
            printf("R %02x %x", bb, h);
            for (int r = 0; r < 64; r++) printf(" %02x", (uint8_t)((f6_t)ROM_I2C_R)(bb, h, r, 0, 0, 0));
            printf("\n");
        }
        fflush(stdout);
    }
    printf("#SONDA koniec\n");
    fflush(stdout);
    for (;;) vTaskDelay(pdMS_TO_TICKS(1000));
}
