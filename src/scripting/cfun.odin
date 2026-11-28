package scripting

import "base:runtime"
import "core:c"
import "core:fmt"
import "core:log"

import j "../ffi/janet"

import ml "../session/modeline"
import p "../session/preferences"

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

obtain_modeline :: proc() -> ^ml.Modeline {
	val := j.janet_dyn("modeline-callbacks")

	if j.janet_checktype(val, .JANET_POINTER) == 0 {
		typ := j.janet_type(val)
		fmt.eprintf("Janet value type: %v\n", typ)
		j.janet_panic("missing :modeline-callbacks pointer in Janet dynamic bindings!")
	}
	return (^ml.Modeline)(j.janet_unwrap_pointer(val))
}

// Odin function binding (set-font-size <size>).
cfun_set_font_size :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = g_ctx
	j.janet_fixarity(argc, 1)

	size := j.janet_unwrap_number(argv[0])
	if size < 3.0 || size > 96.0 {
		j.janet_panicf("Font size out of range: %g", size)
	}

	prefs := obtain_preferences()
	prefs.font_size = f32(size)
	log.debug("Config set font_size =", prefs.font_size)

	return j.janet_wrap_nil()
}


// Register a modeline callback.
// Odin function binding (register-modeline-cb <func> <optional table>).
// Table can hold following items:
// :priority <integer> higher priority means the modeline will render more to the left on the modeline.
// :interval-ms <integer> amount of time that needs to pass for modeline cell to rerender.
// :visibility <boolean> What the visibility should be of the modeline cell.
cfun_register_modeline_cb :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = g_ctx
	j.janet_arity(argc, 1, 2)

	if !j.janet_istype(argv[0], .JANET_FUNCTION) {
		j.panic_janet_fmt("First argument must be a function", argv[0])
	}

	func := j.janet_unwrap_function(argv[0])

	// Optional argument checking.
	initial_props: ^j.JanetTable
	if (argc == 2) {
		if !j.janet_istype(argv[1], .JANET_TABLE) {
			j.panic_janet_fmt("Second optional argument must a janet table", argv[1])
		}
		initial_props = j.janet_unwrap_table(argv[1])
	} else {
		initial_props = j.janet_table(0)
	}

	// Pin so the objects wont be moved around.
	j.janet_gcroot(j.janet_wrap_function(func))
	j.janet_gcroot(j.janet_wrap_table(initial_props))

	modeline := obtain_modeline()

	cell := ml.ModelineCell{func, initial_props}

	append(&modeline.callbacks, cell)

	return j.janet_wrap_nil()
}

// Register native j.Janet functions.
register_cfuns :: proc(env: ^j.JanetTable) {
	fn_val := j.janet_wrap_cfunction(cfun_set_font_size)
	j.janet_def(env, "set-font-size", fn_val, "(set-font-size n)\n\nSet terminal font size.")

	fn_val = j.janet_wrap_cfunction(cfun_register_modeline_cb)
	j.janet_def(
		env,
		"register-modeline-cb",
		fn_val,
		"(register-modeline-cb priority lambda)\n\nRegister a modeline callback.",
	)
}
