/* Code and drawings in the cartridge, variables in the console's 64 KB */

OUTPUT_ARCH(m68k)
ENTRY(start)

MEMORY {
    rom (rx) : ORIGIN = 0x00000000, LENGTH = 4M
    ram (rwx) : ORIGIN = 0x00FF0000, LENGTH = 0xF000
}

SECTIONS {
    .text : {
        KEEP(*(.boot))
        *(.text .text.*)
        *(.rodata .rodata.*)
        . = ALIGN(4);
        data_rom = .;
    } > rom
    .data : AT(data_rom) {
        data_start = .;
        *(.data .data.*)
        . = ALIGN(4);
        data_end = .;
    } > ram
    .bss (NOLOAD) : {
        *(.bss .bss.* COMMON)
    } > ram
    rom_end = data_rom + SIZEOF(.data);
    /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
