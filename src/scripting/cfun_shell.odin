package scripting

import "base:runtime"
import "core:c"
import "core:fmt"
import "core:log"

import j "../ffi/janet"

import ml "../session/modeline"
import p "../session/preferences"

ShellProperties :: struct {
	cwd: string, // Current working directory for active shell.
	cmd: string, // Last command of the active shell.
}

obtain_shell_props :: proc() -> ^ShellProperties {
	val := j.janet_dyn("shell-props")

	if j.janet_checktype(val, .JANET_POINTER) == 0 {
		typ := j.janet_type(val)
		fmt.eprintf("Janet value type: %v\n", typ)
		j.janet_panic("missing :shell-props pointer in Janet dynamic bindings!")
	}

	return (^ShellProperties)(j.janet_unwrap_pointer(val))
}

// Register a modeline callback.
cfun_shell_cwd :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = g_ctx
	j.janet_fixarity(argc, 0)

	return j.janet_wrap_nil()
}

cfun_shell_cmd :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = g_ctx
	j.janet_fixarity(argc, 0)


	return j.janet_wrap_nil()
}

// Register native j.Janet functions.
register_cfun_shell :: proc(env: ^j.JanetTable) {
	j_fn: j.Janet

	j.janet_def(
		env,
		"shell-cwd",
		j.janet_wrap_cfunction(cfun_shell_cwd),
		"(shell-cwd)\n\nReturns the shells current working directory as a string.",
	)

	j.janet_def(
		env,
		"shell-cmd",
		j.janet_wrap_cfunction(cfun_shell_cmd),
		"(shell-cwd)\n\nReturns the shells current working directory as a string.",
	)
}
