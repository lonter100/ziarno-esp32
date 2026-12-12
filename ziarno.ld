/* ZIARNO: wektory (wspólne dla rdzeni) + kod w IRAM, dane w DRAM; ładowane przez ROM */
MEMORY {
  iram2 (rx): ORIGIN = 0x40078000, LENGTH = 0x8000   /* pamięć podręczna APP CPU (wyłączona) — ładuje ją ROM */
  iram (rx) : ORIGIN = 0x40080000, LENGTH = 0xB000   /* dalej: kod generowany przez PĘD */
  dram (rw) : ORIGIN = 0x3FFB0000, LENGTH = 0x8000
  dram2 (r) : ORIGIN = 0x3FFE8000, LENGTH = 0x15B00  /* SRAM1: sekwencja Wi-Fi (KZ używa tego jako roboczej!) */
}
ENTRY(_start)
SECTIONS {
  .vectors : {
    *(.vgap.literal .vgap)              /* rzadko używany kod w luce 0x000-0x2FF */
    . = 0x300;
    KEEP(*(.vectors))
  } > iram
  .text   : ALIGN(4) { *(.literal .text .literal.* .text.*) } > iram
  .t2     : ALIGN(4) { *(.t2.literal .t2) } > iram2
  .ibss (NOLOAD) : ALIGN(4) { *(.ibss) } > iram    /* kod tworzony przy starcie: nie ma go w obrazie */
  .rodata : ALIGN(8) { *(.rodata .rodata.* .data .data.*) } > dram
  .bss (NOLOAD) : ALIGN(8) { *(.bss .bss.*) } > dram   /* bufory: nie ma ich w obrazie */
  .sek    : ALIGN(4) { *(.sek) } > dram2
  /DISCARD/ : { *(.xtensa.info) *(.comment) }
}
