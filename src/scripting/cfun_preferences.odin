package scripting

import "base:runtime"
import "core:c"
import "core:fmt"
import "core:log"
import "core:os"
import "core:strings"

import j "../ffi/janet"

import ml "../session/modeline"
import p "../session/preferences"
import t "../types"
import u "../util"

is_ttf :: proc(path: string) -> bool {
	if path == "" {
		return false
	}
	handle, err := os.open(path)
	if err != os.ERROR_NONE {
		return false
	}
	defer os.close(handle)

	header: [4]u8
	n, read_err := os.read(handle, header[:])
	if read_err != os.ERROR_NONE || n < 4 {
		return false
	}

	// TrueType: 0x00010000.
	is_ttf := header[0] == 0x00 && header[1] == 0x01 && header[2] == 0x00 && header[3] == 0x00

	return is_ttf
}

// Obtain preferences pointer from dynamic binding.
obtain_preferences :: proc() -> ^p.Preferences {
	val := j.janet_dyn("preferences")

	if j.janet_checktype(val, .JANET_POINTER) == 0 {
		typ := j.janet_type(val)
		fmt.eprintf("Janet value type: %v\n", typ)
		j.janet_panic("missing :preferences pointer in Janet dynamic bindings!")
	}
	return (^p.Preferences)(j.janet_unwrap_pointer(val))
}

unwrap_ccode :: proc(j_ccode: j.Janet) -> (string, bool) {
	if !j.janet_istype(j_ccode, .JANET_STRING) {
		j.panic_janet_fmt("The color code argument must be a string", j_ccode)
		return "", false
	}

	str_ccode := j.janet_unwrap_string(j_ccode)
	length := int(j.janet_string_length(str_ccode))
	if length != u.CCODE_LEN {
		j.janet_panic("missing :preferences pointer in Janet dynamic bindings!")
		return "", false
	}

	fg_ccode, err := strings.clone_from_ptr(([^]u8)(str_ccode), length)
	if err != nil {
		log.errorf("Error: %v", err)
		return "", false
	}

	return fg_ccode, true
}

// Odin function binding (set-font-size <size>).
cfun_set_font_size :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	if !j.janet_istype(argv[0], .JANET_NUMBER) {
		j.panic_janet_fmt("First argument must be a number", argv[0])
	}

	size := j.janet_unwrap_number(argv[0])
	if size < 3.0 || size > 96.0 {
		j.janet_panicf("Font size out of range: %g", size)
	}

	prefs := obtain_preferences()
	prefs.font_size = f32(size)
	log.debug("Config set font_size =", prefs.font_size)

	return j.janet_wrap_nil()
}

cfun_set_font_path :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	if !j.janet_istype(argv[0], .JANET_STRING) {
		j.panic_janet_fmt("First argument must be a string", argv[0])
	}

	prefs := obtain_preferences()
	MAX_FONT_PATH_LEN := t.max_bytes(&prefs.font_path)

	j_path := j.janet_unwrap_string(argv[0])
	length := int(j.janet_string_length(j_path))
	if length <= 0 {
		return j.janet_wrap_nil()
	} else if length >= MAX_FONT_PATH_LEN {
		j.janet_panicf("Path length passed exceeds maximum (%d)", c.int(MAX_FONT_PATH_LEN))
		return j.janet_wrap_nil()
	}

	font_path, err := strings.clone_from_ptr(([^]u8)(j_path), length)
	if err != nil {
		log.errorf("Error: %v", err)
	}
	defer delete(font_path)

	if !is_ttf(font_path) {
		log.warnf("Invalid font path passed")
		return j.janet_wrap_nil()
	}

	t.set_text(&prefs.font_path, font_path)
	log.debug("Config set font_size =", prefs.font_size)

	return j.janet_wrap_nil()
}

cfun_set_fg_color :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.fg_color = u.ccode_to_color(ccode)
	log.debug("Config set fg_color =", prefs.fg_color)

	return j.janet_wrap_nil()
}

cfun_set_bg_color :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.bg_color = u.ccode_to_color(ccode)
	log.debug("Config set bg_color =", prefs.bg_color)

	return j.janet_wrap_nil()
}

cfun_set_modeline_fg :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.modeline_fg = u.ccode_to_color(ccode)
	log.debug("Config set modeline_fg =", prefs.modeline_fg)

	return j.janet_wrap_nil()
}

cfun_set_modeline_bg :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.modeline_bg = u.ccode_to_color(ccode)
	log.debug("Config set modeline_bg =", prefs.modeline_bg)

	return j.janet_wrap_nil()
}

cfun_set_accent_color :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.accent_color = u.ccode_to_color(ccode)
	log.debug("Config set accent_color =", prefs.accent_color)

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_black :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.BLACK] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.BLACK] =", prefs.ansi_colors[.BLACK])

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_red :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.RED] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.RED] =", prefs.ansi_colors[.RED])

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_green :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.GREEN] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.GREEN] =", prefs.ansi_colors[.GREEN])

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_yellow :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.YELLOW] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.YELLOW] =", prefs.ansi_colors[.YELLOW])

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_blue :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.BLUE] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.BLUE] =", prefs.ansi_colors[.BLUE])

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_magenta :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.MAGENTA] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.MAGENTA] =", prefs.ansi_colors[.MAGENTA])

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_cyan :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.CYAN] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.CYAN] =", prefs.ansi_colors[.CYAN])

	return j.janet_wrap_nil()
}

cfun_set_ansi_color_white :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 1)

	ccode, ok := unwrap_ccode(argv[0])
	if !ok {
		return j.janet_wrap_nil()
	}
	defer delete(ccode)

	prefs := obtain_preferences()
	prefs.ansi_colors[.WHITE] = u.ccode_to_color(ccode)
	log.debug("Config set ansi_colors[.WHITE] =", prefs.ansi_colors[.WHITE])

	return j.janet_wrap_nil()
}

// Register native j.Janet functions.
register_cfun_preferences :: proc(env: ^j.JanetTable) {
	// Font:
	j.janet_def(
		env,
		"set-font-size",
		j.janet_wrap_cfunction(cfun_set_font_size),
		"(set-font-size <size>)\n\nSet terminal font size.",
	)

	j.janet_def(
		env,
		"set-font-path",
		j.janet_wrap_cfunction(cfun_set_font_path),
		"(set-font-path <path>)\n\nSet terminal font load path.",
	)

	// Colors:
	j.janet_def(
		env,
		"set-fg-color",
		j.janet_wrap_cfunction(cfun_set_fg_color),
		"(set-fg-color <color code>)\n\nSet foreground color of the terminal.",
	)

	j.janet_def(
		env,
		"set-bg-color",
		j.janet_wrap_cfunction(cfun_set_bg_color),
		"(set-bg-color <color code>)\n\nSet background color of the terminal.",
	)

	j.janet_def(
		env,
		"set-modeline-fg",
		j.janet_wrap_cfunction(cfun_set_modeline_fg),
		"(set-modeline-fg <color code>)\n\nSet modeline foreground color.",
	)

	j.janet_def(
		env,
		"set-modeline-bg",
		j.janet_wrap_cfunction(cfun_set_modeline_bg),
		"(set-modeline-bg <color code>)\n\nSet modeline background color.",
	)

	j.janet_def(
		env,
		"set-ansi-color-black",
		j.janet_wrap_cfunction(cfun_set_ansi_color_black),
		"(set-ansi-color-black <color code>)\n\nSet ANSI color color.",
	)
}
