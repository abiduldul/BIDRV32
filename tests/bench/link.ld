OUTPUT_ARCH("riscv")
ENTRY(_start)
SECTIONS {
    . = 0;
    .text   : { *(.text.init) *(.text*) }
    .rodata : { *(.rodata*) *(.srodata*) }
    . = ALIGN(16);
    .data   : { *(.data*) __global_pointer$ = . + 0x800; *(.sdata*) }
    . = ALIGN(4);
    __bss_start = .;
    .bss (NOLOAD) : { *(.sbss*) *(.bss*) *(COMMON) }
    . = ALIGN(4);
    __bss_end = .;
    __stack_top = 0x20000;                      /* 128 KB */
    ASSERT(. <= 0x1E000, "program terlalu besar")
}
