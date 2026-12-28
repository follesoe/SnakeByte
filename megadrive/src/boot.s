| Everything before main(): the vectors, the cartridge header, and waking up the machine.

        .section .boot, "ax"

        .long   0x00FFFF00              | stack
        .long   start
        .rept   26
        .long   fault
        .endr
        .long   between_lines           | level 4: horizontal blank
        .long   ignore
        .long   vertical_blank          | level 6
        .long   ignore
        .rept   32
        .long   ignore
        .endr

        .ascii  "SEGA MEGA DRIVE "
        .ascii  "(C)C+JF 2026.DEC"
        .ascii  "SNAKE-BYTE                                      "
        .ascii  "SNAKE-BYTE                                      "
        .ascii  "GM 19831224-41"
        .word   0                       | checksum, filled in by tools/finish-rom.js
        .ascii  "J               "
        .long   0x00000000, rom_end - 1 | filled in as well
        .long   0x00FF0000, 0x00FFFFFF
        .ascii  "RA"                    | battery memory for the high scores, on odd addresses
        .byte   0xF8, 0x20
        .long   0x00200001, 0x00203FFF
        .ascii  "            "
        .ascii  "                                        "
        .ascii  "JUE             "

        .globl  start
start:  move.w  #0x2700, %sr
        move.b  0xA10001, %d0           | later consoles stay dark until they are told this
        andi.b  #0x0F, %d0
        beq.s   1f
        move.l  #0x53454741, 0xA14000   | "SEGA"
1:
        move.w  #0x0100, 0xA11100       | the sound processor is never used: stop it, so that this one gets to the sound chip
        move.w  #0x0000, 0xA11200
        moveq   #60, %d0
2:      dbra    %d0, 2b
        move.w  #0x0100, 0xA11200
        move.b  #0x9F, 0xC00011         | the other sound chip hums until its four channels are turned off
        move.b  #0xBF, 0xC00011
        move.b  #0xDF, 0xC00011
        move.b  #0xFF, 0xC00011

        lea     0x00FF0000, %a0         | clear the memory
        move.w  #0x3FBF, %d0            | up to the stack
        moveq   #0, %d1
3:      move.l  %d1, (%a0)+
        dbra    %d0, 3b

        lea     data_rom, %a0           | variables that start with a value
        lea     data_start, %a1
        lea     data_end, %a2
4:      cmpa.l  %a2, %a1
        bhs.s   5f
        move.w  (%a0)+, (%a1)+
        bra.s   4b
5:
        jsr     main
fault:  bra.s   fault

between_lines:                          | the next colour of the sky
        tst.b   sky_begun
        beq.s   4f
        movem.l %d0/%a0-%a1, -(%sp)
        movea.l sky_at, %a0
        move.w  (%a0)+, %d0
        move.l  %a0, sky_at
        cmp.w   -4(%a0), %d0
        beq.s   3f                      | still the same
        lea     0xC00004, %a1           | This comes late when a long instruction had to be finished, and then the line
1:      btst    #2, 1(%a1)              | would begin in the old colour. So let this gap between two lines go by, and
        bne.s   1b                      | take the next one from its very beginning.
2:      btst    #2, 1(%a1)
        beq.s   2b
        move.w  %d0, -4(%a1)
3:      movem.l (%sp)+, %d0/%a0-%a1
        rte
4:      st      sky_begun               | the first one: from the next on, every 8 lines
        move.w  #0x8A07, 0xC00004
        move.l  #0xC0000000, 0xC00004   | that has changed where data goes: back to the first colour
        rte

vertical_blank:
        movem.l %d0-%d1/%a0-%a1, -(%sp)
        jsr     on_frame
        movem.l (%sp)+, %d0-%d1/%a0-%a1
ignore: rte
