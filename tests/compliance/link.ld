/* Kode mulai di 0 (nilai reset PC). Data menyusul setelahnya. */
OUTPUT_ARCH("riscv")
ENTRY(_start)
SECTIONS {
    . = 0;
    .text : { *(.text.init) *(.text*) }
    . = ALIGN(16);
    .data : { *(.data*) *(.rodata*) *(.sdata*) *(.bss*) *(.sbss*) }
    . = ASSERT(. <= 0x10000, "image lebih besar dari memori testbench (64 KB)");
}
