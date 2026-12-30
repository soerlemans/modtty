package preferences

import "core:c"
import "core:c/libc"
import "core:encoding/hex"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"
import "core:sys/posix"

import sdl "vendor:sdl3"

import t "../../types"
import u "../../util"

// TODO: Deduplicate from render package.


when ODIN_OS == .Linux {
	FONT_SYSTEM_DEFAULT :: "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
} else when ODIN_OS == .Darwin {
	// FONT_SYSTEM_DEFAULT :: "/System/Library/Fonts/Supplemental/Courier New.ttf"
	FONT_SYSTEM_DEFAULT :: "/System/Library/Fonts/Supplemental/Andale Mono.ttf"
}
FONT_SIZE :: 15.0
MODELINE_HEIGHT :: 24.0

TITLE_MAX :: 128
FONT_PATH_MAX :: 512

Title :: t.FixedText(TITLE_MAX)
FontPath :: t.FixedText(FONT_PATH_MAX)

AnsiColors :: enum u8 {
	BLACK          = 0,
	RED            = 1,
	GREEN          = 2,
	YELLOW         = 3,
	BLUE           = 4,
	MAGENTA        = 5,
	CYAN           = 6,
	WHITE          = 7,

	// Bright variants:
	BRIGHT_BLACK   = 8,
	BRIGHT_RED     = 9,
	BRIGHT_GREEN   = 10,
	BRIGHT_YELLOW  = 11,
	BRIGHT_BLUE    = 12,
	BRIGHT_MAGENTA = 13,
	BRIGHT_CYAN    = 14,
	BRIGHT_WHITE   = 15,
}


// Settable from Janet.
Preferences :: struct {
	title:           Title,
	font_size:       f32,
	font_path:       FontPath,
	fg_color:        sdl.Color,
	bg_color:        sdl.Color,
	accent_color:    sdl.Color,
	modeline_fg:     sdl.Color,
	modeline_bg:     sdl.Color,
	modeline_height: f32,
	ansi_colors:     [AnsiColors]sdl.Color,
}

preferences_init :: proc() -> ^Preferences {
	prefs := new(Preferences)

	t.set_text(&prefs.title, "ModTTY")

	prefs.font_size = FONT_SIZE
	t.set_text(&prefs.font_path, FONT_SYSTEM_DEFAULT)

	prefs.fg_color = u.ccode_to_color("#EBDBB2")
	prefs.bg_color = u.ccode_to_color("#32302F")

	prefs.modeline_fg = u.ccode_to_color("#FBF1C7")
	prefs.modeline_bg = u.ccode_to_color("#3C3836")
	prefs.modeline_height = MODELINE_HEIGHT

	prefs.accent_color = u.ccode_to_color("#83A598")

	// Default ANSI color slots:
	prefs.ansi_colors[.BLACK] = u.ccode_to_color("#282828")
	prefs.ansi_colors[.RED] = u.ccode_to_color("#CC241D")
	prefs.ansi_colors[.GREEN] = u.ccode_to_color("#98971A")
	prefs.ansi_colors[.YELLOW] = u.ccode_to_color("#D79921")
	prefs.ansi_colors[.BLUE] = u.ccode_to_color("#458588")
	prefs.ansi_colors[.MAGENTA] = u.ccode_to_color("#B16286")
	prefs.ansi_colors[.CYAN] = u.ccode_to_color("#689D6A")
	prefs.ansi_colors[.WHITE] = u.ccode_to_color("#A89984")

	prefs.ansi_colors[.BRIGHT_BLACK] = u.ccode_to_color("#928374")
	prefs.ansi_colors[.BRIGHT_RED] = u.ccode_to_color("#FB4934")
	prefs.ansi_colors[.BRIGHT_GREEN] = u.ccode_to_color("#B8BB26")
	prefs.ansi_colors[.BRIGHT_YELLOW] = u.ccode_to_color("#FABD2F")
	prefs.ansi_colors[.BRIGHT_BLUE] = u.ccode_to_color("#83A598")
	prefs.ansi_colors[.BRIGHT_MAGENTA] = u.ccode_to_color("#D3869B")
	prefs.ansi_colors[.BRIGHT_CYAN] = u.ccode_to_color("#8EC07C")
	prefs.ansi_colors[.BRIGHT_WHITE] = u.ccode_to_color("#FBF1C7")

	return prefs
}
