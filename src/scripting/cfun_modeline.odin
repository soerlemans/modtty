package scripting

import "base:runtime"
import "core:c"
import "core:fmt"
import "core:log"

import j "../ffi/janet"

import ml "../session/modeline"
import p "../session/preferences"
import u "../util"

obtain_modeline :: proc() -> ^ml.Modeline {
	val := j.janet_dyn("modeline-callbacks")

	if j.janet_checktype(val, .JANET_POINTER) == 0 {
		typ := j.janet_type(val)
		fmt.eprintf("Janet value type: %v\n", typ)
		j.janet_panic("missing :modeline-callbacks pointer in Janet dynamic bindings!")
	}
	return (^ml.Modeline)(j.janet_unwrap_pointer(val))
}

// Register a modeline callback.
// Odin function binding (register-modeline-cb <func> <optional table>).
// Table can hold following items:
// :priority <integer> higher priority means the modeline will render more to the left on the modeline.
// :interval-ms <integer> amount of time that needs to pass for modeline cell to rerender.
// :visibility <boolean> What the visibility should be of the modeline cell.
cfun_register_modeline_cb :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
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

	cell := ml.ModelineCell{0, ml.CachedText{}, func, initial_props}
	append(&modeline.callbacks, cell)

	return j.janet_wrap_nil()
}

// Register native j.Janet functions.
register_cfun_modeline :: proc(env: ^j.JanetTable) {
	j_fn: j.Janet

	j_fn = j.janet_wrap_cfunction(cfun_register_modeline_cb)
	j.janet_def(
		env,
		"register-modeline-cb",
		j_fn,
		"(register-modeline-cb <callback> <property table>)\n\nRegister a modeline callback.",
	)
}
