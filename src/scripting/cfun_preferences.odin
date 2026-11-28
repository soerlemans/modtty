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

// Odin function binding (set-font-size <size>).
cfun_set_font_size :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = g_ctx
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
	context = g_ctx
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
		log.errorf("Error: %v")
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

// Register native j.Janet functions.
register_cfun_preferences :: proc(env: ^j.JanetTable) {
	j_fn: j.Janet

	j_fn = j.janet_wrap_cfunction(cfun_set_font_size)
	j.janet_def(env, "set-font-size", j_fn, "(set-font-size <size>)\n\nSet terminal font size.")

	j_fn = j.janet_wrap_cfunction(cfun_set_font_path)
	j.janet_def(
		env,
		"set-font-path",
		j_fn,
		"(set-font-path <path>)\n\nSet terminal font load path.",
	)
}
