package util


import "core:c"
import "core:c/libc"
import "core:encoding/hex"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:sys/posix"
import "core:time"

import sdl "vendor:sdl3"

CCODE_LEN :: 7

// Parser a color code like #2E3440 into a fcolor.
ccode_to_fcolor :: proc(ccode: string) -> sdl.FColor {
	assert(len(ccode) == CCODE_LEN, "Color code must be 7 long (#RRGGBB hexstring)!")
	assert(ccode[0] == '#', "Color code must start with #!")

	bytes, err := hex.decode(transmute([]u8)ccode[1:])
	if err != nil {
		log.errorf("Invalid hex string \"%s\" (%v)", ccode, err)
		os.exit(1)
	}

	fcolor := sdl.FColor {
		(f32(bytes[0]) / 255.0),
		(f32(bytes[1]) / 255.0),
		(f32(bytes[2]) / 255.0),
		1.0,
	}

	return fcolor
}

ccode_to_color :: proc(ccode: string) -> sdl.Color {
	assert(len(ccode) == CCODE_LEN, "Color code must be 7 long (#RRGGBB hexstring)!")
	assert(ccode[0] == '#', "Color code must start with #!")

	bytes, err := hex.decode(transmute([]u8)ccode[1:])
	if err != nil {
		log.errorf("Invalid hex string \"%s\" (%v)", ccode, err)
		os.exit(1)
	}
	defer delete(bytes)

	color := sdl.Color{bytes[0], bytes[1], bytes[2], 255}

	return color
}
