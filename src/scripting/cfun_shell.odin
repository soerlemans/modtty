package scripting

import "base:runtime"
import "core:c"
import "core:fmt"
import "core:log"

import j "../ffi/janet"

import ml "../session/modeline"
import p "../session/preferences"
import sh "../session/shell"

obtain_shell_props :: proc() -> ^sh.ShellProperties {
	val := j.janet_dyn("shell-properties")

	if j.janet_checktype(val, .JANET_POINTER) == 0 {
		typ := j.janet_type(val)
		fmt.eprintf("Janet value type: %v\n", typ)
		j.janet_panic("missing :shell-properties pointer in Janet dynamic bindings!")
	}

	return (^sh.ShellProperties)(j.janet_unwrap_pointer(val))
}

// Register a modeline callback.
cfun_shell_cwd :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = g_ctx
	j.janet_fixarity(argc, 0)

	sh_props := obtain_shell_props()
	log.errorf("sh_prosp: %v", sh_props.cwd)

	return j.janet_stringv(sh_props.cwd)
}

cfun_shell_cmd :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = g_ctx
	j.janet_fixarity(argc, 0)

	sh_props := obtain_shell_props()

	return j.janet_stringv(sh_props.cmd)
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
