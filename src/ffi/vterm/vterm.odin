package vterm

import "core:c"

when ODIN_OS == .Linux {
		foreign import libvterm {
				// Prefer locally built libvterm as it comes with debug symbols.
				"../../../deps/build/_deps/vterm-src/.libs/libvterm.a",
				"system:vterm"
		}
} else when ODIN_OS == .Darwin {
		foreign import libvterm {
 				// FIXME: Not woking not MACHO.
				// "../../../deps/build/_deps/vterm-src/.libs/libvterm.a",
				"system:vterm"
		}
} else when ODIN_OS == .Windows {
		foreign import libvterm {
				"../../../deps/build/_deps/vterm-src/.libs/vterm.lib",
		}
}

VTermOutputCallback :: #type proc "c" (s: [^]u8, len: c.size_t, user: rawptr)

VTERM_MAX_CHARS_PER_CELL :: 6

VTermProp :: enum {
	/* NONE = 0 */
	CURSORVISIBLE = 1, // bool.
	CURSORBLINK, // bool.
	ALTSCREEN, // bool.
	TITLE, // string.
	ICONNAME, // string.
	REVERSE, // bool.
	CURSORSHAPE, // number.
	MOUSE, // number.
	FOCUSREPORT, // bool.
	N_PROPS, // Prop size.
}

VTermValueType :: enum {
	/* NONE = 0 */
	BOOL = 1,
	INT,
	STRING,
	COLOR,
	N_VALUETYPES,
}

VTermColorType :: enum u8 {
  /**
   * If the lower bit of `type` is not set, the colour is 24-bit RGB.
   */
  VTERM_COLOR_RGB = 0x00,

  /**
   * The colour is an index into a palette of 256 colours.
   */
  VTERM_COLOR_INDEXED = 0x01,

  /**
   * Mask that can be used to extract the RGB/Indexed bit.
   */
  VTERM_COLOR_TYPE_MASK = 0x01,

  /**
   * If set, indicates that this colour should be the default foreground
   * color, i.e. there was no SGR request for another colour. When
   * rendering this colour it is possible to ignore "idx" and just use a
   * colour that is not in the palette.
   */
  VTERM_COLOR_DEFAULT_FG = 0x02,

  /**
   * If set, indicates that this colour should be the default background
   * color, i.e. there was no SGR request for another colour. A common
   * option when rendering this colour is to not render a background at
   * all, for example by rendering the window transparently at this spot.
   */
  VTERM_COLOR_DEFAULT_BG = 0x04,

  /**
   * Mask that can be used to extract the default foreground/background bit.
   */
  VTERM_COLOR_DEFAULT_MASK = 0x06
}


VTermModifier :: enum c.int {
	NONE  = 0x00,
	SHIFT = 0x01,
	ALT   = 0x02,
	CTRL  = 0x04,
}

VTermKey :: enum c.int {
	NONE = 0,
	ENTER,
	TAB,
	BACKSPACE,
	ESCAPE,
	UP,
	DOWN,
	LEFT,
	RIGHT,
	INS,
	DEL,
	HOME,
	END,
	PAGEUP,
	PAGEDOWN,
	FUNCTION_0 = 256, // F1 is FUNCTION_0 + 1, F2 is FUNCTION_0 + 2, etc.
}

VTermScreenCellAttrs :: bit_field i32 {
	bold:      i32 | 1,
	underline: i32 | 2,
	italic:    i32 | 1,
	blink:     i32 | 1,
	reverse:   i32 | 1,
	conceal:   i32 | 1,
	strike:    i32 | 1,
	font:      i32 | 4, // 0 to 9.
	dwl:       i32 | 1, // On a DECDWL or DECDHL line.
	dhl:       i32 | 2, // On a DECDHL line (1=top 2=bottom).
	small:     i32 | 1,
	baseline:  i32 | 2,
}


VTermStringFragmentFlags :: bit_field c.size_t {
	len:     c.size_t | 30,
	initial: bool     | 1,
	final:   bool     | 1,
}

VTermStringFragment :: struct {
	str:         [^]u8,
	using flags: VTermStringFragmentFlags,
}

VTermValue :: struct #raw_union {
	boolean: c.int,
	number:  c.int,
	string:  VTermStringFragment,
	color:   VTermColor,
}

// Opaque C handles
VTerm :: struct {}
VTermState :: struct {}
VTermScreen :: struct {}

VTermPos :: struct {
	row: c.int,
	col: c.int,
}

VTermRect :: struct {
	start_row: c.int,
	end_row:   c.int,
	start_col: c.int,
	end_col:   c.int,
}

VTermColor :: struct #raw_union {
	type:    u8,
	rgb:     struct {
		type:  u8,
		red:   u8,
		green: u8,
		blue:  u8,
	},
	indexed: struct {
		type: u8,
		idx:  u8,
	},
}

VTermScreenCell :: struct {
	chars: [VTERM_MAX_CHARS_PER_CELL]u32,
	width: u8,
	attrs: VTermScreenCellAttrs,
	fg:    VTermColor,
	bg:    VTermColor,
}

// Screen callbacks structure (must match vterm.h layout)
VTermScreenCallbacks :: struct {
	damage:      proc "c" (rect: VTermRect, user: rawptr) -> c.int,
	moverect:    proc "c" (dest: VTermRect, src: VTermRect, user: rawptr) -> c.int,
	movecursor:  proc "c" (pos: VTermPos, oldpos: VTermPos, visible: c.int, user: rawptr) -> c.int,
	settermprop: proc "c" (prop: VTermProp, val: ^VTermValue, user: rawptr) -> c.int,
	bell:        proc "c" (user: rawptr) -> c.int,
	resize:      proc "c" (rows: c.int, cols: c.int, user: rawptr) -> c.int,
	sb_pushline: proc "c" (cols: c.int, cells: [^]VTermScreenCell, user: rawptr) -> c.int,
	sb_popline:  proc "c" (cols: c.int, cells: [^]VTermScreenCell, user: rawptr) -> c.int,
	sb_clear:    proc "c" (user: rawptr) -> c.int,
}

VTermStateFallbacks :: struct {
  control: proc "c" (control: u8, user: rawptr) -> c.int,
  csi: proc "c" (leader: cstring, args: ^c.long, argcount: c.int, intermed: cstring, command: u8, user: rawptr) -> c.int,
  osc: proc "c" (command: c.int,  frag: VTermStringFragment, user: rawptr) -> c.int,
  dcs: proc "c" (command: cstring,  commandlen: c.size_t, frag: VTermStringFragment, user: rawptr) -> c.int,
  apc: proc "c" (frag: VTermStringFragment, user: rawptr) -> c.int,
  pm: proc "c" (frag: VTermStringFragment, user: rawptr) -> c.int,
  sos: proc "c" (frag: VTermStringFragment, user: rawptr) -> c.int
}

/*
typedef struct {
  int (*putglyph)(VTermGlyphInfo *info, VTermPos pos, void *user);
  int (*movecursor)(VTermPos pos, VTermPos oldpos, int visible, void *user);
  int (*scrollrect)(VTermRect rect, int downward, int rightward, void *user);
  int (*moverect)(VTermRect dest, VTermRect src, void *user);
  int (*erase)(VTermRect rect, int selective, void *user);
  int (*initpen)(void *user);
  int (*setpenattr)(VTermAttr attr, VTermValue *val, void *user);
  int (*settermprop)(VTermProp prop, VTermValue *val, void *user);
  int (*bell)(void *user);
  int (*resize)(int rows, int cols, VTermStateFields *fields, void *user);
  int (*setlineinfo)(int row, const VTermLineInfo *newinfo, const VTermLineInfo *oldinfo, void *user);
  int (*sb_clear)(void *user);
  // ABI-compat only enabled if vterm_state_callbacks_has_premove() is invoked
  int (*premove)(VTermRect dest, void *user);
} VTermStateCallbacks;
*/

@(default_calling_convention = "c")
foreign libvterm {
	// Lifecycle
	vterm_new :: proc(rows: c.int, cols: c.int) -> ^VTerm ---
	vterm_free :: proc(vt: ^VTerm) ---
	vterm_set_size :: proc(vt: ^VTerm, rows: c.int, cols: c.int) ---
	vterm_set_utf8 :: proc(vt: ^VTerm, is_utf8: c.int) ---

	// Input / Output
	// vterm_input_write :: proc(vt: ^VTerm, bytes: [^]u8, len: c.size_t) -> c.size_t ---
	vterm_input_write :: proc(vt: ^VTerm, bytes: rawptr, len: c.size_t) -> c.size_t ---
	vterm_output_read :: proc(vt: ^VTerm, buffer: [^]u8, len: c.size_t) -> c.size_t ---
	vterm_output_set_callback :: proc(vt: ^VTerm, func: VTermOutputCallback, user: rawptr) ---

	// State layer
	vterm_obtain_state :: proc(vt: ^VTerm) -> ^VTermState ---
	vterm_state_reset :: proc(state: ^VTermState, hard: c.int) ---

	// Screen layer
	vterm_obtain_screen :: proc(vt: ^VTerm) -> ^VTermScreen ---
	vterm_screen_reset :: proc(screen: ^VTermScreen, hard: c.int) ---
	vterm_screen_set_callbacks :: proc(screen: ^VTermScreen, callbacks: ^VTermScreenCallbacks, user: rawptr) ---

    vterm_screen_set_unrecognised_fallbacks :: proc(screen: ^VTermScreen, fallbacks: ^VTermStateFallbacks, user: rawptr) ---
    vterm_screen_get_unrecognised_fbdata :: proc(screen: ^VTermScreen) -> rawptr ---

	vterm_screen_flush_damage :: proc(screen: ^VTermScreen) ---
	vterm_screen_get_cell :: proc(screen: ^VTermScreen, pos: VTermPos, cell: ^VTermScreenCell) -> c.int ---
	vterm_screen_convert_color_to_rgb :: proc(screen: ^VTermScreen, col: ^VTermColor) ---

	// Keyboard layer
	vterm_keyboard_unichar :: proc(vt: ^VTerm, c: u32, mod: VTermModifier) ---
	vterm_keyboard_key :: proc(vt: ^VTerm, key: VTermKey, mod: VTermModifier) ---
	vterm_keyboard_start_paste :: proc(vt: ^VTerm) ---
	vterm_keyboard_end_paste :: proc(vt: ^VTerm) ---
}
