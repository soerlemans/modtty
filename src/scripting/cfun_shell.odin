package scripting

import "base:runtime"
import "core:c"
import "core:fmt"
import "core:log"

import j "../ffi/janet"

import ml "../session/modeline"
import p "../session/preferences"
import sh "../session/shell"
import u "../util"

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
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 0)

	sh_props := obtain_shell_props()

	return j.janet_stringv(sh_props.cwd)
}

cfun_shell_cmd :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 0)

	sh_props := obtain_shell_props()

	return j.janet_stringv(sh_props.cmd)
}

cfun_shell_exit_code :: proc "c" (argc: i32, argv: [^]j.Janet) -> j.Janet {
	context = u.obtain_rt_ctx()
	j.janet_fixarity(argc, 0)

	T :: type_of(sh.ShellProperties{}.exit_code)
	#assert(size_of(T) <= size_of(c.int), "Exit code will be truncated during Janet marshalling.")

	sh_props := obtain_shell_props()

	return j.janet_wrap_integer(c.int(sh_props.exit_code))
}

// Register native j.Janet functions.
register_cfun_shell :: proc(env: ^j.JanetTable) {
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

	j.janet_def(
		env,
		"shell-exit-code",
		j.janet_wrap_cfunction(cfun_shell_exit_code),
		"(shell-exit-code)\n\nReturns the last ran command exit code.",
	)
}
