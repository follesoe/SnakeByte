;
; Everything that has to be quick: waking up, the two interrupts, and drawing in the field.
;
; The field is a bitmap of 120 x 120 dots. Video memory can only be written to while nothing is shown, which is about 1,100
; steps of the processor for each picture. So the game draws in ordinary memory (_easel), and puts what has changed in a
; queue of pairs of bytes with their addresses. The interrupt at the end of the picture takes them from there with the stack
; pointer, the fastest way there is: 11 steps for each pair.
;
; A picture can only show 256 different tiles, and the field alone takes 240. So there is an interrupt between the lines as
; well, which changes the meaning of the tile numbers on its way down: the upper block of memory, or the lower one.
;
	.module video

	.globl _main, _on_frame, _pad
	.globl s__DATA, l__DATA, s__INITIALIZER, s__INITIALIZED, l__INITIALIZER

QUEUE = 0xC000		; 63 times: address, two bytes
SPRITES = 0xC100
SPLITS = 0xC1A0		; what the line interrupt works from: control, line, control, line...
NEXT_SPLITS = 0xC1A8	; the same for the next picture
WAVE = 0xC200
STACK = 0xD000		; it grows down, to where the variables end
EASEL = 0xD000		; a page for each of the 15 columns of tiles
COLOURS = 0xDF00	; what is left of its last page: eight palettes for the background, and eight for the sprites

	.globl _sprites, _next_splits, _wave
_sprites = SPRITES
_next_splits = NEXT_SPLITS
_wave = WAVE

rP1 = 0x00
rTIMA = 0x05
rTMA = 0x06
rTAC = 0x07
rIF = 0x0F
rLCDC = 0x40
rSTAT = 0x41
rSCY = 0x42
rSCX = 0x43
rLY = 0x44
rLYC = 0x45
rDMA = 0x46
rBGP = 0x47
rOBP0 = 0x48
rOBP1 = 0x49
rVBK = 0x4F		; and these are only there on a Game Boy Color: which half of the video memory
rBCPS = 0x68		; where in the palettes, and the next register has what is there
rOCPS = 0x6A
rIE = 0xFF

; High memory
copy_sprites = 0x80	; 10 bytes of code: nothing else can be read while sprites are copied
line_jump = 0x8A	; 3 bytes: a jump to what the line interrupt does
ready = 0x8D		; not 0 if the next picture is complete
queued = 0x8E		; bytes in the queue
split = 0x8F		; where the line interrupt is in SPLITS
stack = 0x90		; 2 bytes
bank = 0x92		; the part of the cartridge from 4000 on
console = 0x93		; which one it is, see video.h
new_colours = 0x94	; a bit for each half of the palettes that has changed: the background's two, and the sprites'
sending = 0x95		; not 0 while a Super Game Boy listens to the lines that are for the buttons otherwise
rROMB = 0x2000
ROOM_BANK = 2		; the others are in video.h
NOTE_BANK = 3
ROOM_HIGH = 0	; the high bits of the two shades: all ones for the dark ones, and 0 for the light ones

; --- The cartridge ----------------------------------------------------------------------------------------------------

	.area _HEADER (ABS)
	.org 0x40
	jp frame
	.org 0x48
	jp 0xFF00 + line_jump
	.org 0x50
	jp dark_frame
	.org 0x58
	reti
	.org 0x60
	reti
	.org 0x100
	nop
	jp power_on
	.org 0x14F
	.ds 1		; rgbfix writes the rest of the header

	.area _CODE
	.area _HOME
	.area _INITIALIZER
	.area _GSINIT
	.area _GSFINAL
	.area _DATA
	.area _INITIALIZED
	.area _BSEG
	.area _BSS
	.area _HEAP

	.area _DATA
_screen::		; for the next picture
	.ds 5		; scroll y, scroll x, shades of the background, of sprites, and of the other sprites
_ring::
	.ds 1		; which line of tile memory has the first line of the field
_easel_line::
	.ds 1
_room::
	.ds 2
_blit_count::
	.ds 1

	.area _CODE

; --- Waking up -----------------------------------------------------------------------------------------------------------

; Every console leaves something else in the registers.
power_on:
	ld b, #1	; a Game Boy Color
	cp #0x11
	jr z, 1$
	ld d, a
	ld a, c
	ld b, #2	; a Super Game Boy, which is a little too fast
	cp #0x14
	jr nz, 2$
	bit 7, d	; the second kind has a clock of its own
	jr z, 1$
	inc b
	jr 1$
2$:	ld b, #0
1$:	ld a, b
	ldh (console), a

; Also where A + B + SELECT + START leads
_wake_up::
	di
	ld sp, #STACK
	; silence, and the screen off
	xor a
	ldh (0x26), a
	ldh (rTAC), a
	ldh a, (rLCDC)
	add a, a
	jr nc, 2$
1$:	ldh a, (rLY)
	cp #145
	jr nz, 1$
	xor a
	ldh (rLCDC), a
2$:	; clear the memory
	ld hl, #0xC000
	ld bc, #0x0F00	; not the stack, which is in use
	call clear
	ld hl, #EASEL
	ld bc, #0x1000
	call clear
	ld a, #1	; the colours of the maps first. On the first Game Boy this is the same half again
	call clear_half
	xor a
	call clear_half
	ld hl, #s__INITIALIZER
	ld de, #s__INITIALIZED
	ld bc, #l__INITIALIZER
3$:	ld a, b
	or c
	jr z, 4$
	ld a, (hl+)
	ld (de), a
	inc de
	dec bc
	jr 3$
4$:	ld hl, #copy_code
	ld c, #copy_sprites
	ld b, #10
5$:	ld a, (hl+)
	ldh (c), a
	inc c
	dec b
	jr nz, 5$
	ld a, #0xC3	; jp
	ldh (line_jump), a
	ld a, #1
	ldh (bank), a
	ld (rROMB), a
	xor a
	ldh (ready), a
	ldh (queued), a
	ldh (new_colours), a
	ldh (sending), a
	ldh (rIF), a
	call _split_lines
	ld a, #7	; pictures, lines and the timer
	ldh (rIE), a
	call _main
	jr _wake_up

clear_half:
	ldh (rVBK), a
	ld hl, #0x8000
	ld bc, #0x2000
clear:	xor a
	ld (hl+), a
	dec bc
	ld a, b
	or c
	jr nz, clear
	ret

copy_code:
	ldh (rDMA), a
	ld a, #40
1$:	dec a
	jr nz, 1$
	ret

; --- The end of a picture -------------------------------------------------------------------------------------------------

frame:	push af
	push bc
	push de
	push hl
	ldh a, (ready)
	or a
	jr z, 9$
	ld a, #>SPRITES
	call 0xFF00 + copy_sprites
	call empty_queue
	ldh a, (new_colours)
	or a
	call nz, send_colours
	ld hl, #_screen
	ld a, (hl+)
	ldh (rSCY), a
	ld a, (hl+)
	ldh (rSCX), a
	ld a, (hl+)
	ldh (rBGP), a
	ld a, (hl+)
	ldh (rOBP0), a
	ld a, (hl)
	ldh (rOBP1), a
	ld hl, #NEXT_SPLITS
	ld de, #SPLITS
	.rept 8
	ld a, (hl+)
	ld (de), a
	inc e
	.endm
	xor a
	ldh (ready), a
9$:	ld hl, #SPLITS
	ld a, (hl+)
	ldh (rLCDC), a
	ld a, (hl+)
	ldh (rLYC), a
	ld a, l
	ldh (split), a
	ldh a, (rIF)
	and #0xFD
	ldh (rIF), a
	ei		; the lines cannot wait for the rest
	ld a, #1	; what follows needs the usual part of the cartridge, and this may be in the middle of a room
	ld (rROMB), a
	call _on_frame
	ldh a, (bank)
	ld (rROMB), a
	pop hl
	pop de
	pop bc
	pop af
	ret

; Jumps into the middle of 63 copies of the same five instructions, so that as many are left as there are pairs.
empty_queue:
	ldh a, (queued)
	or a
	ret z
	ld e, a
	srl a
	srl a
	ld l, a
	ld d, #0
	ld h, d
	add hl, de	; five bytes for each pair
	ld a, #<queue_done
	sub a, l
	ld l, a
	ld a, #>queue_done
	sbc a, h
	ld h, a
	ld (saved_stack), sp
	ld sp, #QUEUE
	jp (hl)
	.rept 63
	pop hl
	pop de
	ld (hl), e
	inc l
	ld (hl), d
	.endm
queue_done:
	ld hl, #saved_stack
	ld a, (hl+)
	ld h, (hl)
	ld l, a
	ld sp, hl
	xor a
	ldh (queued), a
	ret

; The palettes, as many halves as there is time for. The others have to wait for the next picture.
send_colours:
	ld e, a
	ld b, #1	; the bit for this half
	ld d, #0	; and its number
1$:	ld a, e
	and b
	jr z, 3$
	ldh a, (rLY)
	sub #144
	cp #8		; it takes less than two lines
	jr nc, 4$
	ld a, d
	swap a
	add a, a
	ld l, a
	ld h, #>COLOURS
	and #0x20
	or #0x80	; one after the other
	ld c, #rBCPS
	bit 1, d
	jr z, 2$
	ld c, #rOCPS
2$:	ldh (c), a
	inc c
	.rept 32
	ld a, (hl+)
	ldh (c), a
	.endm
	ld a, e
	xor b
	ld e, a
3$:	inc d
	sla b
	bit 4, b
	jr z, 1$
4$:	ld a, e
	ldh (new_colours), a
	ret

	.area _DATA
saved_stack:
	.ds 2
	.area _CODE

; void next_frame(void): what has been drawn is complete. Waits until it is on the screen, if that is on.
_next_frame::
	ldh a, (rLCDC)
	add a, a
	ret nc
	ld a, #1
	ldh (ready), a
1$:	di		; so that the picture cannot end between looking and sleeping
	ldh a, (ready)
	or a
	jr z, 2$
	halt		; wakes up without going to the interrupt, which has to wait for ei
	nop
	ei
	nop
	jr 1$
2$:	ei
	ret

; --- Between the lines ----------------------------------------------------------------------------------------------------

; void split_lines(void): the interrupt changes the control register at the lines in SPLITS
_split_lines::
	ld hl, #at_split
	ld b, #0x40	; when a certain line begins
	jr set_line_jump

; void wave_lines(void): the interrupt moves every line sideways, by the numbers in WAVE
_wave_lines::
	ld hl, #at_wave
	ld b, #0x08	; at the end of each line
set_line_jump:
	di
	ld a, l
	ldh (line_jump + 1), a
	ld a, h
	ldh (line_jump + 2), a
	ld a, b
	ldh (rSTAT), a
	; One of the old kind may be waiting, and writing to rSTAT makes one as well. It would take the next step in SPLITS.
	ld hl, #0xFF00 + rIF
	res 1, (hl)
	ei
	ret

; One line early, and then it waits for the end of that line.
at_split:
	push af
	push hl
	ldh a, (split)
	ld l, a
	ld h, #>SPLITS
1$:	ldh a, (rSTAT)
	and #3
	jr nz, 1$
	ld a, (hl+)
	ldh (rLCDC), a
	ld a, (hl+)
	ldh (rLYC), a
	ld a, l
	ldh (split), a
	pop hl
	pop af
	reti

at_wave:
	push af
	push hl
	ldh a, (rLY)
	ld l, a
	ld h, #>WAVE
	ld a, (hl)
	ldh (rSCX), a
	pop hl
	pop af
	reti

; --- The field ------------------------------------------------------------------------------------------------------------

; void clear_easel(void)
_clear_easel::
	ld a, #ROOM_BANK
	ldh (bank), a	; first this, because a picture can end in between
	ld (rROMB), a
	ld a, (_room)
	ld e, a
	ld a, (_room + 1)
	ld d, a
	ld h, #>EASEL
	ld b, #ROOM_HIGH
1$:	ld l, #0
	ld c, #15
2$:	.rept 8
	ld a, (de)
	inc e
	ld (hl+), a
	ld (hl), b
	inc l
	.endm
	dec c
	jr nz, 2$
	ld a, e
	add a, #8
	ld e, a
	jr nc, . + 3
	inc d
	inc h
	ld a, h
	cp #>EASEL + 15
	jr nz, 1$
usual_bank:
	ld a, #1
	ldh (bank), a
	ld (rROMB), a
	ret

; void clear_cell(uint8_t column): what is behind the maze, at easel_line
_clear_cell::
	ld c, a
	srl a
	ld b, a
	add a, #>EASEL
	ld d, a
	; room + 128 * the column of tiles + easel_line
	ld h, b
	xor a
	srl h
	rra
	ld l, a
	ld a, (_room)
	add a, l
	ld l, a
	ld a, (_room + 1)
	adc a, h
	ld h, a
	ld a, (_easel_line)
	ld e, a
	add a, l
	ld l, a
	sla e
	ld b, #0xF0	; the half that is new: the left one
	bit 0, c
	jr z, 1$
	ld b, #0x0F
1$:	ld a, #ROOM_BANK
	ldh (bank), a
	ld (rROMB), a
	.rept 5
	ld a, (de)	; the new half in the place of the old one
	xor (hl)
	and b
	ld c, a
	ld a, (de)
	xor c
	ld (de), a
	inc l
	inc e
	ld a, (de)
	xor #ROOM_HIGH ^ 0xFF
	or b
	xor #ROOM_HIGH ^ 0xFF
	ld (de), a
	inc e
	.endm
	jp usual_bank

; void paint(const uint8_t *picture, uint8_t column): a cell, at easel_line
_paint::
	ld c, a
	srl a
	add a, #>EASEL
	ld h, a
	ld a, (_easel_line)
	add a, a
	ld l, a
	bit 0, c
	jr nz, right_half
	.rept 5
	ld a, (de)
	xor (hl)
	and #0xF0
	xor (hl)
	ld (hl+), a
	ld a, (de)
	inc de
	swap a
	xor (hl)
	and #0xF0
	xor (hl)
	ld (hl+), a
	.endm
	ret
right_half:
	.rept 5
	ld a, (de)
	swap a
	xor (hl)
	and #0x0F
	xor (hl)
	ld (hl+), a
	ld a, (de)
	inc de
	xor (hl)
	and #0x0F
	xor (hl)
	ld (hl+), a
	.endm
	ret

; void send_cell(uint8_t column): puts the cell at easel_line in the queue
_send_cell::
	srl a
	ld b, a
	add a, #>EASEL
	ld d, a
	ld a, (_easel_line)
	ld c, a
	add a, a
	ld e, a
	ld a, (_ring)
	add a, c
	and #0x7F
	ld c, a
	ldh a, (queued)
	ld l, a
	ld h, #>QUEUE
	.rept 5
	; in a column of tiles, one line follows the other
	ld a, c
	and #0x3F
	add a, a
	bit 0, b
	jr z, . + 4
	or #0x80
	ld (hl+), a
	ld a, b
	srl a
	or #0x80
	bit 6, c
	jr z, . + 4
	or #0x10
	ld (hl+), a
	ld a, (de)
	inc e
	ld (hl+), a
	ld a, (de)
	inc e
	ld (hl+), a
	inc c
	res 7, c
	.endm
	ld a, l
	ldh (queued), a
	ret

; void send_line(uint8_t line): puts a whole line of the field in the queue
_send_line::
	ld c, a
	add a, a
	ld e, a
	ld d, #>EASEL
	ld a, (_ring)
	add a, c
	and #0x7F
	ld c, a
	and #0x3F
	add a, a
	ld b, a
	ld a, c
	and #0x40
	rrca
	rrca
	or #0x80
	ld c, a
	ldh a, (queued)
	ld l, a
	ld h, #>QUEUE
	.rept 7
	ld a, b
	ld (hl+), a
	ld a, c
	ld (hl+), a
	ld a, (de)
	inc e
	ld (hl+), a
	ld a, (de)
	dec e
	inc d
	ld (hl+), a
	ld a, b
	or #0x80
	ld (hl+), a
	ld a, c
	inc c
	ld (hl+), a
	ld a, (de)
	inc e
	ld (hl+), a
	ld a, (de)
	dec e
	inc d
	ld (hl+), a
	.endm
	ld a, b
	ld (hl+), a
	ld a, c
	ld (hl+), a
	ld a, (de)
	inc e
	ld (hl+), a
	ld a, (de)
	ld (hl+), a
	ld a, l
	ldh (queued), a
	ret

; --- Small things in video memory, while a picture is shown -------------------------------------------------------------------

; void poke(uint8_t *to, uint8_t value)
_poke::
	ld l, a
1$:	di
	ldh a, (rSTAT)
	and #2
	jr z, 2$
	ei
	jr 1$
2$:	ld a, l
	ld (de), a
	ei
	ret

; void blit(uint8_t *to, const uint8_t *from): blit_count pairs of bytes. The memory can be written to until the drawing of
; the next line begins, which is at least 20 steps after the look at rSTAT: enough for two bytes, if they are at hand.
_blit::
	ld h, d
	ld l, e
3$:	ld a, (bc)
	inc bc
	ld d, a
	ld a, (bc)
	inc bc
	ld e, a
5$:	di
	ldh a, (rSTAT)
	and #2
	jr z, 4$
	ei
	jr 5$
4$:	ld a, d
	ld (hl+), a
	ld a, e
	ld (hl+), a
	ei
	ld a, (_blit_count)
	dec a
	ld (_blit_count), a
	jr nz, 3$
	ret

; --- While the screen is off -----------------------------------------------------------------------------------------------

; void lcd_off(void): only after the last line, because anything else harms the screen. The music and the clock go on,
; so the timer ends the pictures now, 59.4 times a second.
_lcd_off::
	ldh a, (rLCDC)
	add a, a
	ret nc
1$:	ei
	nop
	di
	ldh a, (rLY)
	cp #145
	jr c, 1$
	cp #152
	jr nc, 1$
	xor a
	ldh (rLCDC), a
	ld a, #256 - 69
	ldh (rTIMA), a
	ldh (rTMA), a
	ld a, #4
	ldh (rTAC), a
	xor a
	ldh (rIF), a
	ei
	ret

dark_frame:
	push af
	push bc
	push de
	push hl
	ld a, #1
	ld (rROMB), a
	call _on_frame
	ldh a, (bank)
	ld (rROMB), a
	pop hl
	pop de
	pop bc
	pop af
	reti

; uint16_t notes_at(const uint8_t *at): two bytes from the part of the cartridge with the music. Only for the interrupt, which
; may have come in the middle of a room.
_notes_at::
	ld a, #NOTE_BANK
	ld (rROMB), a
	ld a, (de)
	ld c, a
	inc de
	ld a, (de)
	ld b, a
	ld a, #1	; the usual one, where the player is
	ld (rROMB), a
	ret

; void pour_colours(void): the palettes of the background, without waiting for the end of the picture. The same rules as for
; blit, and this takes 16 steps.
_pour_colours::
	ld a, #0x80
	ldh (rBCPS), a
	ld hl, #COLOURS
	ld c, #rBCPS + 1
	ld b, #16
1$:	di
	ldh a, (rSTAT)
	and #2
	jr nz, 2$
	.rept 4
	ld a, (hl+)
	ldh (c), a
	.endm
	ei
	dec b
	jr nz, 1$
	ret
2$:	ei
	jr 1$

; --- Much at once, into any memory ---------------------------------------------------------------------------------------------

; void copy_far(uint8_t bank, uint8_t *to, const void *from, uint16_t size): from that part of the cartridge, two bytes at a
; time, so there will be one more if the size is an odd number. They are written as soon as the memory can be written to.
; There are at least 20 steps left then, and it takes 17.
_copy_far::
	ldh (bank), a	; first this, because a picture can end in between
	ld (rROMB), a
	ldhl sp, #2
	ld a, (hl+)
	ld c, a
	ld a, (hl+)
	ld b, a
	ld a, (hl+)
	ld h, (hl)
	ld l, a
	inc hl
	srl h
	rr l
1$:	di
	ldh a, (rSTAT)
	and #2
	jr nz, 2$
	ld a, (bc)
	ld (de), a
	inc bc
	inc de
	ld a, (bc)
	ld (de), a
	ei
	inc bc
	inc de
	dec hl
	ld a, h
	or l
	jr nz, 1$
	pop hl		; what has been read is taken off the stack here
	add sp, #4
	push hl
	jp usual_bank
2$:	ei
	jr 1$

; void copy_letters(uint8_t *to, const uint8_t *from, uint16_t size): one bit for each dot becomes two
_copy_letters::
	ldhl sp, #2
	ld a, (hl+)
	ld h, (hl)
	ld l, a
1$:	di
	ldh a, (rSTAT)
	and #2
	jr z, 2$
	ei
	jr 1$
2$:	ld a, (bc)
	ld (de), a
	inc de
	ld (de), a
	ei
	inc de
	inc bc
	dec hl
	ld a, h
	or l
	jr nz, 1$
	pop hl
	pop af
	jp (hl)

; --- The buttons -----------------------------------------------------------------------------------------------------------

; uint8_t read_pad(void): start, select, B, A, down, up, left, right
_read_pad::
	ldh a, (sending)
	or a
	ld a, (_pad)
	ret nz
	ld a, #0x20
	ldh (rP1), a
	ldh a, (rP1)
	ldh a, (rP1)
	cpl
	and #0x0F
	ld b, a
	ld a, #0x10
	ldh (rP1), a
	ldh a, (rP1)
	ldh a, (rP1)
	ldh a, (rP1)
	ldh a, (rP1)
	ldh a, (rP1)
	ldh a, (rP1)
	cpl
	and #0x0F
	swap a
	or b
	ld b, a
	ld a, #0x30
	ldh (rP1), a
	ld a, b
	ret

; --- The Super Game Boy ------------------------------------------------------------------------------------------------------

; void send_packet(const uint8_t *packet): 16 bytes, bit by bit, over the lines that say which buttons to look at. An interrupt
; in between makes a bit longer, and that does no harm.
_send_packet::
	ld a, #1
	ldh (sending), a
	xor a		; both lines: a new packet
	ldh (rP1), a
	ld b, #16
	ld a, #0x30
	ldh (rP1), a
1$:	ld a, (de)
	inc de
	ld c, a
	ld h, #8
2$:	rr c
	ld a, #0x10	; a 1
	jr c, 3$
	ld a, #0x20	; a 0
3$:	call send_bit
	dec h
	jr nz, 2$
	dec b
	jr nz, 1$
	ld a, #0x20	; and one more
	call send_bit
	xor a
	ldh (sending), a
	ret

send_bit:
	ldh (rP1), a
	nop
	nop
	ld a, #0x30
	nop
	ldh (rP1), a
	nop
	nop
	nop
	ret
